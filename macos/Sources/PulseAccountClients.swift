import AppKit
import CFNetwork
import CryptoKit
import Darwin
import Foundation
import SQLite3

enum PulseAccountError: Error, Equatable {
    case endpoint
    case credentials
    case scope
    case denied
    case rateLimited(retrySeconds: Int)
    case network
    case response
    case cliMissing
    case cliVersion
    case cliUnavailable
    case cancelled
}

struct StoredAccountCredential: Codable, Equatable {
    let accessToken: String
    let refreshToken: String?
    let expiresAt: Date

    init(accessToken: String, refreshToken: String? = nil, expiresAt: Date) {
        self.accessToken = accessToken
        self.refreshToken = refreshToken
        self.expiresAt = expiresAt
    }
}

/// 仅保存 HaloDock 自己经官方网页授权获得的凭据。
/// 使用当前用户私有目录（0700）与 0600 权限文件 + AES-GCM 密封存储，
/// 不调用旧版登录钥匙串 ACL，避免临时签名应用在启动或升级后反复弹窗索要系统密码。
final class LocalAccountCredentialVault: @unchecked Sendable {
    private let directory: URL
    private let keyFile: URL
    private let lock = NSLock()
    private var cache: [PulseAppID: StoredAccountCredential] = [:]

    init(directory: URL? = nil) {
        if let directory {
            self.directory = directory
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support", isDirectory: true)
            let newDir = appSupport.appendingPathComponent("HaloDock/accounts", isDirectory: true)
            let legacyDir = appSupport.appendingPathComponent("PulseCompanion/accounts", isDirectory: true)
            let fm = FileManager.default
            if !fm.fileExists(atPath: newDir.path) && fm.fileExists(atPath: legacyDir.path) {
                try? fm.createDirectory(at: newDir.deletingLastPathComponent(), withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
                try? fm.copyItem(at: legacyDir, to: newDir)
                try? fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: newDir.path)
            }
            self.directory = newDir
        }
        self.keyFile = self.directory.appendingPathComponent(".vault.key")
    }

    private func fileURL(for id: PulseAppID) -> URL {
        directory.appendingPathComponent("\(id.rawValue).vault")
    }

    private func ensurePrivateDirectory() throws {
        let fm = FileManager.default
        if !fm.fileExists(atPath: directory.path) {
            try fm.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        }
        try? fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directory.path)
    }

    private func writePrivateAtomically(_ data: Data, to target: URL) throws {
        try ensurePrivateDirectory()
        let tmp = directory.appendingPathComponent(".\(target.lastPathComponent).\(UUID().uuidString).tmp")
        let fm = FileManager.default
        defer { try? fm.removeItem(at: tmp) }
        guard fm.createFile(atPath: tmp.path, contents: data, attributes: [.posixPermissions: 0o600]) else {
            throw CocoaError(.fileWriteUnknown)
        }
        try? fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: tmp.path)
        if fm.fileExists(atPath: target.path) {
            _ = try fm.replaceItemAt(target, withItemAt: tmp)
        } else {
            try fm.moveItem(at: tmp, to: target)
        }
        try? fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: target.path)
    }

    private func loadOrCreateKey(createIfMissing: Bool) -> SymmetricKey? {
        if let existing = try? Data(contentsOf: keyFile), existing.count == 32 {
            return SymmetricKey(data: existing)
        }
        guard createIfMissing else { return nil }
        let key = SymmetricKey(size: .bits256)
        let raw = key.withUnsafeBytes { Data($0) }
        guard (try? writePrivateAtomically(raw, to: keyFile)) != nil else { return nil }
        return key
    }

    func load(id: PulseAppID) -> StoredAccountCredential? {
        guard id.canAuthorize else { return nil }
        lock.lock()
        defer { lock.unlock() }
        if let cached = cache[id] { return cached }
        let url = fileURL(for: id)
        guard FileManager.default.fileExists(atPath: url.path),
              let combined = try? Data(contentsOf: url),
              let key = loadOrCreateKey(createIfMissing: false),
              let box = try? AES.GCM.SealedBox(combined: combined),
              let plain = try? AES.GCM.open(box, using: key),
              let decoded = try? JSONDecoder().decode(StoredAccountCredential.self, from: plain),
              PulseTokenValidation.isSafeToken(decoded.accessToken),
              decoded.refreshToken == nil || PulseTokenValidation.isSafeToken(decoded.refreshToken) else {
            return nil
        }
        cache[id] = decoded
        return decoded
    }

    @discardableResult
    func save(id: PulseAppID, credential: StoredAccountCredential) -> Bool {
        guard id.canAuthorize,
              PulseTokenValidation.isSafeToken(credential.accessToken),
              credential.refreshToken == nil || PulseTokenValidation.isSafeToken(credential.refreshToken),
              let plain = try? JSONEncoder().encode(credential) else { return false }
        lock.lock()
        defer { lock.unlock() }
        guard let key = loadOrCreateKey(createIfMissing: true),
              let sealed = try? AES.GCM.seal(plain, using: key),
              let combined = sealed.combined else { return false }
        do {
            try writePrivateAtomically(combined, to: fileURL(for: id))
            cache[id] = credential
            return true
        } catch {
            return false
        }
    }

    func delete(id: PulseAppID) {
        guard id.canAuthorize else { return }
        lock.lock()
        defer { lock.unlock() }
        cache.removeValue(forKey: id)
        try? FileManager.default.removeItem(at: fileURL(for: id))
    }
}

