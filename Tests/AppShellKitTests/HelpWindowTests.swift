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
                paragraphs: ["Point the app at your **game folder**."],
                bullets: ["Supports `Steam` and GOG installs."],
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

    @Test func sectionsReceiveUniqueStableIDsAndPreParsedMarkdown() {
        let article1 = HelpArticle(
            id: "faq",
            title: "FAQ",
            symbol: "questionmark",
            sections: [
                HelpSectionContent(paragraphs: ["Repeated **text**.", "Repeated **text**."]),
                HelpSectionContent(paragraphs: ["Repeated **text**."], bullets: ["Same", "Same"]),
                HelpSectionContent(id: "custom-id", heading: "Custom", paragraphs: ["Hello"])
            ]
        )
        let article2 = HelpArticle(
            id: "faq",
            title: "FAQ",
            symbol: "questionmark",
            sections: [
                HelpSectionContent(paragraphs: ["Repeated **text**.", "Repeated **text**."]),
                HelpSectionContent(paragraphs: ["Repeated **text**."], bullets: ["Same", "Same"]),
                HelpSectionContent(id: "custom-id", heading: "Custom", paragraphs: ["Hello"])
            ]
        )

        let ids = article1.sections.map(\.id)
        #expect(Set(ids).count == 3)
        #expect(ids[2] == "custom-id")
        #expect(article1 == article2)
        #expect(String(article1.sections[0].parsedParagraphs[0].characters) == "Repeated text.")
        #expect(article1.sections[1].parsedBullets.count == 2)
    }

    @Test func resolvedSelectionStaysSynchronizedWhenSearchFiltersOutCurrentArticle() {
        let other = HelpArticle(id: "shortcuts", title: "Shortcuts", symbol: "command", sections: [])
        let all = [sample, other]
        #expect(HelpWindowView.resolvedSelection(current: "getting-started", filtered: all) == "getting-started")
        #expect(HelpWindowView.resolvedSelection(current: "getting-started", filtered: [other]) == "shortcuts")
        #expect(HelpWindowView.resolvedSelection(current: "getting-started", filtered: []) == nil)
    }

    @MainActor
    @Test func helpNavigationQueuesAndConsumesDeepLinkTopics() {
        let nav = HelpNavigation()
        #expect(nav.requestedTopicID == nil)
        #expect(nav.requestToken == 0)

        nav.select("shortcuts")
        #expect(nav.requestedTopicID == "shortcuts")
        #expect(nav.requestToken == 1)
        #expect(nav.consume() == "shortcuts")
        #expect(nav.requestedTopicID == nil)

        nav.select("shortcuts")
        #expect(nav.requestToken == 2)
        #expect(nav.consume() == "shortcuts")
    }
}
