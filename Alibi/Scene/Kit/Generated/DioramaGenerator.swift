// Scene/Kit/Generated/DioramaGenerator.swift
// Assembles the diorama of a generated case from room modules (PLAN-GAME SF5, layer 2): one wing of at most
// six rooms on a three-column, two-storey grid; figures, items, the prize and its hiding container at the
// modules' anchors; a figure look per suspect drawn from the seed so no two are alike. Pure and deterministic.
import Foundation
import simd

enum DioramaGenerator {
    static let wingID = WingID("main")
    static let columns = 3
    static let widthRange: ClosedRange<Float> = 3.0...4.6
    static let maxWingWidth: Float = 12.6

    /// PLAN-GAME 8.2 signature over the generated case's data.
    static func spec(for generated: GeneratedCase, seed: UInt64, modules: [RoomModule]) -> DioramaSpec {
        var rng = ColdCaseRandom(seed: seed ^ 0xD10_4A3A)
        let rooms = generated.rooms
        let storeys = rooms.count > columns ? 2 : 1
        var widths = (0..<columns).map { _ in rng.float(in: widthRange) }
        let total = widths.reduce(0, +)
        if total > maxWingWidth { widths = widths.map { $0 * maxWingWidth / total } }

        // Grid: the prize room upstairs in the middle when there are two storeys, the rest shuffled around it.
        var cells = (0..<storeys).flatMap { storey in (0..<columns).map { (column: $0, storey: storey) } }
        let prizeCell = storeys == 2 ? (column: 1, storey: 1) : (column: 1, storey: 0)
        cells.removeAll { $0 == prizeCell }
        cells = rng.shuffled(cells)
        var placement: [String: (column: Int, storey: Int)] = [generated.staging.prizeRoom: prizeCell]
        for room in rooms where room.id != generated.staging.prizeRoom {
            if !cells.isEmpty { placement[room.id] = cells.removeFirst() }
        }

        var roomSpecs: [RoomSpec] = []
        var used: [String: RoomModule] = [:]
        for room in rooms {
            guard let cell = placement[room.id],
                  let module = RoomModuleLibrary.module(for: room.id, archetype: room.archetype, in: modules) else { continue }
            used[room.id] = module
            var spec = module.room(id: RoomID(room.id), title: room.title, column: cell.column, storey: cell.storey)
            if room.id == generated.staging.hidingRoom, let hide = module.anchors["hide"] {
                spec.props.append(PropPlacement(
                    parts: PropBuilder.starChartBox(), at: hide, yawDegrees: rng.float(in: -12...12),
                    opening: OpeningSpec(id: generated.staging.hidingContainer, title: generated.staging.hidingTitle,
                                         moving: PropBuilder.starChartLid(), pivot: [0, PropBuilder.starChartBoxSize.y, -PropBuilder.starChartBoxSize.z / 2],
                                         openEulerDegrees: [-100, 0, 0])))
            }
            roomSpecs.append(spec)
        }
        roomSpecs.sort { ($0.storey, $0.column) < ($1.storey, $1.column) }

        let wing = WingSpec(id: wingID, title: generated.caseFile.meta.location, origin: [-widths.reduce(0, +) / 2, 0, 0],
                            columnWidths: widths, storeys: storeys, rooms: roomSpecs)

        // Figures at their room's figure anchors (a second figure in the same room takes "figure2").
        let looks = figureLooks(for: generated, rng: &rng)
        var figureCount: [String: Int] = [:]
        var figures: [FigurePlacement] = []
        for suspect in generated.caseFile.suspects {
            guard let roomID = generated.staging.figureRooms[suspect.id.rawValue], let module = used[roomID],
                  let look = looks[suspect.id] else { continue }
            let n = figureCount[roomID, default: 0]
            figureCount[roomID] = n + 1
            let feet = module.anchors[n == 0 ? "figure" : "figure2"] ?? module.anchors["figure"] ?? .zero
            figures.append(FigurePlacement(look: look, room: RoomID(roomID), feet: feet, yawDegrees: rng.float(in: -20...20)))
        }

        // Items at evidence anchors, in case order, one anchor each.
        var anchorCount: [String: Int] = [:]
        var evidence: [EvidencePlacement] = []
        for item in generated.caseFile.evidence {
            guard let roomID = generated.staging.evidenceRooms[item.id.rawValue], let module = used[roomID] else { continue }
            let anchors = module.evidenceAnchors
            let n = anchorCount[roomID, default: 0]
            anchorCount[roomID] = n + 1
            guard n < anchors.count else { continue }
            let form = generated.staging.evidenceForms[item.id.rawValue].flatMap(EvidenceForm.init(rawValue:)) ?? .memo
            evidence.append(EvidencePlacement(id: item.id, form: form, room: RoomID(roomID), at: anchors[n],
                                              yawDegrees: form == .displayCase ? 0 : rng.float(in: -15...15)))
        }

        let prizeModule = used[generated.staging.prizeRoom]
        let prize = PrizeSpec(name: generated.staging.prizeName, parts: PropBuilder.lens(),
                              homeRoom: RoomID(generated.staging.prizeRoom),
                              home: prizeModule?.anchors["prize"] ?? [0, 1.2, -0.4],
                              hidingRoom: RoomID(generated.staging.hidingRoom), hiddenIn: generated.staging.hidingContainer)

        return DioramaSpec(caseID: generated.caseFile.id, plinthTitle: plinthTitle(generated.caseFile.meta.location),
                           theme: PaletteTheme(rawValue: generated.theme) ?? .observatory, envelope: DioramaEnvelope(),
                           wings: [wing], figures: figures, evidence: evidence, prize: prize,
                           briefingRoom: RoomID(generated.staging.prizeRoom))
    }

