import SwiftUI

/// Photo mode laid over the game shell. Reads the case and the figures' current acting from the store.
struct PhotoModeOverlay: View {
    @Environment(GameStore.self) private var store
    @Binding var isOpen: Bool
    var blueprint: SceneBlueprint?

    var body: some View {
        if isOpen, let blueprint {
            PhotoModeView(blueprint: blueprint,
                          startShot: PhotoStageCoordinator.gameShot(layout: blueprint.layout),
                          caseTitle: store.caseFile?.title,
                          subjects: subjects) {
                withAnimation(.snappy) { isOpen = false }
            }
            .transition(.opacity)
        }
    }

    private var subjects: [PhotoSubject] {
        let visuals = store.sceneSnapshot.suspects
        let suspects = store.caseFile?.suspects ?? []
        return suspects.filter { blueprint?.layout.suspects[$0.id] != nil }.map { suspect in
            PhotoSubject(id: suspect.id, name: suspect.name,
                         pose: visuals[suspect.id].map(PhotoPose.nearest(to:)) ?? PhotoPose())
        }
    }
}

/// The toolbar and menu button that opens photo mode.
struct PhotoModeButton: View {
    @Binding var isOpen: Bool

    var body: some View {
        Button {
            withAnimation(.snappy) { isOpen = true }
        } label: {
            Label("Photo Mode", systemImage: "camera.aperture")
        }
    }
}
