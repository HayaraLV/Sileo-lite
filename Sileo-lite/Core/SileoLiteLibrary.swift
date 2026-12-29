import Foundation

/// Remote library/greeting client for the GitHub Pages site. URLs are fixed in
/// the app: remote JSON can change the greeting and list packages, but can
/// never redirect Sileo-lite to a different host. The app only displays this
/// data and opens the hard-coded library URL.
enum SileoLiteLibrary {
    static let baseURLString = "https://hayaralv.github.io/Sileo-lite/"
    static let repositoryURLString = baseURLString + "repo/"
    static let builtInRepositoryID = UUID(uuidString: "D4E5F6A7-B8C9-4D0E-9F1A-2B3C4D5E6F70")!
    static let builtInRepositoryName = "Sileo-lite Library"
    static let libraryURL = URL(string: baseURLString + "library.json")!
    static let welcomeURL = URL(string: baseURLString + "welcome.json")!
    /// Featured content lives in the main repository so it can be edited on
    /// GitHub without rebuilding or redeploying the app or the website.
    static let featuredContentURL = URL(string: "https://raw.githubusercontent.com/HayaraLV/Sileo-lite/main/site/featured.json")!
    static let websiteURL = URL(string: baseURLString)!

    static let fallbackWelcome = SileoLiteWelcome(
        eyebrow: "HAYARALV / SILEO-LITE",
        title: "Welcome to Sileo-lite.",
        message: "One place for real JavaScript tweaks that run through SpringBoard RemoteCall. Read the library, install a .deb, then enable, run and configure it from its package card in Packages. Start Kernel R/W + RemoteCall from the Runtime section of the profile menu.",
        notice: "v1.0.0 · stable release, unsigned. Kernel R/W, RemoteCall and visual tweaks can restart your device or cause a kernel panic. Use a test device. Supports all devices on iOS 27.0–27.2.1; tested on iPhone 16 Pro and iPhone 14 Pro (both iOS 27.2.1).",
        libraryTitle: "Sileo-lite Library",
        librarySummary: "The live library could not be loaded. Open the site to browse the current packages."
    )

    static let fallbackLibrary = SileoLiteLibraryIndex(
        name: "Sileo-lite Library",
        packages: [])

    static func fetchWelcome() async -> SileoLiteWelcome {
        do {
            let request = URLRequest(url: welcomeURL, cachePolicy: .reloadIgnoringLocalCacheData,
                                     timeoutInterval: 6)
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200,
                  data.count <= 256_000 else {
                return fallbackWelcome
            }
            let decoded = try JSONDecoder().decode(RemoteWelcome.self, from: data)
            return decoded.sanitized
        } catch {
            return fallbackWelcome
        }
    }

    static func fetchLibrary() async -> SileoLiteLibraryIndex {
        do {
            let request = URLRequest(url: libraryURL, cachePolicy: .reloadIgnoringLocalCacheData,
                                     timeoutInterval: 6)
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200,
                  data.count <= 1_000_000 else {
                return fallbackLibrary
            }
            let decoded = try JSONDecoder().decode(RemoteLibrary.self, from: data)
            let packages = decoded.packages.prefix(100).map { $0.sanitized }
            return SileoLiteLibraryIndex(name: clean(decoded.name, fallback: "Sileo-lite Library", limit: 80),
                                         packages: Array(packages))
        } catch {
            return fallbackLibrary
        }
    }

    private static func clean(_ value: String?, fallback: String, limit: Int) -> String {
        guard let value else { return fallback }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return fallback }
        return String(trimmed.prefix(limit))
    }

    private struct RemoteWelcome: Decodable {
        let eyebrow: String?
        let title: String?
        let message: String?
        let notice: String?
        let libraryTitle: String?
        let librarySummary: String?

        var sanitized: SileoLiteWelcome {
            SileoLiteWelcome(
                eyebrow: SileoLiteLibrary.clean(eyebrow, fallback: SileoLiteLibrary.fallbackWelcome.eyebrow, limit: 80),
                title: SileoLiteLibrary.clean(title, fallback: SileoLiteLibrary.fallbackWelcome.title, limit: 120),
                message: SileoLiteLibrary.clean(message, fallback: SileoLiteLibrary.fallbackWelcome.message, limit: 800),
                notice: SileoLiteLibrary.clean(notice, fallback: SileoLiteLibrary.fallbackWelcome.notice, limit: 500),
                libraryTitle: SileoLiteLibrary.clean(libraryTitle, fallback: SileoLiteLibrary.fallbackWelcome.libraryTitle, limit: 100),
                librarySummary: SileoLiteLibrary.clean(librarySummary, fallback: SileoLiteLibrary.fallbackWelcome.librarySummary, limit: 500)
            )
        }
    }

    private struct RemoteLibrary: Decodable {
        let name: String?
        let packages: [RemotePackage]
    }

    private struct RemotePackage: Decodable {
        let id: String?
        let name: String?
        let version: String?
        let summary: String?
        let category: String?
        let activation: String?
        let config: [RemoteField]?

        var sanitized: SileoLiteLibraryPackage {
            SileoLiteLibraryPackage(
                id: SileoLiteLibrary.clean(id, fallback: "unknown", limit: 160),
                name: SileoLiteLibrary.clean(name, fallback: "Unnamed package", limit: 120),
                version: SileoLiteLibrary.clean(version, fallback: "?", limit: 40),
                summary: SileoLiteLibrary.clean(summary, fallback: "", limit: 360),
                category: SileoLiteLibrary.clean(category, fallback: "Tweak", limit: 40),
                activation: SileoLiteLibrary.clean(activation, fallback: "persistent", limit: 20),
                configCount: config?.count ?? 0
            )
        }
    }

    private struct RemoteField: Decodable {
        let key: String?
        let title: String?
        let type: String?
    }

}

struct SileoLiteWelcome: Sendable {
    let eyebrow: String
    let title: String
    let message: String
    let notice: String
    let libraryTitle: String
    let librarySummary: String
}

struct SileoLiteLibraryPackage: Sendable, Identifiable {
    let id: String
    let name: String
    let version: String
    let summary: String
    let category: String
    let activation: String
    let configCount: Int
}

struct SileoLiteLibraryIndex: Sendable {
    let name: String
    let packages: [SileoLiteLibraryPackage]
}
