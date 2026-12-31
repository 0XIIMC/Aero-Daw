import SwiftUI

let cw: CGFloat = 30, rh: CGFloat = 22, top = 84

struct Playhead: View {
    @EnvironmentObject var store: Store
    let width: CGFloat
    var body: some View {
        TimelineView(.animation) { _ in
            Rectangle().fill(.white).frame(width: 2)
                .offset(x: CGFloat(store.audio.position.truncatingRemainder(dividingBy: Double(steps))) * width)
                .opacity(store.playing ? 1 : 0)
        }.allowsHitTesting(false)
    }
}

struct PianoRoll: View {
    @EnvironmentObject var store: Store
    @State private var length = 2
    var body: some View {
        VStack(spacing: 4) {
            Picker("Length", selection: $length) {
                ForEach([1, 2, 4, 8], id: \.self) { Text("1/\(16 / $0)").tag($0) }
            }.pickerStyle(.segmented).frame(width: 240)
            ScrollViewReader { proxy in
                ScrollView([.horizontal, .vertical]) {
                    HStack(spacing: 0) {
                        keys
                        ZStack(alignment: .topLeading) {
                            grid
                            ForEach(store.notes) { NoteView(note: $0) }
                            Playhead(width: cw)
                        }.frame(width: cw * CGFloat(steps), height: rh * 61)
                    }
                }.onAppear { proxy.scrollTo(store.track == 1 ? 36 : 60, anchor: .leading) }
            }
        }
    }
    var keys: some View {
        VStack(spacing: 0) {
            ForEach(0..<61, id: \.self) { row in
                let p = top - row
                let black = [1, 3, 6, 8, 10].contains(p % 12)
                Text(p % 12 == 0 ? "C\(p / 12 - 1)" : "").font(.caption2).foregroundColor(.black)
                    .frame(width: 36, height: rh).background(black ? Color.gray : Color.white).id(p)
            }
        }
    }
    var grid: some View {
        Canvas { g, size in
            for row in 0..<61 {
                let black = [1, 3, 6, 8, 10].contains((top - row) % 12)
                g.fill(Path(CGRect(x: 0, y: CGFloat(row) * rh, width: size.width, height: rh - 1)), with: .color(.white.opacity(black ? 0.05 : 0.13)))
            }
            for s in 0...steps {
                g.fill(Path(CGRect(x: CGFloat(s) * cw, y: 0, width: 1, height: size.height)), with: .color(.white.opacity(s % 4 == 0 ? 0.55 : 0.15)))
            }
        }
        .contentShape(Rectangle())
        .gesture(SpatialTapGesture().onEnded { tap in
            let start = min(steps - 1, max(0, Int(tap.location.x / cw)))
            let pitch = top - Int(tap.location.y / rh)
            store.editNotes { $0.append(Note(pitch: pitch, start: start, length: min(length, steps - start))) }
        })
    }
}

struct NoteView: View {
    @EnvironmentObject var store: Store
    let note: Note
    @GestureState private var move = CGSize.zero
    @GestureState private var stretch: CGFloat = 0
    var body: some View {
        let width = max(cw * 0.8, cw * CGFloat(note.length) + stretch - 2)
        RoundedRectangle(cornerRadius: 6)
            .fill(LinearGradient(colors: [.white, .mint, .green], startPoint: .top, endPoint: .bottom))
            .frame(width: width, height: rh - 2)
            .onTapGesture { store.editNotes { $0.removeAll { $0.id == note.id } } }
            .gesture(DragGesture()
                .updating($move) { v, s, _ in s = v.translation }
                .onEnded { v in
                    change { n in
                        n.start = min(steps - n.length, max(0, n.start + Int((v.translation.width / cw).rounded())))
                        n.pitch = min(top, max(top - 60, n.pitch - Int((v.translation.height / rh).rounded())))
                    }
                })
            .overlay(alignment: .trailing) {
                Capsule().fill(.blue).frame(width: 7, height: rh - 6)
                    .frame(width: 14).contentShape(Rectangle())
                    .highPriorityGesture(DragGesture(coordinateSpace: .global)
                        .updating($stretch) { v, s, _ in s = v.translation.width }
                        .onEnded { v in
                            change { n in n.length = min(steps - n.start, max(1, n.length + Int((v.translation.width / cw).rounded()))) }
                        })
            }
            .offset(x: CGFloat(note.start) * cw + move.width, y: CGFloat(top - note.pitch) * rh + move.height)
    }
    func change(_ f: (inout Note) -> Void) {
        store.editNotes { list in
            if let i = list.firstIndex(where: { $0.id == note.id }) { f(&list[i]) }
        }
    }
}

