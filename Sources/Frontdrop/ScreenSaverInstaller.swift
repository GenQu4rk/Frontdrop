import Foundation
import Darwin

enum ScreenSaverInstaller {
    static var installedURL: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Screen Savers/Frontdrop.saver", isDirectory: true)
    }

    static func configuration(at bundle: URL = installedURL) -> ScreenSaverConfiguration? {
        guard let data = try? Data(contentsOf: bundle.appendingPathComponent("Contents/Resources/wallpaper.json")),
              let configuration = try? JSONDecoder().decode(ScreenSaverConfiguration.self, from: data),
              (try? configuration.validate()) != nil else { return nil }
        return configuration
    }

    /// Builds and verifies a new snapshot before replacing the previous installation.
    static func install(template: URL, configuration: ScreenSaverConfiguration, video: URL?, destination: URL = installedURL,
                        move: (URL, URL) throws -> Void = { try FileManager.default.moveItem(at: $0, to: $1) }) throws {
        try configuration.validate()
        let fm = FileManager.default
        guard fm.fileExists(atPath: template.appendingPathComponent("Contents/MacOS/FrontdropScreenSaver").path) else {
            throw InstallError("The screen saver module is missing. Download the latest Frontdrop app.")
        }
        let parent = destination.deletingLastPathComponent()
        try fm.createDirectory(at: parent, withIntermediateDirectories: true)
        let work = parent.appendingPathComponent(".frontdrop-" + UUID().uuidString, isDirectory: true)
        try fm.createDirectory(at: work, withIntermediateDirectories: false)
        var cleanWork = true
        defer { if cleanWork { try? fm.removeItem(at: work) } }
        let staged = work.appendingPathComponent("Frontdrop.saver", isDirectory: true)
        try fm.copyItem(at: template, to: staged)
        let resources = staged.appendingPathComponent("Contents/Resources", isDirectory: true)
        if let filename = configuration.videoFilename {
            guard let video else { throw InstallError("The video is unavailable. Reconnect your wallpaper drive and try again.") }
            // Copy media bytes only. FinderInfo/resource forks on imported media
            // are not needed for playback and make a bundle fail code signing.
            let target = resources.appendingPathComponent(filename)
            guard copyfile(video.path, target.path, nil, copyfile_flags_t(COPYFILE_DATA | COPYFILE_EXCL)) == 0 else {
                throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno))
            }
        }
        try JSONEncoder().encode(configuration).write(to: resources.appendingPathComponent("wallpaper.json"), options: .atomic)
        // Resource changes need a fresh signature. codesign is part of macOS;
        // users do not need Xcode or a compiler to install a snapshot.
        try runCodesign(["--force", "--sign", "-", staged.path])
        try runCodesign(["--verify", "--deep", "--strict", staged.path])
        let previous = work.appendingPathComponent("Previous.saver", isDirectory: true)
        let hadPrevious = fm.fileExists(atPath: destination.path)
        if hadPrevious { try move(destination, previous) }
        do { try move(staged, destination) }
        catch {
            if hadPrevious {
                do { try move(previous, destination) }
                catch {
                    cleanWork = false
                    throw InstallError("The installation could not finish or restore automatically. Your previous screen saver is preserved at \(previous.path). Move it back to \(destination.path) before trying again.")
                }
            }
            throw error
        }
    }

    private static func runCodesign(_ arguments: [String]) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/codesign")
        process.arguments = arguments
        let output = Pipe()
        process.standardError = output
        process.standardOutput = output
        try process.run()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw InstallError("The screen saver could not be signed or verified. " + (String(data: data, encoding: .utf8) ?? "Please try again."))
        }
    }

    struct InstallError: LocalizedError {
        let errorDescription: String?
        init(_ message: String) { errorDescription = message }
    }
}
