//
//  VoiceServices.swift
//  Pulse224
//
//  Riconoscimento vocale in italiano (Speech) e lettura ad alta voce (AVSpeechSynthesizer).
//  Se il microfono non è disponibile, l'app funziona solo col testo.
//

import AVFoundation
import Foundation
import Observation
import Speech

/// Parte "audio" non isolata sul main actor: le callback arrivano da thread di sistema.
nonisolated final class SpeechCapture: @unchecked Sendable {
    enum CaptureError: LocalizedError {
        case unavailable, noMicrophone
        var errorDescription: String? {
            switch self {
            case .unavailable: "Il riconoscimento vocale non è disponibile in questo momento."
            case .noMicrophone: "Non trovo un microfono."
            }
        }
    }

    private let engine = AVAudioEngine()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var hasInputTap = false
    #if os(iOS)
    private var hasAudioSession = false
    #endif
    private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "it-IT"))

    static func requestPermissions() async -> Bool {
        let status = await withCheckedContinuation { (c: CheckedContinuation<SFSpeechRecognizerAuthorizationStatus, Never>) in
            SFSpeechRecognizer.requestAuthorization { c.resume(returning: $0) }
        }
        guard status == .authorized else { return false }
        return await AVAudioApplication.requestRecordPermission()
    }

    func start(onUpdate: @escaping @Sendable (String, Bool) -> Void,
               onError: @escaping @Sendable (String) -> Void) throws {
        stop()
        guard let recognizer, recognizer.isAvailable, recognizer.supportsOnDeviceRecognition else {
            throw CaptureError.unavailable
        }

        #if os(iOS)
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playAndRecord, mode: .measurement, options: [.duckOthers, .defaultToSpeaker])
        try session.setActive(true)
        hasAudioSession = true
        #endif

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        request.requiresOnDeviceRecognition = true
        self.request = request

        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else { throw CaptureError.noMicrophone }
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
            request.append(buffer)
        }
        hasInputTap = true
        engine.prepare()
        try engine.start()

        task = recognizer.recognitionTask(with: request) { result, error in
            if let result {
                onUpdate(result.bestTranscription.formattedString, result.isFinal)
            } else if let error {
                onError(error.localizedDescription)
            }
        }
    }

    func stop() {
        if engine.isRunning { engine.stop() }
        if hasInputTap {
            engine.inputNode.removeTap(onBus: 0)
            hasInputTap = false
        }
        request?.endAudio()
        request = nil
        task?.finish()
        task = nil
        #if os(iOS)
        if hasAudioSession {
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
            hasAudioSession = false
        }
        #endif
    }
}

@Observable
final class VoiceInput {
    enum Phase: Equatable {
        case idle, requestingPermission, listening, understood
        case failed(String)
    }

    var phase: Phase = .idle
    var transcript = ""

    @ObservationIgnored private let capture = SpeechCapture()
    @ObservationIgnored private var captureID: UUID?

    func start() async {
        guard phase != .requestingPermission, phase != .listening else { return }
        let id = UUID()
        captureID = id
        transcript = ""
        phase = .requestingPermission
        let authorized = await SpeechCapture.requestPermissions()
        guard captureID == id else { return }
        guard authorized else {
            phase = .failed("Per parlare serve il permesso al microfono e al riconoscimento vocale. Puoi sempre scrivere la domanda.")
            return
        }
        do {
            try capture.start(
                onUpdate: { [weak self] text, isFinal in
                    Task { @MainActor [weak self] in
                        guard let self, self.captureID == id, self.phase == .listening else { return }
                        self.transcript = text
                        if isFinal { self.finish() }
                    }
                },
                onError: { [weak self] _ in
                    Task { @MainActor [weak self] in
                        guard let self, self.captureID == id, self.phase == .listening else { return }
                        self.capture.stop()
                        self.phase = self.transcript.isEmpty
                            ? .failed("Non ho sentito bene. Riprova o scrivi la domanda.")
                            : .understood
                    }
                })
            phase = .listening
        } catch {
            capture.stop()
            phase = .failed("\(error.localizedDescription) Puoi scrivere la domanda.")
        }
    }

    func finish() {
        capture.stop()
        phase = transcript.trimmingCharacters(in: .whitespaces).isEmpty
            ? .failed("Non ho sentito nulla. Riprova o scrivi la domanda.")
            : .understood
    }

    func cancel() {
        captureID = nil
        capture.stop()
        transcript = ""
        phase = .idle
    }
}

/// Le voci italiane disponibili sull'iPhone, dalla migliore alla peggiore.
/// Sono tutte voci di sistema che funzionano SUL DISPOSITIVO, senza internet: le Premium ed Enhanced
/// sono neurali e molto più naturali della voce «compact» di base.
enum PulseVoices {
    static let preferenceKey = "assistantVoiceID"
    /// La voce neurale integrata nell'app.
    static let neuralID = "pulse.neural.paola"