/// 严格对齐 PulseAccountHttp.cs：固定 HTTPS 主机、禁止重定向与自动 Cookie、限时 20s、上限 1 MiB、尊重 429 Retry-After。
final class PulseAccountHTTP: NSObject, URLSessionTaskDelegate {
    private lazy var session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.httpShouldSetCookies = false
        config.httpCookieAcceptPolicy = .never
        config.urlCache = nil
        config.timeoutIntervalForRequest = 20
        config.timeoutIntervalForResource = 25
        return URLSession(configuration: config, delegate: self, delegateQueue: nil)
    }()

    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        // 绝不把 Cookie / Bearer / PKCE verifier 跟随跳转。
        completionHandler(nil)
    }

    func send(url: URL, method: String, body: Data? = nil, accessToken: String? = nil) async throws -> Data? {
        guard PulseTokenValidation.allowedEndpoint(url: url, method: method) else {
            throw PulseAccountError.endpoint
        }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let body {
            request.httpBody = body
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        if let accessToken {
            guard PulseTokenValidation.isSafeToken(accessToken) else { throw PulseAccountError.credentials }
            let host = url.host?.lowercased() ?? ""
            if host == "cursor.com" {
                guard let cookie = PulseTokenValidation.cursorSessionCookie(accessToken: accessToken) else {
                    throw PulseAccountError.credentials
                }
                request.setValue(cookie, forHTTPHeaderField: "Cookie")
                request.setValue("https://cursor.com", forHTTPHeaderField: "Origin")
            } else if host == "api.anthropic.com" {
                request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
                request.setValue("oauth-2025-04-20", forHTTPHeaderField: "anthropic-beta")
                request.setValue("claude-cli (external, cli)", forHTTPHeaderField: "User-Agent")
            } else {
                throw PulseAccountError.endpoint
            }
        }

        let (data, rawResponse): (Data, URLResponse)
        do {
            (data, rawResponse) = try await session.data(for: request)
        } catch is CancellationError {
            throw PulseAccountError.cancelled
        } catch {
            throw PulseAccountError.network
        }

        guard let http = rawResponse as? HTTPURLResponse else { throw PulseAccountError.network }
        let code = http.statusCode
        let host = url.host?.lowercased() ?? ""
        if code == 404 && host == "api2.cursor.sh" { return nil }
        if code == 429 {
            var retry = 60
            if let header = http.value(forHTTPHeaderField: "Retry-After"), let sec = Int(header.trimmingCharacters(in: .whitespaces)) {
                retry = min(3600, max(60, sec))
            }
            throw PulseAccountError.rateLimited(retrySeconds: retry)
        }
        if code == 401 || code == 403 || (code == 400 && host == "platform.claude.com") {
            throw PulseAccountError.credentials
        }
        if code >= 300 { throw PulseAccountError.network }
        if data.count > 1_048_576 { throw PulseAccountError.response }
        return data
    }
}

/// 严格对齐 PulseAccountLogin.cs：仅在用户主动点击后打开官方页面，支持 Cursor、Grok Bot（PKCE 轮询）与 Claude（本机回环 OAuth + user:profile 最小权限）。
enum PulseOfficialWebLogin {
    static func randomSecret() -> String {
        var bytes = [UInt8](repeating: 0, count: 32)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return PulseTokenValidation.base64URLEncode(Data(bytes))
    }

    static func pkceChallenge(verifier: String) -> String {
        let digest = SHA256.hash(data: Data(verifier.utf8))
        return PulseTokenValidation.base64URLEncode(Data(digest))
    }

    static func cursorLoginURL(appID: PulseAppID, verifier: String, uuid: String) -> URL? {
        guard appID == .cursor || appID == .grokBot else { return nil }
        var comps = URLComponents()
        comps.scheme = "https"
        comps.host = "cursor.com"
        comps.path = "/loginDeepControl"
        var items = [
            URLQueryItem(name: "challenge", value: pkceChallenge(verifier: verifier)),
            URLQueryItem(name: "uuid", value: uuid),
            URLQueryItem(name: "mode", value: "login"),
            URLQueryItem(name: "supportsSelectedTeamLogin", value: "true")
        ]
        if appID == .grokBot {
            items.append(URLQueryItem(name: "redirectTarget", value: "sand"))
        }
        comps.queryItems = items
        return comps.url
    }

    static func authorize(appID: PulseAppID, http: PulseAccountHTTP) async throws -> StoredAccountCredential {
        if appID == .claude {
            return try await authorizeClaude(http: http)
        }
        guard appID == .cursor || appID == .grokBot else { throw PulseAccountError.endpoint }
        let verifier = randomSecret()
        let uuid = UUID().uuidString.lowercased()
        guard let url = cursorLoginURL(appID: appID, verifier: verifier, uuid: uuid),
              url.scheme == "https", url.host == "cursor.com" else {
            throw PulseAccountError.endpoint
        }
        await MainActor.run {
            _ = NSWorkspace.shared.open(url)
        }

        let deadline = Date().addingTimeInterval(300)
        while Date() < deadline {
            try await Task.sleep(nanoseconds: 2_000_000_000)
            try Task.checkCancellation()
            var pollComps = URLComponents()
            pollComps.scheme = "https"
            pollComps.host = "api2.cursor.sh"
            pollComps.path = "/auth/poll"
            pollComps.queryItems = [
                URLQueryItem(name: "uuid", value: uuid),
                URLQueryItem(name: "verifier", value: verifier)
            ]
            guard let pollURL = pollComps.url else { throw PulseAccountError.endpoint }
            let data: Data?
            do {
                data = try await http.send(url: pollURL, method: "GET")
            } catch PulseAccountError.network {
                continue
            }
            guard let data,
                  let obj = (try? JSONSerialization.jsonObject(with: data)) as? JSONObject,
                  let token = obj["accessToken"] as? String else { continue }
            guard PulseTokenValidation.isSafeToken(token),
                  PulseTokenValidation.cursorSessionCookie(accessToken: token) != nil,
                  let exp = PulseTokenValidation.jwtExpirationDate(token),
                  exp > Date() else {
                throw PulseAccountError.credentials
            }
            return StoredAccountCredential(accessToken: token, expiresAt: exp)
        }
        throw PulseAccountError.cancelled
    }

    static func parseClaudeCredential(_ data: Data, previousRefresh: String?) throws -> StoredAccountCredential {
        guard let obj = (try? JSONSerialization.jsonObject(with: data)) as? JSONObject,
              let access = obj["access_token"] as? String,
              PulseTokenValidation.isSafeToken(access) else {
            throw PulseAccountError.response
        }
        let refresh = (obj["refresh_token"] as? String) ?? previousRefresh
        if let refresh, !PulseTokenValidation.isSafeToken(refresh) {
            throw PulseAccountError.response
        }
        if let scope = obj["scope"] as? String {
            let parts = scope.split(separator: " ").map(String.init)
            if parts.contains(where: { $0 != PulseTokenValidation.claudeScope }) {
                throw PulseAccountError.scope
            }
        }
        guard let expNum = obj["expires_in"] as? NSNumber,
              CFGetTypeID(expNum) != CFBooleanGetTypeID(),
              expNum.doubleValue.isFinite,
              expNum.doubleValue > 0,
              expNum.doubleValue <= 31_536_000 else {
            throw PulseAccountError.response
        }
        return StoredAccountCredential(
            accessToken: access,
            refreshToken: refresh,
            expiresAt: Date().addingTimeInterval(expNum.doubleValue)
        )
    }

    static func refreshClaudeToken(refreshToken: String, http: PulseAccountHTTP) async throws -> StoredAccountCredential {
        guard let url = URL(string: "https://platform.claude.com/v1/oauth/token") else { throw PulseAccountError.endpoint }
        let payload: JSONObject = [
            "grant_type": "refresh_token",
            "refresh_token": refreshToken,
            "client_id": PulseTokenValidation.claudeClientID,
            "scope": PulseTokenValidation.claudeScope
        ]
        let body = try JSONSerialization.data(withJSONObject: payload)
        guard let data = try await http.send(url: url, method: "POST", body: body) else {
            throw PulseAccountError.response
        }
        return try parseClaudeCredential(data, previousRefresh: refreshToken)
    }

