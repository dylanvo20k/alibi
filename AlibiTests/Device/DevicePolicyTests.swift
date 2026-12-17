import Foundation
import Testing
@testable import Alibi

@Suite("Device policy")
struct DevicePolicyTests {
    func half(_ degrees: Double) -> HingeReading { HingeReading(status: .partiallyOpen, degrees: degrees) }

    @Test func withoutAHingeTheHouseOpensOnceAtLaunch() {
        #expect(DevicePolicy.opening(hinge: nil, launchOpened: false) == 0)
        #expect(DevicePolicy.opening(hinge: nil, launchOpened: true) == 1)
    }

    @Test func theHingeDrivesTheOpening() {
        // Folded shut is the outer display: it behaves like any iPhone.
        #expect(DevicePolicy.opening(hinge: HingeReading(status: .closed, degrees: 0), launchOpened: false) == 0)
        #expect(DevicePolicy.opening(hinge: HingeReading(status: .closed, degrees: 0), launchOpened: true) == 1)
        #expect(DevicePolicy.opening(hinge: HingeReading(status: .fullyOpen, degrees: 180), launchOpened: false) == 1)
        #expect(DevicePolicy.opening(hinge: half(10), launchOpened: true) == 0)
        #expect(DevicePolicy.opening(hinge: half(170), launchOpened: false) == 1)
        #expect(DevicePolicy.opening(hinge: half(90), launchOpened: false) == 0.5)
        // Monotonic as the phone unfolds.
        var last: Float = -1
        for degrees in stride(from: 0.0, through: 180, by: 5) {
            let value = DevicePolicy.opening(hinge: half(degrees), launchOpened: false)
            #expect(value >= last)
            #expect((0...1).contains(value))
            last = value
        }
    }

    @Test func openingsAreQuantisedSoJitterDoesNotChurnTheScene() {
        let a = DevicePolicy.opening(hinge: half(91.0), launchOpened: false)
        let b = DevicePolicy.opening(hinge: half(91.2), launchOpened: false)
        #expect(a == b)
        let steps = (a / DevicePolicy.openingStep)
        #expect(abs(steps - steps.rounded()) < 0.0001)
        #expect(DevicePolicy.quantised(1.4) == 1)
        #expect(DevicePolicy.quantised(-0.2) == 0)
    }

    @Test func deskPoseHasHysteresis() {
        #expect(!DevicePolicy.isDeskPose(nil, wasDesk: true))
        #expect(!DevicePolicy.isDeskPose(HingeReading(status: .fullyOpen, degrees: 90), wasDesk: true))
        #expect(DevicePolicy.isDeskPose(half(90), wasDesk: false))
        #expect(!DevicePolicy.isDeskPose(half(30), wasDesk: false))   // not yet in
        #expect(DevicePolicy.isDeskPose(half(30), wasDesk: true))     // stays in
        #expect(!DevicePolicy.isDeskPose(half(20), wasDesk: true))    // leaves
        #expect(!DevicePolicy.isDeskPose(half(160), wasDesk: false))
        #expect(DevicePolicy.isDeskPose(half(160), wasDesk: true))
    }

    @Test func debugHingeArgumentsParse() {
        #expect(DeviceDebug.parseHinge("closed") == HingeReading(status: .closed, degrees: 0))
        #expect(DeviceDebug.parseHinge("open") == HingeReading(status: .fullyOpen, degrees: 180))
        #expect(DeviceDebug.parseHinge("half:95") == half(95))
        #expect(DeviceDebug.parseHinge("half") == nil)
        #expect(DeviceDebug.parseHinge("sideways") == nil)
    }

    @Test func dropRules() {
        let vance = SuspectID(rawValue: "vance"), park = SuspectID(rawValue: "park")
        let entry = UUID()
        let open = DropResolver.Context(isInvestigating: true, isBusy: false, hasVerdict: false,
                                        canQuestion: [vance, park], presentable: [entry])
        #expect(DropResolver.recipient(of: entry, droppedOn: .suspect(vance), context: open) == vance)
        // Anything but a figure does nothing.
        for target: SceneTarget? in [nil, .background, .room(RoomID("dome")), .evidence(EvidenceID(rawValue: "till-log")),
                                     .container("drawer"), .wing(WingID("east"))] {
            #expect(DropResolver.recipient(of: entry, droppedOn: target, context: open) == nil)
        }
        #expect(DropResolver.recipient(of: nil, droppedOn: .suspect(vance), context: open) == nil)
        #expect(DropResolver.recipient(of: UUID(), droppedOn: .suspect(vance), context: open) == nil)
        #expect(DropResolver.recipient(of: entry, droppedOn: .suspect(SuspectID(rawValue: "nobody")), context: open) == nil)
        var context = open
        context.isInvestigating = false
        #expect(DropResolver.recipient(of: entry, droppedOn: .suspect(vance), context: context) == nil)
        context = open
        context.isBusy = true
        #expect(DropResolver.recipient(of: entry, droppedOn: .suspect(vance), context: context) == nil)
        context = open
        context.hasVerdict = true
        #expect(DropResolver.recipient(of: entry, droppedOn: .suspect(vance), context: context) == nil)
        context = open
        context.canQuestion = [park]
        #expect(DropResolver.recipient(of: entry, droppedOn: .suspect(vance), context: context) == nil)
        #expect(DropResolver.recipient(of: entry, droppedOn: .suspect(park), context: context) == park)
    }
}
