import AppKit
@testable import AppShellDesign
import AppShellKit
import Foundation
import Testing

@MainActor
@Suite struct AppShellDesignTests {
    @Test func accentOptionsAndTypealiasAreConsistent() {
        let all = AccentOption.all
        #expect(all.count == 11)
        #expect(Set(all.map(\.id)).count == 11)
        #expect(all.first?.id == "system")
        #expect(all.first?.tint == nil)

        let mint: Theme = try! #require(all.first { $0.id == "mint" })
        #expect(mint.darkText)
        #expect(mint.tint != nil)
    }

    @Test func themeStoreRespectsDefaultBrandEnvironmentAndTestRunGuard() throws {
        let suite = "AppShellDesignTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let brand = AccentOption(id: "brand", name: "Brand", shades: .init(light: 0x8EEBC4, base: 0x2BC48A, deep: 0x0F7A55), darkText: true)

        // Default ID + Multicolor brand applies only when themeID == "system" and macIsMulticolor is true.
        let store = ThemeStore(defaultID: "system", brand: brand, defaults: defaults, environment: [:], isTestRun: false, macIsMulticolor: true)
        #expect(store.themeID == "system")
        #expect(store.theme.shades == brand.shades)
        #expect(store.theme.darkText)

        store.setMacIsMulticolor(false)
        #expect(store.theme.shades == nil)

        // configure(defaultID:brand:) updates default when no user choice is persisted yet.
        store.configure(defaultID: "indigo", brand: nil)
        #expect(store.themeID == "indigo")
        #expect(defaults.string(forKey: ThemeStore.defaultsKey) == nil)

        // Explicit user change persists when not in a test run.
        store.themeID = "teal"
        #expect(defaults.string(forKey: ThemeStore.defaultsKey) == "teal")

        // APP_ACCENT environment variable overrides persisted default.
        let envStore = ThemeStore(defaultID: "system", defaults: defaults, environment: ["APP_ACCENT": "violet"], isTestRun: true)
        #expect(envStore.themeID == "violet")
        // Test run never writes to defaults.
        envStore.themeID = "red"
        #expect(defaults.string(forKey: ThemeStore.defaultsKey) == "teal")
    }

    @Test func spaceAndRadiusMatchFourPointGrid() {
        for value in [Space.xs, Space.sm, Space.md, Space.lg, Space.xl, Space.xxl, Space.section, Space.margin] {
            #expect(value.truncatingRemainder(dividingBy: 4) == 0)
        }
        #expect(Radius.control == 8)
        #expect(Radius.banner == 12)
        #expect(Radius.card == 16)
    }

    @Test func bytesTextFormatsSignedAndUnsignedSizes() {
        #expect(!Int64(0).bytesText.isEmpty)
        #expect(!Int64(1_500_000).bytesText.isEmpty)
        #expect(!UInt64(4_096).bytesText.isEmpty)
        #expect(!UInt64.max.bytesText.isEmpty)
    }

    @Test func repositoryLinksBuildValidURLs() throws {
        let links = RepositoryLinks(repository: "matguitarist/AppShellKit")
        #expect(links.home.absoluteString == "https://github.com/matguitarist/AppShellKit")
        #expect(links.releases.absoluteString == "https://github.com/matguitarist/AppShellKit/releases")
        #expect(links.latestRelease.absoluteString == "https://github.com/matguitarist/AppShellKit/releases/latest")

        let issue = links.newIssue(app: "Tome")
        let components = try #require(URLComponents(url: issue, resolvingAgainstBaseURL: false))
        #expect(components.path == "/matguitarist/AppShellKit/issues/new")
        let body = try #require(components.queryItems?.first(where: { $0.name == "body" })?.value)
        #expect(body.contains("Tome"))
    }

    @Test func aboutPanelRendersTextAndLinks() {
        let url1 = URL(string: "https://example.com/a")!
        let url2 = URL(string: "https://example.com/b")!
        let attributed = AboutPanel.text([
            .text("Built with care."),
            .links([(title: "Site", url: url1), (title: "Source", url: url2)])
        ])
        #expect(attributed.string == "Built with care.\n\nSite · Source")
    }

    @Test func whatsNewVersionComparisonAndPendingLogic() throws {
        #expect(WhatsNew.compare("2.10", "2.9") == .orderedDescending)
        #expect(WhatsNew.compare("2.4", "2.4.0") == .orderedSame)
        #expect(WhatsNew.compare("1.0", "2.0") == .orderedAscending)
        #expect(!WhatsNew.isNewer("1.0", than: nil))
        #expect(WhatsNew.isNewer("1.1", than: "1.0"))
        #expect(!WhatsNew.isNewer("1.0", than: "1.0"))

        let suite = "WhatsNewTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        // Test run never touches defaults.
        #expect(WhatsNew.pending(defaults: defaults, currentVersion: "1.0", isTestRun: true) == nil)
        #expect(defaults.string(forKey: WhatsNew.lastSeenKey) == nil)

        // Fresh install records version silently.
        #expect(WhatsNew.pending(defaults: defaults, currentVersion: "2.0", isTestRun: false) == nil)
        #expect(defaults.string(forKey: WhatsNew.lastSeenKey) == "2.0")

        // Opening an older build keeps the newer version recorded.
        #expect(WhatsNew.pending(defaults: defaults, currentVersion: "1.5", isTestRun: false) == nil)
        #expect(defaults.string(forKey: WhatsNew.lastSeenKey) == "2.0")
    }

    @Test func notesBlockParsesHeadingsListsAndParagraphs() {
        let md = """
        ## Highlights

        - First item
          wrapped line
        1. Numbered step

        A paragraph
        across two lines.
        """
        let blocks = NotesBlock.parse(md)
        #expect(blocks == [
            .heading("Highlights"),
            .item(marker: "•", text: "First item wrapped line"),
            .item(marker: "1.", text: "Numbered step"),
            .paragraph("A paragraph across two lines."),
        ])
        #expect(String(NotesBlock.inline("Use **bold** and `code`.").characters) == "Use bold and code.")
    }

    @Test func allStringCatalogsHaveCompleteFrenchTranslations() throws {
        let packageRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let catalogs = [
            "Sources/AppShellKit/Resources/Localizable.xcstrings",
            "Sources/AppShellDesign/Resources/Localizable.xcstrings",
            "Sources/AppShellUpdates/Resources/Localizable.xcstrings",
        ]
        for relative in catalogs {
            let url = packageRoot.appendingPathComponent(relative)
            let data = try Data(contentsOf: url)
            let json = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any], "Invalid JSON in \(relative)")
            let strings = try #require(json["strings"] as? [String: [String: Any]], "Missing strings in \(relative)")
            #expect(!strings.isEmpty, "Empty catalog \(relative)")
            for (key, entry) in strings {
                let localizations = entry["localizations"] as? [String: [String: Any]]
                let fr = localizations?["fr"]?["stringUnit"] as? [String: Any]
                let state = fr?["state"] as? String
                let value = fr?["value"] as? String
                #expect(state == "translated", "Missing French state for '\(key)' in \(relative)")
                #expect(!(value ?? "").isEmpty, "Empty French translation for '\(key)' in \(relative)")
            }
        }
    }
}
