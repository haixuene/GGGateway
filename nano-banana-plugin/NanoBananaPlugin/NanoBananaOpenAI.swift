import Foundation

extension APIConverters {
    private static func firstNonEmptyString(_ candidates: [JSONValue?]) -> String? {
        for candidate in candidates {
            if let text = candidate?.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines),
               !text.isEmpty {
                return text
            }
        }
        return nil
    }

    static func applyOpenAIImageConfig(
        _ genConfig: inout [String: JSONValue],
        obj: [String: JSONValue],
        spec: PlaygroundModelSpec
    ) {
        let extra = obj["extra_body"]?.objectValue ?? [:]
        let extraGoogle = extra["google"]?.objectValue ?? [:]
        let rawModalities = obj["modalities"]?.arrayValue ?? extra["modalities"]?.arrayValue
        if let rawModalities {
            let normalized = rawModalities
                .compactMap { $0.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() }
                .filter { !$0.isEmpty }
            if !normalized.isEmpty {
                genConfig["responseModalities"] = .array(normalized.map(JSONValue.string))
            }
        }
        if genConfig["responseModalities"] == nil,
           NanoBananaPlugin.isImageOutputModel(spec.upstreamModel) {
            genConfig["responseModalities"] = .array([.string("TEXT"), .string("IMAGE")])
        }

        let rawImageCfg: [String: JSONValue]
        if let cfg = obj["image_config"]?.objectValue ?? obj["imageConfig"]?.objectValue {
            rawImageCfg = cfg
        } else if let cfg = extra["image_config"]?.objectValue ?? extra["imageConfig"]?.objectValue {
            rawImageCfg = cfg
        } else if let cfg = extraGoogle["image_config"]?.objectValue ?? extraGoogle["imageConfig"]?.objectValue {
            rawImageCfg = cfg
        } else {
            rawImageCfg = [:]
        }

        var aspectRatio = firstNonEmptyString([
            rawImageCfg["aspectRatio"],
            rawImageCfg["aspect_ratio"],
            obj["aspectRatio"],
            obj["aspect_ratio"],
            extra["aspectRatio"],
            extra["aspect_ratio"]
        ])

        var imageSize = firstNonEmptyString([
            rawImageCfg["imageSize"],
            rawImageCfg["image_size"],
            obj["imageSize"],
            obj["image_size"],
            extra["imageSize"],
            extra["image_size"]
        ])

        if let sizeParam = firstNonEmptyString([obj["size"], extra["size"]]) {
            let upper = sizeParam.uppercased()
            if ["1K", "2K", "4K", "8K", "512PX"].contains(upper) {
                if imageSize == nil { imageSize = upper }
            } else if sizeParam.range(of: #"^\d+:\d+$"#, options: .regularExpression) != nil {
                if aspectRatio == nil { aspectRatio = sizeParam }
            }
        }

        var imageCfg: [String: JSONValue] = [:]
        if let aspectRatio { imageCfg["aspectRatio"] = .string(aspectRatio) }
        if let imageSize { imageCfg["imageSize"] = .string(imageSize.uppercased()) }
        if !imageCfg.isEmpty {
            genConfig["imageConfig"] = .object(imageCfg)
        }
    }

    static func renderInlineImageMarkdown(mime: String, data: String, into content: inout String) {
        let cleanMime = mime.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanData = data.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanMime.isEmpty, !cleanData.isEmpty else { return }
        if !content.isEmpty && !content.hasSuffix("\n") {
            content += "\n\n"
        }
        content += "![image](data:\(cleanMime);base64,\(cleanData))"
    }
}
