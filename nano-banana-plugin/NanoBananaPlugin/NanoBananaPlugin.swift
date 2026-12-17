import Foundation

/// Standalone plugin namespace for Nano Banana 3 (`models/gemini-nano-banana-3`)
/// image-generation support via MakerSuite `CreateInteractionStream`.
enum NanoBananaPlugin {
    static let upstreamModel = "gemini-nano-banana-3"
    static let displayModel = "pg-gemini-nano-banana-3"
    static let imageOutputCapability = 21

    static let interactionStreamURL = URL(
        string: "https://alkalimakersuite-pa.clients6.google.com/$rpc/google.internal.alkali.applications.makersuite.v1.MakerSuiteService/CreateInteractionStream"
    )!

    static func isImageOutputModel(_ upstreamModel: String) -> Bool {
        let lower = PlaygroundModelCatalog.canonicalUpstreamModel(upstreamModel).lowercased()
        return lower.contains("nano-banana") || lower.contains("image")
    }

    static func isImageOutputRow(_ capabilities: [Int]) -> Bool {
        capabilities.contains(imageOutputCapability)
    }

    static func builtInBaseSpec() -> PlaygroundModelCatalog.BaseSpec {
        PlaygroundModelCatalog.BaseSpec(
            displayModel: displayModel,
            upstreamModel: upstreamModel,
            baseModelID: 3013
        )
    }

    static func fallbackThinkingLevels(for upstreamModel: String) -> [String]? {
        let lower = upstreamModel.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard lower.contains("nano-banana") else { return nil }
        return ["MINIMAL", "MEDIUM", "HIGH"]
    }

    static func builtInMinimumTier(for upstreamModel: String) -> AccountTier? {
        guard PlaygroundModelCatalog.canonicalUpstreamModel(upstreamModel).lowercased() == Self.upstreamModel else {
            return nil
        }
        return .pro
    }

    static func defaultAccessModes(for upstreamModel: String) -> Set<Int>? {
        guard PlaygroundModelCatalog.canonicalUpstreamModel(upstreamModel).lowercased() == Self.upstreamModel else {
            return nil
        }
        return [3]
    }
}
