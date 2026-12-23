import Foundation
import Network

@MainActor
@Observable
final class NetworkMonitor {
    private(set) var isConnected: Bool = true
    var onConnectionRestored: (() -> Void)?

    private let monitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "com.browse.network-monitor", qos: .utility)
    private var hasSeenPathUpdate: Bool = false
    private var restoreTask: Task<Void, Never>?

    init() {
        monitor.pathUpdateHandler = { [weak self] path in
            let satisfied = (path.status == .satisfied)
            Task { @MainActor [weak self] in
                self?.handlePathUpdate(isSatisfied: satisfied)
            }
        }
        monitor.start(queue: queue)
    }

    deinit {
        monitor.cancel()
    }

    private func handlePathUpdate(isSatisfied: Bool) {
        let wasOffline = hasSeenPathUpdate && !isConnected
        hasSeenPathUpdate = true
        isConnected = isSatisfied

        if !isSatisfied {
            restoreTask?.cancel()
            restoreTask = nil
            return
        }

        if wasOffline {
            restoreTask?.cancel()
            restoreTask = Task { @MainActor [weak self] in
                // Brief settle window so macOS DNS/routing finishes coming up after reconnect.
                try? await Task.sleep(for: .milliseconds(650))
                guard !Task.isCancelled, let self, self.isConnected else { return }
                self.onConnectionRestored?()
            }
        }
    }
}
