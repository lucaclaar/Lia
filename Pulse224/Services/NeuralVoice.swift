//
//  NeuralVoice.swift
//  Pulse
//
//  Voce neurale italiana integrata nell'app («Paola», Piper), eseguita SUL DISPOSITIVO
//  con sherpa-onnx + onnxruntime. Nessun server: il testo delle risposte non lascia l'iPhone.
//  Il modello è nel bundle PaolaVoice.bundle; se manca, l'app usa la voce di sistema.
//

import AVFoundation
import Foundation

#if canImport(SherpaOnnxC)
import SherpaOnnxC

/// Il motore: carica il modello una volta e trasforma una frase in campioni audio.
/// Lavora su una sua coda, fuori dal thread dell'interfaccia.
nonisolated final class PaolaEngine: @unchecked Sendable {
    static let shared = PaolaEngine()

    private let queue = DispatchQueue(label: "pulse.neural-voice", qos: .userInitiated)
    private var tts: OpaquePointer?
    private(set) var sampleRate: Double = 22_050

    static var bundleURL: URL? { Bundle.main.url(forResource: "PaolaVoice", withExtension: "bundle") }
    static var isInstalled: Bool { bundleURL != nil }

    /// Carica il modello (circa un secondo, la prima volta).
    private func loadIfNeeded() -> Bool {
        if tts != nil { return true }
        guard let dir = Self.bundleURL else { return false }
        let model = strdup(dir.appendingPathComponent("it_IT-paola-medium.onnx").path)
        let tokens = strdup(dir.appendingPathComponent("tokens.txt").path)
        let data = strdup(dir.appendingPathComponent("espeak-ng-data").path)
        let empty = strdup("")
        let cpu = strdup("cpu")
        defer { [model, tokens, data, empty, cpu].forEach { free($0) } }

        var config = SherpaOnnxOfflineTtsConfig()
        config.model.vits.model = UnsafePointer(model)
        config.model.vits.tokens = UnsafePointer(tokens)
        config.model.vits.data_dir = UnsafePointer(data)
        config.model.vits.lexicon = UnsafePointer(empty)
        config.model.vits.dict_dir = UnsafePointer(empty)
        // Valori consigliati nella scheda del modello: voce stabile e naturale.
        config.model.vits.noise_scale = 0.5
        config.model.vits.noise_scale_w = 0.333
        config.model.vits.length_scale = 1.0
        config.model.num_threads = 2
        config.model.provider = UnsafePointer(cpu)
        config.model.debug = 0
        config.rule_fsts = UnsafePointer(empty)
        config.rule_fars = UnsafePointer(empty)
        config.max_num_sentences = 1
        config.silence_scale = 0.2

        guard let created = SherpaOnnxCreateOfflineTts(&config) else { return false }
        tts = created
        sampleRate = Double(SherpaOnnxOfflineTtsSampleRate(created))
        return true
    }

    /// Prepara il modello in anticipo, così la prima risposta parte subito.
    func prewarm() {
        queue.async { _ = self.loadIfNeeded() }
    }

    /// Sintetizza una frase. `speed` < 1 = più lenta.
    /// Testo sicuro per la pronuncia: solo lettere, cifre e punteggiatura semplice, frasi brevi.
    /// (Simboli come «» – • / + e frasi lunghissime possono far cadere il fonetizzatore.)
    static func clean(_ text: String) -> String {
        var out = ""
        for ch in text {
            if ch.isLetter || ch.isNumber || " .,;:!?'".contains(ch) { out.append(ch) }
            else if ch == "’" { out.append("'") }
            else { out.append(" ") }
        }
        let collapsed = out.split(separator: " ", omittingEmptySubsequences: true).joined(separator: " ")
        return collapsed
    }

    func synthesize(_ text: String, speed: Float, completion: @escaping @Sendable ([Float], Double) -> Void) {
        let text = Self.clean(text)
        queue.async {
            guard !text.trimmingCharacters(in: .whitespaces).isEmpty,
                  self.loadIfNeeded(), let tts = self.tts else { completion([], 0); return }
            guard let audio = SherpaOnnxOfflineTtsGenerate(tts, text, 0, speed) else { completion([], 0); return }
            defer { SherpaOnnxDestroyOfflineTtsGeneratedAudio(audio) }
            let n = Int(audio.pointee.n)
            let samples = n > 0 ? Array(UnsafeBufferPointer(start: audio.pointee.samples, count: n)) : []
            completion(samples, Double(audio.pointee.sample_rate))
        }
    }
}
#endif