    private static func authorizeClaude(http: PulseAccountHTTP) async throws -> StoredAccountCredential {
        let verifier = randomSecret()
        let state = randomSecret()

        // 仅监听 127.0.0.1 随机空闲端口，接收官方浏览器回环回调。
        let listenFD = Darwin.socket(AF_INET, SOCK_STREAM, 0)
        guard listenFD >= 0 else { throw PulseAccountError.network }

        var opt: Int32 = 1
        _ = setsockopt(listenFD, SOL_SOCKET, SO_REUSEADDR, &opt, socklen_t(MemoryLayout<Int32>.size))

        var addr = sockaddr_in()
        addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = 0
        addr.sin_addr = in_addr(s_addr: inet_addr("127.0.0.1"))

        let bound = withUnsafePointer(to: &addr) { ptr -> Int32 in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.bind(listenFD, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        guard bound == 0, Darwin.listen(listenFD, 4) == 0 else {
            Darwin.close(listenFD)
            throw PulseAccountError.network
        }

        var boundAddr = sockaddr_in()
        var boundLen = socklen_t(MemoryLayout<sockaddr_in>.size)
        let gotName = withUnsafeMutablePointer(to: &boundAddr) { ptr -> Int32 in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.getsockname(listenFD, $0, &boundLen)
            }
        }
        guard gotName == 0 else {
            Darwin.close(listenFD)
            throw PulseAccountError.network
        }
        let port = Int(UInt16(bigEndian: boundAddr.sin_port))
        let redirect = "http://localhost:\(port)/callback"

        var authComps = URLComponents()
        authComps.scheme = "https"
        authComps.host = "claude.com"
        authComps.path = "/cai/oauth/authorize"
        authComps.queryItems = [
            URLQueryItem(name: "code", value: "true"),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "client_id", value: PulseTokenValidation.claudeClientID),
            URLQueryItem(name: "redirect_uri", value: redirect),
            URLQueryItem(name: "scope", value: PulseTokenValidation.claudeScope),
            URLQueryItem(name: "code_challenge", value: pkceChallenge(verifier: verifier)),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "state", value: state)
        ]
        guard let authURL = authComps.url, authURL.scheme == "https", authURL.host == "claude.com" else {
            Darwin.close(listenFD)
            throw PulseAccountError.endpoint
        }

        await MainActor.run {
            _ = NSWorkspace.shared.open(authURL)
        }

        let code = try await waitForLoopbackCode(listenFD: listenFD, port: port, expectedState: state, timeoutSeconds: 300)
        try Task.checkCancellation()

        guard let tokenURL = URL(string: "https://platform.claude.com/v1/oauth/token") else {
            throw PulseAccountError.endpoint
        }
        let tokenPayload: JSONObject = [
            "grant_type": "authorization_code",
            "code": code,
            "redirect_uri": redirect,
            "client_id": PulseTokenValidation.claudeClientID,
            "code_verifier": verifier,
            "state": state
        ]
        let body = try JSONSerialization.data(withJSONObject: tokenPayload)
        guard let data = try await http.send(url: tokenURL, method: "POST", body: body) else {
            throw PulseAccountError.response
        }
        return try parseClaudeCredential(data, previousRefresh: nil)
    }

    private static func waitForLoopbackCode(listenFD: Int32, port: Int, expectedState: String, timeoutSeconds: TimeInterval) async throws -> String {
        let stateBox = LoopbackCancelState(fd: listenFD)
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                DispatchQueue.global(qos: .utility).async {
                    defer { stateBox.closeListener() }
                    let deadline = Date().addingTimeInterval(timeoutSeconds)
                    let expectedHost = "host: localhost:\(port)"

                    while Date() < deadline {
                        if stateBox.isCancelled {
                            continuation.resume(throwing: PulseAccountError.cancelled)
                            return
                        }
                        var pfd = pollfd(fd: listenFD, events: Int16(POLLIN), revents: 0)
                        let ready = Darwin.poll(&pfd, 1, 500)
                        if ready == 0 { continue }
                        if ready < 0 {
                            if errno == EINTR { continue }
                            continuation.resume(throwing: stateBox.isCancelled ? PulseAccountError.cancelled : PulseAccountError.network)
                            return
                        }

                        var clientAddr = sockaddr_in()
                        var clientLen = socklen_t(MemoryLayout<sockaddr_in>.size)
                        let clientFD = withUnsafeMutablePointer(to: &clientAddr) { ptr -> Int32 in
                            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                                Darwin.accept(listenFD, $0, &clientLen)
                            }
                        }
                        guard clientFD >= 0 else { continue }

                        var tv = timeval(tv_sec: 5, tv_usec: 0)
                        _ = setsockopt(clientFD, SOL_SOCKET, SO_RCVTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))
                        _ = setsockopt(clientFD, SOL_SOCKET, SO_SNDTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))

                        var bytes = Data()
                        var buf = [UInt8](repeating: 0, count: 1024)
                        var headerText = ""
                        while bytes.count < 8192 {
                            let n = Darwin.read(clientFD, &buf, buf.count)
                            if n <= 0 { break }
                            bytes.append(buf, count: n)
                            headerText = String(decoding: bytes, as: UTF8.self)
                            if headerText.contains("\r\n\r\n") { break }
                        }

                        let lines = headerText.components(separatedBy: "\r\n")
                        let reqParts = (lines.first ?? "").split(separator: " ").map(String.init)
                        let hostHeaders = lines.dropFirst().filter { $0.lowercased().hasPrefix("host:") }
                        let validEnvelope = bytes.count <= 8192 &&
                            headerText.contains("\r\n\r\n") &&
                            reqParts.count == 3 && reqParts[0] == "GET" && reqParts[2] == "HTTP/1.1" &&
                            hostHeaders.count == 1 && hostHeaders[0].trimmingCharacters(in: .whitespaces).lowercased() == expectedHost

                        let code = validEnvelope ? PulseTokenValidation.claudeCallbackCode(target: reqParts[1], expectedState: expectedState) : nil
                        let denied = validEnvelope && PulseTokenValidation.claudeCallbackDenied(target: reqParts[1], expectedState: expectedState)

                        let bodyText = code != nil
                            ? "授权回调已接收，请返回 HaloDock 查看结果。"
                            : (denied ? "你已拒绝授权，未保存新的登录凭据。可以关闭本页。" : "无效的授权回调。请返回 HaloDock 重试。")
                        let bodyData = Data(bodyText.utf8)
                        let statusLine = code != nil ? "200 OK" : "400 Bad Request"
                        let respHead = "HTTP/1.1 \(statusLine)\r\nContent-Type: text/plain; charset=utf-8\r\nCache-Control: no-store\r\nReferrer-Policy: no-referrer\r\nConnection: close\r\nContent-Length: \(bodyData.count)\r\n\r\n"
                        var respData = Data(respHead.utf8)
                        respData.append(bodyData)
                        respData.withUnsafeBytes { raw in
                            if let base = raw.baseAddress {
                                _ = Darwin.write(clientFD, base, raw.count)
                            }
                        }
                        Darwin.close(clientFD)

                        if let code {
                            continuation.resume(returning: code)
                            return
                        }
                        if denied {
                            continuation.resume(throwing: PulseAccountError.denied)
                            return
                        }
                    }
                    continuation.resume(throwing: PulseAccountError.cancelled)
                }
            }
        } onCancel: {
            stateBox.cancel()
        }
    }
}