struct DrumView: View {
    @EnvironmentObject var store: Store
    var body: some View {
        ScrollView([.horizontal, .vertical]) {
            ZStack(alignment: .topLeading) {
                VStack(spacing: 6) {
                    ForEach(0..<8, id: \.self) { row in
                        HStack(spacing: 3) {
                            ForEach(0..<steps, id: \.self) { pad(row, $0) }
                        }
                    }
                }
                Playhead(width: 33)
            }
            HStack { Text("Rows: " + drumNames.joined(separator: " · ")).font(.caption); Spacer() }
        }
    }
    func pad(_ row: Int, _ s: Int) -> some View {
        let on = store.notes.contains { $0.pitch == row && $0.start == s }
        return RoundedRectangle(cornerRadius: 7)
            .fill(on ? Color.mint : Color.white.opacity(s / 4 % 2 == 0 ? 0.28 : 0.13))
            .frame(width: 30, height: 30)
            .onTapGesture {
                store.editNotes { list in
                    if on { list.removeAll { $0.pitch == row && $0.start == s } }
                    else { list.append(Note(pitch: row, start: s, length: 1)) }
                }
            }
    }
}

struct MixerView: View {
    @EnvironmentObject var store: Store
    var body: some View {
        VStack {
            ForEach(0..<4, id: \.self) { i in
                let c = store.project.channels[i]
                HStack {
                    Text(trackNames[i]).frame(width: 60)
                    Text("Vol")
                    Slider(value: Binding(get: { c.volume }, set: { v in store.edit { $0.channels[i].volume = v } }), in: 0...1, step: 0.05)
                    Text("Pan")
                    Slider(value: Binding(get: { c.pan }, set: { v in store.edit { $0.channels[i].pan = v } }), in: -1...1, step: 0.1).frame(width: 160)
                    Button("Mute") { store.edit { $0.channels[i].mute.toggle() } }.buttonStyle(Gloss(active: c.mute))
                }
            }
        }.tint(.mint)
    }
}

struct SongView: View {
    @EnvironmentObject var store: Store
    var body: some View {
        VStack(spacing: 14) {
            Text("Tap a block to change its pattern. Set the top button to Song to hear it.").font(.caption)
            HStack {
                ForEach(store.project.song.indices, id: \.self) { i in
                    Button(["A", "B", "C", "D"][store.project.song[i]]) {
                        store.edit { $0.song[i] = ($0.song[i] + 1) % 4 }
                    }.buttonStyle(Gloss(active: store.project.song[i] == store.pattern))
                }
            }
        }
    }
}

struct RackView: View {
    @EnvironmentObject var store: Store
    let open: () -> Void
    @State private var page = 0
    var body: some View {
        VStack(spacing: 8) {
            Picker("Bar", selection: $page) { Text("Bar 1").tag(0); Text("Bar 2").tag(1) }
                .pickerStyle(.segmented).frame(width: 200)
            ForEach(0..<4, id: \.self) { row($0) }
        }
    }
    func row(_ t: Int) -> some View {
        let c = store.project.channels[t]
        return HStack(spacing: 4) {
            Button(trackNames[t]) { store.track = t; open() }.buttonStyle(Gloss(active: !c.mute)).frame(width: 70)
            Menu(presets[t][c.preset ?? 0]) {
                ForEach(0..<4, id: \.self) { i in
                    Button(presets[t][i]) { store.edit { $0.channels[t].preset = i } }
                }
                Button(c.mute ? "Unmute" : "Mute") { store.edit { $0.channels[t].mute.toggle() } }
            }.font(.caption).frame(width: 84)
            ForEach(page * 16..<page * 16 + 16, id: \.self) { step($0, t) }
        }
    }
    func step(_ s: Int, _ t: Int) -> some View {
        let list = store.project.patterns[store.pattern][t]
        let hit: (Note) -> Bool = { $0.start == s && (t != 3 || $0.pitch == 0) }
        let on = list.contains(where: hit)
        let base: Color = s / 4 % 2 == 0 ? .cyan : .white
        return RoundedRectangle(cornerRadius: 5)
            .fill(on ? Color.green : base.opacity(0.25))
            .frame(maxWidth: .infinity, maxHeight: 40)
            .onTapGesture {
                store.edit { p in
                    if on { p.patterns[store.pattern][t].removeAll(where: hit) }
                    else { p.patterns[store.pattern][t].append(Note(pitch: [60, 36, 60, 0][t], start: s, length: 1)) }
                }
            }
    }
}
