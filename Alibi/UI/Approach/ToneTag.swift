// UI/Approach/ToneTag.swift
// Player bubble footer: how the question was heard (SF1) and, for a presentation of another suspect's words,
// who was brought face to face (SF2). Owned by INT.
// UI slot (PLAN-GAME 8.2): the host view calls it and lays out correctly while it is empty. The tone half
// arrives with SF1 (it needs the engine's `Approach`).
import SwiftUI

struct ToneTag: View {
    var message: ChatMessage
    var body: some View {
        FaceToFaceTag(message: message)
    }
}
