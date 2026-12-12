import SwiftUI
import AVFoundation
import UIKit

// MARK: - Record

struct RecordView: View {
    @EnvironmentObject var store: MeetingStore
    @EnvironmentObject var recorder: Recorder
    @AppStorage("autoTranscribe") private var autoTranscribe = true
    @AppStorage("language") private var language = "en-GB"
    @State private var title = ""
    @State private var notes = ""
    @State private var markText = ""
    @State private var savedMessage: String?
    @State private var confirmDiscard = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Meeting name (optional)", text: $title)
                }
                Section {
                    VStack(spacing: 14) {
                        Label(stateText, systemImage: recorder.state == .recording ? "record.circle.fill" : "mic")
                            .foregroundStyle(recorder.state == .recording ? .red : .secondary)
                            .font(.headline)
                        Text(formatTime(recorder.elapsed))
                            .font(.system(size: 52, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                        ProgressView(value: Double(recorder.level))
                            .tint(.green)
                        HStack(spacing: 24) {
                            Button(recorder.state == .paused ? "Resume" : "Pause") {
                                recorder.state == .paused ? recorder.resume() : recorder.pause()
                            }
                            .buttonStyle(.bordered)
                            .disabled(recorder.state == .idle)

                            Button(action: recordTapped) {
                                ZStack {
                                    Circle().stroke(Color.red, lineWidth: 4).frame(width: 84, height: 84)
                                    if recorder.state == .idle {
                                        Circle().fill(Color.red).frame(width: 64, height: 64)
                                    } else {
                                        RoundedRectangle(cornerRadius: 6).fill(Color.red).frame(width: 32, height: 32)
                                    }
                                }
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(recorder.state == .idle ? "Start recording" : "Stop and save")

                            Button("Discard", role: .destructive) { confirmDiscard = true }
                                .buttonStyle(.bordered)
                                .disabled(recorder.state == .idle)
                        }
                        Text(recorder.state == .idle
                             ? "Tap the red button to start. You can lock the screen or put the phone in your pocket."
                             : "Recording carries on with the screen locked. Tap the square to stop and save.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                }
                if let savedMessage {
                    Section { Label(savedMessage, systemImage: "checkmark.circle.fill").foregroundStyle(.green) }
                }
                if let error = recorder.lastError {
                    Section { Label(error, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red) }
                }
                Section("Bookmarks") {
                    HStack {
                        TextField("Note a key moment", text: $markText)
                        Button("Mark") { recorder.mark(markText); markText = "" }
                            .disabled(recorder.state == .idle)
                    }
                    ForEach(recorder.bookmarks) { b in
                        HStack { Text(formatTime(b.time)).monospacedDigit().foregroundStyle(.orange); Text(b.text) }
                    }
                }
                Section("Notes") {
                    TextEditor(text: $notes).frame(minHeight: 100)
                }
            }
            .navigationTitle("Record")
            .confirmationDialog("Discard this recording? It won't be saved.", isPresented: $confirmDiscard, titleVisibility: .visible) {
                Button("Discard", role: .destructive) { recorder.discard() }
            }
        }
    }

    private var stateText: String {
        switch recorder.state {
        case .idle: return "Ready"
        case .recording: return "Recording"
        case .paused: return "Paused"
        }
    }

    private func recordTapped() {
        if recorder.state == .idle {
            savedMessage = nil
            Task { await recorder.start() }
        } else if let meeting = recorder.stop(title: title, notes: notes) {
            store.add(meeting)
            title = ""
            notes = ""
            savedMessage = "Saved: \"\(meeting.title)\" is in Meetings."
            if autoTranscribe {
                store.transcribe(meeting.id, locale: language)
                savedMessage! += " The transcript is being made."
            }
        }
    }
}

// MARK: - Meetings

struct MeetingsView: View {
    @EnvironmentObject var store: MeetingStore
    @State private var search = ""
    @State private var shareItems: [Any]?

    var body: some View {
        NavigationStack {
            List {
                if store.meetings.isEmpty {
                    Text("No meetings recorded yet.").foregroundStyle(.secondary)
                }
                ForEach(filtered) { m in
                    NavigationLink(value: m.id) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(m.title).font(.headline)
                            Text("\(m.date.formatted(date: .abbreviated, time: .shortened)) · \(formatTime(m.duration))")
                                .font(.subheadline).foregroundStyle(.secondary)
                            if store.progress[m.id] != nil {
                                Text("Making transcript…").font(.caption).foregroundStyle(.blue)
                            }
                        }
                    }
                }
                .onDelete { idx in idx.map { filtered[$0] }.forEach(store.delete) }
            }
            .searchable(text: $search, prompt: "Search meetings and transcripts")
            .navigationTitle("Meetings")
            .navigationDestination(for: UUID.self) { id in MeetingDetailView(id: id) }
            .toolbar {
                if !filtered.isEmpty {
                    Button("Save all to Notes") {
                        shareItems = [filtered.map(\.exportText).joined(separator: "\n\n――――――――――\n\n")] + filtered.map { store.audioURL($0) }
                    }
                }
            }
            .sheet(isPresented: Binding(get: { shareItems != nil }, set: { if !$0 { shareItems = nil } })) {
                ShareSheet(items: shareItems ?? [])
            }
        }
    }

    private var filtered: [Meeting] {
        let q = search.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return store.meetings }
        return store.meetings.filter { m in
            ([m.title, m.notes] + m.bookmarks.map(\.text) + m.transcript.map(\.text)).joined(separator: " ").lowercased().contains(q)
        }
    }
}

