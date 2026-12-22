import Foundation

let one = Track(id: UUID(), title: "North", artist: "Riff", duration: 94, file: "1.mp3")
let two = Track(id: UUID(), title: "South", artist: "Riff", duration: 62, file: "2.wav")
var library = Library()
try library.saveGroup("  Road  ", kind: .playlist)
try library.saveGroup("Road", kind: .folder)
let playlist = library.groups[0].id
let folder = library.groups[1].id
precondition(library.groups[0].name == "Road")
do {
    try library.saveGroup("road", kind: .playlist)
    fatalError("Duplicate playlist accepted")
} catch LibraryError.invalidName {}
library.insert(one, into: playlist)
library.insert(two, into: playlist)
library.setMembership(one.id, in: playlist, included: true)
library.setMembership(two.id, in: folder, included: true)
precondition(library.members(playlist) == [one, two])
precondition(library.members(folder) == [two])
precondition(library.tracks == [two, one])
try library.saveGroup("Offline", kind: .folder, editing: folder)
let data = try JSONEncoder().encode(library)
var restored = try JSONDecoder().decode(Library.self, from: data)
precondition(restored.groups[1].name == "Offline")
precondition(restored.members(playlist) == [one, two])
restored.setMembership(two.id, in: folder, included: false)
precondition(restored.tracks.count == 2 && restored.members(folder).isEmpty)
restored.setMembership(two.id, in: folder, included: true)
restored.remove(two.id)
precondition(restored.members(folder).isEmpty && restored.members(playlist) == [one])
restored.groups.removeAll()
precondition(restored.tracks == [one])
for link in ["file:///tmp/test", "http://example.org/t.mp3", "https://", "https://me@example.org/a.mp3"] {
    precondition((try? Library.downloadURL(link)) == nil)
}
let valid = try Library.downloadURL(" https://example.org/music?a=1 \n")
precondition(valid.query == "a=1")
precondition(one.duration.clock == "1:34")
print("Library tests passed.")
