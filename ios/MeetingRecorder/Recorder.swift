import Foundation
import AVFoundation

/// Records to an .m4a file. With the "audio" background mode in Info.plist, recording carries on
/// when the screen locks or another app is opened. A phone call pauses it, and it resumes afterwards.
@MainActor
final class Recorder: ObservableObject {
    enum State { case idle, recording, paused }

    /// True while a recording is in progress, so playback doesn't change the audio session under it.
    static var isActive = false

    @Published private(set) var state: State = .idle
    @Published private(set) var elapsed: TimeInterval = 0
    @Published private(set) var level: Float = 0
    @Published var bookmarks: [Bookmark] = []
    @Published var lastError: String?

    private var recorder: AVAudioRecorder?
    private var timer: Timer?
    private var pausedByInterruption = false
    private var currentID = UUID()
    private var startDate = Date()
    private var observer: NSObjectProtocol?

    private var fileName: String { currentID.uuidString + ".m4a" }

    init() {
        observer = NotificationCenter.default.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
            let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            Task { @MainActor in self?.handleInterruption(raw) }
        }
    }

    private func requestPermission() async -> Bool {
        await withCheckedContinuation { cont in
            AVAudioSession.sharedInstance().requestRecordPermission { cont.resume(returning: $0) }
        }
    }

    func start() async {
        lastError = nil
        guard state == .idle else { return }
        guard await requestPermission() else {
            lastError = "Microphone access is off. Turn it on in Settings › Privacy & Security › Microphone › Recorder."
            return
        }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetooth])
            try session.setActive(true)
            currentID = UUID()
            startDate = Date()
            bookmarks = []
            let url = MeetingStore.folder.appendingPathComponent(fileName)
            let settings: [String: Any] = [
                AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
                AVSampleRateKey: 44_100,
                AVNumberOfChannelsKey: 1,
                AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue,
            ]
            let r = try AVAudioRecorder(url: url, settings: settings)
            r.isMeteringEnabled = true
            guard r.record() else { lastError = "The recording couldn't start. Close other apps that use the microphone and try again."; return }
            recorder = r
            state = .recording
            Recorder.isActive = true
            startTimer()
        } catch {
            lastError = "The recording couldn't start: \(error.localizedDescription)"
        }
    }

    func pause() {
        guard state == .recording else { return }
        recorder?.pause()
        state = .paused
        pausedByInterruption = false
    }

    func resume() {
        guard state == .paused, let r = recorder else { return }
        try? AVAudioSession.sharedInstance().setActive(true)
        if r.record() { state = .recording } else { lastError = "The recording couldn't carry on. Tap Resume to try again." }
    }

    func mark(_ text: String) {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        bookmarks.append(Bookmark(time: recorder?.currentTime ?? elapsed, text: t.isEmpty ? "Bookmark" : t))
    }

    /// Stops recording and returns the finished meeting for saving.
    func stop(title: String, notes: String) -> Meeting? {
        guard let r = recorder else { return nil }
        let duration = r.currentTime
        r.stop()
        finish()
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return Meeting(id: currentID, title: t.isEmpty ? Meeting.defaultTitle(startDate) : t, date: startDate,
                       duration: duration, fileName: fileName,
                       notes: notes.trimmingCharacters(in: .whitespacesAndNewlines), bookmarks: bookmarks)
    }

    func discard() {
        guard let r = recorder else { return }
        r.stop()
        r.deleteRecording()
        finish()
        bookmarks = []
    }

    private func finish() {
        recorder = nil
        timer?.invalidate()
        timer = nil
        state = .idle
        level = 0
        elapsed = 0
        Recorder.isActive = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private func startTimer() {
        timer?.invalidate()
        let t = Timer(timeInterval: 0.2, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func tick() {
        guard let r = recorder else { return }
        elapsed = r.currentTime
        r.updateMeters()
        let db = r.averagePower(forChannel: 0) // -160 (silence) … 0 (loudest)
        level = state == .recording ? max(0, min(1, (db + 50) / 50)) : 0
    }

    private func handleInterruption(_ raw: UInt?) {
        guard let raw, let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
        switch type {
        case .began:
            // a phone call or another app took the microphone; the system has paused the recording
            if state == .recording {
                state = .paused
                pausedByInterruption = true
                bookmarks.append(Bookmark(time: recorder?.currentTime ?? elapsed, text: "⚠ Paused by a phone call or another app"))
            }
        case .ended:
            // carry on recording the meeting once the call is over
            if state == .paused && pausedByInterruption {
                pausedByInterruption = false
                resume()
            }
        @unknown default:
            break
        }
    }
}
