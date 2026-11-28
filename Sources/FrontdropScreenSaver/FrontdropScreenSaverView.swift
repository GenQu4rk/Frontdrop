import AppKit
import ScreenSaver

@objc(FrontdropScreenSaverView)
final class FrontdropScreenSaverView: ScreenSaverView {
    private(set) var renderer: NSView?
    private(set) var configuration: ScreenSaverConfiguration?
    private var message: NSTextField?

    override init?(frame: NSRect, isPreview: Bool) {
        super.init(frame: frame, isPreview: isPreview)
        animationTimeInterval = 1
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.cgColor
    }

    required init?(coder: NSCoder) { super.init(coder: coder) }

    override func startAnimation() {
        super.startAnimation()
        if renderer == nil { prepareRenderer() }
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        (renderer as? AnimatedSceneView)?.setPlaying(!reduceMotion, fps: min(configuration?.fps ?? 30, isPreview ? 24 : 60))
        (renderer as? VideoSceneView)?.setPlaying(!reduceMotion)
    }

    override func stopAnimation() {
        (renderer as? AnimatedSceneView)?.setPlaying(false, fps: configuration?.fps ?? 30)
        (renderer as? VideoSceneView)?.setPlaying(false)
        super.stopAnimation()
    }

    override func animateOneFrame() {}

    override func layout() {
        super.layout()
        renderer?.frame = bounds
        message?.frame = bounds.insetBy(dx: 24, dy: 24)
    }

    private func prepareRenderer() {
        message?.removeFromSuperview()
        message = nil
        do {
            let bundle = Bundle(for: Self.self)
            let snapshot: ScreenSaverConfiguration
            if let url = bundle.url(forResource: "wallpaper", withExtension: "json") {
                snapshot = try JSONDecoder().decode(ScreenSaverConfiguration.self, from: Data(contentsOf: url))
            } else {
                snapshot = ScreenSaverConfiguration(scene: Wallpaper.builtins[0], videoFilename: nil, fps: 30)
            }
            try snapshot.validate()
            configuration = snapshot
            let view: NSView
            if snapshot.scene.shader != nil {
                let animated = try AnimatedSceneView(scene: snapshot.scene, maxWidth: isPreview ? 600 : 1920)
                animated.onError = { [weak self] _ in self?.showMessage("This scene could not render. Install the screen saver again from Frontdrop.") }
                view = animated
            } else {
                guard let filename = snapshot.videoFilename, let url = bundle.url(forResource: filename, withExtension: nil),
                      FileManager.default.fileExists(atPath: url.path) else {
                    throw ScreenSaverInstallerError.missingVideo
                }
                let video = VideoSceneView(url: url, framing: snapshot.scene.framing)
                video.onError = { [weak self] _ in self?.showMessage("This video could not play. Install the screen saver again from Frontdrop.") }
                view = video
            }
            renderer = view
            view.frame = bounds
            view.autoresizingMask = [.width, .height]
            addSubview(view)
        } catch { showMessage("Open Frontdrop and install your screen saver again.\n" + error.localizedDescription) }
    }

    private func showMessage(_ text: String) {
        (renderer as? VideoSceneView)?.setPlaying(false)
        (renderer as? AnimatedSceneView)?.setPlaying(false, fps: 30)
        renderer?.removeFromSuperview()
        renderer = nil
        message?.removeFromSuperview()
        let label = NSTextField(wrappingLabelWithString: text)
        label.alignment = .center
        label.textColor = .white
        label.font = .systemFont(ofSize: isPreview ? 12 : 20)
        label.frame = bounds.insetBy(dx: 24, dy: 24)
        label.autoresizingMask = [.width, .height]
        addSubview(label)
        message = label
    }
}

private enum ScreenSaverInstallerError: LocalizedError {
    case missingVideo
    var errorDescription: String? { "The screen saver video is missing." }
}
