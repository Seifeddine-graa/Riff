import SwiftUI
import UniformTypeIdentifiers

@main
@MainActor
struct RiffApp: App {
    @StateObject private var store: Store
    @StateObject private var player: Player

    init() {
        let library = Store()
        _store = StateObject(wrappedValue: library)
        _player = StateObject(wrappedValue: Player(store: library))
    }

    var body: some Scene {
        WindowGroup {
            Home()
                .environmentObject(store)
                .environmentObject(player)
                .tint(.lime)
                .preferredColorScheme(.dark)
        }
    }
}

extension Color {
    static let lime = Color(red: 0.78, green: 1, blue: 0.31)
    static let ink = Color(red: 0.06, green: 0.065, blue: 0.08)
    static let panel = Color(white: 0.125)
    static let lilac = Color(red: 0.76, green: 0.68, blue: 1)
}

private enum Shelf: String, CaseIterable {
    case music = "Songs", playlists = "Playlists", folders = "Folders"
    var kind: GroupKind? {
        switch self {
        case .music: return nil
        case .playlists: return .playlist
        case .folders: return .folder
        }
    }
}

private struct Naming: Identifiable {
    var id = UUID()
    let kind: GroupKind
    var group: Crate?
    var first: UUID?
}

struct Home: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var player: Player
    @State private var shelf = Shelf.music
    @State private var selected: UUID?
    @State private var query = ""
    @State private var naming: Naming?
    @State private var name = ""
    @State private var deleting: Track?
    @State private var removing: Crate?
    @State private var showingDownload = false
    @State private var picking = false
    @State private var expanded = false
    @State private var editMode = EditMode.inactive
    @State private var search = false
    @State private var destination: UUID?

    private var group: Crate? { store.library.groups.first { $0.id == selected } }
    private var tracks: [Track] {
        let items = selected.map { store.library.members($0) } ?? store.library.tracks
        return query.isEmpty ? items : items.filter {
            $0.title.localizedCaseInsensitiveContains(query) || $0.artist.localizedCaseInsensitiveContains(query)
        }
    }
    private var groups: [Crate] {
        store.library.groups.filter {
            $0.kind == shelf.kind && (query.isEmpty || $0.name.localizedCaseInsensitiveContains(query))
        }
    }
    private var isSongs: Bool { group != nil || shelf == .music }

    var body: some View {
        VStack(spacing: 0) {
            header.padding(.horizontal, 20).padding(.vertical, 12)
            if let activity = store.activity {
                HStack {
                    ProgressView(value: store.fraction).frame(maxWidth: 72)
                    Text(activity).font(.subheadline)
                    Spacer()
                    Button("Cancel") { store.cancel() }
                }.padding().background(Color.panel)
            }
            if isSongs { songs } else { collections }
            if player.current != nil {
                MiniPlayer { expanded = true }
                    .padding(.horizontal, 12).padding(.bottom, 6)
            }
        }
        .background(Color.ink.ignoresSafeArea())
        .environment(\.editMode, $editMode)
        .sheet(isPresented: $expanded) { NowPlaying() }
        .sheet(isPresented: $showingDownload) { DownloadForm(destination: destination) }
        .fileImporter(isPresented: $picking, allowedContentTypes: [.audio], allowsMultipleSelection: true) { result in
            do { store.open(try result.get(), group: destination) }
            catch { store.problem = error.localizedDescription }
        }
        .alert(naming?.group == nil ? "New \(naming?.kind.label ?? "")" : "Rename",
               isPresented: visible($naming), presenting: naming) { item in
            TextField("Name", text: $name)
            Button("Save") {
                store.update { try $0.saveGroup(name, kind: item.kind, editing: item.group?.id, first: item.first) }
                query = ""
            }.disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            Button("Cancel", role: .cancel) {}
        }
        .alert("Delete from library?", isPresented: visible($deleting), presenting: deleting) { track in
            Button("Delete", role: .destructive) { store.delete(track, player: player) }
            Button("Cancel", role: .cancel) {}
        } message: { track in
            Text("This deletes “\(track.title)” from Riff, including its audio file and all playlist and folder entries.")
        }
        .alert("Delete \(removing?.kind.label ?? "")?", isPresented: visible($removing), presenting: removing) { item in
            Button("Delete", role: .destructive) { store.update { $0.groups.removeAll { $0.id == item.id } } }
            Button("Cancel", role: .cancel) {}
        } message: { item in Text("All songs in “\(item.name)” will stay in your library.") }
        .alert("Riff", isPresented: visible($store.problem)) {
            Button("OK") {}
        } message: { Text(store.problem ?? "") }
        .onChange(of: player.problem) { _, error in
            if let error { expanded = false; store.problem = error; player.problem = nil }
        }
    }

    private func visible<T>(_ item: Binding<T?>) -> Binding<Bool> {
        Binding(get: { item.wrappedValue != nil }, set: { if !$0 { item.wrappedValue = nil } })
    }

    private func change(_ shelf: Shelf, group: UUID? = nil) {
        self.shelf = shelf
        selected = group
        query = ""
        search = false
        editMode = .inactive
    }

    private func prompt(_ item: Naming) {
        name = item.group?.name ?? ""
        naming = item
    }

    private var header: some View {
        VStack(spacing: 18) {
            HStack(spacing: 16) {
                if let group {
                    Button { change(shelf) } label: { Image(systemName: "chevron.left") }
                        .accessibilityLabel("Back")
                    Text(group.name).font(.title2.bold()).lineLimit(1)
                } else {
                    Image(systemName: "waveform").font(.title.bold()).foregroundStyle(Color.lime)
                    Text("Riff").font(.system(size: 38, weight: .black, design: .rounded)).tracking(-1.8)
                }
                Spacer()
                if editMode.isEditing {
                    Button("Done") { editMode = .inactive }
                } else {
                    Button { search.toggle(); query = "" } label: {
                        Image(systemName: search ? "xmark" : "magnifyingglass").font(.title3)
                    }.foregroundStyle(.white).accessibilityLabel(search ? "Close search" : "Search")
                    Menu {
                        importOptions
                        if group == nil {
                            Divider()
                            createOptions
                        }
                    } label: {
                        Image(systemName: "plus").font(.title3.bold()).frame(width: 44, height: 44)
                            .foregroundStyle(Color.ink).background(Color.lime, in: Circle())
                    }.accessibilityLabel("Add")
                }
            }
            if group == nil {
                HStack(spacing: 4) {
                    ForEach(Shelf.allCases, id: \.self) { tab in
                        Button { change(tab) } label: {
                            Text(tab.rawValue).font(.subheadline.bold()).frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                                .foregroundStyle(tab == shelf ? Color.ink : Color.white)
                                .background(tab == shelf ? Color.white : Color.clear, in: Capsule())
                        }
                    }
                }.padding(4).background(Color.panel, in: Capsule())
            }
            if search {
                TextField("Search \(group?.name ?? shelf.rawValue)", text: $query)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                    .padding(12).background(Color.panel, in: RoundedRectangle(cornerRadius: 12))
            }
        }
    }

    @ViewBuilder private var importOptions: some View {
        Button { destination = selected; showingDownload = true } label: {
            Label("Download from link", systemImage: "arrow.down.circle")
        }.disabled(store.activity != nil)
        Button { destination = selected; picking = true } label: {
            Label("Import from Files", systemImage: "doc.badge.plus")
        }.disabled(store.activity != nil)
    }

    @ViewBuilder private var createOptions: some View {
        Button { prompt(Naming(kind: .playlist)) } label: {
            Label("New playlist", systemImage: "music.note.list")
        }
        Button { prompt(Naming(kind: .folder)) } label: {
            Label("New folder", systemImage: "folder.badge.plus")
        }
    }

    @ViewBuilder private var songs: some View {
        let items = tracks
        if items.isEmpty {
            if !query.isEmpty { ContentUnavailableView.search(text: query) }
            else {
                ScrollView {
                    VStack(spacing: 15) {
                        Sleeve(seed: 0).frame(width: 166, height: 166).rotationEffect(.degrees(-8))
                            .padding(.vertical, 24)
                        Text(group == nil ? "Start your collection" : "Add your first song")
                            .font(.title2.bold())
                        Text(group == nil ? "Save audio on your iPhone and listen offline." :
                             "Import audio here or use ••• beside a song in Songs to add it.")
                            .foregroundStyle(.secondary).multilineTextAlignment(.center)
                        Menu { importOptions } label: {
                            Label("Add music", systemImage: "plus").font(.headline)
                                .padding(.horizontal, 24).padding(.vertical, 14)
                                .foregroundStyle(Color.ink).background(Color.lime, in: Capsule())
                        }.padding(.top, 8)
                    }.padding(28)
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        } else {
            HStack(spacing: 18) {
                Text("\(items.count) \(items.count == 1 ? "song" : "songs")").foregroundStyle(.secondary)
                Spacer()
                if group != nil && !search && !editMode.isEditing {
                    Button("Reorder") { editMode = .active }
                }
                Button {
                    let mixed = items.shuffled()
                    if let first = mixed.first { player.play(first, in: mixed) }
                } label: { Image(systemName: "shuffle") }.accessibilityLabel("Shuffle")
                Button { if let first = items.first { player.play(first, in: items) } } label: {
                    Label("Play", systemImage: "play.fill")
                }
            }.font(.subheadline.bold()).padding(.horizontal, 22).padding(.vertical, 10)
            List {
                ForEach(items) { track in
                    HStack(spacing: 12) {
                        Button { player.play(track, in: items) } label: {
                            HStack(spacing: 12) {
                                Sleeve(seed: track.id.uuid.0).frame(width: 52, height: 52)
                                SongName(track: track, active: track.id == player.current?.id)
                                Spacer()
                                Text(track.duration.clock).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                            }.contentShape(Rectangle())
                        }.buttonStyle(.plain)
                        Menu { trackActions(track) } label: {
                            Image(systemName: "ellipsis").frame(width: 32, height: 44)
                        }.accessibilityLabel("Manage \(track.title)")
                    }
                    .listRowBackground(Color.clear).listRowSeparator(.hidden)
                    .moveDisabled(group == nil || search)
                }
                .onMove { from, to in
                    guard let selected, !search else { return }
                    store.update { library in
                        if let i = library.groups.firstIndex(where: { $0.id == selected }) {
                            library.groups[i].tracks.move(fromOffsets: from, toOffset: to)
                        }
                    }
                }
            }.listStyle(.plain).scrollContentBackground(.hidden)
        }
    }

    @ViewBuilder private func trackActions(_ track: Track) -> some View {
        ForEach([GroupKind.playlist, .folder], id: \.self) { kind in
            Menu(kind == .playlist ? "Playlists" : "Folders") {
                ForEach(store.library.groups.filter { $0.kind == kind }) { item in
                    let contains = item.tracks.contains(track.id)
                    Button {
                        store.update { $0.setMembership(track.id, in: item.id, included: !contains) }
                    } label: { Label(item.name, systemImage: contains ? "checkmark" : "plus") }
                }
                Button("New \(kind.label.lowercased())…") { prompt(Naming(kind: kind, first: track.id)) }
            }
        }
        Divider()
        if let group {
            Button("Remove from \(group.kind.label.lowercased())", role: .destructive) {
                store.update { $0.setMembership(track.id, in: group.id, included: false) }
            }
        } else {
            Button("Delete from library", role: .destructive) { deleting = track }
        }
    }

    @ViewBuilder private var collections: some View {
        if let kind = shelf.kind {
            if groups.isEmpty && !query.isEmpty { ContentUnavailableView.search(text: query) }
            else {
                List {
                    Button { prompt(Naming(kind: kind)) } label: {
                        Label("New \(kind.label.lowercased())", systemImage: "plus.circle.fill")
                            .font(.headline).padding(.vertical, 10)
                    }.listRowBackground(Color.clear)
                    ForEach(groups) { item in
                        HStack {
                            Button { change(shelf, group: item.id) } label: {
                                HStack(spacing: 14) {
                                    Image(systemName: kind.symbol).font(.title2)
                                        .foregroundStyle(Color.ink).frame(width: 56, height: 56)
                                        .background(kind == .folder ? Color.lilac : Color.lime,
                                                    in: RoundedRectangle(cornerRadius: 14))
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(item.name).font(.headline).lineLimit(1)
                                        Text("\(item.tracks.count) \(item.tracks.count == 1 ? "song" : "songs")")
                                            .font(.subheadline).foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                }.contentShape(Rectangle())
                            }.buttonStyle(.plain)
                            Menu {
                                Button("Rename") { prompt(Naming(kind: kind, group: item)) }
                                Button("Delete", role: .destructive) { removing = item }
                            } label: { Image(systemName: "ellipsis").frame(width: 44, height: 44) }
                                .accessibilityLabel("Manage \(item.name)")
                        }.listRowBackground(Color.clear)
                    }
                }.listStyle(.plain).scrollContentBackground(.hidden)
            }
        }
    }
}
