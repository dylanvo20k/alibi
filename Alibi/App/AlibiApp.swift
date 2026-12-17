// App/AlibiApp.swift
import SwiftUI
import UIKit

@main
struct AlibiApp: App {
    @UIApplicationDelegateAdaptor(AlibiAppDelegate.self) private var appDelegate
    @State private var environment = AppEnvironment.make()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            Group {
                switch environment.gate {
                case .play:
                    RootView()
                        .environment(environment.store)
                        .alibiAudio(environment.store)
                        .task(id: environment.awaitsModel) { await watchForModel() }
                case .requiresIntelligence(let reason):
                    // A new reason (say the model arrives but the language is unsupported) starts a fresh gate.
                    RequiresIntelligenceView(reason: reason) {
                        environment = AppEnvironment.make()
                    }
                    .id(reason)
                }
            }
            .detectsHinge()
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didReceiveMemoryWarningNotification)) { _ in
                environment.store.handleMemoryWarning()
            }
        }
        .onChange(of: scenePhase, initial: true) { _, phase in
            switch phase {
            case .active:
                environment.store.sceneDidBecomeActive()
                environment.adoptModelIfReady()
                #if DEBUG
                DebugOrientation.apply()
                #endif
            case .inactive, .background:
                environment.store.sceneDidBecomeInactive()
            @unknown default:
                break
            }
        }
    }

    /// Debug only (QA-18): while the scripted suspects stand in for a model that is still loading, check
    /// every few seconds and hand over to the live ones once it is ready.
    private func watchForModel() async {
        guard environment.awaitsModel else { return }
        while !Task.isCancelled {
            if environment.adoptModelIfReady() { return }
            try? await Task.sleep(for: .seconds(10))
        }
    }
}
