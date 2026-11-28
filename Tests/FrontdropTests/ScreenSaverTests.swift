import AppKit
import AVFoundation
import MetalKit
import ScreenSaver
import Darwin

@main
struct ScreenSaverTests {
    @MainActor static func main() {
        Task { @MainActor in
            do { try await run(); exit(0) }
            catch { fputs("Screen saver check failed: \(error)\n", stderr); exit(1) }
        }
        NSApplication.shared.run()
    }

    @MainActor static func run() async throws {
        NSApplication.shared.setActivationPolicy(.accessory)
        let template = URL(fileURLWithPath: CommandLine.arguments[1])
        let source = URL(fileURLWithPath: CommandLine.arguments[2])
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("Frontdrop-saver-tests-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: root) }
        if CommandLine.arguments.count > 3 {
            let scene = Wallpaper.builtins[Int(CommandLine.arguments[3])!]
            let destination = root.appendingPathComponent("Shader.saver")
            try ScreenSaverInstaller.install(template: template, configuration: ScreenSaverConfiguration(scene: scene, videoFilename: nil, fps: 30), video: nil, destination: destination)
            guard let bundle = Bundle(url: destination), bundle.load(), let type = bundle.principalClass as? ScreenSaverView.Type,
                  let saver = type.init(frame: NSRect(x: 0, y: 0, width: 400, height: 250), isPreview: true) else { fatalError("Shader plugin did not load") }
            let window = NSWindow(contentRect: NSRect(x: 20, y: 20, width: 400, height: 250), styleMask: [.borderless], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = saver
            window.orderFrontRegardless()
            defer { saver.stopAnimation(); window.close() }
            saver.startAnimation()
            try await Task.sleep(nanoseconds: 250_000_000)
            guard let metal = saver.subviews.first as? MTKView else { fatalError("Shader or bundled artwork did not load") }
            precondition(metal.device != nil && metal.drawableSize.width > 0 && metal.drawableSize.height > 0)
            saver.stopAnimation()
            precondition(metal.isPaused, "Dismissal must pause the Metal renderer")
            print("PASS: packaged screen saver renders \(scene.title) with its own Metal/artwork resources")
            return
        }
        let destination = root.appendingPathComponent("Video.saver")
        let videoScene = Wallpaper(id: "test", title: "My Lock Screen Video", subtitle: "", category: "Imported", shader: nil, filename: "source.mp4", videoFraming: .fill)
        let configuration = ScreenSaverConfiguration(scene: videoScene, videoFilename: "wallpaper.mp4", fps: 30)
        try ScreenSaverInstaller.install(template: template, configuration: configuration, video: source, destination: destination)
        precondition(ScreenSaverInstaller.configuration(at: destination)?.scene.title == videoScene.title)
        let copied = destination.appendingPathComponent("Contents/Resources/wallpaper.mp4")
        let sourceData = try Data(contentsOf: source)
        let copyData = try Data(contentsOf: copied)
        precondition(sourceData == copyData, "The screen saver must contain its own video")
        let tagged = root.appendingPathComponent("Finder-tagged.mp4")
        try FileManager.default.copyItem(at: source, to: tagged)
        let finderInfo = Data(repeating: 1, count: 32)
        let taggedResult = finderInfo.withUnsafeBytes { setxattr(tagged.path, "com.apple.FinderInfo", $0.baseAddress, $0.count, 0, 0) }
        precondition(taggedResult == 0)
        try ScreenSaverInstaller.install(template: template, configuration: configuration, video: tagged, destination: root.appendingPathComponent("Tagged.saver"))
        precondition(getxattr(tagged.path, "com.apple.FinderInfo", nil, 0, 0, 0) == 32, "Original Finder metadata must remain intact")
        do {
            try ScreenSaverInstaller.install(template: template, configuration: configuration, video: root.appendingPathComponent("missing.mp4"), destination: destination)
            preconditionFailure("Missing media must reject installation")
        } catch { }
        precondition(FileManager.default.fileExists(atPath: copied.path), "A failed update must retain the previous screen saver")
        let invalid = ScreenSaverConfiguration(scene: videoScene, videoFilename: "../wallpaper.mp4", fps: 30)
        do { try invalid.validate(); preconditionFailure("Traversal must be rejected") } catch { }
        let failureDestination = root.appendingPathComponent("Rollback.saver")
        try FileManager.default.copyItem(at: destination, to: failureDestination)
        do {
            try ScreenSaverInstaller.install(template: template, configuration: configuration, video: source, destination: failureDestination, move: { from, to in
                if from == failureDestination { try FileManager.default.moveItem(at: from, to: to) }
                else { throw CocoaError(.fileWriteNoPermission) }
            })
            preconditionFailure("Replacement and rollback failure must be reported")
        } catch { }
        let retained = try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil).first {
            FileManager.default.fileExists(atPath: $0.appendingPathComponent("Previous.saver/Contents/Resources/wallpaper.mp4").path)
        }
        precondition(retained != nil, "A failed rollback must keep the backup for recovery")
        print("PASS: standalone media copy, selected title, signature verification and failed-install preservation")

        guard let bundle = Bundle(url: destination), bundle.load(),
              let viewClass = bundle.principalClass as? ScreenSaverView.Type,
              let saver = viewClass.init(frame: NSRect(x: 0, y: 0, width: 400, height: 250), isPreview: true) else {
            fatalError("The packaged .saver must load through its real principal class")
        }
        let window = NSWindow(contentRect: NSRect(x: 20, y: 20, width: 400, height: 250), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = saver
        window.orderFrontRegardless()
        defer { saver.stopAnimation(); window.close() }
        saver.startAnimation()
        guard let layer = saver.subviews.first?.layer?.sublayers?.compactMap({ $0 as? AVPlayerLayer }).first,
              let player = layer.player else { fatalError("Screen saver did not create a real video renderer") }
        let deadline = Date().addingTimeInterval(6)
        while (!player.currentTime().seconds.isFinite || player.currentTime().seconds < 0.3) && Date() < deadline { try await Task.sleep(nanoseconds: 30_000_000) }
        precondition(player.currentTime().seconds >= 0.3 && player.isMuted, "Screen saver video must actually play silently")
        precondition(layer.videoGravity == .resizeAspectFill, "Selected framing must survive installation")
        saver.stopAnimation()
        precondition(player.rate == 0, "Screen saver dismissal must stop playback")
        saver.startAnimation()
        precondition(player.rate > 0, "Screen saver must resume after a later start")
        saver.stopAnimation()
        print("PASS: real plugin loads, video plays muted, framing persists, stop and restart work")
    }
}
