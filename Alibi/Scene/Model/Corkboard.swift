// Scene/Model/Corkboard.swift
// The deduction corkboard: plain data and geometry. The stage draws it; the UI decides what the cards and
// threads are. Board space is metres on the cork plane (z = 0), origin at the board's centre, +y up.
import Foundation
import simd

/// A card pinned to the board: a piece of evidence or a pinned statement.
struct CorkCard: Hashable, Sendable, Identifiable {
    enum Kind: String, Hashable, Sendable { case evidence, statement }
    var id: UUID
    var kind: Kind
    /// Small caps line at the top ("EXHIBIT", or who said it).
    var label: String
    var title: String
    var body: String
    /// The suspect's coat colour for a statement, brass for evidence.
    var accent: PaletteColor
}

/// Red string between two cards.
struct CorkThread: Hashable, Sendable, Identifiable {
    enum State: String, Hashable, Sendable {
        /// The player's own note: plain red string, no ruling.
        case note
        /// Two statements tied together, waiting for the judge.
        case checking
        /// The engine recorded a contradiction: the string glows.
        case contradiction
        /// The judge found no conflict: the string goes slack and drops.
        case cleared
    }

    var a: UUID
    var b: UUID
    var state: State

    init(_ a: UUID, _ b: UUID, state: State) {
        // Stored in a fixed order so a pair has one identity whichever card was tapped first.
        if a.uuidString <= b.uuidString { (self.a, self.b) = (a, b) } else { (self.a, self.b) = (b, a) }
        self.state = state
    }

    var id: String { Self.key(a, b) }

    static func key(_ a: UUID, _ b: UUID) -> String {
        a.uuidString <= b.uuidString ? "\(a.uuidString)|\(b.uuidString)" : "\(b.uuidString)|\(a.uuidString)"
    }

    func touches(_ card: UUID) -> Bool { a == card || b == card }
}

/// What the stage draws: plain values, copied out of the UI each update.
struct CorkboardSnapshot: Hashable, Sendable {
    var cards: [CorkCard] = []
    /// Board-space centres (metres) for every card in `cards`.
    var positions: [UUID: SIMD2<Float>] = [:]
    /// Back to front.
    var order: [UUID] = []
    var threads: [CorkThread] = []
    /// The card holding the loose end of a string.
    var selected: UUID?
    /// The card under the finger.
    var lifted: UUID?
    var geometry = CorkboardGeometry(aspect: 1, cardCount: 0)
}

/// Board size, card size, slots, picking and string curves. Everything here is pure and tested.
struct CorkboardGeometry: Hashable, Sendable {
    static let boardHeight: Float = 1
    static let baseCard = SIMD2<Float>(0.30, 0.22)
    static let minimumCardScale: Float = 0.5
    /// Fraction of the cork that cards may cover before they shrink.
    static let fill: Float = 0.55
    /// The wooden frame around the cork.
    static let frameWidth: Float = 0.035
    /// The camera looks down a little, so the board reads as a wall and lifted cards show their shadow.
    static let cameraPitchDegrees: Float = 5
    static let fieldOfViewDegrees: Float = 30

    /// Cork size (inside the frame).
    let board: SIMD2<Float>
    let card: SIMD2<Float>

    /// `aspect` is the view's width over height; the cork takes the view's shape so it fills the screen.
    init(aspect: Float, cardCount: Int) {
        let a = min(max(aspect.isFinite ? aspect : 1, 0.4), 2.4)
        let height = Self.boardHeight
        let board = SIMD2<Float>(height * a, height)
        self.board = board
        var card = Self.baseCard
        // A narrow board keeps two columns.
        let widest = board.x * 0.44
        if card.x > widest { card *= widest / card.x }
        // Many cards shrink so they still fit, down to a floor where text stays readable.
        let area = board.x * board.y * Self.fill
        let needed = Float(max(cardCount, 1)) * card.x * card.y
        if needed > area { card *= max(Self.minimumCardScale, (area / needed).squareRoot()) }
        self.card = card
    }

    /// Card scale relative to `baseCard` (the stage draws one card mesh and scales it).
    var cardScale: Float { card.x / Self.baseCard.x }

    var halfBoard: SIMD2<Float> { board / 2 }

    // MARK: Slots

    /// Default resting places for `count` cards: a loose grid, evenly spaced, row by row from the top.
    func slots(count: Int) -> [SIMD2<Float>] {
        guard count > 0 else { return [] }
        let inner = board - card * 0.4
        // The column count that keeps the cells closest to the card's own shape.
        var best = (cols: 1, score: Float.infinity)
        for cols in 1...count {
            let rows = Int((Float(count) / Float(cols)).rounded(.up))
            let cell = SIMD2<Float>(inner.x / Float(cols), inner.y / Float(rows))
            let fits = cell.x >= card.x * 0.98 && cell.y >= card.y * 0.98
            let shape = abs(log((cell.x / cell.y) / (card.x / card.y)))
            let score = (fits ? 0 : 100) + shape
            if score < best.score { best = (cols, score) }
        }
        let cols = best.cols
        let rows = Int((Float(count) / Float(cols)).rounded(.up))
        let cell = SIMD2<Float>(inner.x / Float(cols), inner.y / Float(rows))
        return (0..<count).map { i in
            let col = i % cols, row = i / cols
            let x = -inner.x / 2 + cell.x * (Float(col) + 0.5)
            let y = inner.y / 2 - cell.y * (Float(row) + 0.5)
            return clamp(SIMD2(x, y) + jitter(i) * cell * 0.06)
        }
    }