struct MeetingDetailView: View {
    let id: UUID
    @EnvironmentObject var store: MeetingStore
    @AppStorage("language") private var language = "en-GB"
    @StateObject private var player = Player()
    @State private var shareItems: [Any]?
    @State private var confirmDelete = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        if let m = store.meeting(id) {
            Form {
                Section {
                    TextField("Name", text: Binding(get: { m.title }, set: { var c = m; c.title = $0; store.update(c) }))
                        .font(.headline)
                    Text("\(m.date.formatted(date: .complete, time: .shortened)) · \(formatTime(m.duration))")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                Section {
                    HStack(spacing: 16) {
                        Button { player.toggle() } label: {
                            Image(systemName: player.isPlaying ? "pause.circle.fill" : "play.circle.fill").font(.system(size: 44))
                        }
                        .buttonStyle(.plain)
                        VStack {
                            Slider(value: Binding(get: { player.time }, set: { player.seek($0, play: false) }), in: 0...max(player.duration, 1))
                            HStack { Text(formatTime(player.time)); Spacer(); Text(formatTime(player.duration)) }
                                .font(.caption).monospacedDigit().foregroundStyle(.secondary)
                        }
                    }
                    Button { shareItems = [m.exportText, store.audioURL(m)] } label: {
                        Label("Save to Notes", systemImage: "square.and.arrow.up")
                    }
                }
                if !m.bookmarks.isEmpty {
                    Section("Bookmarks") {
                        ForEach(m.bookmarks) { b in
                            Button { player.seek(b.time, play: true) } label: {
                                HStack { Text(formatTime(b.time)).monospacedDigit().foregroundStyle(.orange); Text(b.text).foregroundStyle(.primary) }
                            }
                        }
                    }
                }
                Section {
                    if let p = store.progress[id] {
                        ProgressView(value: p) { Text("Making the transcript… keep the app open") }
                    } else {
                        Button(m.transcript.isEmpty ? "Make transcript" : "Make transcript again") { store.transcribe(id, locale: language) }
                    }
                    if let error = store.errors[id] {
                        Text(error).foregroundStyle(.red).font(.footnote)
                    } else if m.transcriptState == .done && m.transcript.isEmpty {
                        Text("No speech was found in this recording.").foregroundStyle(.secondary)
                    }
                    ForEach(Array(m.transcript.enumerated()), id: \.offset) { _, s in
                        Button { player.seek(s.start, play: true) } label: {
                            (Text(formatTime(s.start) + "  ").foregroundColor(.orange).monospacedDigit() + Text(s.text).foregroundColor(.primary))
                                .multilineTextAlignment(.leading)
                        }
                    }
                } header: { Text("Transcript") } footer: {
                    if !m.transcript.isEmpty { Text("Made automatically, so it may contain mistakes. Tap a line to play from there.") }
                }
                Section("Notes") {
                    TextEditor(text: Binding(get: { m.notes }, set: { var c = m; c.notes = $0; store.update(c) }))
                        .frame(minHeight: 100)
                }
                Section {
                    Button("Delete this meeting", role: .destructive) { confirmDelete = true }
                }
            }
            .navigationTitle(m.title)
            .navigationBarTitleDisplayMode(.inline)
            .onAppear { player.load(store.audioURL(m)) }
            .onDisappear { player.stop() }
            .sheet(isPresented: Binding(get: { shareItems != nil }, set: { if !$0 { shareItems = nil } })) {
                ShareSheet(items: shareItems ?? [])
            }
            .confirmationDialog("Delete \"\(m.title)\"? This can't be undone.", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete", role: .destructive) { player.stop(); store.delete(m); dismiss() }
            }
        } else {
            Text("This meeting was deleted.").foregroundStyle(.secondary)
        }
    }
}

