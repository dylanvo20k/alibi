// UI/FaceToFace/ConfrontAction.swift
// Notebook row action: bring this statement to another suspect (SF2). Owned by INT.
// UI slot (PLAN-GAME 8.2): the host view calls it inside the row's context menu; it is empty for anything
// that is not a statement.
import SwiftUI

struct ConfrontAction: View {
    @Environment(GameStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var entry: NotebookEntry

    var body: some View {
        let model = store.features.faceToFace
        let hosts = model.hosts(for: entry, in: store)
        if let visitor = FaceToFaceRules.visitor(of: entry), !hosts.isEmpty {
            let busy = model.isBusy(in: store)
            // The suspect being questioned comes first, as a single tap.
            if let selected = store.selectedSuspect, let host = hosts.first(where: { $0.id == selected }) {
                Button { confront(host.id) } label: {
                    Label("Face to Face with \(host.name)", systemImage: "person.2.fill")
                }
                .disabled(busy || !host.canAsk)
            }
            Menu {
                Section("Bring \(store.name(of: visitor)) to…") {
                    ForEach(hosts) { host in
                        Button { confront(host.id) } label: {
                            if host.canAsk {
                                Text(host.name)
                            } else {
                                Text("\(host.name) (no questions left)")
                            }
                        }
                        .disabled(busy || !host.canAsk)
                    }
                }
            } label: {
                Label("Face to Face", systemImage: "person.2")
            }
            .disabled(busy)
        }
    }

    private func confront(_ host: SuspectID) {
        store.features.faceToFace.confront(host, with: entry, in: store, reduceMotion: reduceMotion)
    }
}
