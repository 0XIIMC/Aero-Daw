import SwiftUI

struct Note: Codable, Identifiable, Equatable {
    var id = UUID()
    var pitch: Int   // MIDI pitch, or drum row 0...3
    var start: Int   // sixteenth steps
    var length = 2
}
struct Channel: Codable { var volume: Float = 0.7; var pan: Float = 0; var mute = false; var preset: Int? = nil }
struct Project: Codable {
    var tempo = 92.0
    var patterns = Array(repeating: Array(repeating: [Note](), count: 4), count: 4)
    var channels = Array(repeating: Channel(), count: 4)
    var song = [0, 0, 1, 1, 0, 0, 2, 3]
}
let trackNames = ["Keys", "Bass", "Lead", "Drums"]
let steps = 32
let presets = [["Glass Keys", "E-Piano", "Organ", "Bell"], ["Round Bass", "808", "Pluck Bass", "Reese"], ["Soft Saw", "Square", "Flute", "Choir"], ["Trap Kit", "Boom Bap", "Lo-fi Kit", "Hard Kit"]]
let drumNames = ["Kick", "Snare", "Clap", "Hat", "Open Hat", "Tom", "Rim", "Cowbell"]

final class Store: ObservableObject {
    @Published private(set) var project = Project()
    @Published var pattern = 0
    @Published var track = 0
    @Published var playing = false
    @Published var songMode = false
    let audio = AudioHost()
    private var history: [Project] = []
    private var future: [Project] = []
    private let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("project.json")

    init() {
        if let d = try? Data(contentsOf: url), let p = try? JSONDecoder().decode(Project.self, from: d) { project = p }
        sync()
    }
    var notes: [Note] { project.patterns[pattern][track] }
    func edit(_ change: (inout Project) -> Void) {
        history.append(project)
        if history.count > 100 { history.removeFirst() }
        future = []
        change(&project)
        save()
    }
    func editNotes(_ change: (inout [Note]) -> Void) { edit { change(&$0.patterns[pattern][track]) } }
    func undo() { guard let p = history.popLast() else { return }; future.append(project); project = p; save() }
    func redo() { guard let p = future.popLast() else { return }; history.append(project); project = p; save() }
    private func save() { try? JSONEncoder().encode(project).write(to: url, options: .atomic); sync() }
    func sync() { audio.send(project, pattern: pattern, songMode: songMode) }
    func toggle() { playing.toggle(); sync(); audio.setPlaying(playing) }
}
