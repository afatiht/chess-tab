import ChessPlay
import Foundation

/// Röleye tek bir bağlantı denemesi. Bir kez kapanır; yeniden bağlanmak için yenisi kurulur.
@MainActor final class SyncSocket {
    enum Event {
        case text(String)
        /// `status`: el sıkışma reddedildiyse HTTP kodu
        case closed(status: Int?)
    }

    private let session: URLSession
    private let task: URLSessionWebSocketTask
    private var onEvent: ((Event) -> Void)?
    private var loops: [Task<Void, Never>] = []
    private var lastHeard: Date?

    init(url: URL, onEvent: @escaping (Event) -> Void) {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        configuration.httpShouldSetCookies = false
        let ending = EndDelegate()
        session = URLSession(configuration: configuration, delegate: ending, delegateQueue: nil)
        task = session.webSocketTask(with: url)
        task.maximumMessageSize = 256 * 1024
        self.onEvent = onEvent
        ending.onEnd = { [weak self] in
            Task { @MainActor [weak self] in self?.end() }
        }
        task.resume()
        loops = [Task { [weak self] in await self?.receive() }, Task { [weak self] in await self?.watch() }]
    }

    func send(_ text: String) {
        task.send(.string(text)) { [weak self] error in
            guard error != nil else { return }
            Task { @MainActor [weak self] in self?.end() }
        }
    }

    /// Haber vermeden kapatır.
    func close() {
        guard onEvent != nil else { return }
        onEvent = nil
        loops.forEach { $0.cancel() }
        task.cancel(with: .goingAway, reason: nil)
        session.invalidateAndCancel()
    }

    private func end() {
        guard let onEvent else { return }
        let status = (task.response as? HTTPURLResponse)?.statusCode
        close()
        onEvent(.closed(status: status == 101 ? nil : status))
    }

    private func receive() async {
        do {
            while !Task.isCancelled {
                let message = try await task.receive()
                lastHeard = Date()
                if case .string(let text) = message { onEvent?(.text(text)) }
            }
        } catch {
            end()
        }
    }

    /// Uyuyan ya da kopan ağda soket kendiliğinden kapanmayabilir; cevap gelmezse biz kapatırız.
    private func watch() async {
        try? await Task.sleep(for: .seconds(12))
        guard !Task.isCancelled else { return }
        guard lastHeard != nil else { end(); return }
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(30))
            guard !Task.isCancelled else { return }
            let asked = Date()
            send(SyncMessage.ping)
            try? await Task.sleep(for: .seconds(10))
            guard !Task.isCancelled else { return }
            if (lastHeard ?? .distantPast) < asked { end(); return }
        }
    }
}

/// `onEnd` görev başlamadan önce bir kez atanır.
private final class EndDelegate: NSObject, URLSessionWebSocketDelegate, @unchecked Sendable {
    var onEnd: (@Sendable () -> Void)?

    func urlSession(_ session: URLSession, webSocketTask: URLSessionWebSocketTask,
                    didCloseWith closeCode: URLSessionWebSocketTask.CloseCode, reason: Data?) { onEnd?() }
    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) { onEnd?() }
}
