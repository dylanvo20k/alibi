import Foundation
import Testing
@testable import Alibi

/// Source-level guarantees from PLAN-GAME 8.14: no audio is written to disk, nothing outside the voice
/// feature can ask for a permission, and only `UI/Duo/` hears the hinge. Reads the source tree next to
/// this file (the simulator can read the host's files).
@Suite("Device and voice surface")
struct DeviceSurfaceTests {
    static func sources(under folder: String, filePath: String = #filePath) -> [(path: String, text: String)] {
        let root = URL(fileURLWithPath: filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Alibi").appendingPathComponent(folder)
        guard let walker = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil) else { return [] }
        return walker.compactMap { $0 as? URL }
            .filter { $0.pathExtension == "swift" }
            .compactMap { url in (try? String(contentsOf: url, encoding: .utf8)).map { (url.path, $0) } }
    }

    /// Code lines only, so a comment that names an API does not count.
    static func code(_ text: String) -> String {
        text.split(separator: "\n").filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
            .joined(separator: "\n")
    }

    @Test func voiceNeverWritesAudio() {
        let voice = Self.sources(under: "Voice") + Self.sources(under: "UI/Voice")
        #expect(voice.count >= 8)
        let writers = ["AVAudioFile(forWriting", "AVAudioRecorder", "forWriting:", ".write(to:", "createFile(",
                       "FileHandle(forWriting", "outputFileURL", "AVAssetWriter"]
        for (path, text) in voice {
            for writer in writers {
                #expect(!Self.code(text).contains(writer), "\(path) uses \(writer)")
            }
        }
    }

    @Test func onlyTheVoiceFeatureAsksForPermissions() {
        let asks = ["requestRecordPermission", "requestAuthorization", "recordPermission"]
        for (path, text) in Self.sources(under: "") where !path.contains("/Alibi/Voice/") {
            for ask in asks {
                #expect(!Self.code(text).contains(ask), "\(path) uses \(ask)")
            }
        }
    }

    @Test func onlyUIDuoHearsTheHinge() {
        for (path, text) in Self.sources(under: "") where !path.contains("/Alibi/UI/Duo/") {
            #expect(!Self.code(text).contains("onHingeChange"), "\(path) uses onHingeChange")
        }
    }

    @Test func nothingAsksAtLaunch() {
        // The launch path (the root hook) only re-reads permission, and only when the player turned the
        // setting on in an earlier launch; `setEnabled` (the only caller of `request`) is reached from
        // the settings toggle and the retry button alone.
        let hook = Self.sources(under: "UI/Duo").first { $0.path.hasSuffix("DeviceFeatures.swift") }
        #expect(hook.map { !Self.code($0.text).contains("setEnabled") } ?? false)
        let callers = Self.sources(under: "").filter { Self.code($0.text).contains("setEnabled(") }.map(\.path)
        #expect(callers.allSatisfy { $0.hasSuffix("VoiceSettings.swift") || $0.hasSuffix("VoiceModel.swift") })
    }
}
