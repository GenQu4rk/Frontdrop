import Foundation

/// A self-contained snapshot: the saver never needs access to the app's library.
struct ScreenSaverConfiguration: Codable {
    let scene: Wallpaper
    let videoFilename: String?
    let fps: Int

    func validate() throws {
        guard [24, 30, 60].contains(fps) else { throw ConfigurationError.invalid }
        if scene.shader != nil {
            guard Wallpaper.builtins.contains(where: { $0.id == scene.id && $0.shader == scene.shader && $0.filename == scene.filename }), videoFilename == nil else { throw ConfigurationError.invalid }
        } else {
            guard let videoFilename, videoFilename == URL(fileURLWithPath: videoFilename).lastPathComponent,
                  videoFilename.hasPrefix("wallpaper."), !videoFilename.contains("/"), !videoFilename.contains("\\") else { throw ConfigurationError.invalid }
        }
    }

    enum ConfigurationError: LocalizedError {
        case invalid
        var errorDescription: String? { "The screen saver configuration is invalid. Install it again from Frontdrop." }
    }
}
