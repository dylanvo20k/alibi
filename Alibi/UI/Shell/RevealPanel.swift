import SwiftUI

/// One line per reveal beat while the camera tells what happened, with a way to skip to the verdict.
struct RevealPanel: View {
    @Environment(GameStore.self) private var store

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            FileLabel("The reveal")
            Text(caption)
                .caseTitleStyle(.title3)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentTransition(.opacity)
                .accessibilityAddTraits(.updatesFrequently)
            Button(action: store.skipReveal) {
                Label("Skip to the Verdict", systemImage: "forward.end")
            }
            .buttonStyle(.bordered)
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Theme.panel)
        .animation(.default, value: store.revealBeat)
    }

    private var caption: String {
        let accused = store.accusationCulprit.map { store.name(of: $0) } ?? "The accused"
        switch store.revealBeat ?? .restored {
        case .accused: return "You named \(accused)."
        case .hidingPlace:
            guard let room = Self.hidingRoom(in: store.sceneLayout) else { return "Hidden away, out of sight…" }
            return "Hidden away in the \(room.displayName(in: store.sceneLayout).lowercased())…"
        case .prizeFound:
            return "\(store.caseFile?.title ?? "The prize"), safe all along."
        case .restored:
            let culprit = store.caseFile.map { store.name(of: $0.solution.culprit) } ?? "the culprit"
            return "Back where it belongs. It was \(culprit)."
        }
    }

    /// The layout's hiding room, else the room whose box holds the hiding place.
    static func hidingRoom(in layout: SceneLayout?) -> RoomID? {
        guard let layout else { return nil }
        if let room = layout.hidingRoom { return room }
        let point = layout.hidingPlace.center
        return layout.orderedRooms.first { room in
            guard let box = layout.rooms[room] else { return false }
            let delta = point - box.center
            return Swift.abs(delta.x) <= box.size.x / 2 && Swift.abs(delta.y) <= box.size.y / 2
                && Swift.abs(delta.z) <= box.size.z / 2
        }
    }
}
