import SwiftUI

/// A text stand-in for the 3D stage: prints the snapshot and offers one button per tap target, so the
/// whole game can be played and tested before (or without) the RealityKit stage.
struct StageStub: View {
    var caseFile: CaseFile?
    var snapshot: SceneSnapshot
    var coverage: StageCoverage
    var onTap: @MainActor (SceneTarget) -> Void

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text(summary)
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    targets("Rooms", RoomID.halleyLens.map { (SceneTarget.room($0), $0.displayName) })
                    if let caseFile {
                        targets("Figures", caseFile.suspects.map { (SceneTarget.suspect($0.id), $0.name) })
                        targets("Props", caseFile.evidence.map { (SceneTarget.evidence($0.id), label(for: $0)) })
                    }
                    Button("Empty space") { onTap(.background) }
                        .buttonStyle(.bordered)
                }
                .padding()
                .padding(.bottom, CGFloat(coverage.bottom) * proxy.size.height)
            }
        }
        .background(Theme.night)
    }

    private func label(for evidence: Evidence) -> String {
        switch snapshot.evidence[evidence.id] {
        case .collected: "\(evidence.title) (tagged)"
        case .examining: "\(evidence.title) (lifted)"
        default: "\(evidence.title) (glints)"
        }
    }

    private func targets(_ title: String, _ items: [(SceneTarget, String)]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            FileLabel(title)
            FlowRow(items: items, onTap: onTap)
        }
    }

    private var summary: String {
        var lines = ["focus \(snapshot.focus)", "light \(snapshot.lighting)", "lens \(snapshot.prize.rawValue)"]
        if let accused = snapshot.accused { lines.append("accused \(accused.rawValue)") }
        if let culprit = snapshot.culprit { lines.append("culprit \(culprit.rawValue)") }
        if let presented = snapshot.presented {
            lines.append("presented \(presented.evidence?.rawValue ?? "statement") to \(presented.to.rawValue)")
        }
        for (id, v) in snapshot.suspects.sorted(by: { $0.key.rawValue < $1.key.rawValue }) {
            lines.append("\(id.rawValue): \(v.mood.rawValue) \(v.activity.rawValue)"
                         + (v.isSelected ? " selected" : "") + (v.isSubdued ? " subdued" : "")
                         + (v.activity == .talking ? " pulse \(v.talkPulse)" : ""))
        }
        return lines.joined(separator: "\n")
    }
}

private struct FlowRow: View {
    var items: [(SceneTarget, String)]
    var onTap: @MainActor (SceneTarget) -> Void

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 130), spacing: 6)], alignment: .leading, spacing: 6) {
            ForEach(items, id: \.1) { item in
                Button(item.1) { onTap(item.0) }
                    .buttonStyle(.bordered)
                    .font(.footnote)
            }
        }
    }
}
