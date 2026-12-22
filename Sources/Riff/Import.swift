import AVFoundation
import SwiftUI

private let maxBytes: Int64 = 300_000_000

private final class Transfer: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    let report: @Sendable (Double?) -> Void
    init(report: @escaping @Sendable (Double?) -> Void) { self.report = report }

    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(request.url?.scheme?.lowercased() == "https" ? request : nil)
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                    didWriteData bytesWritten: Int64, totalBytesWritten: Int64,
                    totalBytesExpectedToWrite total: Int64) {
        if totalBytesWritten >= maxBytes || total >= maxBytes {
            downloadTask.cancel()
        } else if total > 0 {
            report(min(1, Double(totalBytesWritten) / Double(total)))
        }
    }

    // The async download API delivers the temporary file to its caller.
    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                    didFinishDownloadingTo location: URL) {}
}

enum AudioImport {
    static func fetch(_ url: URL, title: String, folder: URL,
                      report: @escaping @Sendable (Double?) -> Void) async throws -> Track {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForResource = 1800
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }
        let temp: URL
        let response: URLResponse
        do {
            (temp, response) = try await session.download(for: URLRequest(url: url), delegate: Transfer(report: report))
        } catch URLError.cancelled {
            try Task.checkCancellation()
            throw LibraryError.tooLarge
        }
        defer { try? FileManager.default.removeItem(at: temp) }
        guard let http = response as? HTTPURLResponse else { throw LibraryError.badAudio }
        guard (200...299).contains(http.statusCode) else { throw LibraryError.http(http.statusCode) }
        guard http.url?.scheme?.lowercased() == "https",
              http.mimeType?.hasPrefix("text/") != true else { throw LibraryError.badAudio }
        let suggested = http.suggestedFilename ?? url.lastPathComponent
        return try await store(temp, named: suggested, mime: http.mimeType, title: title, folder: folder)
    }

    static func local(_ url: URL, folder: URL) async throws -> Track {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        return try await store(url, named: url.lastPathComponent, mime: nil, title: "", folder: folder)
    }

    private static func store(_ source: URL, named: String, mime: String?,
                              title: String, folder: URL) async throws -> Track {
        let fm = FileManager.default
        let properties = try source.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
        guard properties.isRegularFile == true, let size = properties.fileSize, size > 0 else {
            throw LibraryError.badAudio
        }
        guard size < maxBytes else { throw LibraryError.tooLarge }
        let file = URL(fileURLWithPath: named)
        let types = ["audio/mpeg":"mp3", "audio/mp4":"m4a", "audio/x-m4a":"m4a",
                     "audio/wav":"wav", "audio/x-wav":"wav", "audio/aac":"aac",
                     "audio/flac":"flac", "audio/x-flac":"flac", "audio/x-aiff":"aiff"]
        let supported = ["m4a", "mp3", "aac", "wav", "aiff", "aif", "caf", "flac", "mp4"]
        let suffix = file.pathExtension.lowercased()
        guard let ext = supported.contains(suffix) ? suffix : types[mime ?? ""] else {
            throw LibraryError.badAudio
        }
        let id = UUID()
        let out = folder.appendingPathComponent(id.uuidString).appendingPathExtension(ext)
        try Task.checkCancellation()
        try fm.copyItem(at: source, to: out)
        do {
            try fm.setAttributes([.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication],
                                 ofItemAtPath: out.path)
            guard let audio = try? AVAudioPlayer(contentsOf: out),
                  audio.duration.isFinite, audio.duration > 0 else { throw LibraryError.badAudio }
            let asset = AVURLAsset(url: out)
            guard try await asset.loadTracks(withMediaType: .video).isEmpty else { throw LibraryError.badAudio }
            let tags = (try? await asset.load(.commonMetadata)) ?? []
            func read(_ key: AVMetadataIdentifier) async -> String? {
                guard let tag = tags.first(where: { $0.identifier == key }),
                      let value = try? await tag.load(.stringValue) else { return nil }
                let cleaned = value.trimmingCharacters(in: .whitespacesAndNewlines)
                return cleaned.isEmpty ? nil : cleaned
            }
            let custom = title.trimmingCharacters(in: .whitespacesAndNewlines)
            let embedded = await read(.commonIdentifierTitle)
            let artist = await read(.commonIdentifierArtist)
            let fallback = file.deletingPathExtension().lastPathComponent
            try Task.checkCancellation()
            return Track(id: id, title: custom.isEmpty ? (embedded ?? fallback) : custom,
                         artist: artist ?? ext.uppercased(), duration: audio.duration, file: out.lastPathComponent)
        } catch {
            try? fm.removeItem(at: out)
            throw error
        }
    }
}

@MainActor
final class Store: ObservableObject {
    @Published private(set) var library = Library()
    @Published var problem: String?
    @Published private(set) var activity: String?
    @Published private(set) var fraction: Double?
    private var job: Task<Void, Never>?
    private var ready = false
    private let folder = URL.applicationSupportDirectory.appendingPathComponent("Riff", isDirectory: true)
    private var index: URL { folder.appendingPathComponent("library.json") }

    init() {
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            if FileManager.default.fileExists(atPath: index.path) {
                library = try JSONDecoder().decode(Library.self, from: Data(contentsOf: index))
            }
            ready = true
        } catch { problem = LibraryError.unavailable.localizedDescription }
    }

    func location(_ track: Track) -> URL { folder.appendingPathComponent(track.file) }

    @discardableResult
    func update(_ change: (inout Library) throws -> Void) -> Bool {
        do {
            guard ready else { throw LibraryError.unavailable }
            var next = library
            try change(&next)
            try JSONEncoder().encode(next).write(to: index, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            library = next
            return true
        } catch { problem = error.localizedDescription; return false }
    }

    func delete(_ track: Track, player: Player) {
        guard update({ $0.remove(track.id) }) else { return }
        player.forget(track)
        do { try FileManager.default.removeItem(at: location(track)) }
        catch { problem = error.localizedDescription }
    }

    func download(_ link: String, title: String, group: UUID?) {
        start(status: "Downloading audio") { [self] in
            let url = try Library.downloadURL(link)
            let track = try await AudioImport.fetch(url, title: title, folder: folder) { [weak self] value in
                Task { @MainActor in self?.fraction = value }
            }
            save(track, group: group)
        }
    }

    func open(_ urls: [URL], group: UUID?) {
        start(status: "Importing audio") { [self] in
            var errors: [String] = []
            for (offset, url) in urls.enumerated() {
                try Task.checkCancellation()
                activity = "Importing \(offset + 1) of \(urls.count)"
                do {
                    let track = try await AudioImport.local(url, folder: folder)
                    save(track, group: group)
                } catch { errors.append("\(url.lastPathComponent) — \(error.localizedDescription)") }
            }
            if !errors.isEmpty { problem = errors.prefix(4).joined(separator: "\n") }
        }
    }

    func cancel() { job?.cancel() }

    private func save(_ track: Track, group: UUID?) {
        if Task.isCancelled || !update({ $0.insert(track, into: group) }) {
            try? FileManager.default.removeItem(at: location(track))
        }
    }

    private func start(status: String, action: @escaping @MainActor () async throws -> Void) {
        guard ready else { problem = LibraryError.unavailable.localizedDescription; return }
        guard job == nil else { return }
        activity = status
        fraction = nil
        job = Task {
            defer { job = nil; activity = nil; fraction = nil }
            do { try await action() }
            catch { if !Task.isCancelled { problem = error.localizedDescription } }
        }
    }
}