// MARK: - Settings

struct SettingsView: View {
    @AppStorage("autoTranscribe") private var autoTranscribe = true
    @AppStorage("language") private var language = "en-GB"

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("Make a transcript when I stop", isOn: $autoTranscribe)
                    Picker("Language spoken", selection: $language) {
                        Text("English (UK)").tag("en-GB")
                        Text("English (US)").tag("en-US")
                        Text("Hebrew").tag("he-IL")
                    }
                } footer: {
                    Text("Transcripts use Apple's speech recognition, on the phone where it can. Keep the app open while a transcript is being made.")
                }
                Section("Good to know") {
                    Text("Recording carries on with the screen locked. A phone call pauses it, and it carries on when the call ends (a ⚠ bookmark marks the gap).")
                    Text("Recordings are kept on this iPhone. They are also in the Files app under On My iPhone › Recorder › Recordings. Use Save to Notes to keep a copy elsewhere.")
                    Text("Remember to tell people in the meeting that you are recording.")
                }
            }
            .navigationTitle("Settings")
        }
    }
}

// MARK: - Helpers

@MainActor
final class Player: NSObject, ObservableObject, AVAudioPlayerDelegate {
    @Published var isPlaying = false
    @Published var time: TimeInterval = 0
    @Published var duration: TimeInterval = 0
    private var player: AVAudioPlayer?
    private var timer: Timer?

    func load(_ url: URL) {
        guard player == nil else { return }
        player = try? AVAudioPlayer(contentsOf: url)
        player?.delegate = self
        duration = player?.duration ?? 0
    }

    func toggle() {
        guard let p = player else { return }
        if p.isPlaying {
            p.pause()
            isPlaying = false
            timer?.invalidate()
        } else {
            if !Recorder.isActive { // while recording, the session already allows playback
                try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
                try? AVAudioSession.sharedInstance().setActive(true)
            }
            p.play()
            isPlaying = true
            let t = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in
                Task { @MainActor in if let self, let p = self.player { self.time = p.currentTime } }
            }
            RunLoop.main.add(t, forMode: .common)
            timer = t
        }
    }

    func seek(_ t: TimeInterval, play: Bool) {
        player?.currentTime = t
        time = t
        if play && !isPlaying { toggle() }
    }

    func stop() {
        player?.stop()
        isPlaying = false
        timer?.invalidate()
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in
            self.isPlaying = false
            self.timer?.invalidate()
            self.time = 0
        }
    }
}

/// The iPhone Share menu: choose Notes (or Mail, WhatsApp, Files…).
struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
