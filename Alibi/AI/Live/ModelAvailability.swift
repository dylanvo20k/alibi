// AI/Live/ModelAvailability.swift
// Maps the system model's availability to the contract `AIMode` (PLAN section 5, "Model unavailable").
// Checked at runtime only; the simulator can run the live model when the host Mac has Apple Intelligence.
import Foundation
import FoundationModels

struct ModelAvailability: Sendable {
    static func currentMode(forceScripted: Bool) -> AIMode {
        if forceScripted { return .scripted(.forced) }
        let model = SystemLanguageModel.default
        return mode(for: model.availability, localeSupported: model.supportsLocale())
    }

    static func mode(for availability: SystemLanguageModel.Availability, localeSupported: Bool) -> AIMode {
        switch availability {
        case .available:
            return localeSupported ? .live : .scripted(.unsupportedLanguage)
        case .unavailable(let reason):
            switch reason {
            case .deviceNotEligible: return .scripted(.deviceNotEligible)
            case .appleIntelligenceNotEnabled: return .scripted(.intelligenceOff)
            // Spike: a freshly booted simulator reports modelNotReady for ~30 s before becoming available.
            case .modelNotReady: return .scripted(.modelDownloading)
            @unknown default: return .scripted(.modelDownloading)
            }
        }
    }
}
