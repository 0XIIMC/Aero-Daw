import SwiftUI

@main struct AeroApp: App {
    @StateObject private var store = Store()
    var body: some Scene { WindowGroup { RootView().environmentObject(store).preferredColorScheme(.light) } }
}

extension View {
    func glass() -> some View {
        padding(8)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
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
    @State private var view = 3
    @State private var exported: URL?

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.45, green: 0.8, blue: 1), Color(red: 0.85, green: 0.97, blue: 1), Color(red: 0.55, green: 0.85, blue: 0.45)], startPoint: .top, endPoint: .bottom).ignoresSafeArea()
            GeometryReader { g in
                ForEach(0..<9, id: \.self) { i in
                    Circle().stroke(.white.opacity(0.7), lineWidth: 2)
                        .background(Circle().fill(.white.opacity(0.15)))
                        .frame(width: CGFloat(30 + i * 37 % 90))
                        .position(x: g.size.width * CGFloat(i * 29 % 100) / 100, y: g.size.height * CGFloat(i * 47 % 100) / 100)
                }
            }.ignoresSafeArea().allowsHitTesting(false)
            VStack(spacing: 6) {
                transport
                picker
                Group {
                    if view == 3 { RackView(open: { view = 0 }) }
                    else if view == 1 { MixerView() }
                    else if view == 2 { SongView() }
                    else if store.track == 3 { DrumView() }
                    else { PianoRoll().id(store.track) }
                }.frame(maxWidth: .infinity, maxHeight: .infinity).padding(6)
                .background(Color(red: 0.03, green: 0.16, blue: 0.3).opacity(0.88), in: RoundedRectangle(cornerRadius: 16))
                .environment(\.colorScheme, .dark)
            }.padding(6)
        }
    }
    var transport: some View {
        HStack {
            Text("AERO DAW").font(.headline.italic()).foregroundColor(.blue)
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
            Button("Rack") { view = 3 }.buttonStyle(Gloss(active: view == 3))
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