private final class LoopbackCancelState: @unchecked Sendable {
    private let lock = NSLock()
    private var fd: Int32
    private var cancelled = false

    init(fd: Int32) { self.fd = fd }

    var isCancelled: Bool {
        lock.lock(); defer { lock.unlock() }
        return cancelled
    }

    func cancel() {
        lock.lock()
        cancelled = true
        let current = fd
        fd = -1
        lock.unlock()
        if current >= 0 { Darwin.close(current) }
    }

    func closeListener() {
        lock.lock()
        let current = fd
        fd = -1
        lock.unlock()
        if current >= 0 { Darwin.close(current) }
    }
}

/// 严格对齐 PulseAntigravityCli.cs：仅查固定位置官方 agy CLI，先验版本 >= 1.1.11，空目录限时只读 /usage。
enum AntigravityCLIClient {
    static func locateBinary(home: URL = FileManager.default.homeDirectoryForCurrentUser) -> URL? {
        let candidates = [
            home.appendingPathComponent(".local/bin/agy"),
            home.appendingPathComponent(".gemini/bin/agy"),
            URL(fileURLWithPath: "/opt/homebrew/bin/agy"),
            URL(fileURLWithPath: "/usr/local/bin/agy")
        ]
        return candidates.first(where: { FileManager.default.isExecutableFile(atPath: $0.path) })
    }

    static func readQuota() async throws -> [QuotaWindow] {
        guard let binary = locateBinary() else { throw PulseAccountError.cliMissing }
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("pulse-agy-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let versionData = try await runBounded(binary: binary, arguments: ["--version"], cwd: tempDir, maxBytes: 4096, timeout: 8)
        guard let versionText = String(data: versionData, encoding: .utf8),
              PulseAntigravityParser.supportsUsage(versionOutput: versionText) else {
            throw PulseAccountError.cliVersion
        }

        let usageData = try await runBounded(
            binary: binary,
            arguments: ["--log-file", "/dev/null", "-p", "/usage", "--output-format", "json"],
            cwd: tempDir,
            maxBytes: 524_288,
            timeout: 30
        )
        guard let windows = PulseAntigravityParser.parseCLIOutput(usageData) else {
            throw PulseAccountError.cliUnavailable
        }
        return windows
    }

    /// 构造官方 agy CLI 的只读执行环境：保持最小受控变量，同时透传本机或 macOS 系统代理设置，避免 GUI 启动后因缺失代理环境变量超时。
    static func buildEnvironment(
        processEnv: [String: String] = ProcessInfo.processInfo.environment,
        systemProxySettings: [String: Any]? = nil,
        home: String = NSHomeDirectory(),
        user: String = NSUserName(),
        tempDir: String = NSTemporaryDirectory()
    ) -> [String: String] {
        var env: [String: String] = [
            "HOME": home,
            "USER": processEnv["USER"] ?? user,
            "LOGNAME": processEnv["LOGNAME"] ?? user,
            "TMPDIR": processEnv["TMPDIR"] ?? tempDir,
            "PATH": "/usr/bin:/bin:/usr/sbin:/sbin",
            "LANG": "en_US.UTF-8",
            "AGY_CLI_DISABLE_AUTO_UPDATE": "true"
        ]

        let proxyKeys = ["HTTP_PROXY", "HTTPS_PROXY", "ALL_PROXY", "NO_PROXY", "http_proxy", "https_proxy", "all_proxy", "no_proxy"]
        for key in proxyKeys {
            if let value = processEnv[key], !value.isEmpty {
                env[key] = value
            }
        }

        let resolvedProxy = systemProxySettings ?? (CFNetworkCopySystemProxySettings()?.takeRetainedValue() as? [String: Any])
        if let proxy = resolvedProxy {
            func isEnabled(_ key: String) -> Bool {
                guard let num = proxy[key] as? NSNumber else { return false }
                return num.intValue != 0
            }
            func validHostPort(hostKey: String, portKey: String) -> (String, Int)? {
                guard let rawHost = proxy[hostKey] as? String else { return nil }
                let host = rawHost.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !host.isEmpty,
                      !host.unicodeScalars.contains(where: { CharacterSet.whitespacesAndNewlines.contains($0) || CharacterSet.controlCharacters.contains($0) }),
                      let portNum = proxy[portKey] as? NSNumber else { return nil }
                let port = portNum.intValue
                guard port >= 1 && port <= 65535 else { return nil }
                return (host, port)
            }

            if env["HTTPS_PROXY"] == nil && env["https_proxy"] == nil,
               isEnabled(kCFNetworkProxiesHTTPSEnable as String),
               let (host, port) = validHostPort(hostKey: kCFNetworkProxiesHTTPSProxy as String, portKey: kCFNetworkProxiesHTTPSPort as String) {
                let value = "http://\(host):\(port)"
                env["HTTPS_PROXY"] = value
                env["https_proxy"] = value
            }

            if env["HTTP_PROXY"] == nil && env["http_proxy"] == nil,
               isEnabled(kCFNetworkProxiesHTTPEnable as String),
               let (host, port) = validHostPort(hostKey: kCFNetworkProxiesHTTPProxy as String, portKey: kCFNetworkProxiesHTTPPort as String) {
                let value = "http://\(host):\(port)"
                env["HTTP_PROXY"] = value
                env["http_proxy"] = value
            }

            if env["HTTPS_PROXY"] == nil && env["HTTP_PROXY"] == nil && env["ALL_PROXY"] == nil && env["all_proxy"] == nil,
               isEnabled(kCFNetworkProxiesSOCKSEnable as String),
               let (host, port) = validHostPort(hostKey: kCFNetworkProxiesSOCKSProxy as String, portKey: kCFNetworkProxiesSOCKSPort as String) {
                let value = "socks5://\(host):\(port)"
                env["ALL_PROXY"] = value
                env["all_proxy"] = value
            }

            if env["NO_PROXY"] == nil && env["no_proxy"] == nil,
               let exceptions = proxy[kCFNetworkProxiesExceptionsList as String] as? [String], !exceptions.isEmpty {
                var items = ["localhost", "127.0.0.1", "::1"]
                for entry in exceptions {
                    let trimmed = entry.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmed.isEmpty && !items.contains(trimmed) { items.append(trimmed) }
                }
                let joined = items.joined(separator: ",")
                env["NO_PROXY"] = joined
                env["no_proxy"] = joined
            }
        }

        return env
    }

    private static func runBounded(binary: URL, arguments: [String], cwd: URL, maxBytes: Int, timeout: TimeInterval) async throws -> Data {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                let proc = Process()
                proc.executableURL = binary
                proc.arguments = arguments
                proc.currentDirectoryURL = cwd
                proc.environment = buildEnvironment()
                let stdout = Pipe()
                proc.standardInput = FileHandle.nullDevice
                proc.standardOutput = stdout
                proc.standardError = FileHandle.nullDevice

                var collected = Data()
                var overflow = false

                let timer = DispatchSource.makeTimerSource(queue: DispatchQueue.global(qos: .utility))
                timer.schedule(deadline: .now() + timeout)
                timer.setEventHandler {
                    if proc.isRunning { proc.terminate() }
                }
                timer.resume()

                do {
                    try proc.run()
                } catch {
                    timer.cancel()
                    continuation.resume(throwing: PulseAccountError.cliUnavailable)
                    return
                }

                let reader = stdout.fileHandleForReading
                while true {
                    let chunk = reader.availableData
                    if chunk.isEmpty { break }
                    if collected.count + chunk.count > maxBytes {
                        overflow = true
                        if proc.isRunning { proc.terminate() }
                        break
                    }
                    collected.append(chunk)
                }
                proc.waitUntilExit()
                timer.cancel()
                try? reader.close()

                if overflow {
                    continuation.resume(throwing: PulseAccountError.response)
                } else if proc.terminationStatus != 0 {
                    continuation.resume(throwing: PulseAccountError.cliUnavailable)
                } else {
                    continuation.resume(returning: collected)
                }
            }
        }
    }
}

