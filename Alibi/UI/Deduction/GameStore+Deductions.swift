import Foundation

/// Feature flag. On by default; launch with `-AlibiFeaturedeductioncraft NO` to turn it off.
enum DeductionCraftFeature {
    static let launchKey = "AlibiFeaturedeductioncraft"

    static var isEnabled: Bool { isEnabled(UserDefaults.standard) }

    static func isEnabled(_ defaults: UserDefaults) -> Bool {
        defaults.object(forKey: launchKey) == nil ? true : defaults.bool(forKey: launchKey)
    }
}

/// Everything deduction crafting keeps per case.
struct DeductionState {
    var book: DeductionBook = .empty
    var phraser: any DeductionPhrasing = AuthoredDeductionPhraser()
    /// Formed deductions, oldest first.
    var crafted: [CraftedDeduction] = []
    /// The result of the last combination, for the craft sheet's feedback line.
    var lastOutcome: CraftOutcome?
    var isPhrasing = false

    init() {}

    init(caseFile: CaseFile, mode: AIMode, enabled: Bool = DeductionCraftFeature.isEnabled,
         catalog: DeductionCatalog = DeductionCatalog()) {
        guard enabled else { return }
        book = catalog.book(for: caseFile.id)
        phraser = DeductionPhrasers.make(for: mode)
    }

    var isAvailable: Bool { !book.deductions.isEmpty }
    var known: Set<String> { Set(crafted.map(\.deduction)) }
}

extension GameStore {
    var deductions: [CraftedDeduction] { deductionState.crafted }
    var deductionsEnabled: Bool { deductionState.isAvailable }
    var deductionTotal: Int { deductionState.book.deductions.count }

    func deduction(id: UUID) -> CraftedDeduction? {
        deductionState.crafted.first { $0.id == id }
    }

    /// Notebook items that can go into a combination: evidence and pinned statements.
    var craftableEntries: [NotebookEntry] {
        notebook.filter(DeductionCrafter.canCombine)
    }

    var canCraft: Bool {
        deductionsEnabled && !deductionState.isPhrasing && state?.verdict == nil && phase == .investigation
    }

    /// Checks the pair against the case's authored deductions. A new deduction is phrased (by the model
    /// when live, else the authored sentence) and added. Returns the engine's outcome.
    @discardableResult
    func craft(_ a: NotebookEntry, _ b: NotebookEntry) async -> CraftOutcome {
        guard canCraft, let caseFile else { return .invalid }
        let crafter = DeductionCrafter(book: deductionState.book)
        let outcome = crafter.combine(a, b, known: deductionState.known)
        deductionState.lastOutcome = outcome
        guard case .formed(let authored, let proofs) = outcome else { return outcome }

        deductionState.isPhrasing = true
        let request = DeductionPhraseRequest(
            authored: authored,
            inputs: [a, b].map { "\(title(for: $0)): \(detail(for: $0))" },
            aboutName: authored.about.map(name(of:)))
        let phrased = await deductionState.phraser.phrase(request)
        deductionState.isPhrasing = false
        // The case may have been restarted while the model was phrasing.
        guard self.caseFile?.id == caseFile.id, state?.verdict == nil,
              !deductionState.known.contains(authored.id)
        else { return outcome }
        deductionState.crafted.append(CraftedDeduction(
            id: UUID(), deduction: authored.id, title: authored.title,
            text: phrased ?? authored.text, inputs: [a.id, b.id], proofs: proofs,
            supports: authored.supports, origin: phrased == nil ? .authored : .model))
        return outcome
    }

    func clearCraftOutcome() {
        deductionState.lastOutcome = nil
    }

    /// Presents the deduction to the selected suspect: its strongest proof, with the deduction as the
    /// detective's remark.
    func present(_ deduction: CraftedDeduction) {
        present(deduction.proofs, title: deduction.title, comment: deduction.text)
    }

    /// The notebook-style citation the accusation carries for a deduction.
    func deductionCitation(id: UUID) -> NotebookEntry? {
        deduction(id: id).map(DeductionRules.citation(for:))
    }

    /// The rules result with cited deductions counted toward their proof groups.
    func deductionRules(for accusation: Accusation, base: RulesResult) -> RulesResult {
        guard let caseFile else { return base }
        let cited = DeductionRules.deductions(in: accusation.cited, held: deductionState.crafted)
        guard !cited.isEmpty else { return base }
        return DeductionRules.augment(base, culprit: accusation.culprit, with: cited, solution: caseFile.solution)
    }
}
