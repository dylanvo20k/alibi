// Features/LiveActivity/Shared/CaseActivityAttributes.swift
// The ActivityKit type shared by the app (which starts and updates the activity) and the widget
// extension (which draws it).
import ActivityKit
import Foundation

struct CaseActivityAttributes: ActivityAttributes {
    typealias ContentState = CaseActivityState

    /// Fixed for the life of the activity.
    var caseID: String
    var caseTitle: String

    var link: CaseActivityLink { CaseActivityLink(caseID: caseID) }
}
