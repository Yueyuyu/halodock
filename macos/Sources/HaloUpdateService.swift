import AppKit
import CryptoKit
import Foundation

/// 原生零依赖 GitHub Releases 更新检查器（仅在用户主动点击时发起请求，支持 SHA256SUMS.txt 校验）。
enum HaloUpdateService {
    static var currentAppVersion: String {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "v", with: "", options: [.anchored, .caseInsensitive])
            ?? "1.3.1"
    }

    static func checkForUpdates(
        currentVersion: String = currentAppVersion,
        completion: @escaping @Sendable (HaloUpdateCheckOutcome) -> Void
    ) {
        var req = URLRequest(url: HaloUpdateLogic.latestReleaseAPI, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        req.setValue("HaloDock/\(currentVersion)", forHTTPHeaderField: "User-Agent")

        URLSession.shared.dataTask(with: req) { data, response, error in
            if let error {
                completion(.failed(error.localizedDescription))
                return
            }
            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                completion(.failed("HTTP \(http.statusCode)"))
                return
            }
            guard let data else {
                completion(.failed("Empty response"))
                return
            }
            do {
                let info = try HaloUpdateLogic.parseReleaseJSON(data, hostArch: currentArch())
                guard HaloUpdateLogic.isNewer(info.version, than: currentVersion) else {
                    completion(.upToDate(currentVersion: currentVersion))
                    return
                }
                if info.expectedSHA256 == nil, let checksumsURL = info.checksumsDownloadURL {
                    fetchExpectedSHA256(from: checksumsURL, assetName: info.dmgAssetName) { resolvedSHA in
                        let enriched = HaloReleaseUpdateInfo(
                            version: info.version,
                            tagName: info.tagName,
                            releasePageURL: info.releasePageURL,
                            dmgAssetName: info.dmgAssetName,
                            dmgDownloadURL: info.dmgDownloadURL,
                            checksumsDownloadURL: info.checksumsDownloadURL,
                            expectedSHA256: resolvedSHA,
                            releaseNotesSummary: info.releaseNotesSummary
                        )
                        completion(.available(enriched))
                    }
                } else {
                    completion(.available(info))
                }
            } catch {
                completion(.failed(error.localizedDescription))
            }
        }.resume()
    }

    static func downloadAndVerifyDMG(
        info: HaloReleaseUpdateInfo,
        completion: @escaping @Sendable (HaloUpdateCheckOutcome) -> Void
    ) {
        guard let url = info.dmgDownloadURL, let name = info.dmgAssetName else {
            DispatchQueue.main.async { NSWorkspace.shared.open(info.releasePageURL) }
            completion(.available(info))
            return
        }

        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 180)
        req.setValue("HaloDock/\(currentAppVersion)", forHTTPHeaderField: "User-Agent")

        URLSession.shared.downloadTask(with: req) { tempURL, response, error in
            if let error {
                completion(.failed(error.localizedDescription))
                return
            }
            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                completion(.failed("Download HTTP \(http.statusCode)"))
                return
            }
            guard let tempURL else {
                completion(.failed("Missing downloaded file"))
                return
            }
            do {
                let fileData = try Data(contentsOf: tempURL)
                if let expected = info.expectedSHA256 {
                    let digest = SHA256.hash(data: fileData)
                    let actual = digest.map { String(format: "%02x", $0) }.joined()
                    guard actual.lowercased() == expected.lowercased() else {
                        completion(.failed("SHA-256 校验不匹配，已终止安装"))
                        return
                    }
                }
                let downloadsDir = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
                    ?? FileManager.default.temporaryDirectory
                let destURL = downloadsDir.appendingPathComponent(name)
                if FileManager.default.fileExists(atPath: destURL.path) {
                    try FileManager.default.removeItem(at: destURL)
                }
                try FileManager.default.moveItem(at: tempURL, to: destURL)
                completion(.downloadedAndVerified(fileURL: destURL, version: info.version))
            } catch {
                completion(.failed(error.localizedDescription))
            }
        }.resume()
    }

    private static func fetchExpectedSHA256(
        from url: URL,
        assetName: String?,
        completion: @escaping @Sendable (String?) -> Void
    ) {
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10)
        req.setValue("HaloDock/\(currentAppVersion)", forHTTPHeaderField: "User-Agent")
        URLSession.shared.dataTask(with: req) { data, response, _ in
            guard let data,
                  let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode),
                  let text = String(data: data, encoding: .utf8) else {
                completion(nil)
                return
            }
            completion(HaloUpdateLogic.extractExpectedSHA256(from: text, assetName: assetName))
        }.resume()
    }

    private static func currentArch() -> String {
        #if arch(arm64)
        return "arm64"
        #elseif arch(x86_64)
        return "x86_64"
        #else
        return "universal"
        #endif
    }
}
