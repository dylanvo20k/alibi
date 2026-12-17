// UI/FaceToFace/FaceToFaceTag.swift
// SF2 Face to Face: under a player's presentation of another suspect's words, who was brought face to face.
// Owned by INT; hosted in the player bubble footer through `ToneTag`.
import SwiftUI

struct FaceToFaceTag: View {
    @Environment(GameStore.self) private var store
    var message: ChatMessage

    var body: some View {
        if let host = host, let visitor = FaceToFaceRules.visitor(in: message, host: host, caseFile: store.caseFile) {
            Label("Face to face · \(store.name(of: visitor))", systemImage: "person.2.fill")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .accessibilityLabel("Face to face with \(store.name(of: visitor))")
        }
    }

    /// The suspect whose transcript holds this message.
    private var host: SuspectID? {
        store.state?.transcripts.first { $0.value.contains { $0.id == message.id } }?.key
    }
}
