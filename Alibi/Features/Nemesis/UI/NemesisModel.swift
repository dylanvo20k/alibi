// Features/Nemesis/UI/NemesisModel.swift
// The app-side owner of the detective profile: records each closed case, asks the writer for callback lines,
// and keeps the written lines so the views can show them. Reads the game only through `GameStore`'s public state.
import Foundation
import Observation

@MainActor @Observable
final class NemesisModel {
    // MARK: Flags

    /// `-AlibiFeaturenemesis NO` turns the feature off. On by default.
    nonisolated static let featureArgument = "-AlibiFeaturenemesis"
    /// `-AlibiNemesisReset YES` forgets every past case at launch.
    nonisolated static let resetArgument = "-AlibiNemesisReset"
    /// Debug only: `-AlibiNemesisSeed YES` replaces the profile with two sample past cases, so the
    /// callbacks can be seen on the first launch.
    nonisolated static let seedArgument = "-AlibiNemesisSeed"
    /// Debug only: `-AlibiNemesisGallery YES` opens a sheet with every callback surface, for screenshots.
    nonisolated static let galleryArgument = "-AlibiNemesisGallery"

    nonisolated static func isEnabled(_ arguments: [String] = ProcessInfo.processInfo.arguments) -> Bool {
        flag(featureArgument, in: arguments) ?? true
    }

    /// The value after `name`: true for yes/true/1, false for no/false/0, true when it is the last argument.
    nonisolated static func flag(_ name: String, in arguments: [String]) -> Bool? {
        guard let index = arguments.lastIndex(of: name) else { return nil }
        let next = arguments.index(after: index)
        guard next < arguments.endIndex else { return true }
        switch arguments[next].lowercased() {
        case "yes", "true", "1": return true
        case "no", "false", "0": return false
        default: return true
        }
    }

    // MARK: State

    private(set) var profile: DetectiveProfile
    /// Lines written so far, by request ID.
    private(set) var lines: [String: CallbackLine] = [:]
    /// The record made for the case on screen, once its verdict is in.
    private(set) var currentRecordID: UUID?

    private let storage: any ProfileStorage
    private let writer: any CallbackWriting
    private var inFlight: Set<String> = []
    private var recordedThisGame = false

    init(storage: any ProfileStorage, writer: any CallbackWriting) {
        self.storage = storage
        self.writer = writer
        self.profile = storage.load()
    }

    /// The model for the running app: file storage, the live writer when the model is in use.
    static func make(for mode: AIMode, arguments: [String] = ProcessInfo.processInfo.arguments) -> NemesisModel {
        let storage = FileProfileStorage.standard()
        if flag(resetArgument, in: arguments) == true { storage.reset() }
        let writer: any CallbackWriting = switch mode {
        case .live: LiveCallbackWriter.system()
        case .scripted: ScriptedCallbackWriter()
        }
        let model = NemesisModel(storage: storage, writer: writer)
        #if DEBUG
        if flag(seedArgument, in: arguments) == true, let caseFile = try? CaseRepository().loadCase(id: "halley-lens") {
            model.replaceProfile(NemesisSamples.profile(for: caseFile))
        }
        #endif
        return model
    }

    // MARK: Recording

    var currentRecord: CaseRecord? {
        guard let currentRecordID else { return nil }
        return profile.records.first { $0.id == currentRecordID }
    }

    /// Called whenever the game's verdict changes. Records the case once per verdict.
    func observeVerdict(caseFile: CaseFile?, state: GameState?, accusation: Accusation?) {
        guard let caseFile, let state, let verdict = state.verdict, let accusation else {
            recordedThisGame = false
            currentRecordID = nil
            return
        }
        guard !recordedThisGame else { return }
        recordedThisGame = true
        let record = CaseRecordBuilder.record(caseFile: caseFile, state: state, accusation: accusation, verdict: verdict)
        profile.append(record)
        currentRecordID = record.id
        storage.save(profile)
        for request in CallbackPlanner.epilogue(for: record, profile: profile) { requestLine(request) }
    }

    func replaceProfile(_ profile: DetectiveProfile) {
        self.profile = profile
        lines = [:]
        currentRecordID = nil
        storage.save(profile)
    }

    func forgetEverything() {
        storage.reset()
        replaceProfile(DetectiveProfile())
    }

    // MARK: Lines

    func prewarm() {
        let writer = self.writer
        Task { await writer.prewarm() }
    }

    /// The written line for a request, or nil while it is being written. Lines stored with a record
    /// are returned straight away.
    func line(for request: CallbackRequest) -> CallbackLine? {
        if let line = lines[request.id] { return line }
        if let stored = storedEpilogue(for: request) { return CallbackLine(text: stored, isModelWritten: false) }
        return nil
    }

    /// Starts writing a line unless it is written, stored or already being written.
    func requestLine(_ request: CallbackRequest, extraNames: [String] = []) {
        guard lines[request.id] == nil, storedEpilogue(for: request) == nil, !inFlight.contains(request.id) else { return }
        inFlight.insert(request.id)
        let writer = self.writer
        let names = knownNames + extraNames
        Task { [weak self] in
            let line = await writer.write(request, knownNames: names)
            guard let self else { return }
            self.inFlight.remove(request.id)
            self.lines[request.id] = line
            self.storeEpilogue(line, for: request)
        }
    }

    /// Every character name the profile knows, for the guard.
    var knownNames: [String] {
        var names = NemesisCast.all.map(\.name)
        for record in profile.records {
            for suspect in record.suspects where !names.contains(suspect.name) { names.append(suspect.name) }
        }
        return names
    }

    // MARK: Epilogue storage

    private func recordID(for request: CallbackRequest) -> UUID? {
        guard request.slot == .rival || request.slot == .fixer,
              let uuid = request.id.split(separator: "-", maxSplits: 1).last.map(String.init)
        else { return nil }
        return UUID(uuidString: uuid)
    }

    private func storedEpilogue(for request: CallbackRequest) -> String? {
        guard let id = recordID(for: request) else { return nil }
        return profile.records.first { $0.id == id }?.epilogue[request.slot.rawValue]
    }

    private func storeEpilogue(_ line: CallbackLine, for request: CallbackRequest) {
        guard let id = recordID(for: request) else { return }
        profile.setEpilogue(line.text, slot: request.slot.rawValue, for: id)
        storage.save(profile)
    }
}