/// 严格只读：仅从 Antigravity 本地 conversations/*.db 的 `gen_metadata` 数值列（或数值缓存）读取最近一次对话速率、上下文与缓存命中，不读对话正文与凭据。
final class AntigravityTelemetryReader: @unchecked Sendable {
    private let home: URL
    private let lock = NSLock()
    private var cachedStamp: String = ""
    private var cachedTelemetry: ThreadTelemetry?

    init(home: URL = FileManager.default.homeDirectoryForCurrentUser) {
        self.home = home
    }

    func readLatest(force: Bool = false) -> ThreadTelemetry? {
        lock.lock()
        defer { lock.unlock() }
        let baseDir = home.appendingPathComponent(".gemini/antigravity", isDirectory: true)
        let convDir = baseDir.appendingPathComponent("conversations", isDirectory: true)
        let fm = FileManager.default

        var candidates: [(url: URL, mtime: TimeInterval, stamp: String)] = []
        if let items = try? fm.contentsOfDirectory(at: convDir, includingPropertiesForKeys: [.contentModificationDateKey, .fileSizeKey], options: [.skipsHiddenFiles]) {
            for url in items where url.pathExtension.lowercased() == "db" {
                let dbMeta = fileMeta(url)
                let walURL = URL(fileURLWithPath: url.path + "-wal")
                let walMeta = fileMeta(walURL)
                let mtime = max(dbMeta.mtime, walMeta.mtime)
                let stamp = "\(url.lastPathComponent):\(dbMeta.mtime):\(dbMeta.size):\(walMeta.mtime):\(walMeta.size)"
                candidates.append((url, mtime, stamp))
            }
        }
        candidates.sort { $0.mtime > $1.mtime }
        let topCandidates = Array(candidates.prefix(5))

        let cacheURL = baseDir.appendingPathComponent("plugin_data/agy-powertools/usage-history-cache.json")
        let cacheMeta = fileMeta(cacheURL)
        let combinedStamp = topCandidates.map(\.stamp).joined(separator: "|") + "#cache:\(cacheMeta.mtime):\(cacheMeta.size)"
        if !force && combinedStamp == cachedStamp {
            return cachedTelemetry
        }

        var resolved: ThreadTelemetry? = nil
        for candidate in topCandidates {
            let blobs = readLatestGenerationBlobs(dbURL: candidate.url, limit: 32)
            if !blobs.isEmpty,
               let summary = AntigravityTelemetryParser.summarize(
                   blobs: blobs,
                   updatedAt: Date(timeIntervalSince1970: candidate.mtime)
               ) {
                resolved = summary
                break
            }
        }

        if resolved == nil, cacheMeta.size > 0, cacheMeta.size <= 4_194_304,
           let data = try? Data(contentsOf: cacheURL, options: [.mappedIfSafe]) {
            resolved = AntigravityTelemetryParser.parseUsageHistoryCache(data)
        }

        cachedStamp = combinedStamp
        cachedTelemetry = resolved
        return resolved
    }

    private func fileMeta(_ url: URL) -> (mtime: TimeInterval, size: UInt64) {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: url.path) else { return (0, 0) }
        let mtime = (attrs[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0
        let size = (attrs[.size] as? NSNumber)?.uint64Value ?? 0
        return (mtime, size)
    }

    private func readLatestGenerationBlobs(dbURL: URL, limit: Int) -> [Data] {
        var db: OpaquePointer?
        let rc = sqlite3_open_v2(dbURL.path, &db, SQLITE_OPEN_READONLY, nil)
        guard rc == SQLITE_OK, let db else {
            if let db { sqlite3_close(db) }
            return []
        }
        defer { sqlite3_close(db) }

        sqlite3_busy_timeout(db, 200)
        sqlite3_exec(db, "PRAGMA query_only = ON;", nil, nil, nil)

        let sql = "SELECT data FROM gen_metadata ORDER BY idx DESC LIMIT ?;"
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else {
            return []
        }
        defer { sqlite3_finalize(stmt) }

        sqlite3_bind_int(stmt, 1, Int32(max(1, min(limit, 64))))
        var rows: [Data] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            if let ptr = sqlite3_column_blob(stmt, 0) {
                let count = Int(sqlite3_column_bytes(stmt, 0))
                if count > 0 && count <= 262_144 {
                    rows.append(Data(bytes: ptr, count: count))
                }
            }
        }
        return rows.reversed()
    }
}

