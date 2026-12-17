import Foundation

extension RoomID {
    /// The room's name as the player reads it: the staged layout's title first, then the observatory's
    /// transitional names, then the raw value spelled out ("conductorCabin" -> "Conductor cabin").
    func displayName(in layout: SceneLayout?) -> String {
        if let title = layout?.roomTitles[self], !title.isEmpty { return title }
        return displayName
    }

    var displayName: String {
        switch self {
        case .domeRoom: "Dome Room"
        case .archive: "Archive"
        case .reception: "Reception Hall"
        case .giftShop: "Gift Shop"
        case .keyNook: "Key Nook"
        case .eastStairs: "East Stairs"
        default: Self.spelled(rawValue)
        }
    }

    /// "conductorCabin" -> "Conductor cabin".
    static func spelled(_ raw: String) -> String {
        var words: [String] = []
        var current = ""
        for character in raw {
            if character.isUppercase, !current.isEmpty {
                words.append(current)
                current = ""
            }
            current.append(character)
        }
        if !current.isEmpty { words.append(current) }
        let sentence = words.map { $0.lowercased() }.joined(separator: " ")
        return sentence.prefix(1).uppercased() + sentence.dropFirst()
    }
}

extension WingID {
    func displayName(in layout: SceneLayout?) -> String {
        if let title = layout?.wingTitles[self], !title.isEmpty { return title }
        return RoomID.spelled(rawValue)
    }
}
