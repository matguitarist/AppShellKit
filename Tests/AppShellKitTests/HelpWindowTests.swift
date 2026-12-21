import Testing
@testable import AppShellKit

@Suite("HelpWindow")
struct HelpWindowTests {
    let sample = HelpArticle(
        id: "getting-started",
        title: "Getting Started",
        symbol: "star",
        sections: [
            HelpSectionContent(
                heading: "Setup Assistant",
                paragraphs: ["Point the app at your game folder."],
                bullets: ["Supports Steam and GOG installs."],
                shortcuts: [HelpShortcut("⌘O", "Open Archive")]
            )
        ]
    )

    @Test func emptyQueryMatchesEverything() {
        #expect(sample.matches(""))
        #expect(sample.matches("   "))
    }

    @Test func matchesTitleHeadingParagraphBulletAndShortcut() {
        #expect(sample.matches("started"))
        #expect(sample.matches("assistant"))
        #expect(sample.matches("game folder"))
        #expect(sample.matches("steam"))
        #expect(sample.matches("open archive"))
        #expect(!sample.matches("unrelated-term"))
    }

    @Test func markdownPreservesLiteralPercentAndParsesInlineFormatting() {
        let parsed = HelpWindowView.markdownAttributed("Save **100%** of `%@` files.")
        #expect(parsed != nil)
        #expect(String(parsed!.characters) == "Save 100% of %@ files.")
    }
}
