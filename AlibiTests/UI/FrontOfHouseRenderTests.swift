// AlibiTests/UI/FrontOfHouseRenderTests.swift
// Lays out the front-of-house views off screen at the default size and at AX5, on a 440 pt wide phone and
// the 300 pt outer-display width, with every feature slot empty. With TEST_RUNNER_ALIBI_RENDER_DIR set, the
// images are written there for review.
import Foundation
import SwiftUI
import Testing
@testable import Alibi

@MainActor @Suite struct FrontOfHouseRenderTests {
    static let widths: [CGFloat] = [440, 300]
    static let sizes: [DynamicTypeSize] = [.large, .accessibility5]

    private func render(_ name: String, width: CGFloat, size: DynamicTypeSize, _ view: some View) throws -> CGSize {
        let renderer = ImageRenderer(content: view
            .frame(width: width)
            .background(Theme.panel)
            .environment(\.dynamicTypeSize, size)
            .environment(\.colorScheme, .dark)
            .tint(Theme.accent))
        renderer.scale = 2
        let image = try #require(renderer.uiImage, "\(name) rendered nothing")
        if let directory = ProcessInfo.processInfo.environment["ALIBI_RENDER_DIR"], let data = image.pngData() {
            let file = URL(fileURLWithPath: directory).appendingPathComponent("\(name)-\(Int(width))-\(size).png")
            try data.write(to: file)
        }
        #expect(image.size.width == width)
        return image.size
    }

    private func desk(_ campaign: FakeCampaign) -> FrontDesk { FrontDesk(campaign: campaign) }

    @Test func titleMenuLaysOut() throws {
        let campaign = FakeCampaign(cases: try UIFixtures.campaign())
        campaign.savedCase = SavedCaseSummary(caseID: "halley-lens", title: "The Halley Lens", questionsUsed: 12)
        campaign.progress.record(UIFixtures.result("halley-lens", stars: 2))
        let store = UIFixtures.store()
        for width in Self.widths {
            for size in Self.sizes {
                let view = VStack(spacing: 24) { Wordmark(); TitleMenu() }
                    .padding(20)
                    .environment(desk(campaign))
                    .environment(store)
                let rendered = try render("title", width: width, size: size, view)
                #expect(rendered.height > 200)
            }
        }
    }

    @Test func caseCardsLayOut() throws {
        var progress = ProgressState()
        progress.record(UIFixtures.result("halley-lens", stars: 3, modifiers: [.noTell, .oneShot]))
        let cards = CaseCards.make(cases: try UIFixtures.campaign(), progress: progress, hasSave: { $0 == "kestrel-violin" })
        for width in Self.widths {
            for size in Self.sizes {
                let view = VStack(spacing: 12) {
                    ForEach(cards.prefix(3)) { CaseCardView(card: $0, compact: width < 400) }
                }
                .padding(20)
                _ = try render("cards", width: width, size: size, view)
            }
        }
    }

    @Test func resultsCardLaysOut() async throws {
        let store = UIFixtures.store()
        try await ShellAutoplay.run(store, through: .verdict)
        let campaign = FakeCampaign(cases: try UIFixtures.campaign())
        campaign.lastResult = UIFixtures.result("halley-lens", stars: 2, questions: 18, par: 14, evidence: (4, 5),
                                                hint: .direction, modifiers: [.alone])
        campaign.progress.record(try #require(campaign.lastResult))
        for width in Self.widths {
            for size in Self.sizes {
                let view = VStack(spacing: 20) { ResultsCard(); ConfessionSection(); ResultsActions() }
                    .padding(20)
                    .environment(desk(campaign))
                    .environment(store)
                    .environment(DetectiveMonologue())
                let rendered = try render("results", width: width, size: size, view)
                #expect(rendered.height > 300)
            }
        }
    }

    @Test func wrongCulpritPanelLaysOut() throws {
        let store = UIFixtures.store()
        try store.startCase(id: "halley-lens")
        store.accusationCulprit = SuspectID(rawValue: "park")
        let campaign = FakeCampaign(cases: try UIFixtures.campaign())
        campaign.pendingWrongVerdict = true
        for size in Self.sizes {
            _ = try render("wrong", width: 300, size: size,
                           WrongCulpritPanel(scrolls: false).environment(desk(campaign)).environment(store))
        }
    }

    @Test func coachBannerLaysOut() throws {
        let store = UIFixtures.store()
        try store.startCase(id: "halley-lens")
        store.beginInvestigation()
        store.select(SuspectID(rawValue: "vance"))
        let campaign = FakeCampaign(cases: try UIFixtures.campaign())
        let meta = store.features.meta
        meta.observe(store)
        for size in Self.sizes {
            _ = try render("coach", width: 300, size: size,
                           CoachBanner().padding().environment(desk(campaign)).environment(store))
        }
    }
}
