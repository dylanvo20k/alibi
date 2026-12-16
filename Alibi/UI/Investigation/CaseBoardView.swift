import SwiftUI

/// The sidebar: suspects or notebook, switched by a segmented control.
struct CaseBoardView: View {
    @Environment(GameStore.self) private var store

    var body: some View {
        @Bindable var store = store
        Group {
            switch store.boardTab {
            case .suspects: SuspectListView()
            case .notebook: NotebookView()
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            Picker("Case board", selection: $store.boardTab) {
                Text("Suspects").tag(GameStore.BoardTab.suspects)
                Text("Notebook (\(store.notebook.count))").tag(GameStore.BoardTab.notebook)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal)
            .padding(.vertical, 8)
            .background(.bar)
        }
    }
}
