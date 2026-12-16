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
            case .requiresIntelligence(let reason):
                // A new reason (say the model arrives but the language is unsupported) starts a fresh gate.
                RequiresIntelligenceView(reason: reason) {
                    environment = AppEnvironment.make()
                }
                .id(reason)
            }
        }
    }
}
