import Foundation

enum CaseRepositoryError: Error, Equatable {
    case notFound(String)
}

/// Loads bundled case JSON. Looks in `Cases/` first, then the bundle root (XcodeGen groups
/// flatten resources into the root).
struct CaseRepository: Sendable {
    private let bundle: Bundle

    init(bundle: Bundle = .main) {
        self.bundle = bundle
    }

    func loadCase(id: String) throws -> CaseFile {
        guard let url = bundle.url(forResource: id, withExtension: "json", subdirectory: "Cases")
            ?? bundle.url(forResource: id, withExtension: "json") else {
            throw CaseRepositoryError.notFound(id)
        }
        return try Self.decode(Data(contentsOf: url))
    }

    func availableCaseIDs() -> [String] {
        let urls = (bundle.urls(forResourcesWithExtension: "json", subdirectory: "Cases") ?? [])
            + (bundle.urls(forResourcesWithExtension: "json", subdirectory: nil) ?? [])
        var ids = Set<String>()
        for url in urls {
            let name = url.deletingPathExtension().lastPathComponent
            guard let data = try? Data(contentsOf: url), let file = try? Self.decode(data), file.id == name else { continue }
            ids.insert(name)
        }
        return ids.sorted()
    }

    static func decode(_ data: Data) throws -> CaseFile {
        try JSONDecoder().decode(CaseFile.self, from: data)
    }
}
