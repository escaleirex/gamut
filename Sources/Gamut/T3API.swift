import AppKit
import GamutCore
import Network
import Security

/// Drives T3 Code over its local MCP server, which the `t3` CLI can't: stop a run, steer it,
/// send attachments, switch models. T3 Code only accepts OAuth there, so the first use asks the
/// user to approve Gamut in T3 Code; the token then lives in a private file.
actor T3API {
    enum Failure: Error, LocalizedError {
        case notConnected, denied, unreachable
        case message(String)
        var errorDescription: String? {
            switch self {
            case .notConnected: "Connect Gamut to T3 Code first."
            case .denied: "T3 Code did not approve the connection."
            case .unreachable: "T3 Code is not running."
            case .message(let text): text
            }
        }
    }

    private static let ports: ClosedRange<UInt16> = 53682...53690
    private var session: String?
    private var nextID = 10

    // MARK: Token

    private var token: (value: String, expires: Date?)? {
        guard let raw = Self.keychainRead(), let sep = raw.firstIndex(of: "|") else { return nil }
        let value = String(raw[..<sep])
        let expires = Double(raw[raw.index(after: sep)...]).map(Date.init(timeIntervalSince1970:))
        if let expires, expires < Date() { return nil }
        return (value, expires)
    }

    var isConnected: Bool { token != nil }

    func disconnect() {
        Self.keychainDelete()
        session = nil
    }

    // MARK: Connecting

    /// Opens T3 Code's approval page and waits for the user to say yes.
    func connect() async throws {
        let origin = try serverOrigin()
        let verifier = T3MCP.codeVerifier()
        let state = T3MCP.codeVerifier()
        let listener = try RedirectListener()
        let redirect = "http://127.0.0.1:\(listener.port)/callback"
        var request = URLRequest(url: origin.appending(path: "oauth/mcp/register"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        request.httpBody = T3MCP.registrationBody(redirect: redirect)
        let (registration, _) = try await URLSession.shared.data(for: request)
        guard let clientID = T3MCP.clientID(fromRegistration: registration),
            let url = T3MCP.authorizeURL(
                base: origin, clientID: clientID, redirect: redirect,
                challenge: T3MCP.codeChallenge(for: verifier), state: state)
        else { throw Failure.unreachable }
        await MainActor.run { _ = NSWorkspace.shared.open(url) }
        guard let callback = await listener.firstRequest(timeout: 180),
            let code = T3MCP.authorizationCode(fromRedirect: callback, state: state)
        else { throw Failure.denied }
        var tokenRequest = URLRequest(url: origin.appending(path: "oauth/mcp/token"))
        tokenRequest.httpMethod = "POST"
        tokenRequest.setValue(
            "application/x-www-form-urlencoded", forHTTPHeaderField: "content-type")
        tokenRequest.httpBody = T3MCP.tokenBody(
            code: code, verifier: verifier, clientID: clientID, redirect: redirect,
            resource: origin.appending(path: "mcp").absoluteString)
        let (data, _) = try await URLSession.shared.data(for: tokenRequest)
        guard let granted = T3MCP.token(fromResponse: data, now: Date()) else {
            throw Failure.denied
        }
        Self.keychainWrite("\(granted.token)|\(granted.expires?.timeIntervalSince1970 ?? 0)")
        session = nil
    }

    private func serverOrigin() throws -> URL {
        struct Runtime: Decodable { let origin: String }
        guard let data = try? Data(contentsOf: T3CLI.runtimeFile),
            let runtime = try? JSONDecoder().decode(Runtime.self, from: data),
            let url = URL(string: runtime.origin)
        else { throw Failure.unreachable }
        return url
    }

    // MARK: Calling tools

    /// Calls a T3 Code MCP tool and returns its text answer.
    @discardableResult
    func call(_ tool: String, _ arguments: [String: Any]) async throws -> String {
        guard let token else { throw Failure.notConnected }
        let origin = try serverOrigin()
        if session == nil { try await startSession(origin: origin, token: token.value) }
        nextID += 1
        let (data, response) = try await post(
            T3MCP.toolCall(id: nextID, name: tool, arguments: arguments), origin: origin,
            token: token.value)
        if response.statusCode == 401 {
            disconnect()
            throw Failure.notConnected
        }
        if response.statusCode == 404 {  // the server forgot the session
            session = nil
            return try await call(tool, arguments)
        }
        switch T3MCP.result(fromResponse: data) {
        case .text(let text): return text
        case .failure(let message): throw Failure.message(T3MCP.readable(failure: message))
        case nil: throw Failure.message("T3 Code sent no answer.")
        }
    }

    private func startSession(origin: URL, token: String) async throws {
        let (_, response) = try await post(T3MCP.initializeRequest(), origin: origin, token: token)
        guard response.statusCode == 200 else {
            if response.statusCode == 401 { disconnect() }
            throw Failure.notConnected
        }
        session = response.value(forHTTPHeaderField: "Mcp-Session-Id") ?? "none"
        _ = try await post(T3MCP.initializedNotification(), origin: origin, token: token)
    }

    private func post(_ body: Data, origin: URL, token: String) async throws -> (
        Data, HTTPURLResponse
    ) {
        var request = URLRequest(url: origin.appending(path: "mcp"))
        request.httpMethod = "POST"
        request.httpBody = body
        request.timeoutInterval = 30
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        request.setValue("application/json, text/event-stream", forHTTPHeaderField: "accept")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "authorization")
        if let session, session != "none" {
            request.setValue(session, forHTTPHeaderField: "Mcp-Session-Id")
        }
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw Failure.unreachable }
        return (data, http)
    }

    // MARK: Token file

    /// A file only this user can read, not the Keychain: a self-signed app has no stable access
    /// to the Keychain, and macOS then asks for the login password again and again.
    private static var tokenFile: URL {
        FileManager.default.homeDirectoryForCurrentUser.appending(
            path: "Library/Application Support/Gamut/t3-token")
    }

    private static func keychainRead() -> String? {
        try? String(contentsOf: tokenFile, encoding: .utf8)
    }

    private static func keychainWrite(_ value: String) {
        let manager = FileManager.default
        do {
            try manager.createDirectory(
                at: tokenFile.deletingLastPathComponent(), withIntermediateDirectories: true,
                attributes: [.posixPermissions: 0o700])
            manager.createFile(
                atPath: tokenFile.path, contents: Data(value.utf8),
                attributes: [.posixPermissions: 0o600])
        } catch {
            log.error("could not store the T3 Code token")
        }
    }

    private static func keychainDelete() { try? FileManager.default.removeItem(at: tokenFile) }
}

