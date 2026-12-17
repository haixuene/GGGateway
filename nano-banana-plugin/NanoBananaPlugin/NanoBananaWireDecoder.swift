import Foundation

extension MakerSuiteWireDecoder {
    /// Parses a single `CreateInteractionStream` wire event into a `GeminiDecodedChunk`.
    static func parseInteractionEvent(_ data: Data) throws -> GeminiDecodedChunk? {
        let json = try JSONValue.parse(data)
        guard case .array(let root) = json, !root.isEmpty else {
            throw WireStreamDecoder.DecodeError.malformedStream("interaction chunk is not array")
        }

        // Interaction stream events can be wrapped as [[event]] or [event].
        let event: JSONValue
        if let first = root.first, case .array = first {
            event = first
        } else {
            event = json
        }

        var parts: [GeminiPartDecoded] = []
        var finishReason: String?
        var usage: GeminiUsageMetadata?
        var responseID: String?

        // Event slot 18 carries interaction start metadata, including response/interaction ID.
        if let startInfo = event[18], case .array = startInfo {
            if let id = startInfo[0]?[0]?.stringValue, !id.isEmpty {
                responseID = id
            }
        }

        // Event slot 10 carries content deltas:
        // [10][2] -> [0] text delta, [1] inline image ([1] base64, [4] mime), [9] thought ([0] signature, [1] text).
        if let deltaEnvelope = event[10], case .array = deltaEnvelope,
           let content = deltaEnvelope[2], case .array = content {
            if let textArr = content[0], let text = textArr[0]?.stringValue, !text.isEmpty {
                parts.append(GeminiPartDecoded(text: text))
            }
            if let imageArr = content[1], case .array = imageArr,
               let base64 = imageArr[1]?.stringValue, !base64.isEmpty {
                let mime = imageArr[4]?.stringValue ?? "image/png"
                parts.append(GeminiPartDecoded(inlineData: (mimeType: mime, data: base64)))
            }
            if let thoughtArr = content[9], case .array = thoughtArr {
                let sig = thoughtArr[0]?.stringValue
                let thoughtText = thoughtArr[1]?.stringValue
                if (thoughtText?.isEmpty == false) || (sig?.isEmpty == false) {
                    parts.append(GeminiPartDecoded(
                        text: thoughtText,
                        thought: true,
                        thoughtSignature: sig
                    ))
                }
            }
        }

        // Event slot 19 carries completion metadata and usage counts.
        if let completeInfo = event[19], case .array = completeInfo {
            finishReason = "STOP"
            if let usageObj = completeInfo[0]?[10], case .array = usageObj {
                let prompt = usageObj[0]?.intValue ?? 0
                let thoughts = usageObj[2]?.intValue ?? 0
                let candidates = usageObj[3]?.intValue ?? 0
                let total = usageObj[4]?.intValue ?? (prompt + candidates + thoughts)
                if prompt > 0 || candidates > 0 || thoughts > 0 || total > 0 {
                    usage = GeminiUsageMetadata(
                        promptTokenCount: prompt,
                        candidatesTokenCount: candidates,
                        thoughtsTokenCount: thoughts,
                        cachedContentTokenCount: 0,
                        totalTokenCount: total
                    )
                }
            }
        }

        guard !parts.isEmpty || finishReason != nil || usage != nil || responseID != nil else {
            return nil
        }

        return GeminiDecodedChunk(
            parts: parts,
            finishReason: finishReason,
            finishMessage: nil,
            promptFeedback: nil,
            usageMetadata: usage,
            responseID: responseID,
            groundingMetadata: nil,
            hasCandidate: !parts.isEmpty || finishReason != nil,
            continuationToken: nil
        )
    }
}
