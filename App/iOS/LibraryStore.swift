import Foundation
import SwiftUI

@MainActor
final class LibraryStore: ObservableObject {
    @Published private(set) var notes: [Note] = []
    @Published private(set) var isLoading = false
    @Published private(set) var isReady = false
    @Published private(set) var loadError: String?
    @Published private(set) var importError: String?
    @Published private(set) var isImporting = false
    @Published private(set) var notesRevision = 0
    @Published private(set) var searchResults: [Note] = []
    @Published private(set) var searchError: String?
    @Published private(set) var isSearching = false
    @Published private(set) var completedQuery: String?
    @Published private(set) var completedSearchRevision = -1
    private var searchGeneration = 0
    @Published private(set) var recoveredRecordings: [AudioDraft] = []
    private var isRecoveringAudio = false
    /// Drafts the inline recorder is still capturing; recovery must leave them alone.
    var activeRecordingIDs: Set<UUID> = []
    /// The one phone recorder. Lives as long as the library so anything outside the recording
    /// panel (e.g. a future Live Activity or intent) can read `phase`/`elapsed` and call `save()`.
    private(set) lazy var recorder = RecordingController(store: self)
    /// The recording currently being transcribed automatically, if any.
    @Published private(set) var autoTranscribingAssetID: UUID?
    private var autoTranscriptionWake: Task<Void, Never>?
    private var autoTranscriptionPassRunning = false
    private var autoTranscriptionRerun = false
    private var autoTranscriptionDelay: TimeInterval = 60
    var audioVault: AudioVault? { repository?.audioVault }
    @Published private(set) var areaCatalog = AreaCatalog()
    @Published private(set) var areasReady = false
    @Published private(set) var areasError: String?
    @Published private(set) var areasBusy = false
    private var detailDrafts: [UUID: NoteDetailDraft] = [:]
    private var repository: NoteRepository?
    private var transcriptionService: TranscriptionService?
    private var transcriptionUsesFixture = false
    var showsTranscriptionFixture: Bool { transcriptionUsesFixture }
    private var shareImportEnabled = true
    private var shareTestSession: UUID?
    private let storeURL: URL?
    var preferenceScope: String { storeURL?.deletingLastPathComponent().lastPathComponent ?? "library" }
    private let beforeCommit: (@Sendable () throws -> Void)?
    private var failFirstLoad = false
    private var failFirstSearch = false

    #if DEBUG
    /// Unit tests: an isolated library in a temporary folder, with no share import.
    /// Test hook: stop after the note is committed, before its recovery files are cleaned up.
    var skipAcknowledgeForTesting = false

    init(testStoreURL: URL, failFirstSave: Bool = false, transcriptFixture: Bool = false) {
        storeURL = testStoreURL
        transcriptionUsesFixture = transcriptFixture
        let failure = FailOnce()
        beforeCommit = failFirstSave ? { @Sendable in try failure.check() } : nil
        shareImportEnabled = false
    }
    #endif