/// A one-shot web server on the loopback interface that catches OAuth's redirect.
private final class RedirectListener: @unchecked Sendable {
    let port: UInt16
    private let listener: NWListener
    private var continuation: CheckedContinuation<URL?, Never>?
    private let queue = DispatchQueue(label: "gamut.oauth-redirect")

    init() throws {
        var found: (NWListener, UInt16)?
        for candidate in 53682...53690 {
            if let port = NWEndpoint.Port(rawValue: UInt16(candidate)),
                let listener = try? NWListener(using: .tcp, on: port)
            {
                found = (listener, UInt16(candidate))
                break
            }
        }
        guard let (listener, port) = found else { throw T3API.Failure.unreachable }
        self.listener = listener
        self.port = port
        listener.newConnectionHandler = { [weak self] connection in self?.handle(connection) }
        listener.start(queue: queue)
    }

    func firstRequest(timeout: TimeInterval) async -> URL? {
        await withCheckedContinuation { continuation in
            queue.async {
                self.continuation = continuation
                self.queue.asyncAfter(deadline: .now() + timeout) { self.finish(nil) }
            }
        }
    }

    private func handle(_ connection: NWConnection) {
        connection.start(queue: queue)
        connection.receive(minimumIncompleteLength: 1, maximumLength: 8192) {
            [weak self] data, _, _, _ in
            let line = data.flatMap {
                String(decoding: $0, as: UTF8.self).split(separator: "\r\n").first
            }
            let target = line?.split(separator: " ").dropFirst().first.map(String.init)
            let page =
                "<html><body style=\"font-family:-apple-system;text-align:center;padding:60px\">"
                + "<h2>Gamut is connected to T3 Code</h2><p>You can close this tab.</p></body></html>"
            let response =
                "HTTP/1.1 200 OK\r\ncontent-type: text/html\r\ncontent-length: \(page.utf8.count)\r\nconnection: close\r\n\r\n\(page)"
            connection.send(
                content: Data(response.utf8),
                completion: .contentProcessed { _ in connection.cancel() })
            self?.finish(target.flatMap { URL(string: "http://127.0.0.1\($0)") })
        }
    }

    private func finish(_ url: URL?) {
        guard let continuation else { return }
        self.continuation = nil
        listener.cancel()
        continuation.resume(returning: url)
    }
}
