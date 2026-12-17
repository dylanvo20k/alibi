import Foundation

extension RoomID {
    /// The room's name as the player reads it.
    var displayName: String {
        switch self {
        case .domeRoom: "Dome Room"
        case .archive: "Archive"
        case .reception: "Reception Hall"
        case .giftShop: "Gift Shop"
        case .keyNook: "Key Nook"
        case .eastStairs: "East Stairs"
        default: rawValue
        }
    }
}