/// 统一管理 macOS 上 Antigravity 与 Grok Bot 的只读额度刷新、本地只读速率、授权与停止偏好。
@MainActor
final class MultiAppQuotaCoordinator {
    private let defaults: UserDefaults
    private let vault = LocalAccountCredentialVault()
    private let http = PulseAccountHTTP()
    private let telemetryQueue = DispatchQueue(label: "io.github.yueyuyu.halodock.telemetry", qos: .utility)
    private let agyTelemetry = AntigravityTelemetryReader()
    private let onUpdate: ([PulseAppID: AppQuotaSnapshot]) -> Void
    private let onTelemetryUpdate: ([PulseAppID: ThreadTelemetry]) -> Void

    private var snapshots: [PulseAppID: AppQuotaSnapshot] = [:]
    private var telemetries: [PulseAppID: ThreadTelemetry] = [:]
    private var telemetryInFlight = false
    private var nextPoll: [PulseAppID: Date] = [:]
    private var retryAfter: [PulseAppID: Date] = [:]
    private var operations: [PulseAppID: Task<Void, Never>] = [:]
    private var generations: [PulseAppID: Int] = [:]

    init(
        defaults: UserDefaults = .standard,
        onUpdate: @escaping ([PulseAppID: AppQuotaSnapshot]) -> Void,
        onTelemetryUpdate: @escaping ([PulseAppID: ThreadTelemetry]) -> Void = { _ in }
    ) {
        self.defaults = defaults
        self.onUpdate = onUpdate
        self.onTelemetryUpdate = onTelemetryUpdate
        for id in PulseAppID.allCases where id != .codex {
            if !id.canReadQuota {
                snapshots[id] = AppQuotaSnapshot(
                    id: id,
                    isOpen: false,
                    quotaState: .unsupported,
                    readMode: .off,
                    windows: [],
                    sourceLabel: "适配待完成",
                    notice: "此应用的只读额度与实时任务接口尚未接通；不会使用其他产品的额度替代。",
                    hasStoredCredential: false,
                    updatedAt: nil
                )
                continue
            }
            let savedMode = defaults.string(forKey: Self.modeKey(id)).flatMap(AppReadMode.init(rawValue:))
            let hasCred = id.canAuthorize ? (vault.load(id: id) != nil) : false
            let mode: AppReadMode
            if id == .antigravity {
                mode = (savedMode == .off) ? .off : .auto
            } else {
                mode = (savedMode == .web && hasCred) ? .web : .off
            }
            let state: AppQuotaState
            let notice: String
            if mode == .off {
                state = id.canAuthorize ? .signedOut : .unavailable
                notice = Self.signedOutNotice(for: id)
            } else {
                state = .loading
                notice = id == .antigravity ? "正在通过官方 agy CLI 查询额度…" : "正在读取 \(id.displayName) 额度…"
            }
            snapshots[id] = AppQuotaSnapshot(
                id: id,
                isOpen: false,
                quotaState: state,
                readMode: mode,
                windows: [],
                sourceLabel: Self.sourceLabel(for: id),
                notice: notice,
                hasStoredCredential: hasCred,
                updatedAt: nil
            )
        }
    }

    private static func sourceLabel(for id: PulseAppID) -> String {
        if id == .antigravity { return "官方 agy CLI" }
        if id.canAuthorize { return "官方网页 只读" }
        return "适配待完成"
    }

    private static func signedOutNotice(for id: PulseAppID) -> String {
        switch id {
        case .antigravity:
            return "已停止调用官方 agy CLI，恢复后可继续查询。"
        case .claude:
            return "请点击下方按钮通过 Claude 官方网页授权（仅 user:profile 只读），不读取原应用登录凭据。"
        case .grokBot:
            return "请点击下方按钮通过 Cursor 官方网页授权读取 Grok Bot 额度，不读取原应用登录凭据。"
        case .cursor:
            return "请点击下方按钮通过 Cursor 官方网页授权读取 Cursor 月度额度，不读取原应用登录凭据。"
        default:
            return "此应用的只读额度与实时任务接口尚未接通；不会使用其他产品的额度替代。"
        }
    }

    private static func modeKey(_ id: PulseAppID) -> String { "pulseAppReadMode.\(id.rawValue)" }

    func currentSnapshots() -> [PulseAppID: AppQuotaSnapshot] { snapshots }

    func detectOpenApps() -> Set<PulseAppID> {
        var open = Set<PulseAppID>()
        let runningApps = NSWorkspace.shared.runningApplications.filter { !$0.isTerminated }
        for id in PulseAppID.allCases {
            let byBundle = runningApps.contains { app in
                guard let bid = app.bundleIdentifier else { return false }
                return id.bundleIdentifiers.contains(bid)
            }
            if byBundle {
                open.insert(id)
                continue
            }
            if !id.desktopProcessNames.isEmpty {
                let byName = runningApps.contains { app in
                    guard app.activationPolicy == .regular else { return false }
                    let candidates = [
                        app.localizedName?.lowercased(),
                        app.executableURL?.lastPathComponent.lowercased()
                    ].compactMap { $0 }
                    return candidates.contains(where: { id.desktopProcessNames.contains($0) })
                }
                if byName { open.insert(id) }
            }
        }
        return open
    }

    func tick(paused: Bool, force: Bool = false) {
        let open = detectOpenApps()
        var changed = false
        for id in PulseAppID.allCases where id != .codex {
            guard var snap = snapshots[id] else { continue }
            let nowOpen = open.contains(id)
            if snap.isOpen != nowOpen {
                changed = true
                if !nowOpen && snap.quotaState != .authorizing {
                    // 应用关闭后暂停新查询，保留授权与偏好
                    cancelOperation(id: id)
                } else if nowOpen && id.canReadQuota && snap.readMode != .off && snap.quotaState != .rateLimited {
                    nextPoll[id] = .distantPast
                }
                snap = AppQuotaSnapshot(
                    id: snap.id, isOpen: nowOpen, quotaState: snap.quotaState, readMode: snap.readMode,
                    windows: snap.windows, sourceLabel: snap.sourceLabel, notice: snap.notice,
                    hasStoredCredential: snap.hasStoredCredential, updatedAt: snap.updatedAt, retryAt: snap.retryAt
                )
                snapshots[id] = snap
            }

            guard !paused, nowOpen, id.canReadQuota, snap.readMode != .off, snap.quotaState != .authorizing else { continue }
            if operations[id] != nil { continue }
            if let retry = retryAfter[id], Date() < retry { continue }
            if force || Date() >= (nextPoll[id] ?? .distantPast) {
                startRead(id: id)
            }
        }
        if changed { onUpdate(snapshots) }

        // Antigravity 本地只读数值速率（即使无运行中对话，也展示最近一次对话的 tok/s 与上下文占比）。
        let agySnap = snapshots[.antigravity]
        let allowAgyTelemetry = !paused && (agySnap?.isOpen == true) && (agySnap?.readMode != .off)
        if !allowAgyTelemetry {
            if telemetries[.antigravity] != nil {
                telemetries.removeValue(forKey: .antigravity)
                onTelemetryUpdate(telemetries)
            }
        } else {
            refreshAntigravityTelemetry(force: force)
        }
    }

