import CryptoKit
import Foundation

/// The OAuth 2.1 + PKCE steps and the MCP (Streamable HTTP) messages Gamut needs to drive T3
/// Code: stop a run, steer it, send attachments, switch models. Pure data in, data out.
public enum T3MCP {
    public static let scope = "orchestration:read orchestration:operate"

    /// T3 Code's tool errors are JSON; the ones a user can fix get a sentence instead.
    public static func readable(failure message: String) -> String {
        message.contains("mode_escalation_denied") ? needsFullAccess : message
    }

    /// What T3 Code says when a thread runs above the access the user gave Gamut. Only the
    /// approval page sets that access, so the fix is to approve again and pick Full access.
    public static let needsFullAccess =
        "This thread outranks Gamut's access. Reconnect with Full access."

    // MARK: PKCE

    /// A random, URL-safe code verifier.
    public static func codeVerifier() -> String {
        base64URL(Data((0..<32).map { _ in UInt8.random(in: 0...255) }))
    }

    public static func codeChallenge(for verifier: String) -> String {
        base64URL(Data(SHA256.hash(data: Data(verifier.utf8))))
    }

    static func base64URL(_ data: Data) -> String {
        data.base64EncodedString().replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }

    // MARK: Sign-in code

    /// The arguments of `t3 auth pairing create` for a short-lived code. It keeps T3's standard
    /// scopes: a code with fewer cannot grant Full access, and the code only picks the access
    /// level on T3 Code's approval page, while the token Gamut gets stays orchestration-only.
    public static let signInCodeArguments = [
        "auth", "pairing", "create", "--ttl", "5m", "--label", "Gamut", "--json",
    ]

    public static func signInCode(fromPairing data: Data) -> String? {
        (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["credential"] as? String
    }

    // MARK: OAuth requests

    public static func registrationBody(redirect: String) -> Data {
        let body: [String: Any] = [
            "client_name": "Gamut", "redirect_uris": [redirect],
            "token_endpoint_auth_method": "none", "grant_types": ["authorization_code"],
            "response_types": ["code"], "scope": scope,
        ]
        return (try? JSONSerialization.data(withJSONObject: body)) ?? Data()
    }

    public static func clientID(fromRegistration data: Data) -> String? {
        (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["client_id"] as? String
    }

    public static func authorizeURL(
        base: URL, clientID: String, redirect: String, challenge: String, state: String
    ) -> URL? {
        var parts = URLComponents(
            url: base.appending(path: "oauth/mcp/authorize"), resolvingAgainstBaseURL: false)
        parts?.queryItems = [
            .init(name: "response_type", value: "code"), .init(name: "client_id", value: clientID),
            .init(name: "redirect_uri", value: redirect),
            .init(name: "code_challenge", value: challenge),
            .init(name: "code_challenge_method", value: "S256"),
            .init(name: "scope", value: scope), .init(name: "state", value: state),
            .init(name: "resource", value: base.appending(path: "mcp").absoluteString),
        ]
        return parts?.url
    }

    /// The `code` of the redirect back to Gamut, if `state` matches.
    public static func authorizationCode(fromRedirect url: URL, state: String) -> String? {
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func value(_ name: String) -> String? { items.first { $0.name == name }?.value }
        guard value("state") == state else { return nil }
        return value("code")
    }

    public static func tokenBody(
        code: String, verifier: String, clientID: String, redirect: String, resource: String
    ) -> Data {
        var parts = URLComponents()
        parts.queryItems = [
            .init(name: "grant_type", value: "authorization_code"),
            .init(name: "code", value: code), .init(name: "code_verifier", value: verifier),
            .init(name: "client_id", value: clientID), .init(name: "redirect_uri", value: redirect),
            .init(name: "resource", value: resource),
        ]
        return Data((parts.percentEncodedQuery ?? "").utf8)
    }

    /// The access token and when it stops working (nil: no expiry given).
    public static func token(fromResponse data: Data, now: Date) -> (token: String, expires: Date?)?
    {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let token = object["access_token"] as? String
        else { return nil }
        let expires = (object["expires_in"] as? Double).map { now.addingTimeInterval($0) }
        return (token, expires)
    }

    // MARK: MCP messages

    public static func initializeRequest() -> Data {
        rpc(
            id: 1, method: "initialize",
            params: [
                "protocolVersion": "2025-03-26", "capabilities": [String: Any](),
                "clientInfo": ["name": "Gamut", "version": "1"],
            ])
    }

    public static func initializedNotification() -> Data {
        rpc(id: nil, method: "notifications/initialized", params: [:])
    }

    public static func toolCall(id: Int, name: String, arguments: [String: Any]) -> Data {
        rpc(id: id, method: "tools/call", params: ["name": name, "arguments": arguments])
    }

    private static func rpc(id: Int?, method: String, params: [String: Any]) -> Data {
        var message: [String: Any] = ["jsonrpc": "2.0", "method": method, "params": params]
        if let id { message["id"] = id }
        return (try? JSONSerialization.data(withJSONObject: message)) ?? Data()
    }

    /// What a tool call answered: its text, or the error T3 Code gave.
    public enum Result: Equatable, Sendable {
        case text(String)
        case failure(String)
    }

    /// A response body: plain JSON, or a server-sent event stream carrying the JSON.
    public static func result(fromResponse data: Data) -> Result? {
        let text = String(decoding: data, as: UTF8.self)
        let payloads =
            text.hasPrefix("{")
            ? [text]
            : text.split(separator: "\n").filter { $0.hasPrefix("data:") }
                .map { String($0.dropFirst(5)).trimmingCharacters(in: .whitespaces) }
        for payload in payloads {
            guard
                let object = (try? JSONSerialization.jsonObject(with: Data(payload.utf8)))
                    as? [String: Any]
            else { continue }
            if let error = object["error"] as? [String: Any] {
                return .failure((error["message"] as? String) ?? "Request failed")
            }
            guard let result = object["result"] as? [String: Any] else { continue }
            let content = (result["content"] as? [[String: Any]]) ?? []
            let joined = content.compactMap { $0["text"] as? String }.joined(separator: "\n")
            return (result["isError"] as? Bool) == true ? .failure(joined) : .text(joined)
        }
        return nil
    }
}