    init() {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        // UI tests get an isolated store. Never reset or erase the user's library.
        if let flag = arguments.firstIndex(of: "--ui-test-store"),
           arguments.indices.contains(flag + 1), let id = UUID(uuidString: arguments[flag + 1]) {
            storeURL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
                .appendingPathComponent("MyBrainUITests", isDirectory: true)
                .appendingPathComponent(id.uuidString, isDirectory: true)
                .appendingPathComponent("Library.sqlite")
            shareImportEnabled = arguments.contains("--ui-test-import-shares")
            if shareImportEnabled {
                shareTestSession = id
                let defaults = UserDefaults(suiteName: SharedCaptureLocation.groupID)
                defaults?.set(id.uuidString, forKey: "shareUITestSession")
                defaults?.set(Date().addingTimeInterval(600), forKey: "shareUITestExpires")
                defaults?.synchronize()
            }
            let failure = FailOnce()
            if arguments.contains("--fail-first-save") {
                beforeCommit = { @Sendable in try failure.check() }
            } else {
                beforeCommit = nil
            }
            transcriptionUsesFixture = storeURL != nil && arguments.contains("--transcript-test-fixture")
            if let flag = arguments.firstIndex(of: "--auto-transcribe-delay"), arguments.indices.contains(flag + 1),
               let seconds = TimeInterval(arguments[flag + 1]) {
                autoTranscriptionDelay = seconds
            }
            failFirstLoad = arguments.contains("--fail-first-load")
            failFirstSearch = arguments.contains("--fail-first-search")
        } else {
            storeURL = nil
            beforeCommit = nil
            let defaults = UserDefaults(suiteName: SharedCaptureLocation.groupID)
            defaults?.removeObject(forKey: "shareUITestSession")
            defaults?.removeObject(forKey: "shareUITestExpires")
            defaults?.synchronize()
        }
        #else
        storeURL = nil
        beforeCommit = nil
        #endif
    }