    private func refreshAntigravityTelemetry(force: Bool) {
        guard !telemetryInFlight else { return }
        telemetryInFlight = true
        let reader = agyTelemetry
        telemetryQueue.async { [weak self] in
            let latest = reader.readLatest(force: force)
            DispatchQueue.main.async {
                guard let self else { return }
                self.telemetryInFlight = false
                let snap = self.snapshots[.antigravity]
                guard snap?.isOpen == true, snap?.readMode != .off else {
                    if self.telemetries.removeValue(forKey: .antigravity) != nil {
                        self.onTelemetryUpdate(self.telemetries)
                    }
                    return
                }
                if self.telemetries[.antigravity] != latest {
                    if let latest {
                        self.telemetries[.antigravity] = latest
                    } else {
                        self.telemetries.removeValue(forKey: .antigravity)
                    }
                    self.onTelemetryUpdate(self.telemetries)
                }
            }
        }
    }

    func refresh(id: PulseAppID) {
        guard id.canReadQuota, let snap = snapshots[id], snap.readMode != .off, snap.quotaState != .authorizing else { return }
        if let retry = retryAfter[id], Date() < retry { return }
        if id == .antigravity { refreshAntigravityTelemetry(force: true) }
        if operations[id] == nil {
            startRead(id: id)
        }
    }

    func enableAntigravityCLI() {
        let id = PulseAppID.antigravity
        cancelOperation(id: id)
        defaults.set(AppReadMode.auto.rawValue, forKey: Self.modeKey(id))
        let isOpen = snapshots[id]?.isOpen ?? detectOpenApps().contains(id)
        snapshots[id] = AppQuotaSnapshot(
            id: id, isOpen: isOpen, quotaState: .loading, readMode: .auto,
            windows: [], sourceLabel: "官方 agy CLI",
            notice: "正在通过官方 agy CLI 查询模型组额度…",
            hasStoredCredential: false, updatedAt: nil
        )
        nextPoll[id] = .distantPast
        onUpdate(snapshots)
        if isOpen {
            refreshAntigravityTelemetry(force: true)
            startRead(id: id)
        }
    }

    func authorizeGrokBot() {
        authorize(id: .grokBot)
    }

    func authorize(id: PulseAppID) {
        guard id.canAuthorize else { return }
        cancelOperation(id: id)
        let gen = bumpGeneration(id: id)
        let isOpen = snapshots[id]?.isOpen ?? detectOpenApps().contains(id)
        let providerLabel = id == .claude ? "Claude" : "Cursor"
        snapshots[id] = AppQuotaSnapshot(
            id: id, isOpen: isOpen, quotaState: .authorizing, readMode: .off,
            windows: [], sourceLabel: "官方网页 只读",
            notice: "请在刚打开的 \(providerLabel) 官方页面完成登录（5 分钟内有效，可随时取消）。",
            hasStoredCredential: false, updatedAt: nil
        )
        onUpdate(snapshots)

        operations[id] = Task { [weak self] in
            guard let self else { return }
            do {
                let credential = try await PulseOfficialWebLogin.authorize(appID: id, http: self.http)
                guard self.isCurrent(id: id, generation: gen) else { return }
                let saved = self.vault.save(id: id, credential: credential)
                guard saved else { throw PulseAccountError.credentials }
                self.defaults.set(AppReadMode.web.rawValue, forKey: Self.modeKey(id))
                let openNow = self.snapshots[id]?.isOpen ?? true
                self.snapshots[id] = AppQuotaSnapshot(
                    id: id, isOpen: openNow, quotaState: .loading, readMode: .web,
                    windows: [], sourceLabel: "官方网页 只读",
                    notice: "授权成功，正在读取 \(id.displayName) 额度…",
                    hasStoredCredential: true, updatedAt: nil
                )
                self.operations[id] = nil
                self.nextPoll[id] = .distantPast
                self.onUpdate(self.snapshots)
                self.startRead(id: id)
            } catch {
                guard self.isCurrent(id: id, generation: gen) else { return }
                self.operations[id] = nil
                let openNow = self.snapshots[id]?.isOpen ?? true
                let accErr = error as? PulseAccountError
                let isCancelled = accErr == .cancelled || error is CancellationError
                let notice: String
                if isCancelled {
                    notice = "已取消登录，未保存新的授权凭据。"
                } else if accErr == .denied {
                    notice = "你已在官方页面拒绝授权，未保存新的登录凭据。"
                } else if accErr == .scope {
                    notice = "授权范围不是只读 user:profile，未保存凭据。"
                } else {
                    notice = "登录未完成或授权校验失败，请重试；原应用登录不受影响。"
                }
                self.snapshots[id] = AppQuotaSnapshot(
                    id: id, isOpen: openNow, quotaState: (isCancelled || accErr == .denied) ? .signedOut : .error, readMode: .off,
                    windows: [], sourceLabel: "官方网页 只读",
                    notice: notice,
                    hasStoredCredential: false, updatedAt: nil
                )
                self.onUpdate(self.snapshots)
            }
        }
    }

    func cancelAuthorization(id: PulseAppID) {
        guard snapshots[id]?.quotaState == .authorizing else { return }
        cancelOperation(id: id)
        let openNow = snapshots[id]?.isOpen ?? true
        let hasCred = vault.load(id: id) != nil
        snapshots[id] = AppQuotaSnapshot(
            id: id, isOpen: openNow, quotaState: hasCred ? .loading : .signedOut,
            readMode: hasCred ? .web : .off, windows: [],
            sourceLabel: "官方网页 只读",
            notice: "已取消登录，晚到的授权不会保存。",
            hasStoredCredential: hasCred, updatedAt: nil
        )
        onUpdate(snapshots)
    }

    func disconnect(id: PulseAppID) {
        guard id.canReadQuota else { return }
        cancelOperation(id: id)
        defaults.set(AppReadMode.off.rawValue, forKey: Self.modeKey(id))
        if id.canAuthorize { vault.delete(id: id) }
        if telemetries.removeValue(forKey: id) != nil {
            onTelemetryUpdate(telemetries)
        }
        let openNow = snapshots[id]?.isOpen ?? false
        snapshots[id] = AppQuotaSnapshot(
            id: id, isOpen: openNow,
            quotaState: id.canAuthorize ? .signedOut : .unavailable,
            readMode: .off, windows: [],
            sourceLabel: Self.sourceLabel(for: id),
            notice: id.canAuthorize
                ? "已停止读取并清除本机授权文件，不影响原应用登录。"
                : "已停止调用官方 agy CLI，重启后保持停止。",
            hasStoredCredential: false, updatedAt: nil
        )
        onUpdate(snapshots)
    }

