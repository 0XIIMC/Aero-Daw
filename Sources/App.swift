import SwiftUI

@main struct AeroApp: App {
    @StateObject private var store = Store()
    var body: some Scene { WindowGroup { RootView().environmentObject(store).preferredColorScheme(.dark) } }
}

extension View {
    func glass() -> some View {
        padding(8)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(LinearGradient(colors: [.white.opacity(0.8), .cyan.opacity(0.2)], startPoint: .top, endPoint: .bottom)))
    }
}
struct Gloss: ButtonStyle {
    var active = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.caption.bold()).foregroundColor(.white)
            .padding(.horizontal, 11).padding(.vertical, 7)
            .background(LinearGradient(colors: active ? [.mint, .green] : [.cyan, .blue], startPoint: .top, endPoint: .bottom), in: Capsule())
            .overlay(Capsule().fill(.white.opacity(0.3)).frame(height: 12).padding(.horizontal, 5), alignment: .top)
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}

struct RootView: View {
    @EnvironmentObject var store: Store
    @State private var view = 0
    @State private var exported: URL?

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.35, green: 0.75, blue: 0.95), Color(red: 0, green: 0.22, blue: 0.42), Color(red: 0, green: 0.35, blue: 0.3)], startPoint: .top, endPoint: .bottom).ignoresSafeArea()
            VStack(spacing: 6) {
                transport
                picker
                Group {
                    if view == 1 { MixerView() }
                    else if view == 2 { SongView() }
                    else if store.track == 3 { DrumView() }
                    else { PianoRoll().id(store.track) }
                }.frame(maxWidth: .infinity, maxHeight: .infinity).glass()
            }.padding(6)
        }
    }
    var transport: some View {
        HStack {
            Text("AERO DAW").font(.headline.italic()).foregroundColor(.white)
            Button(store.playing ? "Stop" : "Play") { store.toggle() }.buttonStyle(Gloss(active: store.playing))
            Button(store.songMode ? "Song" : "Loop") { store.songMode.toggle(); store.sync() }.buttonStyle(Gloss())
            Button("−") { store.edit { $0.tempo = max(50, $0.tempo - 2) } }.buttonStyle(Gloss())
            Text("\(Int(store.project.tempo)) BPM").font(.caption.monospacedDigit())
            Button("+") { store.edit { $0.tempo = min(200, $0.tempo + 2) } }.buttonStyle(Gloss())
            Spacer()
            Button("Undo") { store.undo() }.buttonStyle(Gloss())
            Button("Redo") { store.redo() }.buttonStyle(Gloss())
            Button("Export") { exported = store.audio.export(store.project) }.buttonStyle(Gloss())
            if let url = exported { ShareLink("Share", item: url).font(.caption.bold()) }
        }.glass()
    }
    var picker: some View {
        HStack {
            ForEach(0..<4, id: \.self) { i in
                Button(trackNames[i]) { store.track = i; view = 0 }.buttonStyle(Gloss(active: store.track == i && view == 0))
            }
            Button("Mixer") { view = 1 }.buttonStyle(Gloss(active: view == 1))
            Button("Arrange") { view = 2 }.buttonStyle(Gloss(active: view == 2))
            Spacer()
            ForEach(0..<4, id: \.self) { i in
                Button(["A", "B", "C", "D"][i]) { store.pattern = i; store.sync() }.buttonStyle(Gloss(active: store.pattern == i))
            }
        }
    }
}
