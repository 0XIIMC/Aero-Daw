import AVFoundation

struct Voice { var track = 0; var pitch = 0; var age = 0; var hold = 0; var phase = 0.0; var low: Float = 0; var on = false; var preset = 0 }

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
                voices[slot] = Voice(track: t, pitch: n.pitch, hold: hold, on: true, preset: project.channels[t].preset ?? 0)
            }
        }
    }

    private func sample(_ v: inout Voice) -> Float {
        let time = Double(v.age) / rate
        v.age += 1
        if v.track == 3 {
            let noise = Float.random(in: -1...1)
            if time > 0.6 { v.on = false }
            let tune = [1.0, 0.85, 0.75, 1.15][v.preset]
            let decay = [1.0, 1.4, 1.8, 0.8][v.preset]
            switch v.pitch {
            case 0: return Float(tanh((v.preset == 3 ? 3 : 1.2) * sin(2 * .pi * tune * (48 * time + 3 * (1 - exp(-time * 35))))) * exp(-time * 8 / decay))
            case 1: return (noise * 0.6 + Float(sin(2 * .pi * 185 * tune * time)) * 0.4) * Float(exp(-time * 18 / decay))
            case 2: return noise * Float(exp(-time * 25 / decay)) * (time < 0.03 && Int(time * 100) % 2 == 1 ? 0.1 : 0.7)
            case 3, 4: let h = noise - v.low; v.low = noise; return h * Float(exp(-time * (v.pitch == 3 ? 60 : 9) / decay)) * 0.35
            case 5: return Float(sin(2 * .pi * tune * (100 * time + 2 * (1 - exp(-time * 20)))) * exp(-time * 9))
            case 6: return Float(sin(2 * .pi * 800 * tune * time) * exp(-time * 90))
            default: return Float((sin(2 * .pi * 540 * time) + sin(2 * .pi * 800 * time)) * exp(-time * 14)) * 0.35
            }
        }
        let released = Double(v.age - v.hold) / rate
        let env = Float(min(1, time / 0.005) * (released > 0 ? max(0, 1 - released / 0.12) : 1))
        if released > 0.12 { v.on = false }
        v.phase += 440 * pow(2, Double(v.pitch - 69) / 12) / rate
        let w = 2 * .pi * v.phase
        let saw = Float(v.phase.truncatingRemainder(dividingBy: 1) * 2 - 1)
        let out: Double
        switch (v.track, v.preset) {
        case (0, 0): out = sin(w + 1.4 * exp(-time * 4) * sin(w)) * exp(-time * 1.2) * 0.5
        case (0, 1): out = sin(w + 0.8 * exp(-time * 6) * sin(2 * w)) * exp(-time * 0.9) * 0.5
        case (0, 2): out = (sin(w) + 0.5 * sin(2 * w) + 0.25 * sin(4 * w)) * 0.3
        case (0, _): out = sin(w + 2 * sin(3.5 * w)) * exp(-time * 2) * 0.4
        case (1, 0): out = tanh(2.2 * sin(w)) * 0.55
        case (1, 1): out = tanh(3 * sin(w + 4 * (1 - exp(-time * 30)))) * exp(-time * 0.8) * 0.6
        case (1, 2): out = sin(w + 3 * exp(-time * 9) * sin(w)) * exp(-time * 3) * 0.6
        case (1, _): out = (sin(w) + sin(1.012 * w) + 0.3 * sin(2.02 * w)) * 0.3
        case (2, 1): out = sin(w) > 0 ? 0.22 : -0.22
        case (2, 2): out = sin(w + 0.04 * sin(2 * .pi * 5 * time)) * 0.4
        case (2, 3): out = (sin(w) + sin(1.006 * w) + sin(2 * w) * 0.3) * 0.22 * min(1, time * 4)
        default: v.low += 0.18 * (saw - v.low); out = Double(v.low) * 0.45
        }
        return Float(out) * env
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