    func load() async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            if failFirstLoad {
                failFirstLoad = false
                throw NoteStoreError.storeUnavailable
            }
            if repository == nil {
                let url = try storeURL ?? NoteRepository.defaultStoreURL()
                repository = try await NoteRepository.open(at: url, beforeCommit: beforeCommit)
            }
            guard let repository else { throw NoteStoreError.storeUnavailable }
            notes = try await repository.notes()
            if transcriptionService == nil {
                await prepareTranscription(repository)
            }
            loadError = nil
            isReady = true
            notesRevision += 1
            await loadAreas()
            await importShares()
            await recoverRecordings()
            scheduleAutomaticTranscription(after: 1)
        } catch {
            loadError = (error as? NoteStoreError ?? .storeUnavailable).localizedDescription
            isReady = false
        }
    }

    func loadAreas() async {
        guard let repository, !areasReady, !areasBusy else { return }
        areasBusy = true
        defer { areasBusy = false }
        let preference = UserDefaults.standard.object(forKey: AreaPreference.storageKey(scope: preferenceScope))
        // A value of the wrong type is unreadable, distinct from a missing preference.
        let legacy = preference.map { $0 as? Data ?? Data() }
        do {
            areaCatalog = try await repository.areaPersistence.load(legacy: legacy)
            areasReady = true
            areasError = nil
        } catch {
            areasError = error.localizedDescription
        }
    }

    func saveArea(_ area: AreaPreference) async throws {
        try await changeAreas { try await $0.save(area) }
    }

    func deleteArea(_ id: String) async throws {
        try await changeAreas { try await $0.delete(id: id) }
    }

    func assignAreas(_ ids: Set<String>, to noteID: UUID) async throws {
        try await changeAreas { try await $0.assign(noteID: noteID, areaIDs: ids) }
    }

    private func changeAreas(_ change: (AreaPersistence) async throws -> AreaCatalog) async throws {
        guard areasReady, !areasBusy, let repository else { throw AreaStoreError.unavailable }
        areasBusy = true
        defer { areasBusy = false }
        areaCatalog = try await change(repository.areaPersistence)
    }

    private func prepareTranscription(_ repository: NoteRepository) async {
        do {
            _ = try await repository.transcriptPersistence.recoverInterrupted()
            let engine: any TranscriptionEngine
            #if DEBUG
            engine = transcriptionUsesFixture ? UITestTranscriptionEngine() : AppleTranscriptionEngine()
            #else
            engine = AppleTranscriptionEngine()
            #endif
            transcriptionService = TranscriptionService(
                engine: engine, persistence: repository.transcriptPersistence, vault: repository.audioVault
            )
        } catch {
            // A failed transcript recovery should leave the library and playback usable.
        }
    }

    func transcriptionAvailability() async throws -> TranscriptionAvailability {
        guard let transcriptionService else { throw NoteStoreError.storeUnavailable }
        return await transcriptionService.availability()
    }

    func installTranscriptionModel() async throws -> TranscriptionAvailability {
        guard let transcriptionService else { throw NoteStoreError.storeUnavailable }
        return try await transcriptionService.installModel()
    }

    func transcripts(noteID: UUID) async throws -> [Transcript] {
        guard let repository else { throw NoteStoreError.storeUnavailable }
        return try await repository.transcriptPersistence.transcripts(noteID: noteID)
    }

    func transcribe(_ asset: AudioAsset) async throws -> Transcript {
        guard let transcriptionService else { throw NoteStoreError.storeUnavailable }
        let transcript = try await transcriptionService.run(asset: asset)
        notesRevision += 1
        return transcript
    }

    // MARK: Automatic transcription

    /// Asks for an automatic transcription pass after `seconds`. A pass already transcribing is never
    /// cancelled by a new request; it simply looks again when it finishes.
    /// The delay of the most recent request, for tests.
    private(set) var lastAutomaticTranscriptionRequest: TimeInterval?

    func scheduleAutomaticTranscription(after seconds: TimeInterval) {
        lastAutomaticTranscriptionRequest = seconds
        if autoTranscriptionPassRunning { autoTranscriptionRerun = true; return }
        autoTranscriptionWake?.cancel()
        autoTranscriptionWake = Task { [weak self] in
            try? await Task.sleep(for: .seconds(max(0.5, seconds)))
            guard !Task.isCancelled else { return }
            await self?.runAutomaticTranscription()
        }
    }

    /// Transcribes, on this iPhone, every voice note that is at least a minute old and has no transcript,
    /// including recordings saved before automatic transcription existed. One note at a time.
    /// Runs only while Jot is open and not recording, never downloads a speech model, and never changes
    /// the note's own text: the transcript is stored alongside the note, as with manual transcription.
    /// A failed or cancelled attempt (for example on leaving the app) is tried again next time Jot is
    /// opened; a recording with no speech is not retried.
    func runAutomaticTranscription() async {
        guard isReady, !autoTranscriptionPassRunning, let repository, let transcriptionService else { return }
        guard UIApplication.shared.applicationState == .active, activeRecordingIDs.isEmpty else { return }
        guard case .ready = await transcriptionService.availability() else { return }
        autoTranscriptionPassRunning = true
        autoTranscriptionRerun = false
        var nextDue: Date?
        // Every voice note without a transcript, older ones included, newest recording first.
        for note in notes.sorted(by: { $0.createdAt > $1.createdAt }) {
            guard let asset = note.audio else { continue }
            let due = note.createdAt.addingTimeInterval(autoTranscriptionDelay)
            if due > .now, !transcribeSoon.contains(note.id) { nextDue = min(nextDue ?? due, due); continue }
            guard let existing = try? await repository.transcriptPersistence.transcripts(noteID: note.id) else { continue }
            let finished = existing.contains { $0.hasSavedText || $0.status == .running || $0.status == .pending
                || $0.failure == .noSpeech || $0.failure == .tooLong || $0.failure == .sourceChanged }
            if finished { continue }
            // Yield to the person: stop if they start recording or leave the app.
            guard UIApplication.shared.applicationState == .active, activeRecordingIDs.isEmpty else { break }
            autoTranscribingAssetID = asset.id
            do {
                _ = try await transcriptionService.run(asset: asset)
                transcribeSoon.remove(note.id)
                notesRevision += 1
            } catch {
                notesRevision += 1 // Let an open note show the attempt; it is retried next time.
                if (error as? TranscriptionFailure) == .busy || (error as? TranscriptionFailure) == .cancelled {
                    autoTranscribingAssetID = nil
                    break
                }
            }
            autoTranscribingAssetID = nil
        }
        autoTranscriptionPassRunning = false
        if autoTranscriptionRerun {
            scheduleAutomaticTranscription(after: 1)
        } else if let nextDue {
            scheduleAutomaticTranscription(after: nextDue.timeIntervalSinceNow + 0.5)
        }
    }

    /// Called when recording starts: an automatic pass in progress is cancelled (and retried on a
    /// later pass); a transcription the person started is left alone.
    func yieldAutomaticTranscription() async {
        guard autoTranscribingAssetID != nil else { return }
        await transcriptionService?.cancel()
    }

    func cancelTranscription() async {
        await transcriptionService?.cancel()
    }

    func importShares() async {
        guard shareImportEnabled, isReady, !isImporting, let repository else { return }
        isImporting = true
        defer { isImporting = false }
        do {
            let inbox = CaptureInbox(directory: try SharedCaptureLocation.directory(testSession: shareTestSession))
            let names = try await inbox.names()
            var failures: [String] = []
            for name in names {
                do {
                    let capture = try await inbox.read(name: name)
                    _ = try await repository.importCapture(capture)
                    try await inbox.acknowledge(name: name, digest: capture.digest)
                } catch {
                    failures.append((error as? LocalizedError)?.errorDescription ?? "A shared item could not be imported.")
                }
            }
            notes = try await repository.notes()
            if !names.isEmpty { notesRevision += 1 }
            importError = failures.first.map { "Shared items are still waiting. " + $0 }
        } catch {
            if (error as? CaptureError) == .inboxUnavailable {
                importError = "Shared captures could not be opened. Your existing local notes are still available. Check sharing setup and retry."
            } else {
                importError = (error as? CaptureError ?? .invalidData).localizedDescription
            }
        }
    }

    func search(_ query: String) async {
        searchGeneration += 1
        let generation = searchGeneration
        let revision = notesRevision
        guard isReady, let repository else { return }
        isSearching = true
        searchError = nil
        defer {
            if generation == searchGeneration { isSearching = false }
        }
        do {
            let parsed = try NoteSearchQuery(query)
            if failFirstSearch && !parsed.terms.isEmpty {
                failFirstSearch = false
                throw NoteSearchError.unavailable
            }
            let results: [Note]
            if parsed.terms.isEmpty { results = notes }
            else { results = try await repository.notes(matching: query) }
            guard generation == searchGeneration, revision == notesRevision, !Task.isCancelled else { return }
            searchResults = results
            completedQuery = query
            completedSearchRevision = revision
        } catch {
            guard generation == searchGeneration, revision == notesRevision, !Task.isCancelled else { return }
            searchResults = []
            completedQuery = query
            completedSearchRevision = revision
            searchError = (error as? LocalizedError)?.errorDescription ?? "Search could not be completed. Your notes are still saved. Try again."
        }
    }

    /// Cards for messages that need attention (recovered recordings, kept parts, review).
    @Published private(set) var notices: [JotNotice] = []

    func dismissNotice(_ id: String) { notices.removeAll { $0.id == id } }

    private func post(_ notice: JotNotice) {
        notices.removeAll { $0.id == notice.id }
        notices.append(notice)
    }

    /// One "needs review" card for whatever is still waiting, kept in step with the list.
    private func refreshReviewNotice() {
        notices.removeAll { $0.id.hasPrefix("review-") }
        guard let first = recoveredRecordings.first else { return }
        let count = recoveredRecordings.count
        post(JotNotice(id: "review-\(first.id.uuidString)", title: "Recording needs review",
                       message: count == 1 ? "Jot found a recording it couldn’t save by itself. Its audio is kept."
                                           : "Jot found \(count) recordings it couldn’t save by themselves. Their audio is kept.",
                       actionTitle: "Review recording", action: .reviewRecording(first.id)))
    }

    /// Kept parts each card reports; recorded as reported only once that card has been on screen.
    private var keptPartsShownBy: [String: [String]] = [:]
    /// Recovered notes to transcribe on the next automatic pass without the usual one-minute wait.
    private var transcribeSoon: Set<UUID> = []

    /// Called by the card when it actually appears on screen.
    func noticeDidAppear(_ id: String) {
        guard let names = keptPartsShownBy.removeValue(forKey: id), let vault = audioVault else { return }
        Task { try? await vault.markKeptPartsReported(names) }
    }

    /// The app-written line on a recovered recording's new note. Short, and only what is known:
    /// the cut-off wording only when the recording was still going when Jot ended, and "Recovered
    /// 0:06 of" when part of it could not be read.
    static func recoveryLine(_ asset: AudioAsset, cutOff: Bool, partial: Bool) -> String {
        let length = asset.durationLabel
        switch (cutOff, partial) {
        case (true, false): return "Recording stopped at \(length) because Jot was closed."
        case (true, true): return "Recovered \(length) of this recording after Jot was closed. The rest couldn’t be read and was kept."
        case (false, false): return "This recording was recovered after it was not saved."
        case (false, true): return "Recovered \(length) of this recording after it was not saved. The rest couldn’t be read and was kept."
        }
    }

    /// Finds recordings left unsaved and saves each one as a note, exactly like Save, with a short
    /// line saying what happened; each is then transcribed automatically. Saving is keyed to the
    /// recording's own note ID and never overwrites an existing note, so a relaunch mid-recovery
    /// never creates a second one. Only unsafe cases stay for review: a conflict, no readable audio,
    /// or a save that fails. A recording in progress is never touched. Audio is never deleted here.
    /// Every message reaches the person as a card.
    func recoverRecordings() async {
        guard isReady, !isRecoveringAudio, let repository else { return }
        isRecoveringAudio = true
        defer { isRecoveringAudio = false }
        do {
            let recovery = try await repository.audioVault.recover(excluding: activeRecordingIDs)
            var pending: [AudioDraft] = []
            var autoSaved = 0
            var issues: [String] = recovery.issue.map { [$0] } ?? []
            var keptLeft = Set(recovery.keptParts)
            for draft in recovery.drafts {
                let committed: Bool
                do { committed = try await repository.recordingIsCommitted(draft) }
                catch { pending.append(draft); continue } // conflict: review
                if committed {
                    // Saved before Jot ended; only its recovery copies remain. Nothing is lost.
                    do { try await repository.audioVault.acknowledge(draft) }
                    catch { post(Self.cleanupNotice) }
                    continue
                }
                guard let asset = draft.asset, !activeRecordingIDs.contains(draft.id) else {
                    pending.append(draft) // No readable audio: review keeps today's behaviour.
                    continue
                }
                let kept = recovery.keptParts.filter { $0.hasPrefix(draft.noteID.uuidString + "/") }
                let cutOff = recovery.cutOff.contains(draft.id)
                do {
                    try await saveRecording(draft, title: draft.title,
                                            content: Self.recoveryLine(asset, cutOff: cutOff, partial: !kept.isEmpty))
                    autoSaved += 1
                    transcribeSoon.insert(draft.noteID)
                    let id = "recovered-\(draft.noteID.uuidString)"
                    var message = cutOff
                        ? "Jot was closed while recording. The \(asset.durationLabel) it had recorded was saved as a note and will be transcribed automatically."
                        : "A recording that wasn’t saved (\(asset.durationLabel)) has been saved as a note and will be transcribed automatically."
                    if !kept.isEmpty {
                        message += " Part of it couldn’t be read; that part has been kept in Jot’s private files."
                        keptPartsShownBy[id] = kept
                        keptLeft.subtract(kept)
                    }
                    post(JotNotice(id: id, title: "Recording recovered", message: message,
                                   actionTitle: "Open note", action: .openNote(draft.noteID)))
                } catch {
                    pending.append(draft) // A failed save stays for review; its files are kept.
                }
            }
            let knownIDs = try await repository.referencedAudioIDs().union(recovery.drafts.map(\.id))
            if try await repository.audioVault.hasUnreferencedFiles(knownIDs: knownIDs) {
                issues.append("Additional audio files need recovery review. They have been retained, and your library has not been reset.")
            }
            if !keptLeft.isEmpty {
                // Parts kept for notes saved earlier (for example by Save on an earlier launch).
                let names = keptLeft.sorted()
                let owner = names.compactMap { UUID(uuidString: String($0.prefix { $0 != "/" })) }.first { id in notes.contains { $0.id == id } }
                let id = "kept-\(names.count)-\(names[0])"
                keptPartsShownBy[id] = names
                post(JotNotice(id: id, title: "Part of a recording couldn’t be read",
                               message: "That part has been kept in Jot’s private files. The rest of the audio is in the note.",
                               actionTitle: owner == nil ? nil : "Open note", action: owner.map { .openNote($0) }))
            }
            if issues.isEmpty {
                notices.removeAll { $0.id == "recovery-issue" }
            } else {
                post(JotNotice(id: "recovery-issue", title: "Some recording files need attention",
                               message: issues.joined(separator: " "), actionTitle: "Try again", action: .retryRecovery))
            }
            recoveredRecordings = pending
            refreshReviewNotice()
            // Recovered notes skip the usual one-minute wait.
            if autoSaved > 0 { scheduleAutomaticTranscription(after: 2) }
        } catch {
            post(JotNotice(id: "recovery-issue", title: "Recordings couldn’t be checked",
                           message: "Recording recovery could not be opened. Your existing notes are still available; audio files have not been removed.",
                           actionTitle: "Try again", action: .retryRecovery))
        }
    }

    static let cleanupNotice = JotNotice(id: "recovery-cleanup", title: "Recording saved",
        message: "Your recording is saved. A recovery copy is still waiting for cleanup; your saved audio has been kept.",
        actionTitle: "Try again", action: .retryRecovery)

    func saveRecording(_ draft: AudioDraft, title: String, content: String = "") async throws {
        guard isReady, let repository else { throw NoteStoreError.storeUnavailable }
        let published = try await repository.audioVault.publish(draft, title: title)
        guard let asset = published.asset else { throw AudioCaptureError.invalidRecording }
        let note = try await repository.saveRecording(asset, title: title, content: content)
        if let index = notes.firstIndex(where: { $0.id == note.id }) { notes[index] = note }
        else { notes.append(note) }
        notes.sort {
            if $0.createdAt == $1.createdAt { return $0.id.uuidString < $1.id.uuidString }
            return $0.createdAt > $1.createdAt
        }
        notesRevision += 1
        recoveredRecordings.removeAll { $0.id == draft.id }
        refreshReviewNotice()
        scheduleAutomaticTranscription(after: autoTranscriptionDelay)
        #if DEBUG
        if skipAcknowledgeForTesting { return } // as if Jot ended between commit and cleanup
        #endif
        do { try await repository.audioVault.acknowledge(published) }
        catch { post(Self.cleanupNotice) }
    }

    func discardRecording(_ draft: AudioDraft) async throws {
        guard isReady, let repository else { throw NoteStoreError.storeUnavailable }
        guard try await !repository.recordingIsCommitted(draft) else { throw AudioCaptureError.alreadySaved }
        try await repository.audioVault.discard(draft)
        recoveredRecordings.removeAll { $0.id == draft.id }
        refreshReviewNotice()
    }

    func exportBackup(to destination: URL) async throws -> PortableLibrary {
        guard isReady, areasReady, !isImporting, let repository else { throw NoteStoreError.storeUnavailable }
        let id = try BackupPreferences.libraryID(scope: preferenceScope)
        return try await LocalBackup.export(repository, libraryID: id, to: destination)
    }

    func detailDraft(for id: UUID) -> NoteDetailDraft {
        if let draft = detailDrafts[id] { return draft }
        let draft = NoteDetailDraft(id: id, note: notes.first { $0.id == id })
        detailDrafts[id] = draft
        return draft
    }

    func releaseDraft(_ draft: NoteDetailDraft) {
        if !draft.hasChanges && !draft.saving { detailDrafts.removeValue(forKey: draft.id) }
    }

    func persistInlineNote(id: UUID, title: String, body: String, revision: Int64) async throws -> Note {
        try await save(id: id, title: title, content: body, expectedRevision: revision)
        guard let note = notes.first(where: { $0.id == id }) else { throw NoteStoreError.missingNote }
        return note
    }

    // MARK: Delete and Recently deleted

    /// Notes in Recently deleted, newest deletion first. Loaded on demand.
    @Published private(set) var deletedNotes: [Note] = []
    @Published private(set) var deletedNotesLoaded = false

    /// Moves a note to Recently deleted. Everything in it is kept; it can be restored.
    func delete(noteID: UUID) async throws {
        guard isReady, let repository else { throw NoteStoreError.storeUnavailable }
        let deleted = try await repository.delete(noteID: noteID)
        notes.removeAll { $0.id == noteID }
        searchResults.removeAll { $0.id == noteID }
        deletedNotes.removeAll { $0.id == noteID }
        deletedNotes.insert(deleted, at: 0)
        deletedNotesLoaded = true
        notesRevision += 1
        // Area membership counts leave the deleted note out.
        await loadAreas()
    }

    func loadDeletedNotes() async throws {
        guard isReady, let repository else { throw NoteStoreError.storeUnavailable }
        deletedNotes = try await repository.recentlyDeletedNotes()
        deletedNotesLoaded = true
    }

    /// Puts a note back exactly as it was.
    func restore(noteID: UUID) async throws {
        guard isReady, let repository else { throw NoteStoreError.storeUnavailable }
        let restored = try await repository.restore(noteID: noteID)
        deletedNotes.removeAll { $0.id == noteID }
        if let index = notes.firstIndex(where: { $0.id == restored.id }) { notes[index] = restored }
        else {
            notes.append(restored)
            notes.sort {
                if $0.createdAt == $1.createdAt { return $0.id.uuidString < $1.id.uuidString }
                return $0.createdAt > $1.createdAt
            }
        }
        notesRevision += 1
        // Area membership counts include the restored note again.
        await loadAreas()
    }

    func setPinned(id: UUID, isPinned: Bool) async throws {
        guard isReady, let repository else { throw NoteStoreError.storeUnavailable }
        let saved = try await repository.setPinned(id: id, isPinned: isPinned)
        if let index = notes.firstIndex(where: { $0.id == saved.id }) {
            notes[index] = saved
        }
        notesRevision += 1
    }

    func save(id: UUID, title: String, content: String, expectedRevision: Int64?) async throws {
        guard isReady, let repository else { throw NoteStoreError.storeUnavailable }
        let saved = try await repository.save(id: id, title: title, content: content, expectedRevision: expectedRevision)
        if let index = notes.firstIndex(where: { $0.id == saved.id }) { notes[index] = saved }
        else { notes.append(saved) }
        notes.sort {
            if $0.createdAt == $1.createdAt { return $0.id.uuidString < $1.id.uuidString }
            return $0.createdAt > $1.createdAt
        }
        notesRevision += 1
    }
}

#if DEBUG
private struct UITestTranscriptionEngine: TranscriptionEngine {
    let identifier = "fixture.ui"
    func availability(requestedLocale: String) async -> TranscriptionAvailability {
        .ready(locale: requestedLocale)
    }
    func transcribe(file: URL, locale: String) async throws -> String {
        "Generated transcript fixture: a cobalt telescope."
    }
}

/// Thread-safe, one-shot fault injection used only with an isolated UI-test store.
final class FailOnce: @unchecked Sendable {
    private let lock = NSLock()
    private var remaining = true

    func check() throws {
        lock.lock()
        defer { lock.unlock() }
        if remaining {
            remaining = false
            throw NoteStoreError.saveFailed
        }
    }
}
#endif
