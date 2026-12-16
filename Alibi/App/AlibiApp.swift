// App/AlibiApp.swift
import SwiftUI

@main
struct AlibiApp: App {
    @State private var environment = AppEnvironment.make()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            switch environment.gate {
            case .play:
                RootView()
                    .environment(environment.store)
                    .alibiAudio(environment.store)
            case .requiresIntelligence(let reason):
                // A new reason (say the model arrives but the language is unsupported) starts a fresh gate.
                RequiresIntelligenceView(reason: reason) {
                    environment = AppEnvironment.make()
                }
                .id(reason)
            }
        }
        #if DEBUG
        .onChange(of: scenePhase, initial: true) { _, phase in
            if phase == .active { DebugOrientation.apply() }
        }
        #endif
    }
}
