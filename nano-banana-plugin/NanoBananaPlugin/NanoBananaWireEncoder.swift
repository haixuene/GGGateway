import CryptoKit
import Foundation

extension MakerSuiteWireEncoder {
    /// Encodes a Gemini-style request body into the MakerSuite `CreateInteractionStream` positional wire array.
    static func encodeInteractionRequest(_ geminiBody: JSONValue, upstreamModel: String) throws -> [JSONValue] {
        guard case .object(let root) = geminiBody else {
            throw EncodeError.invalidRequest("request body must be a JSON object")
        }

        let qualified = upstreamModel.hasPrefix("models/") ? upstreamModel : "models/\(upstreamModel)"
        var inputItems: [JSONValue] = []

        if let sys = root["systemInstruction"]?.objectValue ?? root["system_instruction"]?.objectValue,
           let sysParts = sys["parts"]?.arrayValue {
            inputItems.append(contentsOf: encodeInteractionParts(sysParts))
        }

        let rawContents = root["contents"]?.arrayValue ?? []
        for turn in rawContents {
            guard let parts = turn["parts"]?.arrayValue else { continue }
            inputItems.append(contentsOf: encodeInteractionParts(parts))
        }
        guard !inputItems.isEmpty else {
            throw EncodeError.invalidRequest("contents must contain at least one valid turn")
        }

        let genConfig = root["generationConfig"]?.objectValue ?? root["generation_config"]?.objectValue ?? [:]
        let rawModalities = genConfig["responseModalities"]?.arrayValue ?? genConfig["response_modalities"]?.arrayValue ?? []
        var modalities: [JSONValue] = []
        for item in rawModalities {
            switch (item.stringValue ?? "").trimmingCharacters(in: .whitespacesAndNewlines).uppercased() {
            case "TEXT":
                if !modalities.contains(.int(1)) { modalities.append(.int(1)) }
            case "IMAGE":
                if !modalities.contains(.int(2)) { modalities.append(.int(2)) }
            default:
                break
            }
        }
        if modalities.isEmpty {
            modalities = [.int(1), .int(2)]
        }

        let thinking = genConfig["thinkingConfig"]?.objectValue ?? genConfig["thinking_config"]?.objectValue ?? [:]
        let levelText = (thinking["thinkingLevel"]?.stringValue ?? thinking["thinking_level"]?.stringValue ?? "HIGH")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .uppercased()
        let thinkingCode: Int64
        switch levelText {
        case "MINIMAL": thinkingCode = 4
        case "LOW": thinkingCode = 1
        case "MEDIUM": thinkingCode = 2
        case "HIGH", "XHIGH", "MAX": thinkingCode = 3
        default: thinkingCode = 3
        }
        let includeThoughtsFlag: JSONValue? = (thinking["includeThoughts"]?.boolValue ?? thinking["include_thoughts"]?.boolValue) == false
            ? nil
            : .int(1)

        let imageCfg = genConfig["imageConfig"]?.objectValue ?? genConfig["image_config"]?.objectValue ?? [:]
        let rawAspectRatio = (imageCfg["aspectRatio"]?.stringValue ?? imageCfg["aspect_ratio"]?.stringValue ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let rawImageSize = (imageCfg["imageSize"]?.stringValue ?? imageCfg["image_size"]?.stringValue ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .uppercased()
        let imageConfigWire = JSONValue.array([
            rawAspectRatio.isEmpty ? .null : .string(rawAspectRatio),
            .string(rawImageSize.isEmpty ? "2K" : rawImageSize)
        ])

        let modelConfig = interactionPositional([
            (5, .int(thinkingCode)),
            (6, includeThoughtsFlag),
            (12, imageConfigWire)
        ])
        let modelSpec = JSONValue.array([.string(qualified), modelConfig])

        let hasGoogleSearch = (root["tools"]?.arrayValue ?? []).contains { entry in
            entry["googleSearch"] != nil || entry["google_search"] != nil
        }
        let interactionTools: JSONValue? = hasGoogleSearch
            ? .array([interactionPositional([(5, .array([]))])])
            : nil

        // Interaction input wraps the items array in 4 outer array levels
        // (StepList -> steps -> step -> user_input -> content) at slot 26.
        let wrappedInput = JSONValue.array([.array([.array([.array([.array(inputItems)])])])])
        let interactionSpec = interactionPositional([
            (7, interactionTools),
            (13, .array(modalities)),
            (17, modelSpec),
            (26, wrappedInput)
        ])

        return interactionPositionalArray([
            (0, .int(1)),
            (1, .int(1)),
            (3, interactionSpec),
            (5, .int(1))
        ])
    }

    static func interactionContentDigest(for geminiBody: JSONValue) -> String {
        guard let turns = geminiBody["contents"]?.arrayValue else {
            return sha256Hex("")
        }
        var fragments: [String] = []
        for turn in turns {
            guard let parts = turn["parts"]?.arrayValue else { continue }
            for part in parts {
                if let text = part["text"]?.stringValue {
                    fragments.append(text)
                } else if let inline = part["inlineData"]?.objectValue ?? part["inline_data"]?.objectValue {
                    fragments.append(inline["data"]?.stringValue ?? "")
                } else if let file = part["fileData"]?.objectValue ?? part["file_data"]?.objectValue {
                    fragments.append(
                        file["mimeType"]?.stringValue
                        ?? file["mime_type"]?.stringValue
                        ?? file["fileUri"]?.stringValue
                        ?? file["file_uri"]?.stringValue
                        ?? ""
                    )
                } else {
                    fragments.append("")
                }
            }
        }
        return sha256Hex(fragments.joined(separator: " "))
    }

    private static func encodeInteractionParts(_ rawParts: [JSONValue]) -> [JSONValue] {
        var items: [JSONValue] = []
        for raw in rawParts {
            guard case .object(let fields) = raw else { continue }
            if let inline = fields["inlineData"]?.objectValue ?? fields["inline_data"]?.objectValue {
                let mime = inline["mimeType"]?.stringValue ?? inline["mime_type"]?.stringValue ?? "image/png"
                let data = inline["data"]?.stringValue ?? ""
                if !data.isEmpty {
                    let media = interactionPositional([(0, .int(2)), (1, .string(data)), (4, .string(mime))])
                    items.append(interactionPositional([(1, media)]))
                }
                continue
            }
            if let file = fields["fileData"]?.objectValue ?? fields["file_data"]?.objectValue {
                let uri = (file["fileUri"]?.stringValue ?? file["file_uri"]?.stringValue ?? "")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                if !uri.isEmpty {
                    items.append(interactionPositional([(8, .array([.string(uri)]))]))
                }
                continue
            }
            if fields["thought"]?.boolValue == true {
                continue
            }
            if let text = fields["text"]?.stringValue, !text.isEmpty {
                items.append(.array([.array([.string(text)])]))
            }
        }
        return items
    }

    private static func interactionPositional(_ entries: [(Int, JSONValue?)]) -> JSONValue {
        .array(interactionPositionalArray(entries))
    }

    private static func interactionPositionalArray(_ entries: [(Int, JSONValue?)]) -> [JSONValue] {
        let last = entries.compactMap { index, value -> Int? in
            guard let value, !value.isNull else { return nil }
            return index
        }.max() ?? -1
        guard last >= 0 else { return [] }
        var slots = Array(repeating: JSONValue.null, count: last + 1)
        for (index, value) in entries {
            if let value, !value.isNull, index <= last {
                slots[index] = value
            }
        }
        return slots
    }
}
