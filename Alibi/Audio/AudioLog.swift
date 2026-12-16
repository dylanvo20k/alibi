// Audio/AudioLog.swift
// One log channel for audio, every line tagged ALIBI_AUDIO so it is easy to filter.
import Foundation
import os

@MainActor
enum AudioLog {
    private static let logger = Logger(subsystem: "com.dylanvo20k.alibi", category: "audio")

    static func info(_ message: String) {
        logger.info("ALIBI_AUDIO \(message, privacy: .public)")
        #if DEBUG
        print("ALIBI_AUDIO \(message)")
        #endif
    }
}
