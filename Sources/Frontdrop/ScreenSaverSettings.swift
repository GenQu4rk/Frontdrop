import SwiftUI

struct ScreenSaverSettings: View {
    @EnvironmentObject private var model: LibraryStore
    @State private var installing = false
    @State private var installedTitle: String?
    @State private var status: String?

    var body: some View {
        Form {
            Section("Your wallpaper, while you’re away") {
                Text("Frontdrop can play a scene or video as a native macOS screen saver, including while your Mac is locked. Moving the pointer or pressing a key returns to macOS’s normal unlock screen.")
                    .font(.callout)
                Text("Selected: \(model.selected.title)").font(.headline)
                Text("Choose a different wallpaper in the library before installing. This saves a separate copy, including any video, in your user Screen Savers folder. It works with Frontdrop closed and does not follow desktop rotation.")
                    .font(.caption).foregroundStyle(.secondary)
                Button(action: install) {
                    HStack(spacing: 8) {
                        if installing { ProgressView().controlSize(.small) }
                        else { Image(systemName: "display") }
                        Text(installing ? "Installing…" : installedTitle == nil ? "Install Selected Wallpaper" : "Update Screen Saver to Selection")
                    }
                }.buttonStyle(FluidButtonStyle(prominent: true)).disabled(installing || model.importing)
                if let installedTitle { Label("Installed: \(installedTitle)", systemImage: "checkmark.circle").font(.caption) }
                if let status { Text(status).font(.callout).textSelection(.enabled) }
            }
            Section("Choose Frontdrop in macOS") {
                Text("After installing, open macOS Screen Saver settings (Wallpaper → Screen Saver on newer macOS versions) and select Frontdrop under Other. Use Show All if needed. If you replaced a previous selection, close and reopen System Settings to refresh its preview.")
                    .font(.callout)
                Button(ProcessInfo.processInfo.operatingSystemVersion.majorVersion >= 26 ? "Open macOS Wallpaper Settings" : "Open Screen Saver Settings") {
                    let pane = ProcessInfo.processInfo.operatingSystemVersion.majorVersion >= 26 ? "com.apple.Wallpaper-Settings.extension" : "com.apple.ScreenSaver-Settings.extension"
                    if !NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:" + pane)!) {
                        status = "Open System Settings manually, then choose Wallpaper → Screen Saver."
                    }
                }.buttonStyle(FluidButtonStyle())
                Text("Set the screen saver start delay and password requirement in macOS Lock Screen settings. Your display must stay awake long enough for the screen saver to run. This does not change the background behind the password prompt or the login screen after a restart.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }.formStyle(.grouped)
            .onAppear { installedTitle = ScreenSaverInstaller.configuration()?.scene.title }
    }

    private func install() {
        guard let template = Bundle.main.url(forResource: "Frontdrop", withExtension: "saver") else {
            status = "This app is missing its screen saver. Download the latest Frontdrop DMG and try again."
            return
        }
        let scene = model.selected
        let video = model.videoURL(for: scene)
        do { if scene.shader == nil { try model.requireStorageAvailable() } }
        catch { status = error.localizedDescription; return }
        let filename = video.map { "wallpaper." + $0.pathExtension.lowercased() }
        let configuration = ScreenSaverConfiguration(scene: scene, videoFilename: filename, fps: model.state.fps)
        installing = true
        status = nil
        Task {
            defer { installing = false }
            do {
                try await Task.detached(priority: .userInitiated) {
                    try ScreenSaverInstaller.install(template: template, configuration: configuration, video: video)
                }.value
                installedTitle = scene.title
                status = "Ready. Select Frontdrop in macOS Screen Saver settings to turn it on."
            } catch { status = "Couldn’t install the screen saver: \(error.localizedDescription)" }
        }
    }
}
