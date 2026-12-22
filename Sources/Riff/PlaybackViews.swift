import SwiftUI

struct Sleeve: View {
    let seed: UInt8
    private var hue: Color {
        let colors: [Color] = [.lime, .lilac, .orange, .mint, .pink, .cyan]
        return colors[Int(seed) % colors.count]
    }

    var body: some View {
        GeometryReader { proxy in
            let size = min(proxy.size.width, proxy.size.height)
            ZStack {
                LinearGradient(colors: [hue, hue.opacity(0.78)], startPoint: .topLeading, endPoint: .bottomTrailing)
                ZStack {
                    Circle().fill(AngularGradient(colors: [.black, Color(white: 0.25), .black,
                                                          .ink, Color(white: 0.24), .black],
                                                   center: .center))
                    ForEach(0..<8, id: \.self) { index in
                        Circle().stroke(.white.opacity(0.13), lineWidth: size * 0.004)
                            .padding(size * (0.04 + CGFloat(index) * 0.031))
                    }
                    Circle().fill(hue).frame(width: size * 0.37)
                    Image(systemName: "waveform").font(.system(size: size * 0.19, weight: .heavy))
                        .foregroundStyle(Color.ink)
                }.padding(size * 0.075)
                    .rotationEffect(.degrees(Double(seed % 8) * 9 - 18))
            }
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: size * 0.14, style: .continuous))
        }.aspectRatio(1, contentMode: .fit).accessibilityHidden(true)
    }
}

struct SongName: View {
    let track: Track
    let active: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(track.title).font(.headline).foregroundStyle(active ? Color.lime : .white)
            Text(track.artist).font(.subheadline).foregroundStyle(.secondary)
        }.lineLimit(1)
    }
}

struct MiniPlayer: View {
    @EnvironmentObject private var player: Player
    var open: () -> Void
    var body: some View {
        if let track = player.current {
            HStack(spacing: 8) {
                Button(action: open) {
                    HStack(spacing: 12) {
                        Sleeve(seed: track.id.uuid.0).frame(width: 44, height: 44)
                        SongName(track: track, active: false)
                        Spacer()
                    }.contentShape(Rectangle())
                }.buttonStyle(.plain)
                Button { player.toggle() } label: {
                    Image(systemName: player.playing ? "pause.fill" : "play.fill").frame(width: 44, height: 44)
                }.accessibilityLabel(player.playing ? "Pause" : "Play")
                Button { player.next() } label: {
                    Image(systemName: "forward.fill").frame(width: 44, height: 44)
                }.accessibilityLabel("Next song")
            }.font(.title3).padding(12)
                .overlay(alignment: .bottom) {
                    ProgressView(value: min(player.position, track.duration), total: track.duration)
                }
                .background(Color(white: 0.16))
                .clipShape(RoundedRectangle(cornerRadius: 20))
        }
    }
}

struct NowPlaying: View {
    @EnvironmentObject private var player: Player
    @Environment(\.dismiss) private var dismiss
    @State private var scrub: Double?

    var body: some View {
        ScrollView {
            if let track = player.current {
                VStack(spacing: 24) {
                    HStack {
                        Button { dismiss() } label: { Image(systemName: "chevron.down") }
                            .accessibilityLabel("Close player")
                        Spacer()
                        Text("NOW PLAYING").font(.caption.bold()).tracking(2)
                        Spacer()
                        Button { player.repeatAll.toggle() } label: {
                            Image(systemName: "repeat").foregroundStyle(player.repeatAll ? Color.lime : .secondary)
                        }.accessibilityLabel(player.repeatAll ? "Turn repeat off" : "Repeat queue")
                    }.font(.title3).foregroundStyle(.white)
                    Sleeve(seed: track.id.uuid.0).frame(maxWidth: 350).padding(10)
                    VStack(spacing: 6) {
                        Text(track.title).font(.title.bold()).lineLimit(2)
                        Text(track.artist).foregroundStyle(.secondary)
                    }.multilineTextAlignment(.center)
                    VStack {
                        Slider(value: Binding(get: { scrub ?? min(player.position, track.duration) },
                                              set: { scrub = $0 }), in: 0...track.duration) { editing in
                            if !editing, let scrub { player.seek(scrub); self.scrub = nil }
                        }.accessibilityLabel("Playback position")
                        HStack {
                            Text((scrub ?? player.position).clock)
                            Spacer()
                            Text(track.duration.clock)
                        }.font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    }
                    HStack(spacing: 48) {
                        Button { player.previous() } label: { Image(systemName: "backward.fill") }
                            .accessibilityLabel("Previous song")
                        Button { player.toggle() } label: {
                            Image(systemName: player.playing ? "pause.fill" : "play.fill")
                                .foregroundStyle(Color.ink).frame(width: 76, height: 76)
                                .background(Color.lime, in: Circle())
                        }.accessibilityLabel(player.playing ? "Pause" : "Play")
                        Button { player.next() } label: { Image(systemName: "forward.fill") }
                            .accessibilityLabel("Next song")
                    }.font(.title).foregroundStyle(.white)
                    Divider()
                    Text("Queue").font(.headline).frame(maxWidth: .infinity, alignment: .leading)
                    LazyVStack(spacing: 18) {
                        ForEach(player.queue) { item in
                            Button { player.play(item, in: player.queue) } label: {
                                HStack {
                                    SongName(track: item, active: item.id == track.id)
                                    Spacer()
                                    if item.id == track.id { Image(systemName: "waveform").foregroundStyle(Color.lime) }
                                }.contentShape(Rectangle())
                            }.buttonStyle(.plain)
                        }
                    }
                }.padding(26).onChange(of: track.id) { _, _ in scrub = nil }
            }
        }.background(Color.ink.ignoresSafeArea()).presentationDragIndicator(.visible)
    }
}

struct DownloadForm: View {
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss
    @State var destination: UUID?
    @State private var link = ""
    @State private var title = ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("https://example.org/song.mp3", text: $link)
                        .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                    TextField("Song title (optional)", text: $title)
                } header: {
                    Text("Direct audio link")
                } footer: {
                    Text("Use a file you have permission to download, under 300 MB. Keep Riff open until it finishes. Streaming pages and video links aren’t supported.")
                }
                Section {
                    Picker("Save to", selection: $destination) {
                        Text("Songs only").tag(nil as UUID?)
                        ForEach(store.library.groups) { item in
                            Label(item.name, systemImage: item.kind.symbol).tag(Optional(item.id))
                        }
                    }
                } footer: { Text("All downloads also appear in Songs.") }
                Button {
                    store.download(link, title: title, group: destination)
                    dismiss()
                } label: { Label("Download", systemImage: "arrow.down.circle.fill") }
                    .disabled((try? Library.downloadURL(link)) == nil || store.activity != nil)
            }
            .navigationTitle("Download music").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
    }
}
