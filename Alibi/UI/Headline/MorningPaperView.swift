import SwiftUI

/// The verdict panel's way into the morning paper: a button that opens the front page in a sheet. It waits
/// for the evening's replay and then the culprit's confession, so the endings come one at a time.
struct MorningPaperButton: View {
    @Environment(GameStore.self) private var store
    @Environment(ReconstructionDirector.self) private var director: ReconstructionDirector?
    @Environment(MorningPaperPress.self) private var press: MorningPaperPress?
    @State private var isPresented = false

    private var replayHoldsTheStage: Bool {
        director?.holdsTheStage(outcome: store.state?.verdict?.rules.outcome, hasLayout: store.sceneLayout != nil) ?? false
    }

    private var confession: ConfessionModel { store.features.confession }

    var body: some View {
        if HeadlineFeature.isEnabled, let press, store.state?.verdict != nil, !replayHoldsTheStage {
            if confession.holdsTheStage(in: store) {
                // The confession section starts it; starting here too keeps the paper reachable if no host
                // shows the confession.
                if store.isRevealComplete {
                    Color.clear.frame(height: 0)
                        .task(id: ConfessionModel.key(for: store)) { confession.begin(for: store) }
                }
            } else {
                button(press)
            }
        }
    }

    private func button(_ press: MorningPaperPress) -> some View {
        Group {
            Button { isPresented = true } label: {
                Label("Read the Morning Paper", systemImage: "newspaper")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .tint(Theme.accent)
            .controlSize(.large)
            .sheet(isPresented: $isPresented) {
                MorningPaperSheet()
                    .environment(store)
                    .environment(press)
            }
            .task {
                if HeadlineFeature.opensOnVerdict() { isPresented = true }
            }
        }
    }
}

/// Shows the front page for this verdict and shares it as an image. The page is written once per verdict
/// by `MorningPaperPress`; reopening the sheet shows the cached page.
struct MorningPaperSheet: View {
    @Environment(GameStore.self) private var store
    @Environment(MorningPaperPress.self) private var press
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        NavigationStack {
            ScrollView {
                if let page = press.page {
                    BroadsheetView(page: page, columns: typeSize.isAccessibilitySize ? 1 : 2)
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                        .shadow(color: .black.opacity(0.45), radius: 14, y: 6)
                        .padding()
                        .frame(maxWidth: 560)
                        .frame(maxWidth: .infinity)
                        .transition(.opacity.combined(with: .scale(scale: 0.96)))
                } else {
                    VStack(spacing: 14) {
                        ProgressView().tint(Theme.accent)
                        Text("Setting the morning edition…")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 120)
                }
            }
            .background(Theme.night)
            .navigationTitle("Morning Paper")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    if let shareImage = press.shareImage, let page = press.page {
                        ShareLink(item: shareImage, preview: SharePreview(page.headline, image: shareImage)) {
                            Label("Share", systemImage: "square.and.arrow.up")
                        }
                    }
                }
            }
        }
        .onAppear { press.compose(for: store) }
    }

    /// The paper reports the case the morning after it was played.
    static func nextMorning(after now: Date = Date()) -> Date {
        Calendar.current.date(byAdding: .day, value: 1, to: now) ?? now
    }

    #if DEBUG
    /// Debug only: writes the share image to Documents/morning-paper.png so screenshots can check it.
    static func saveForInspection(_ page: FrontPage) {
        let renderer = ImageRenderer(content: BroadsheetView(page: page).frame(width: 390))
        renderer.scale = 2
        guard let cgImage = renderer.cgImage, let data = UIImage(cgImage: cgImage).pngData() else {
            print("MorningPaper: render failed")
            return
        }
        let url = URL.documentsDirectory.appendingPathComponent("morning-paper.png")
        do { try data.write(to: url); print("MorningPaper: wrote \(url.path)") }
        catch { print("MorningPaper: \(error)") }
    }
    #endif

    /// The front page at a fixed phone-column width, rendered at 3x for sharing.
    static func render(_ page: FrontPage) -> Image? {
        let renderer = ImageRenderer(content: BroadsheetView(page: page).frame(width: 390))
        renderer.scale = 3
        guard let cgImage = renderer.cgImage else { return nil }
        return Image(decorative: cgImage, scale: 3)
    }
}