    /// The location in capitals, at most 24 characters, cut at a word.
    static func plinthTitle(_ location: String) -> String {
        var title = ""
        for word in location.uppercased().split(separator: " ") {
            let next = title.isEmpty ? String(word) : title + " " + word
            if next.count > 24 { break }
            title = next
        }
        return title.isEmpty ? String(location.uppercased().prefix(24)) : title
    }

    // MARK: Figures

    static let sheHair: [FigureLook.Hair] = [.bun, .bob, .curls, .headscarf]
    static let heHair: [FigureLook.Hair] = [.flatCap, .slick, .bald, .peakedCap]
    static let coats: [PaletteColor] = [.coat1, .coat2, .coat3, .coat4, .coat5, .coat6, .coat7, .coat8]
    static let skins: [PaletteColor] = [.skinLight, .skinMid, .skinDeep]

    /// Distinct build, coat and hair for every suspect; the rest varies freely.
    static func figureLooks(for generated: GeneratedCase, rng: inout ColdCaseRandom) -> [SuspectID: FigureLook] {
        let suspects = generated.caseFile.suspects
        let builds = rng.shuffled(FigureLook.Build.allCases)
        let coatPick = rng.shuffled(coats)
        let accessories = rng.shuffled(FigureLook.Accessory.allCases)
        let habits = rng.shuffled(FigureLook.Habit.allCases)
        let props = rng.shuffled(FigureLook.HandProp.allCases.filter { $0 != .none })
        var usedHair = Set<FigureLook.Hair>()
        var looks: [SuspectID: FigureLook] = [:]
        for (index, suspect) in suspects.enumerated() {
            let isShe = generated.staging.pronouns[suspect.id.rawValue] == LocationTemplate.Pronoun.she.rawValue
            let pool = (isShe ? sheHair : heHair).filter { !usedHair.contains($0) }
            let hair = pool.isEmpty ? FigureLook.Hair.allCases.first { !usedHair.contains($0) } ?? .curls : rng.pick(pool)
            usedHair.insert(hair)
            looks[suspect.id] = FigureLook(
                suspect: suspect.id, build: builds[index % builds.count], heightScale: rng.float(in: 0.92...1.08),
                coat: coatPick[index % coatPick.count], skin: rng.pick(skins), hair: hair,
                accessory: accessories[index % accessories.count],
                handProp: rng.chance(0.5) ? props[index % props.count] : .none, habit: habits[index % habits.count])
        }
        return looks
    }
}
