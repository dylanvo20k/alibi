// Features/IntentsWidgets/App/IntentRouter.swift
// Hands links from App Intents (which run in the app process) to the view that owns the store.
import Foundation
import Observation

@MainActor @Observable
final class IntentRouter {
    static let shared = IntentRouter()

    /// The link waiting to be applied. The bridge clears it once the store has acted on it.
    var pending: AlibiLink?

    func submit(_ link: AlibiLink) {
        pending = link
    }

    func take() -> AlibiLink? {
        defer { pending = nil }
        return pending
    }
}
