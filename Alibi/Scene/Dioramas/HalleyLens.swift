// Scene/Dioramas/HalleyLens.swift
// The Halley Lens: Pinecrest Observatory. Owned by KIT.
// Today the scene is hand-built by `SceneBuilder.halleyLens`. KIT ports it to a `DioramaSpec` here behind a
// golden test (PLAN-GAME 4.7), then deletes the hand-built builder and the room constants below.
import Foundation

extension DioramaCatalog {
    static func halleyLens() -> DioramaSpec? { nil }
}

/// The observatory's rooms. Transitional: code outside this case's diorama should read rooms from
/// `SceneLayout` (`orderedRooms`, `roomTitles`) instead of naming them.
extension RoomID {
    static let domeRoom = RoomID("domeRoom")
    static let archive = RoomID("archive")
    static let reception = RoomID("reception")
    static let giftShop = RoomID("giftShop")
    static let keyNook = RoomID("keyNook")
    static let eastStairs = RoomID("eastStairs")

    /// The observatory's rooms in the order the hand-built scene lists them.
    static let halleyLens: [RoomID] = [.domeRoom, .archive, .reception, .giftShop, .keyNook, .eastStairs]
}
