// AlibiTests/DarkRooms/DarkRoomsAudioTests.swift
// The sound of a lamp being lit (D26): the existing glint cue, once, and never for a room that is still dark.
import Foundation
import Testing
@testable import Alibi

@Suite struct DarkRoomsAudioTests {
    func cues(_ old: AudioFrame, _ change: (inout AudioFrame) -> Void) -> [AudioCue] {
        var new = old
        change(&new)
        return AudioCueMapper.cues(from: old, to: new)
    }

    @Test func aLampLitPlaysTheGlintOnce() {
        let overview = AudioCueMapperTests.investigating()
        // From the overview the tap also moves the camera in: one glint, not two.
        let tapped = cues(overview) {
            $0.focus = .room(.archive); $0.focusedRoom = .archive; $0.undiscoveredInFocusedRoom = true; $0.lampsLit = 1
        }
        #expect(tapped == [.whoosh(.in), .glint])
        // A room with nothing left to find still answers the tap.
        let empty = cues(overview) { $0.focus = .room(.archive); $0.focusedRoom = .archive; $0.lampsLit = 1 }
        #expect(empty == [.whoosh(.in), .glint])
        // Already framed (stepping back from someone standing there): the lamp is the only thing that changed.
        let framed = AudioCueMapperTests.investigating { $0.focus = .room(.keyNook); $0.focusedRoom = .keyNook }
        #expect(cues(framed) { $0.lampsLit = 1; $0.undiscoveredInFocusedRoom = true } == [.glint])
        #expect(cues(framed) { _ in }.isEmpty)
    }

    @MainActor @Test func aDarkRoomNeverGlintsToTheEar() throws {
        let store = try DarkFixture.investigation()
        // Framed and still dark: the key nook holds the key log, but nothing glints there yet.
        store.handleSceneTap(.suspect(DarkFixture.park))
        store.stepBack()
        var frame = AudioFrame(store: store)
        #expect(frame.focusedRoom == .keyNook && !frame.undiscoveredInFocusedRoom && frame.lampsLit == 0)
        let before = frame
        store.handleSceneTap(.room(.keyNook))
        frame = AudioFrame(store: store)
        #expect(frame.undiscoveredInFocusedRoom && frame.lampsLit == 1)
        #expect(AudioCueMapper.cues(from: before, to: frame) == [.glint])
    }
}
