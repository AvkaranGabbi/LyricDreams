import Foundation
import Network

/// Serves the current session to the screen saver on localhost.
///
/// The screen saver runs inside Apple's sandboxed screen saver engine. That
/// engine can use the network, but it cannot read the app's files, so the app
/// answers every request with the latest session JSON.
public final class SessionServer {
    public static let port: UInt16 = 47823
    public static let shared = SessionServer()

    private let queue = DispatchQueue(label: "LyricDreams.SessionServer")
    private let lock = NSLock()
    private var payload = Data()
    private var listener: NWListener?
    /// Seconds since the last beat. Set this before calling `start()`.
    public var beatAge: (() -> Double)?

    private init() {}

    public func start() {
        guard listener == nil else { return }
        let params = NWParameters.tcp
        guard let port = NWEndpoint.Port(rawValue: Self.port) else { return }
        params.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: port)
        params.allowLocalEndpointReuse = true
        guard let l = try? NWListener(using: params) else { return }
        listener = l
        l.newConnectionHandler = { [weak self] connection in
            self?.handle(connection)
        }
        l.start(queue: queue)
    }

    /// Keeps the newest session ready for the screen saver to pick up.
    public func update(_ session: Session) {
        guard let data = try? JSONEncoder().encode(session) else { return }
        lock.lock()
        payload = data
        lock.unlock()
    }

    private func handle(_ connection: NWConnection) {
        connection.start(queue: queue)
        connection.receive(minimumIncompleteLength: 1, maximumLength: 1024) { [weak self] request, _, _, _ in
            guard let self else {
                connection.cancel()
                return
            }
            let body: Data
            if request?.starts(with: Data("BEAT".utf8)) == true {
                body = Data(String(self.beatAge?() ?? 999).utf8)
            } else {
                self.lock.lock()
                body = self.payload
                self.lock.unlock()
            }
            connection.send(content: body, completion: .contentProcessed { _ in
                connection.cancel()
            })
        }
    }
}
