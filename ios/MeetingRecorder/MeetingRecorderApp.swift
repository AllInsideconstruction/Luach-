import SwiftUI

@main
struct MeetingRecorderApp: App {
    @StateObject private var store = MeetingStore()
    @StateObject private var recorder = Recorder()

    var body: some Scene {
        WindowGroup {
            TabView {
                RecordView()
                    .tabItem { Label("Record", systemImage: "mic.fill") }
                MeetingsView()
                    .tabItem { Label("Meetings", systemImage: "list.bullet") }
                SettingsView()
                    .tabItem { Label("Settings", systemImage: "gearshape") }
            }
            .environmentObject(store)
            .environmentObject(recorder)
        }
    }
}
