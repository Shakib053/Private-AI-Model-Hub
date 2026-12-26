import Foundation
import MLXLMCommon
import OSLog
import UIKit

/// Stops local models before the app leaves the screen.
///
/// iOS does not let an app use the GPU in the background, and MLX closes the whole app when its
/// GPU work is refused. Apple's own model does not have this limit.
final class LocalModelActivity {
    /// One reply that a local model is writing.
    final class Reply {
        var task: Task<Void, Never>?
        fileprivate(set) var session: ChatSession?
        fileprivate(set) var wasStopped = false
    }

    static let shared = LocalModelActivity()

    /// iOS closes an app that takes much longer than this to leave the screen.
    private static let longestWait: DispatchTimeInterval = .seconds(4)

    private var replies: [Reply] = []

    private init() {
        // With no queue, the block runs before iOS puts the app in the background.
        NotificationCenter.default.addObserver(
            forName: UIApplication.didEnterBackgroundNotification,
            object: nil,
            queue: nil
        ) { _ in
            MainActor.assumeIsolated { LocalModelActivity.shared.stopAll() }
        }
    }

    var isInBackground: Bool {
        UIApplication.shared.applicationState == .background
    }

    /// Call right before the session starts to write, with no `await` in between. Otherwise the
    /// app could leave the screen without stopping this reply.
    func begin(_ reply: Reply, session: ChatSession) throws {
        try Task.checkCancellation()
        guard !isInBackground else { throw ChatBackendError.stoppedInBackground }
        reply.session = session
        replies.append(reply)
    }

    /// Waits for the reply's last GPU work, which can go on for a moment after it is cancelled.
    func end(_ reply: Reply) async {
        await reply.session?.synchronize()
        replies.removeAll { $0 === reply }
    }

    func waitUntilForeground() async throws {
        while isInBackground {
            try await Task.sleep(for: .milliseconds(200))
        }
    }

    /// Holds the main thread until the GPU is idle, because the GPU is refused once this returns.
    /// The library does its work on other threads, so it can finish meanwhile.
    private func stopAll() {
        guard !replies.isEmpty else { return }
        let group = DispatchGroup()
        for reply in replies {
            reply.wasStopped = true
            reply.task?.cancel()
            nonisolated(unsafe) let session = reply.session
            group.enter()
            Task.detached {
                await session?.synchronize()
                group.leave()
            }
        }
        if group.wait(timeout: .now() + Self.longestWait) == .timedOut {
            AppLogger.chat.error("A local model was still running when the app entered the background")
        }
    }
}
