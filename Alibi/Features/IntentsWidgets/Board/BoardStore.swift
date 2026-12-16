// Features/IntentsWidgets/Board/BoardStore.swift
// Where the app leaves the case board for the widget: JSON in the shared app group defaults.
import Foundation

struct BoardStore: @unchecked Sendable {
    static let appGroup = "group.com.dylanvo20k.alibi"
    static let key = "caseBoard.v1"

    private let defaults: UserDefaults

    init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    /// The shared app group store, or standard defaults when the group is not available
    /// (unsigned builds); the widget then shows its placeholder board.
    static var shared: BoardStore {
        BoardStore(defaults: UserDefaults(suiteName: appGroup) ?? .standard)
    }

    func load() -> CaseBoardSnapshot? {
        guard let data = defaults.data(forKey: Self.key) else { return nil }
        return try? JSONDecoder().decode(CaseBoardSnapshot.self, from: data)
    }

    /// Returns true when the stored board changed.
    @discardableResult
    func save(_ snapshot: CaseBoardSnapshot) -> Bool {
        if let current = load(), current.isSameBoard(as: snapshot) { return false }
        guard let data = try? JSONEncoder().encode(snapshot) else { return false }
        defaults.set(data, forKey: Self.key)
        return true
    }
}

extension CaseBoardSnapshot {
    /// Equal apart from the timestamp: saving such a board would only wake the widget for nothing.
    func isSameBoard(as other: CaseBoardSnapshot) -> Bool {
        var a = self, b = other
        a.updatedAt = .distantPast
        b.updatedAt = .distantPast
        return a == b
    }
}
