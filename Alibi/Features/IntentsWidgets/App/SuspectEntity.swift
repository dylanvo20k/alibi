// Features/IntentsWidgets/App/SuspectEntity.swift
// Suspects as App Intents entities, so Siri and Shortcuts can say "Ask Theo ...". Read from the
// bundled case: names and roles are on the public briefing, nothing secret is exposed.
import AppIntents
import Foundation

struct SuspectEntity: AppEntity {
    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Suspect")
    static let defaultQuery = SuspectQuery()

    var id: String
    var name: String
    var role: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)", subtitle: "\(role)",
                              image: .init(systemName: "person.crop.circle"),
                              synonyms: SuspectDirectory.nicknames(for: name).map { "\($0)" })
    }
}

struct SuspectQuery: EntityStringQuery, EnumerableEntityQuery {
    func entities(for identifiers: [SuspectEntity.ID]) async throws -> [SuspectEntity] {
        SuspectDirectory.all().filter { identifiers.contains($0.id) }
    }

    func entities(matching string: String) async throws -> [SuspectEntity] {
        SuspectDirectory.matching(string)
    }

    func allEntities() async throws -> [SuspectEntity] {
        SuspectDirectory.all()
    }

    func suggestedEntities() async throws -> [SuspectEntity] {
        SuspectDirectory.all()
    }
}

/// Suspect lookup over the bundled case. Name matching is pure and tested.
enum SuspectDirectory {
    static func all(caseID: String = IntentsWidgetsFeature.defaultCaseID,
                    repository: CaseRepository = CaseRepository()) -> [SuspectEntity] {
        guard let caseFile = try? repository.loadCase(id: caseID) else { return [] }
        return caseFile.suspects.map { SuspectEntity(id: $0.id.rawValue, name: $0.name, role: $0.role) }
    }

    static func matching(_ text: String) -> [SuspectEntity] {
        let all = all()
        return all.filter { matches($0.name, id: $0.id, query: text) }
    }

    /// "Theo", "Park", "Theo Park", "the caretaker" style queries: every query word must hit a
    /// name word or the id. Case and punctuation are ignored.
    static func matches(_ name: String, id: String, query: String) -> Bool {
        let filler: Set<String> = ["the", "a", "mr", "mrs", "ms", "dr", "doctor"]
        let words = normalized(query).filter { !filler.contains($0) }
        guard !words.isEmpty else { return false }
        let targets = Set(normalized(name) + [id.lowercased()])
        return words.allSatisfy { word in targets.contains(word) }
    }

    /// First and last names, so Siri hears "Theo" or "Park" as Theo Park.
    static func nicknames(for name: String) -> [String] {
        let short = CaseBoardBuilder.shortName(name)
        let last = name.split(separator: " ").last.map(String.init) ?? name
        return Array(Set([short, last])).sorted()
    }

    private static func normalized(_ text: String) -> [String] {
        text.lowercased()
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
    }
}