/// Riproduce la voce neurale frase per frase: la prima frase parte appena è pronta,
/// le successive vengono preparate mentre si ascolta.
@Observable
final class NeuralSpeaker {
    static var isAvailable: Bool {
        #if canImport(SherpaOnnxC)
        PaolaEngine.isInstalled
        #else
        false
        #endif
    }

    @ObservationIgnored private let engine = AVAudioEngine()
    @ObservationIgnored private let player = AVAudioPlayerNode()
    @ObservationIgnored private var format: AVAudioFormat?
    @ObservationIgnored private var generation = 0

    init() {
        engine.attach(player)
    }

    static func prewarm() {
        #if canImport(SherpaOnnxC)
        PaolaEngine.shared.prewarm()
        #endif
    }

    func speak(_ sentences: [(text: String, isQuote: Bool)], speed: Float = 0.92) {
        #if canImport(SherpaOnnxC)
        stop()
        generation += 1
        let current = generation
        #if os(iOS)
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        try? AVAudioSession.sharedInstance().setActive(true)
        #endif
        // Frasi lunghe divise su «;» e «,»: pezzi brevi, più sicuri e più rapidi a partire.
        let pieces = sentences.flatMap { s -> [(text: String, isQuote: Bool)] in
            Self.chunks(s.text, max: 180).map { ($0, s.isQuote) }
        }
        synthesizeNext(pieces, index: 0, speed: speed, generation: current)
        #endif
    }

    static func chunks(_ text: String, max: Int) -> [String] {
        guard text.count > max else { return [text] }
        var out: [String] = []
        var current = ""
        for part in text.split(omittingEmptySubsequences: true, whereSeparator: { $0 == ";" || $0 == "," }) {
            let p = part.trimmingCharacters(in: .whitespaces)
            if !current.isEmpty, current.count + p.count > max {
                out.append(current)
                current = ""
            }
            current += (current.isEmpty ? "" : ", ") + p
        }
        if !current.isEmpty { out.append(current) }
        return out.flatMap { piece -> [String] in
            // Ultima rete: pezzi ancora troppo lunghi divisi per parole.
            guard piece.count > max else { return [piece] }
            var lines: [String] = [], line = ""
            for w in piece.split(separator: " ") {
                if line.count + w.count > max { lines.append(line); line = "" }
                line += (line.isEmpty ? "" : " ") + w
            }
            if !line.isEmpty { lines.append(line) }
            return lines
        }
    }

    #if canImport(SherpaOnnxC)
    private func synthesizeNext(_ sentences: [(text: String, isQuote: Bool)], index: Int, speed: Float, generation current: Int) {
        guard index < sentences.count else { return }
        let s = sentences[index]
        PaolaEngine.shared.synthesize(s.text, speed: speed) { samples, rate in
            Task { @MainActor [weak self] in
                guard let self, self.generation == current else { return }
                self.enqueue(samples, rate: rate, pauseAfter: s.isQuote ? 0.35 : 0.2)
                self.synthesizeNext(sentences, index: index + 1, speed: speed, generation: current)
            }
        }
    }

    private func enqueue(_ samples: [Float], rate: Double, pauseAfter: Double) {
        guard !samples.isEmpty, rate > 0 else { return }
        if format?.sampleRate != rate {
            format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1)
            engine.disconnectNodeOutput(player)
            engine.connect(player, to: engine.mainMixerNode, format: format)
        }
        guard let format else { return }
        let silence = Int(pauseAfter * rate)
        let frames = AVAudioFrameCount(samples.count + silence)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames),
              let channel = buffer.floatChannelData?[0] else { return }
        buffer.frameLength = frames
        samples.withUnsafeBufferPointer { channel.update(from: $0.baseAddress!, count: samples.count) }
        (channel + samples.count).update(repeating: 0, count: silence)

        if !engine.isRunning { try? engine.start() }
        player.scheduleBuffer(buffer)
        if !player.isPlaying { player.play() }
    }
    #endif

    func stop() {
        generation += 1
        player.stop()
    }
}
