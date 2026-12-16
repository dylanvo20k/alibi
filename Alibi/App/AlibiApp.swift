// App/AlibiApp.swift
import SwiftUI

@main
struct AlibiApp: App {
    @State private var environment = AppEnvironment.make()

    var body: some Scene {
        WindowGroup {
            switch environment.gate {
            case .play:
                RootView()
                    .environment(environment.store)
                    .alibiAudio(environment.store)
                    .alibiLiveActivity(environment.store)
            case .requiresIntelligence(let reason):
                RequiresIntelligenceView(reason: reason) {
                    environment = AppEnvironment.make()
                }
            }
        }
    }
}
