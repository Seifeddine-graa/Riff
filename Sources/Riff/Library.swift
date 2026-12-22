import Foundation

struct Track: Identifiable, Codable, Hashable {
    let id: UUID
    var title: String
    let artist: String
    let duration: TimeInterval
    let file: String
}

enum GroupKind: String, Codable {
    case folder, playlist
    var label: String { self == .folder ? "Folder" : "Playlist" }
    var symbol: String { self == .folder ? "folder.fill" : "music.note.list" }
}

struct Crate: Identifiable, Codable {
    var id = UUID()
    var name: String
    let kind: GroupKind
    var tracks: [UUID] = []
}

enum LibraryError: LocalizedError {
    case invalidName, invalidLink, badAudio, tooLarge, unavailable, http(Int)
    var errorDescription: String? {
        switch self {
        case .invalidName: return "Enter a name that isn’t already in use here."
        case .invalidLink: return "Paste an HTTPS link to an audio file."
        case .badAudio: return "This file can’t be played. Use a direct link to audio such as MP3, M4A or WAV. Web pages and protected streams won’t work."
        case .tooLarge: return "Choose a file smaller than 300 MB."
        case .unavailable: return "The library couldn’t be opened. Existing files have been preserved. Try reopening Riff."
        case .http(let code): return "The server returned HTTP \(code). Check the download link and try again."
        }
    }
}

struct Library: Codable {
    var tracks: [Track] = []
    var groups: [Crate] = []

    static func downloadURL(_ input: String) throws -> URL {
        guard let url = URL(string: input.trimmingCharacters(in: .whitespacesAndNewlines)),
              url.scheme?.lowercased() == "https", url.host?.isEmpty == false,
              url.user == nil, url.password == nil else { throw LibraryError.invalidLink }
        return url
    }

    func members(_ id: UUID) -> [Track] {
        guard let group = groups.first(where: { $0.id == id }) else { return [] }
        let lookup = Dictionary(tracks.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return group.tracks.compactMap { lookup[$0] }
    }

    mutating func saveGroup(_ input: String, kind: GroupKind, editing: UUID? = nil, first: UUID? = nil) throws {
        let name = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, !groups.contains(where: {
            $0.id != editing && $0.kind == kind && $0.name.localizedCaseInsensitiveCompare(name) == .orderedSame
        }) else { throw LibraryError.invalidName }
        if let editing {
            if let i = groups.firstIndex(where: { $0.id == editing }) { groups[i].name = name }
        } else {
            var group = Crate(name: name, kind: kind)
            if let first, tracks.contains(where: { $0.id == first }) { group.tracks = [first] }
            groups.append(group)
        }
    }

    mutating func setMembership(_ track: UUID, in group: UUID, included: Bool) {
        guard let i = groups.firstIndex(where: { $0.id == group }),
              tracks.contains(where: { $0.id == track }) else { return }
        if !included { groups[i].tracks.removeAll { $0 == track } }
        else if !groups[i].tracks.contains(track) { groups[i].tracks.append(track) }
    }

    mutating func insert(_ track: Track, into group: UUID?) {
        tracks.insert(track, at: 0)
        if let group { setMembership(track.id, in: group, included: true) }
    }

    mutating func remove(_ id: UUID) {
        tracks.removeAll { $0.id == id }
        for i in groups.indices { groups[i].tracks.removeAll { $0 == id } }
    }
}

extension TimeInterval {
    var clock: String {
        let seconds = isFinite ? Int(max(0, self)) : 0
        return String(format: "%d:%02d", seconds / 60, seconds % 60)
    }
}