    /// Si usa la voce integrata se c'è e se non è stata scelta una voce di sistema.
    static var usesNeural: Bool {
        let id = UserDefaults.standard.string(forKey: preferenceKey) ?? neuralID
        return id == neuralID && NeuralSpeaker.isAvailable
    }

    static var currentName: String {
        usesNeural ? "Paola" : (current?.name ?? "Sistema")
    }

    /// Voci «di carattere» (nonna, robot…) escluse: non adatte a un assistente.
    private static let novelty = ["Eddy", "Flo", "Grandma", "Grandpa", "Reed", "Rocko", "Sandy", "Shelley"]

    static var italian: [AVSpeechSynthesisVoice] {
        AVSpeechSynthesisVoice.speechVoices()
            .filter { $0.language.hasPrefix("it") }
            .filter { !$0.identifier.contains("super-compact") && !$0.identifier.contains("eloquence") }
            .filter { !novelty.contains($0.name) }
            .sorted { a, b in
                a.quality.rawValue != b.quality.rawValue ? a.quality.rawValue > b.quality.rawValue : a.name < b.name
            }
    }

    /// La voce scelta nelle Impostazioni, altrimenti la migliore installata.
    static var current: AVSpeechSynthesisVoice? {
        if let id = UserDefaults.standard.string(forKey: preferenceKey), id != neuralID,
           let v = AVSpeechSynthesisVoice(identifier: id) { return v }
        return italian.first ?? AVSpeechSynthesisVoice(language: "it-IT")
    }

    static var hasNaturalVoice: Bool { italian.contains { $0.quality != .default } }

    static func qualityLabel(_ v: AVSpeechSynthesisVoice) -> String {
        switch v.quality {
        case .premium: "Premium"
        case .enhanced: "Migliorata"
        default: "Base"
        }
    }
}

/// Voce che legge le risposte, con una lettura più naturale:
/// frase per frase, con piccole pause, le citazioni lette come citazioni.
@Observable
final class SpeechOutput {
    @ObservationIgnored private let synth = AVSpeechSynthesizer()
    @ObservationIgnored private let neural = NeuralSpeaker()

    init() { if PulseVoices.usesNeural { NeuralSpeaker.prewarm() } }

    func speak(_ text: String) {
        if PulseVoices.usesNeural {
            synth.stopSpeaking(at: .immediate)
            neural.speak(Self.sentences(text))
            return
        }
        neural.stop()
        #if os(iOS)
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        try? AVAudioSession.sharedInstance().setActive(true)
        #endif
        synth.stopSpeaking(at: .immediate)
        let voice = PulseVoices.current
        for (i, sentence) in Self.sentences(text).enumerated() {
            let u = AVSpeechUtterance(string: sentence.text)
            u.voice = voice
            // Un po' più lenta del normale: più chiara per chi ascolta meno bene.
            u.rate = AVSpeechUtteranceDefaultSpeechRate * (voice?.quality == .default ? 0.9 : 0.95)
            u.pitchMultiplier = 1.0
            u.volume = 1.0
            u.preUtteranceDelay = i == 0 ? 0 : (sentence.isQuote ? 0.25 : 0.1)
            u.postUtteranceDelay = sentence.isQuote ? 0.35 : 0.2
            u.prefersAssistiveTechnologySettings = false
            synth.speak(u)
        }
    }

    func stop() {
        synth.stopSpeaking(at: .immediate)
        neural.stop()
    }

    /// Divide in frasi e toglie le virgolette («»), che le voci leggono male.
    static func sentences(_ text: String) -> [(text: String, isQuote: Bool)] {
        var out: [(String, Bool)] = []
        var current = ""
        var inQuote = false
        func flush(_ quote: Bool) {
            let t = current.trimmingCharacters(in: .whitespacesAndNewlines)
            if !t.isEmpty { out.append((t, quote)) }
            current = ""
        }
        let chars = Array(text)
        for (i, c) in chars.enumerated() {
            switch c {
            case "«": flush(false); inQuote = true
            case "»": flush(true); inQuote = false
            default:
                current.append(c)
                let next = i + 1 < chars.count ? chars[i + 1] : " "
                if !inQuote, ".!?".contains(c), next == " ", !endsWithAbbreviation(current) { flush(false) }
            }
        }
        flush(inQuote)
        return out
    }

    /// «dott.», «sig.», «prof.»: non sono fine frase.
    private static func endsWithAbbreviation(_ s: String) -> Bool {
        let last = s.split(separator: " ").last.map { $0.lowercased() } ?? ""
        return ["dott.", "dr.", "sig.", "sig.ra", "prof.", "ing.", "avv.", "n."].contains(last)
    }
}
