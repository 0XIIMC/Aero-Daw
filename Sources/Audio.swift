import AVFoundation

struct Voice { var track = 0; var pitch = 0; var age = 0; var hold = 0; var phase = 0.0; var low: Float = 0; var on = false }

final class Synth {
    var project = Project()
    var pattern = 0
    var songMode = false
    var playing = false
    private(set) var position = 0.0   // in steps
    private var lastStep = -1
    private var voices = Array(repeating: Voice(), count: 32)
    let rate = 44100.0

    func rewind() { position = 0; lastStep = -1; for i in voices.indices { voices[i].on = false } }

    private func trigger(_ step: Int) {
        let p = songMode ? project.song[(step / steps) % project.song.count] : pattern
        for t in 0..<4 where !project.channels[t].mute {
            for n in project.patterns[p][t] where n.start == step % steps {
                let slot = voices.firstIndex { !$0.on } ?? 0
                let hold = Int(Double(n.length) * rate * 15 / project.tempo)
                voices[slot] = Voice(track: t, pitch: n.pitch, hold: hold, on: true)
            }
        }
    }

    private func sample(_ v: inout Voice) -> Float {
        let time = Double(v.age) / rate
        v.age += 1
        if v.track == 3 {
            let noise = Float.random(in: -1...1)
            if time > 0.5 { v.on = false }
            switch v.pitch {
            case 0: return Float(sin(2 * .pi * (48 * time + 3 * (1 - exp(-time * 35)))) * exp(-time * 8))
            case 1: return (noise * 0.6 + Float(sin(2 * .pi * 185 * time)) * 0.4) * Float(exp(-time * 18))
            case 2: return noise * Float(exp(-time * 25)) * (time < 0.03 && Int(time * 100) % 2 == 1 ? 0.1 : 0.7)
            default: let h = noise - v.low; v.low = noise; return h * Float(exp(-time * 60)) * 0.35
            }
        }
        let released = Double(v.age - v.hold) / rate
        let env = Float(min(1, time / 0.005) * (released > 0 ? max(0, 1 - released / 0.12) : 1))
        if released > 0.12 { v.on = false }
        v.phase += 440 * pow(2, Double(v.pitch - 69) / 12) / rate
        let w = 2 * .pi * v.phase
        switch v.track {
        case 0: return Float(sin(w + 1.4 * exp(-time * 4) * sin(w)) * exp(-time * 1.2)) * env * 0.5
        case 1: return Float(tanh(2.2 * sin(w))) * env * 0.55
        default:
            let saw = Float(v.phase.truncatingRemainder(dividingBy: 1) * 2 - 1)
            v.low += 0.18 * (saw - v.low)
            return v.low * env * 0.45
        }
    }

    func render(_ left: UnsafeMutablePointer<Float>, _ right: UnsafeMutablePointer<Float>, _ count: Int) {
        for i in 0..<count {
            if playing {
                let step = Int(position)
                if step != lastStep { lastStep = step; trigger(step) }
                position += project.tempo * 4 / 60 / rate
                if !songMode && position >= Double(steps) { position -= Double(steps) }
                if songMode && position >= Double(steps * project.song.count) { position = 0 }
            }
            var l: Float = 0, r: Float = 0
            for k in voices.indices where voices[k].on {
                let c = project.channels[voices[k].track]
                let s = sample(&voices[k]) * c.volume
                l += s * min(1, 1 - c.pan)
                r += s * min(1, 1 + c.pan)
            }
            left[i] = tanh(l * 0.7)
            right[i] = tanh(r * 0.7)
        }
    }
}

final class AudioHost {
    private let engine = AVAudioEngine()
    private let synth = Synth()
    private let lock = NSLock()
    private var pending: (Project, Int, Bool)?
    private var wantsPlay: Bool?
    private let format = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 2)!
    var position: Double { synth.position }

    init() {
        let node = AVAudioSourceNode(format: format) { [unowned self] _, _, frames, list in
            if lock.try() {
                if let p = pending { (synth.project, synth.pattern, synth.songMode) = p; pending = nil }
                if let w = wantsPlay { synth.rewind(); synth.playing = w; wantsPlay = nil }
                lock.unlock()
            }
            let b = UnsafeMutableAudioBufferListPointer(list)
            synth.render(b[0].mData!.assumingMemoryBound(to: Float.self), b[1].mData!.assumingMemoryBound(to: Float.self), Int(frames))
            return noErr
        }
        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: format)
        try? AVAudioSession.sharedInstance().setCategory(.playback)
        try? AVAudioSession.sharedInstance().setActive(true)
        try? engine.start()
    }
    func send(_ p: Project, pattern: Int, songMode: Bool) { lock.lock(); pending = (p, pattern, songMode); lock.unlock() }
    func setPlaying(_ on: Bool) {
        if !engine.isRunning { try? engine.start() }
        lock.lock(); wantsPlay = on; lock.unlock()
    }
    func export(_ project: Project) -> URL? {
        let offline = Synth()
        offline.project = project; offline.songMode = true; offline.playing = true
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("AeroSong.wav")
        let total = Int(Double(steps * project.song.count) * 15 / project.tempo * 44100)
        guard let file = try? AVAudioFile(forWriting: url, settings: format.settings),
              let buf = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4096) else { return nil }
        var done = 0
        while done < total {
            let n = min(4096, total - done)
            buf.frameLength = AVAudioFrameCount(n)
            offline.render(buf.floatChannelData![0], buf.floatChannelData![1], n)
            if (try? file.write(from: buf)) == nil { return nil }
            done += n
        }
        return url
    }
}
