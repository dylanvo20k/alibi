import Testing
@testable import Alibi

/// The compact panel sheet's watch (`keptSheet`): what it does when the sheet is not where the shell wants it.
struct PanelSheetWatchTests {
    @Test func nothingToDoWhileTheSheetIsWhereItShouldBe() {
        #expect(PanelSheetWatch(wanted: true, lost: false, shown: true).remedy == nil)
        #expect(PanelSheetWatch(wanted: false, lost: false, shown: false).remedy == nil)
        // On its way out after the shell closed it.
        #expect(PanelSheetWatch(wanted: false, lost: false, shown: true).remedy == nil)
    }

    @Test func aReportedDismissalIsPutBackAfterTheDismissalHasRun() throws {
        // The binding's setter marked it lost: whether or not the view has left the window yet.
        for shown in [true, false] {
            let remedy = try #require(PanelSheetWatch(wanted: true, lost: true, shown: shown).remedy)
            #expect(remedy.lost == false)
            #expect(remedy.after == PanelSheetWatch.restoreDelay)
        }
    }

    @Test func aSilentLossIsNoticedAndTheBindingTakenDownFirst() throws {
        let remedy = try #require(PanelSheetWatch(wanted: true, lost: false, shown: false).remedy)
        #expect(remedy.lost == true)
        #expect(remedy.after == PanelSheetWatch.grace)
    }

    /// Wanted and never shown: the watch alternates between taking the binding down and putting it up, so a
    /// presentation that was refused is tried again for as long as the sheet is wanted.
    @Test func itKeepsTryingUntilTheSheetIsShown() throws {
        var watch = PanelSheetWatch(wanted: true, lost: false, shown: false)
        var waited: Duration = .zero
        var presentations = 0
        for _ in 0..<6 {
            let remedy = try #require(watch.remedy)
            waited += remedy.after
            if watch.lost, !remedy.lost { presentations += 1 }
            watch.lost = remedy.lost
        }
        #expect(presentations == 3)
        // The third try lands, and the watch rests.
        watch.shown = true
        #expect(watch.remedy == nil)
        // One round is short enough to read as "a moment".
        #expect(PanelSheetWatch.grace + PanelSheetWatch.restoreDelay <= .seconds(3))
        #expect(waited == (PanelSheetWatch.grace + PanelSheetWatch.restoreDelay) * 3)
    }

    @Test func aSheetNoLongerWantedIsNotHeldDown() throws {
        let remedy = try #require(PanelSheetWatch(wanted: false, lost: true, shown: false).remedy)
        #expect(remedy.lost == false)
        #expect(remedy.after == .zero)
    }

    @Test func theGraceOutlastsASlowPresentation() {
        // 0.9 s passed between the shell wanting the sheet and its view reaching the window as a case opened.
        #expect(PanelSheetWatch.grace >= .seconds(2))
        #expect(PanelSheetWatch.restoreDelay >= .milliseconds(500))
    }
}
