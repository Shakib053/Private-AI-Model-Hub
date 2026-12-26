import Foundation
import HuggingFace
import MLXHuggingFace
import MLXLMCommon
import Tokenizers

enum MLXModelLoader {
    static func load(
        configuration: ModelConfiguration,
        progressHandler: @Sendable @escaping (Progress) -> Void
    ) async throws -> ModelContainer {
        try await loadModelContainer(
            from: ForegroundDownloader(base: #hubDownloader()),
            using: #huggingFaceTokenizerLoader(),
            configuration: configuration,
            progressHandler: progressHandler
        )
    }
}

/// A download can finish after the app leaves the screen. Loading the files into MLX then has
/// to wait, because iOS does not allow GPU work in the background.
private nonisolated struct ForegroundDownloader: Downloader {
    let base: any Downloader

    func download(
        id: String,
        revision: String?,
        matching patterns: [String],
        useLatest: Bool,
        progressHandler: @Sendable @escaping (Progress) -> Void
    ) async throws -> URL {
        let directory = try await base.download(
            id: id,
            revision: revision,
            matching: patterns,
            useLatest: useLatest,
            progressHandler: progressHandler
        )
        try await LocalModelActivity.shared.waitUntilForeground()
        return directory
    }
}
