import Foundation
import AVFoundation

struct Bookmark: Codable, Hashable, Identifiable {
    var id = UUID()
    var time: TimeInterval
    var text: String
}

struct Segment: Codable, Hashable {
    var start: TimeInterval
    var text: String
}

struct Meeting: Codable, Identifiable, Hashable {
    enum TranscriptState: String, Codable { case none, running, done, failed }

    var id: UUID
    var title: String
    var date: Date
    var duration: TimeInterval
    var fileName: String
    var notes: String = ""
    var bookmarks: [Bookmark] = []
    var transcript: [Segment] = []
    var transcriptState: TranscriptState = .none

    static func defaultTitle(_ date: Date) -> String {
        "Meeting " + date.formatted(.dateTime.day().month(.abbreviated).hour().minute())
    }

    /// Plain text for Notes, email or a file: title, date, notes, bookmarks and transcript.
    var exportText: String {
        var s = "\(title)\n\(date.formatted(date: .complete, time: .shortened))\nLength: \(formatTime(duration))\n"
        if !notes.isEmpty { s += "\nNOTES\n\(notes)\n" }
        if !bookmarks.isEmpty { s += "\nBOOKMARKS\n" + bookmarks.map { "\(formatTime($0.time))  \($0.text)" }.joined(separator: "\n") + "\n" }
        if !transcript.isEmpty {
            s += "\nTRANSCRIPT – made automatically, may contain mistakes\n"
            s += transcript.map { "[\(formatTime($0.start))] \($0.text)" }.joined(separator: "\n") + "\n"
        }
        return s
    }
}

func formatTime(_ t: TimeInterval) -> String {
    let s = max(0, Int(t)), h = s / 3600, m = (s % 3600) / 60, x = s % 60
    return h > 0 ? String(format: "%d:%02d:%02d", h, m, x) : String(format: "%02d:%02d", m, x)
}

/// Keeps the list of meetings in Documents/Recordings/meetings.json, next to the audio files.
/// The folder is also visible in the Files app (On My iPhone › Recorder), as a backup.
@MainActor
final class MeetingStore: ObservableObject {
    @Published private(set) var meetings: [Meeting] = []
    @Published var progress: [UUID: Double] = [:]
    @Published var errors: [UUID: String] = [:]

    static let folder: URL = {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let url = docs.appendingPathComponent("Recordings", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }()

    private var indexURL: URL { Self.folder.appendingPathComponent("meetings.json") }

    init() { load() }

    func audioURL(_ m: Meeting) -> URL { Self.folder.appendingPathComponent(m.fileName) }
    func meeting(_ id: UUID) -> Meeting? { meetings.first { $0.id == id } }

    func add(_ m: Meeting) { meetings.insert(m, at: 0); save() }

    func update(_ m: Meeting) {
        guard let i = meetings.firstIndex(where: { $0.id == m.id }) else { return }
        meetings[i] = m
        save()
    }

    func delete(_ m: Meeting) {
        try? FileManager.default.removeItem(at: audioURL(m))
        meetings.removeAll { $0.id == m.id }
        save()
    }

    private func load() {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        if let data = try? Data(contentsOf: indexURL), let list = try? decoder.decode([Meeting].self, from: data) {
            meetings = list.map { m in
                var m = m
                if m.transcriptState == .running { m.transcriptState = m.transcript.isEmpty ? .none : .failed } // app was closed mid-transcript
                return m
            }.sorted { $0.date > $1.date }
        }
        recoverOrphans()
    }

    private func save() {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        if let data = try? encoder.encode(meetings) { try? data.write(to: indexURL, options: .atomic) }
    }

    /// An audio file with no entry in the list (for example the phone switched off mid-recording) is added back.
    private func recoverOrphans() {
        let known = Set(meetings.map(\.fileName))
        let files = (try? FileManager.default.contentsOfDirectory(at: Self.folder, includingPropertiesForKeys: [.creationDateKey])) ?? []
        var added = false
        for url in files where url.pathExtension == "m4a" && !known.contains(url.lastPathComponent) {
            let date = (try? url.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? Date()
            let seconds = (try? AVAudioPlayer(contentsOf: url).duration) ?? 0
            let id = UUID(uuidString: url.deletingPathExtension().lastPathComponent) ?? UUID()
            meetings.append(Meeting(id: id, title: Meeting.defaultTitle(date) + " (recovered)", date: date, duration: seconds, fileName: url.lastPathComponent))
            added = true
        }
        if added { meetings.sort { $0.date > $1.date }; save() }
    }

    /// Makes the transcript on the phone, showing the lines as each piece finishes.
    func transcribe(_ id: UUID, locale: String) {
        guard var m = meeting(id), progress[id] == nil else { return }
        m.transcript = []
        m.transcriptState = .running
        update(m)
        progress[id] = 0
        errors[id] = nil
        let url = audioURL(m)
        Task {
            do {
                let segs = try await Transcriber.transcribe(url: url, locale: Locale(identifier: locale)) { [weak self] fraction, soFar in
                    guard let self, var cur = self.meeting(id) else { return }
                    self.progress[id] = fraction
                    cur.transcript = soFar
                    self.update(cur)
                }
                if var cur = meeting(id) { cur.transcript = segs; cur.transcriptState = .done; update(cur) }
            } catch {
                if var cur = meeting(id) { cur.transcriptState = .failed; update(cur) }
                errors[id] = error.localizedDescription
            }
            progress[id] = nil
        }
    }
}
