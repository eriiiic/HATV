import Foundation
import HATVModels
import HATVNetworking

#if DEBUG
/// Debug-only helper for zero-friction Apple TV Simulator testing without committing credentials to git.
/// Supports both Xcode Scheme environment variables (`HATV_SERVER_URL`, `HATV_REMOTE_URL`,
/// `HATV_ACCESS_TOKEN`, `HATV_SERVER_NAME`) and `hatv://pair?url=...&token=...` deep links.
enum DebugLaunchConfig {
    static func credentialsFromEnvironment(
        _ environment: [String: String] = ProcessInfo.processInfo.environment
    ) -> PairedCredentials? {
        guard let rawURL = environment["HATV_SERVER_URL"]?.trimmingCharacters(in: .whitespacesAndNewlines),
              let token = environment["HATV_ACCESS_TOKEN"]?.trimmingCharacters(in: .whitespacesAndNewlines),
              !rawURL.isEmpty,
              !token.isEmpty,
              let baseURL = HAURLNormalizer.normalize(rawURL) else {
            return nil
        }

        let remoteURL = environment["HATV_REMOTE_URL"]
            .flatMap { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .flatMap { $0.isEmpty ? nil : HAURLNormalizer.normalize($0) }
        let name = environment["HATV_SERVER_NAME"]?.trimmingCharacters(in: .whitespacesAndNewlines)

        return PairedCredentials(
            serverName: (name?.isEmpty == false ? name! : "Home Assistant"),
            baseURL: baseURL,
            remoteURL: remoteURL,
            accessToken: token
        )
    }

    static func credentialsFromDebugPairURL(_ url: URL) -> PairedCredentials? {
        guard url.scheme?.caseInsensitiveCompare(HATVTopShelfConstants.urlScheme) == .orderedSame,
              url.host?.lowercased() == "pair",
              let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            return nil
        }

        let query: (String) -> String? = { name in
            components.queryItems?.first(where: { $0.name == name })?.value?
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }

        guard let rawURL = query("url"),
              let token = query("token"),
              !rawURL.isEmpty,
              !token.isEmpty,
              let baseURL = HAURLNormalizer.normalize(rawURL) else {
            return nil
        }

        let remoteURL = query("remote_url").flatMap { $0.isEmpty ? nil : HAURLNormalizer.normalize($0) }
        let name = query("name")

        return PairedCredentials(
            serverName: (name?.isEmpty == false ? name! : "Home Assistant"),
            baseURL: baseURL,
            remoteURL: remoteURL,
            accessToken: token
        )
    }
}
#endif
