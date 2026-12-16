import SwiftUI

/// The notebook's deductions: what the player has worked out, and the way to connect two clues.
struct DeductionSection: View {
    @Environment(GameStore.self) private var store
    var onPresented: (() -> Void)?

    @State private var crafting = false

    var body: some View {
        Section {
            ForEach(store.deductions) { deduction in
                DeductionCard(deduction: deduction)
                    .contextMenu { presentButton(deduction) }
                    .accessibilityActions { presentButton(deduction) }
            }
            Button {
                store.clearCraftOutcome()
                crafting = true
            } label: {
                Label("Connect Two Clues", systemImage: "point.3.connected.trianglepath.dotted")
            }
            .disabled(!store.canCraft || store.craftableEntries.count < 2)
            // On the button row, not the section: section modifiers repeat on every row.
            .sheet(isPresented: $crafting) {
                DeductionCraftSheet()
            }
            #if DEBUG
            .task { await DeductionDemo.run(store) { crafting = true } }
            #endif
        } header: {
            HStack {
                Text("Deductions")
                Spacer()
                Text("\(store.deductions.count) of \(store.deductionTotal)")
                    .monospacedDigit()
            }
        } footer: {
            if store.craftableEntries.count < 2 {
                Text("Collect evidence and pin statements, then connect two of them to work something out.")
            } else if store.deductions.isEmpty {
                Text("Pick two items that only make sense together. A deduction can be presented and cited.")
            } else if store.selectedSuspect != nil {
                Text("Touch and hold a deduction to present it.")
            }
        }
        .listRowBackground(Theme.cardBackground)
    }

    @ViewBuilder private func presentButton(_ deduction: CraftedDeduction) -> some View {
        if let target = store.suspect(store.selectedSuspect), store.canSendMove {
            Button {
                store.present(deduction)
                onPresented?()
            } label: {
                Label("Present to \(target.name)", systemImage: "hand.raised")
            }
        }
    }
}

/// One deduction: what it concludes, and which part of the case it helps prove.
struct DeductionCard: View {
    var deduction: CraftedDeduction
    var lineLimit: Int? = nil

    var body: some View {
        Label {
            VStack(alignment: .leading, spacing: 4) {
                Text(deduction.title)
                    .font(.subheadline.weight(.semibold))
                Text(deduction.text)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(lineLimit)
                    .fixedSize(horizontal: false, vertical: true)
                if !deduction.supports.isEmpty {
                    Text("Proves " + DeductionCard.groupList(deduction.supports))
                        .font(.caption.monospaced().weight(.semibold))
                        .foregroundStyle(Theme.confirm)
                }
            }
        } icon: {
            Image(systemName: "lightbulb.fill")
                .foregroundStyle(Theme.accent)
        }
        .accessibilityElement(children: .combine)
    }

    static func groupList(_ groups: [ProofGroup.Kind]) -> String {
        let order: [ProofGroup.Kind] = [.motive, .means, .opportunity]
        return ScriptedJudge.list(order.filter(groups.contains).map(\.rawValue))
    }
}