    /// A small deterministic offset in -1...1 per slot, so the grid looks pinned by hand.
    func jitter(_ index: Int) -> SIMD2<Float> {
        let x = Float((index * 37 + 11) % 9) / 4 - 1
        let y = Float((index * 53 + 5) % 7) / 3 - 1
        return SIMD2(x, y)
    }

    /// Tilt in degrees for a card, from its slot index: -3...3.
    static func tiltDegrees(_ index: Int) -> Float {
        Float((index * 29 + 3) % 7) - 3
    }

    /// Keeps a card's centre where the whole card stays on the cork.
    func clamp(_ p: SIMD2<Float>) -> SIMD2<Float> {
        let limit = simd_max(halfBoard - card / 2, .zero)
        return simd_clamp(p, -limit, limit)
    }

    /// Board space to normalised 0...1 (top-left origin), so a card keeps its place when the board reshapes.
    func normalized(_ p: SIMD2<Float>) -> SIMD2<Float> {
        SIMD2((p.x + halfBoard.x) / board.x, (halfBoard.y - p.y) / board.y)
    }

    func boardPoint(normalized n: SIMD2<Float>) -> SIMD2<Float> {
        clamp(SIMD2(n.x * board.x - halfBoard.x, halfBoard.y - n.y * board.y))
    }

    // MARK: Picking

    /// The top-most card under a board point. `order` is back to front; cards are treated as upright
    /// rectangles (their tilt is a few degrees) grown by `slop` on each side.
    func card(at point: SIMD2<Float>, positions: [UUID: SIMD2<Float>], order: [UUID], slop: Float = 0.01) -> UUID? {
        let half = card / 2 + slop
        for id in order.reversed() {
            guard let c = positions[id] else { continue }
            let d = simd_abs(point - c)
            if d.x <= half.x, d.y <= half.y { return id }
        }
        return nil
    }

    /// Where a card's pin sits: centred near its top edge.
    func pin(of center: SIMD2<Float>) -> SIMD2<Float> {
        center + SIMD2(0, card.y * 0.38)
    }

    // MARK: Camera

    /// Frames the board and its frame straight on, slightly from above.
    func cameraShot(aspect: Float) -> CameraShot {
        let outer = board + 2 * Self.frameWidth
        let box = SceneLayout.Box(center: .zero, size: SIMD3(outer.x * 1.02, outer.y * 1.02, 0.02))
        return ShotPlanner.frame([box], yaw: 0, pitch: ShotPlanner.radians(Self.cameraPitchDegrees),
                                 fov: Self.fieldOfViewDegrees, aspect: aspect, covered: .init(), margin: 0)
    }

    /// The board point under a view point, or nil when the ray misses the cork plane.
    func boardPoint(viewPoint: SIMD2<Float>, viewSize: SIMD2<Float>, shot: CameraShot) -> SIMD2<Float>? {
        guard viewSize.x > 1, viewSize.y > 1 else { return nil }
        let ndc = ShotPlanner.ndc(viewPoint: viewPoint, viewSize: viewSize)
        let ray = ShotPlanner.ray(throughNDC: ndc, shot: shot, aspect: viewSize.x / viewSize.y)
        guard abs(ray.direction.z) > 1e-5 else { return nil }
        let t = -ray.origin.z / ray.direction.z
        guard t > 0 else { return nil }
        let hit = ray.origin + ray.direction * t
        return SIMD2(hit.x, hit.y)
    }

    // MARK: String

    /// Points along a string from pin `a` to pin `b`, sagging by `sag` of its length at the middle and
    /// standing `lift` off the cork so it passes over cards.
    static func threadPoints(from a: SIMD2<Float>, to b: SIMD2<Float>, sag: Float, lift: Float,
                             segments: Int) -> [SIMD3<Float>] {
        let n = max(segments, 1)
        let length = simd_distance(a, b)
        return (0...n).map { i in
            let t = Float(i) / Float(n)
            let p = simd_mix(a, b, SIMD2(repeating: t))
            let drop = 4 * t * (1 - t) * sag * length
            return SIMD3(p.x, p.y - drop, lift)
        }
    }

    /// How much a string in a given state sags.
    static func sag(for state: CorkThread.State) -> Float {
        switch state {
        case .contradiction: 0.015
        case .note, .checking: 0.05
        case .cleared: 0.22
        }
    }
}

/// Touches on the board, already resolved to board space by the stage.
enum CorkboardGesture: Hashable, Sendable {
    case tap(SIMD2<Float>)
    case dragBegan(SIMD2<Float>)
    case dragMoved(SIMD2<Float>)
    case dragEnded
}