    func stop() {
        for id in PulseAppID.allCases where id != .codex {
            cancelOperation(id: id)
        }
    }

    private func startRead(id: PulseAppID) {
        guard id.canReadQuota else { return }
        let gen = bumpGeneration(id: id)
        nextPoll[id] = Date().addingTimeInterval(60)
        if let existing = snapshots[id], existing.quotaState != .ready {
            snapshots[id] = AppQuotaSnapshot(
                id: existing.id, isOpen: existing.isOpen, quotaState: .loading, readMode: existing.readMode,
                windows: existing.windows, sourceLabel: existing.sourceLabel, notice: nil,
                hasStoredCredential: existing.hasStoredCredential, updatedAt: existing.updatedAt
            )
            onUpdate(snapshots)
        }

        operations[id] = Task { [weak self] in
            guard let self else { return }
            do {
                let windows: [QuotaWindow]
                if id == .antigravity {
                    windows = try await AntigravityCLIClient.readQuota()
                } else {
                    guard var cred = self.vault.load(id: id) else {
                        throw PulseAccountError.credentials
                    }
                    if cred.expiresAt <= Date().addingTimeInterval(30) {
                        if id == .claude, let refresh = cred.refreshToken {
                            cred = try await PulseOfficialWebLogin.refreshClaudeToken(refreshToken: refresh, http: self.http)
                            guard self.isCurrent(id: id, generation: gen) else { return }
                            guard self.vault.save(id: id, credential: cred) else {
                                throw PulseAccountError.credentials
                            }
                        } else {
                            throw PulseAccountError.credentials
                        }
                    }

                    switch id {
                    case .cursor:
                        guard let url = URL(string: "https://cursor.com/api/usage-summary") else { throw PulseAccountError.endpoint }
                        guard let data = try await self.http.send(url: url, method: "GET", accessToken: cred.accessToken),
                              let parsed = PulseCursorParser.parseUsage(data) else {
                            throw PulseAccountError.response
                        }
                        windows = parsed
                    case .grokBot:
                        guard let url = URL(string: "https://cursor.com/api/dashboard/get-sand-usage-status") else { throw PulseAccountError.endpoint }
                        guard let data = try await self.http.send(url: url, method: "POST", body: Data("{}".utf8), accessToken: cred.accessToken),
                              let parsed = PulseGrokBotParser.parseUsage(data) else {
                            throw PulseAccountError.response
                        }
                        windows = parsed
                    case .claude:
                        guard let url = URL(string: "https://api.anthropic.com/api/oauth/usage") else { throw PulseAccountError.endpoint }
                        guard let data = try await self.http.send(url: url, method: "GET", accessToken: cred.accessToken),
                              let parsed = PulseClaudeParser.parseUsage(data) else {
                            throw PulseAccountError.response
                        }
                        windows = parsed
                    default:
                        windows = []
                    }
                }
                guard self.isCurrent(id: id, generation: gen) else { return }
                self.operations[id] = nil
                let openNow = self.snapshots[id]?.isOpen ?? true
                let modeNow = self.snapshots[id]?.readMode ?? (id == .antigravity ? .auto : .web)
                let notice: String?
                if windows.isEmpty {
                    notice = "此账户未返回可用的额度窗口，不代表剩余 100% 或已用尽。"
                } else if id == .antigravity {
                    notice = "来源为官方 agy CLI 当前登录账户，如与桌面账号不同以 CLI 为准。"
                } else if id == .claude {
                    notice = "来源为你授权的 Claude 官方网页账户，可能与桌面账号不同。"
                } else {
                    notice = "来源为你授权的 Cursor 官方网页账户，可能与桌面账号不同。"
                }
                self.snapshots[id] = AppQuotaSnapshot(
                    id: id, isOpen: openNow,
                    quotaState: windows.isEmpty ? .unavailable : .ready,
                    readMode: modeNow, windows: windows,
                    sourceLabel: Self.sourceLabel(for: id),
                    notice: notice,
                    hasStoredCredential: id.canAuthorize ? (self.vault.load(id: id) != nil) : false,
                    updatedAt: Date()
                )
                self.onUpdate(self.snapshots)
            } catch {
                guard self.isCurrent(id: id, generation: gen) else { return }
                self.operations[id] = nil
                let openNow = self.snapshots[id]?.isOpen ?? true
                let modeNow = self.snapshots[id]?.readMode ?? .off
                let accErr = error as? PulseAccountError
                let nextState: AppQuotaState
                let msg: String
                switch accErr {
                case .cliMissing:
                    nextState = .unavailable
                    msg = "未检测到官方 agy CLI（请安装 agy >= 1.1.11 并登录后自动查询）。"
                case .cliVersion:
                    nextState = .unavailable
                    msg = "无法确认官方 agy CLI 版本 >= 1.1.11，已拒绝执行用量命令。"
                case .cliUnavailable:
                    nextState = .unavailable
                    msg = "官方 agy CLI 尚未登录或未返回额度，请检查 CLI 登录状态。"
                case .credentials:
                    nextState = .signedOut
                    msg = "官方网页授权已过期或失效，请重新点击「使用官方网页登录」。"
                case .scope:
                    nextState = .signedOut
                    msg = "授权范围不是只读 user:profile，请重新授权。"
                case .rateLimited(let wait):
                    nextState = .rateLimited
                    self.retryAfter[id] = Date().addingTimeInterval(TimeInterval(wait))
                    self.nextPoll[id] = self.retryAfter[id]
                    msg = "服务限流，冷却后自动重试。"
                default:
                    nextState = .error
                    msg = "额度读取失败，暂不展示旧读数，稍后自动重试。"
                }
                self.snapshots[id] = AppQuotaSnapshot(
                    id: id, isOpen: openNow, quotaState: nextState, readMode: modeNow,
                    windows: [], sourceLabel: Self.sourceLabel(for: id),
                    notice: msg,
                    hasStoredCredential: id.canAuthorize ? (self.vault.load(id: id) != nil) : false,
                    updatedAt: nil, retryAt: nextState == .rateLimited ? self.retryAfter[id] : nil
                )
                self.onUpdate(self.snapshots)
            }
        }
    }

    private func bumpGeneration(id: PulseAppID) -> Int {
        let next = (generations[id] ?? 0) + 1
        generations[id] = next
        return next
    }

    private func isCurrent(id: PulseAppID, generation: Int) -> Bool {
        generations[id] == generation
    }

    private func cancelOperation(id: PulseAppID) {
        _ = bumpGeneration(id: id)
        operations[id]?.cancel()
        operations[id] = nil
    }
}
