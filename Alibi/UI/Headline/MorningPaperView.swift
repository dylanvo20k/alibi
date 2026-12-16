import SwiftUI

/// The verdict panel's way into the morning paper: a button that opens the front page in a sheet.
struct MorningPaperButton: View {
    @Environment(GameStore.self) private var store
    @State private var isPresented = false

    var body: some View {
        if HeadlineFeature.isEnabled, store.state?.verdict != nil {
            Button { isPresented = true } label: {
                Label("Read the Morning Paper", systemImage: "newspaper")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .tint(Theme.accent)
            .controlSize(.large)
            .sheet(isPresented: $isPresented) {
                MorningPaperSheet()
            }
            .task {
                if HeadlineFeature.opensOnVerdict() { isPresented = true }
            }
        }
    }
}

/// Writes the front page once per verdict, shows it, and shares it as an image.
struct MorningPaperSheet: View {
    @Environment(GameStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var page: FrontPage?
    @State private var shareImage: Image?

    var body: some View {
        NavigationStack {
            ScrollView {
                if let page {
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
                    if let shareImage, let page {
                        ShareLink(item: shareImage, preview: SharePreview(page.headline, image: shareImage)) {
                            Label("Share", systemImage: "square.and.arrow.up")
                        }
                    }
                }
            }
        }
        .task { await compose() }
    }

    private func compose() async {
        guard page == nil, let caseFile = store.caseFile, let verdict = store.state?.verdict,
              let accused = store.lastAccusation?.culprit else { return }
        let lies = store.lieReveal().filter(\.broken).map {
            HeadlineBrief.BrokenLie(suspect: $0.suspect, speaker: $0.suspectName, told: $0.told, truth: $0.truth)
        }
        let brief = HeadlineBrief(caseFile: caseFile, verdict: verdict, accused: accused,
                                  brokenLies: lies, publishedOn: Self.nextMorning())
        let writer = HeadlineFeature.writer(for: store.mode, caseFile: caseFile)
        let written = await writer.write(brief)
        withAnimation(.easeOut(duration: 0.35)) { page = written }
        shareImage = Self.render(written)
        #if DEBUG
        if HeadlineFeature.opensOnVerdict() { Self.saveForInspection(written) }
        #endif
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
