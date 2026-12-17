// UI/Duo/DeviceFeatures.swift
// The root hook for SF6 and SF7: hears the hinge, plays the launch opening, and keeps voice listening
// tied to the app being in front. `onHingeChange` appears only in `UI/Duo/` (PLAN-GAME 8.14). Owned by DEV.
import SwiftUI

struct DeviceFeatures: ViewModifier {
    @Environment(GameStore.self) private var store
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    #if DEBUG
    @State private var showsVoiceSettings = DeviceDebug.voiceSettingsDemo
    #endif

    func body(content: Content) -> some View {
        let device = store.features.device
        let voice = store.features.voice
        content
            .onHingeChange(isEnabled: !DeviceDebug.pinsHinge) { _, new in
                let reading = HingeReading(new)
                #if DEBUG
                print("ALIBI_DEVICE hinge=\(reading.map { "\($0.status) \(Int($0.degrees))" } ?? "none")")
                #endif
                device.hingeChanged(reading)
            }
            .task {
                #if DEBUG
                DeviceDebug.apply(to: device)
                #endif
                // Voice: only re-reads support and permission (never prompts), and only if the player
                // turned it on in an earlier launch.
                if voice.isEnabled { Task { await voice.refreshAvailability() } }
                await device.playLaunchOpening(reduceMotion: reduceMotion)
                #if DEBUG
                await DeviceDebug.runVoiceDemo(store)
                #endif
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active {
                    if voice.isEnabled { Task { await voice.refreshAvailability() } }
                } else {
                    voice.cancel()
                }
            }
            .onChange(of: store.phase) { _, _ in voice.cancel() }
            #if DEBUG
            .sheet(isPresented: $showsVoiceSettings) {
                NavigationStack {
                    Form { VoiceSettings() }
                        .navigationTitle("Settings")
                        .navigationBarTitleDisplayMode(.inline)
                }
                .environment(store)
                .preferredColorScheme(.dark)
                .tint(Theme.accent)
            }
            #endif
    }
}

extension HingeReading {
    /// Converts the system's hinge context; nil when this window has no hinge (a regular iPhone, or the
    /// Duo's outer display).
    init?(_ context: DeviceHingeContext) {
        guard let hinge = context.hinge else { return nil }
        let status: Status
        switch hinge.status {
        case .closed: status = .closed
        case .partiallyOpen: status = .partiallyOpen
        case .fullyOpen: status = .fullyOpen
        default: return nil
        }
        self.init(status: status, degrees: hinge.angle.degrees)
    }
}

extension View {
    /// Attach once at the root: the hinge, the launch opening, and voice lifecycle.
    func deviceFeatures() -> some View { modifier(DeviceFeatures()) }
}
