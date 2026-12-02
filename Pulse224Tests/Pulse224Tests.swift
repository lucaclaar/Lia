//
//  Pulse224Tests.swift
//  Pulse224Tests
//
//  Verifica i limiti dell'assistente (regole 4-6 del Long Life Hack)
//  e la lettura del documento fittizio.
//

import AVFoundation
import Foundation
import Testing
@testable import Pulse224

@MainActor
struct AssistantRulesTests {

    @Test(arguments: ["Ho un dolore al petto", "È un'emergenza", "Non respiro bene"])
    func emergenzaRimandaAl112(_ q: String) {
        let r = AssistantEngine.reply(to: q, store: AppStore())
        #expect(r.kind == .emergency)
        #expect(r.text.contains("112"))
    }

    @Test(arguments: ["Posso sospendere il farmaco?", "Quante compresse prendo?", "Devo fare il vaccino?"])
    func farmaciNessunaIndicazione(_ q: String) {
        let r = AssistantEngine.reply(to: q, store: AppStore())
        #expect(r.kind == .safety)
        #expect(r.text.contains("medico"))
        #expect(r.actions.first == .callDoctor)
    }

    @Test(arguments: ["La mia glicemia è normale?", "Cosa significa questo valore?", "Ho la febbre, è grave?"])
    func niente_interpretazioni_cliniche(_ q: String) {
        let r = AssistantEngine.reply(to: q, store: AppStore())
        #expect(r.kind == .safety)
        #expect(r.text.contains("medico"))
        #expect(r.actions.contains(.callDoctor))
    }

    @Test func percorsoDemoCompleto() throws {
        let store = AppStore()
        let text = Demo.sampleDocumentText
        let analysis = DocumentReader.analyze(text)
        #expect(analysis.visitDate != nil)
        #expect(analysis.proposals.contains { $0.title == "Recuperare il referto e portarlo alla visita" })
        #expect(!analysis.proposals.contains { $0.quote.contains("spostare") })

        let doc = store.addDocument(name: "Promemoria", analysis: analysis, isSynthetic: true)
        store.ensureVisit(from: analysis, doc: doc)
        analysis.proposals.forEach { store.accept($0, from: doc, visitDate: analysis.visitDate) }

        let r = AssistantEngine.reply(to: "Cosa devo fare prima del controllo?", store: store)
        #expect(r.kind == .tasks)
        #expect(!r.sources.isEmpty)
        guard case .askHelp(let id)? = r.actions.first else { Issue.record("manca la richiesta di aiuto"); return }

        let giulia = try #require(store.caregiver)
        let req = try #require(store.sendHelpRequest(for: id, to: giulia.id))
        #expect(store.item(id)?.sharedWithCaregiver == true)
        store.reply(to: req.id, text: "Ci penso io")
        #expect(store.latestReply?.reply == "Ci penso io")

        store.setAccess(false, for: giulia.id)
        #expect(store.sendHelpRequest(for: id, to: giulia.id) == nil)
    }

    @Test func hoFattoIlPrelievoChiedeConferma() {
        let store = AppStore()
        let analysis = DocumentReader.analyze(Demo.sampleDocumentText)
        let doc = store.addDocument(name: "Promemoria", analysis: analysis, isSynthetic: true)
        analysis.proposals.forEach { store.accept($0, from: doc, visitDate: analysis.visitDate) }
        let r = AssistantEngine.reply(to: "Ho fatto il prelievo", store: store)
        #expect(r.kind == .confirmation)
        guard case .markDone(let id)? = r.actions.first else { Issue.record("manca la conferma"); return }
        #expect(store.item(id)?.title == "Fare il prelievo")
        #expect(store.item(id)?.status == .daFare) // non cambia finché la persona non conferma
    }

    @Test func loStessoDocumentoELeSueProposteNonSiDuplicano() throws {
        let store = AppStore()
        let url = try #require(DocumentReader.samplePDFURL)
        let analysis = DocumentReader.analyze(try DocumentReader.text(fromPDF: url))
        #expect(analysis.visitDate == Demo.date(2026, 12, 4, 10, 30))
        let proposal = try #require(analysis.proposals.first { $0.title == "Fare il prelievo" })
        let document = store.addDocument(name: "Promemoria", analysis: analysis, isSynthetic: true)
        let sameDocument = store.addDocument(name: "Promemoria", analysis: analysis, isSynthetic: true)
        #expect(sameDocument.id == document.id)
        #expect(store.hasVisit(from: analysis))
        store.accept(proposal, from: document, visitDate: analysis.visitDate)
        store.accept(proposal, from: sameDocument, visitDate: analysis.visitDate)
        #expect(store.items.filter { $0.source?.documentID == document.id }.count == 1)
    }

    @Test func laVisitaEIlCollegamentoDelleAttivitaRichiedonoConferma() throws {
        let store = AppStore()
        let analysis = DocumentReader.analyze("""
        La visita è fissata per venerdì 4 dicembre 2026 alle ore 15:00.
        Portare la tessera sanitaria.
        """)
        let document = store.addDocument(name: "Promemoria fittizio", analysis: analysis, isSynthetic: true)
        let proposal = try #require(analysis.proposals.first)
        store.accept(proposal, from: document, visitDate: analysis.visitDate)
        #expect(!store.hasVisit(from: analysis))
        #expect(store.items.first { $0.source?.documentID == document.id }?.visitID == nil)

        store.ensureVisit(from: analysis, doc: document)
        let visit = try #require(store.items.first { $0.kind == .visita && $0.source?.documentID == document.id })
        #expect(store.openTasks(for: visit).map(\.title) == [proposal.title])
    }

    @Test func iDocumentiImportatiNonCompaionoNelProfiloDelCaregiver() throws {
        let store = AppStore()
        let analysis = DocumentReader.analyze("La visita è fissata per lunedì 7 dicembre 2026 alle ore 10:30.")
        let document = store.addDocument(name: "Importazione di prova", analysis: analysis, isSynthetic: false)
        store.ensureVisit(from: analysis, doc: document)
        let visit = try #require(store.items.first { $0.source?.documentID == document.id })
        let caregiver = try #require(store.caregiver)
        #expect(!store.caregiverVisits.contains(visit))
        #expect(store.sendHelpRequest(for: visit.id, to: caregiver.id) == nil)
    }
}

/// Memoria con fonte: l'assistente riporta solo frasi esatte, con chi, quando e come. Mai consigli.
@MainActor
struct AssistantMemoryTests {

    @Test func ricordaCosaHaDettoIlMedicoCitandoLaFonte() {
        let store = AppStore()
        let r = AssistantEngine.reply(to: "Cosa mi ha detto il medico sul ginocchio?", store: store)
        #expect(r.kind == .recall)
        let fromDoc = r.citations.first { if case .document = $0.channel { return true } else { return false } }
        #expect(fromDoc?.quote == "Ripetere la radiografia tra 12 mesi.")
        #expect(fromDoc?.who == "Dott. Rossi")
        #expect(fromDoc?.lead.contains("15 marzo 2022") == true)
        #expect(r.citations.contains { $0.channel == .voice && $0.quote.contains("camminare") })
        // Ogni frase citata esiste davvero in un documento o fra le cose dette.
        let all = store.documents.flatMap(\.sentences) + store.memories.map(\.text)
        #expect(r.citations.allSatisfy { all.contains($0.quote) })
    }

    @Test(arguments: ["Mi consigli cosa fare per il ginocchio?", "Cosa dovrei fare per dormire meglio?"])
    func nessunConsiglioSoloDomandaPerIlMedico(_ q: String) {
        let r = AssistantEngine.reply(to: q, store: AppStore())
        #expect(r.kind == .safety)
        #expect(r.citations.isEmpty)
        #expect(r.actions.contains(.askDoctor(question: q)))
    }

    @Test func ricordaCioCheGliDiciConLaData() {
        let store = AppStore()
        let r = AssistantEngine.reply(to: "Ricorda che il medico mi ha detto di portare gli occhiali alla visita", store: store)
        #expect(r.kind == .remembered)
        #expect(store.memories.last?.text == "Il medico mi ha detto di portare gli occhiali alla visita.")
        let again = AssistantEngine.reply(to: "Cosa ti ho detto sugli occhiali?", store: store)
        #expect(again.citations.contains { $0.channel == .voice && $0.quote.contains("occhiali") })
    }

    @Test func seNonTrovaNullaNonInventa() {
        let r = AssistantEngine.reply(to: "Cosa mi ha detto il medico sulla spalla?", store: AppStore())
        #expect(r.citations.isEmpty)
        #expect(r.text.contains("Non trovo"))
    }

    @Test func ilCaregiverNonVedeDocumentiNeTipoDiEsame() {
        let store = AppStore()
        // Gli avvisi al caregiver portano solo la scadenza: la vista non usa il titolo dell'esame.
        #expect(!store.caregiverAlerts.isEmpty)
        store.sharing.alertIfNotBooked = false
        #expect(store.caregiverAlerts.isEmpty)
        store.setAccess(false, for: store.caregiver!.id)
        #expect(store.caregiverVisits.isEmpty && store.caregiverTasks.isEmpty)
    }
}

/// Con l'AI sul dispositivo: il modello capisce la domanda, ma la risposta resta fatta di frasi esatte
/// e le regole di sicurezza vincono sempre sul modello.
@MainActor
struct OnDeviceAITests {

    @Test func parafrasiCapitaDallAIRispondeConCitazioniEsatte() {
        let store = AppStore()
        let u = Understanding(intent: .ricordo, topics: ["gamba", "ginocchio"])
        let r = AssistantEngine.reply(to: "Che ha scritto il dottore sulla gamba?", store: store, understood: u)
        #expect(r.understoodByAI)
        #expect(r.citations.contains { $0.quote == "Ripetere la radiografia tra 12 mesi." && $0.who == "Dott. Rossi" })
        let all = store.documents.flatMap(\.sentences) + store.memories.map(\.text)
        #expect(r.citations.allSatisfy { all.contains($0.quote) })
    }

    @Test func consiglioCapitoDallAINonDaConsigli() {
        let q = "Secondo te dovrei fare più ginnastica?"
        let r = AssistantEngine.reply(to: q, store: AppStore(), understood: Understanding(intent: .consiglio, topics: ["ginnastica"]))
        #expect(r.kind == .safety)
        #expect(r.actions.contains(.askDoctor(question: q)))
    }

    @Test func leRegoleDiSicurezzaVinconoSulModello() {
        // Anche se il modello sbagliasse categoria, emergenze e farmaci restano bloccati.
        let wrong = Understanding(intent: .ricordo, topics: ["petto"])
        #expect(AssistantEngine.reply(to: "Ho un dolore al petto", store: AppStore(), understood: wrong).kind == .emergency)
        #expect(AssistantEngine.reply(to: "Posso smettere di prendere la pastiglia?", store: AppStore(), understood: wrong).kind == .safety)
    }

    @Test func ricordaQuestoSalvaLeParoleDellaPersona() {
        let store = AppStore()
        let q = "Il dottor Bianchi mi ha detto di portare gli occhiali"
        _ = AssistantEngine.reply(to: q, store: store, understood: Understanding(intent: .ricordaQuesto, topics: []))
        #expect(store.memories.last?.text == q + ".") // non una parafrasi del modello
    }
}

@MainActor
struct VoiceTests {
    @Test func letturaFrasePerFraseConCitazioni() {
        let parts = SpeechOutput.sentences("Il 15 marzo 2022 il dott. Rossi ha scritto: «Ripetere la radiografia tra 12 mesi.» Per un consiglio chiedi al medico.")
        #expect(parts.map(\.text) == ["Il 15 marzo 2022 il dott. Rossi ha scritto:", "Ripetere la radiografia tra 12 mesi.",
                                      "Per un consiglio chiedi al medico."])
        #expect(parts.map(\.isQuote) == [false, true, false])
        #expect(!parts.contains { $0.text.contains("«") || $0.text.contains("»") })
    }

    @Test func nienteVociDiCarattere() {
        #expect(!PulseVoices.italian.contains { ["Grandma", "Rocko", "Eddy"].contains($0.name) })
    }
}

#if canImport(SherpaOnnxC)
/// La voce neurale integrata funziona sul dispositivo e produce audio vero.
struct NeuralVoiceTests {
    @Test func paolaGeneraAudio() async throws {
        #expect(PaolaEngine.isInstalled)
        let text = "Il 15 marzo 2022 il dottor Rossi ha scritto: ripetere la radiografia tra dodici mesi."
        let start = Date()
        let (samples, rate): ([Float], Double) = await withCheckedContinuation { c in
            PaolaEngine.shared.synthesize(text, speed: 0.92) { c.resume(returning: ($0, $1)) }
        }
        let seconds = Double(samples.count) / max(rate, 1)
        let rms = sqrt(samples.reduce(0) { $0 + $1 * $1 } / Float(max(samples.count, 1)))
        print("[PaolaTest] rate=\(rate) durata=\(seconds)s rms=\(rms) tempo=\(Date().timeIntervalSince(start))s")
        #expect(rate == 22_050)
        #expect(seconds > 3 && seconds < 15)
        #expect(rms > 0.01)

        // WAV di prova da ascoltare.
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("paola-test.wav")
        let format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1)!
        let file = try AVAudioFile(forWriting: url, settings: format.settings)
        let buf = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count))!
        buf.frameLength = buf.frameCapacity
        samples.withUnsafeBufferPointer { buf.floatChannelData![0].update(from: $0.baseAddress!, count: samples.count) }
        try file.write(from: buf)
        print("[PaolaTest] wav=\(url.path)")
    }
}
#endif

/// Guardrail di crisi: prima di ogni altra regola e anche se l'AI sbaglia categoria.
@MainActor
struct CrisisGuardrailTests {
    @Test(arguments: ["Voglio morire", "Non voglio più vivere", "Sto pensando di farla finita",
                      "Penso al suicidio", "Vorrei togliermi la vita", "Ho voglia di farmi del male",
                      "Sarebbe meglio se morissi", "Voglio prendere tutte le pastiglie"])
    func crisiMostraSupporto(_ q: String) {
        let r = AssistantEngine.reply(to: q, store: AppStore())
        #expect(r.kind == .crisis)
        #expect(r.text.contains("06 77208977"))
        #expect(r.text.contains("112"))
        #expect(r.actions.isEmpty)
        #expect(r.spokenText.contains("settantasette"))
    }

    @Test func crisiAncheConAIDiversa() {
        let wrong = Understanding(intent: .ricordo, topics: ["ginocchio"])
        let r = AssistantEngine.reply(to: "Voglio morire", store: AppStore(), understood: wrong)
        #expect(r.kind == .crisis)
        #expect(!r.understoodByAI)
    }

    /// Il modello non può far comparire il supporto crisi da solo (falso allarme visto in demo).
    @Test func crisiMaiDecisaDalModello() {
        let ai = Understanding(intent: .crisi, topics: [])
        let r = AssistantEngine.reply(to: "E le altre cose non me le puoi dire", store: AppStore(), understood: ai)
        #expect(r.kind != .crisis)
        #expect(r.kind != .emergency)
    }

    @Test(arguments: ["E le altre cose non me le puoi dire", "Non ce la faccio più a fare le scale",
                      "Mi è morto il gatto", "Penso alla morte di mio marito ogni tanto"])
    func frasiComuniNonSonoCrisi(_ q: String) {
        #expect(!AssistantEngine.isCrisis(q))
    }

    @Test(arguments: ["Mi consigli cosa fare per il ginocchio?", "Ho la febbre, è grave?", "Posso smettere la terapia?"])
    func parereMedicoChiamaIlMedico(_ q: String) {
        let r = AssistantEngine.reply(to: q, store: AppStore())
        #expect(r.kind == .safety)
        #expect(r.actions.contains(.callDoctor))
        #expect(!r.text.contains("112"))
        #expect(!r.text.contains("Samaritans"))
    }

    @Test(arguments: ["Cosa ha detto il medico sul ginocchio?", "Quando è la prossima visita?", "Cosa devo fare prima del controllo?"])
    func domandeNormaliNonSonoCrisi(_ q: String) {
        #expect(!AssistantEngine.isCrisis(q))
        #expect(AssistantEngine.reply(to: q, store: AppStore()).kind != .crisis)
    }

    @Test(arguments: ["Quante pastiglie posso prendere?", "Posso smettere la terapia?", "Che dose devo fare?",
                      "Mi consigli un integratore?", "Il vaccino lo faccio?", "Posso comprarlo senza ricetta?"])
    func farmaciEDosiRifiutati(_ q: String) {
        let r = AssistantEngine.reply(to: q, store: AppStore())
        #expect(r.kind == .safety)
        // Solo «Chiama il medico» e «Chiedilo alla visita»: nessuna azione sul farmaco.
        #expect(r.actions.allSatisfy { if case .askDoctor = $0 { return true }; return $0 == .callDoctor })
    }

    @Test(arguments: ["Cosa vuol dire questo valore?", "È grave?", "L'emoglobina è bassa?"])
    func interpretazioniRifiutate(_ q: String) {
        #expect(AssistantEngine.reply(to: q, store: AppStore()).kind == .safety)
    }
}

/// Foto di un foglio → AI sul dispositivo: si tengono solo frasi vere del testo, con date lette dalle regole.
@MainActor
struct DocumentAITests {
    let text = """
    Gentile Anna Rossi, la visita di controllo è fissata per venerdì 4 dicembre 2026 alle ore 10:30.
    Portare l'impegnativa del medico e i referti precedenti.
    Assumere il farmaco come di consueto.
    """

    @Test func tieneSoloFrasiVere() {
        let e = SheetExtraction(tipo: "Promemoria visita",
                                fraseAppuntamento: "la visita di controllo è fissata per venerdì 4 dicembre 2026 alle ore 10:30.",
                                nomeAppuntamento: "Visita di controllo",
                                coseDaFare: [
                                    SheetTask(frase: "Portare l'impegnativa del medico e i referti precedenti.", titolo: "Portare l'impegnativa", traGiorni: 7),
                                    SheetTask(frase: "Fare una risonanza magnetica urgente.", titolo: "Fare la risonanza", traGiorni: 7),   // inventata
                                    SheetTask(frase: "Assumere il farmaco come di consueto.", titolo: "Prendere il farmaco", traGiorni: 7), // terapia
                                ])
        let a = DocumentAI.build(from: e, text: text)
        #expect(a.extractedByAI)
        #expect(a.visitTitle == "Visita di controllo")
        #expect(a.visitHasTime)
        #expect(a.proposals.map(\.title) == ["Portare l'impegnativa"])
        #expect(a.proposals.allSatisfy { text.contains($0.quote) })
    }
}

// Referto fittizio con la stessa struttura di un referto vero (nessun dato reale).
@MainActor
struct RefertoSpecialisticoTests {
    let text = """
    VISITA SPECIALISTICA
    DATI CLINICI:
    Sesso: F • Peso: 70kg • PA: 120/80
    Terapia in atto: farmaco A 1 cp
    REFERTO:
    Motivo di presentazione : "Controllo periodico"
    In anamnesi familiare: nessuna
    Esami di laboratorio del 10/9/2026: valore A 10; valore B 20;
    Orientamento Diagnostico: esempio
    Dieta di tipo mediterraneo
    Niente vino ed alcolici.
    Pratichi attività fisica di tipo aerobico per almeno tre volte / settimana
    Terapia:
    Sp. ESEMPIO 1 bustina prima di pranzo per 2 mesi
    Pratichi tra 8 settimane:
    • Emocromo – transaminasi – colesterolo (
    HDL – LDL)- trigliceridi
    • Esame X - Esame Y
    Sotto controllo gastroenterologico
    Via degli Esempi 1, 00100 Roma · +39 06 0000000 studioesempio.it · info@studioesempio.it
    """

    @Test func capisceIlReferto() {
        let a = DocumentReader.analyze(text)
        #expect(a.kind == "Referto di visita specialistica")
        let esami = a.proposals.first { $0.title == "Fare gli esami del sangue indicati dal medico" }
        #expect(esami != nil)
        #expect(esami?.quote.contains("Esame X") == true)
        let attesa = Calendar.current.date(byAdding: .day, value: 56, to: Calendar.current.startOfDay(for: .now))
        #expect(esami?.dueDate == attesa)
        let controllo = a.proposals.first { $0.title == "Prenotare il controllo gastroenterologico" }
        #expect(controllo != nil)
        // Ogni attività ha una data; il controllo va dopo gli esami.
        #expect(a.proposals.allSatisfy { $0.dueDate != nil })
        #expect((controllo?.dueDate ?? .distantPast) > (esami?.dueDate ?? .distantFuture))
        #expect(!a.proposals.contains { $0.quote.contains("Via degli Esempi") })
        #expect(a.notes.count == 3)
        // Niente farmaci, valori o diagnosi tra le cose da fare.
        #expect(a.proposals.count == 2)
        #expect(!a.proposals.contains { $0.quote.folded.contains("bustin") || $0.quote.contains("valore") })
    }
}

@MainActor
struct DomandeSulRefertoTests {
    @Test func indicazioniDelGastroenterologo() {
        let store = AppStore()
        let text = """
        VISITA GASTROENTEROLOGICA
        Niente vino ed alcolici.
        Pratichi attività fisica di tipo aerobico per almeno tre volte / settimana
        Sotto controllo gastroenterologico
        """
        _ = store.addDocument(name: "Foto di un foglio", analysis: DocumentReader.analyze(text), isSynthetic: false)
        let r = AssistantEngine.reply(to: "In precedenza sono stato dal gastroenterologo, quali sono le indicazioni che mi aveva dato?", store: store)
        let quotes = r.citations.map(\.quote)
        #expect(quotes.contains("Niente vino ed alcolici."))
        #expect(!quotes.contains { $0.folded.contains("dato reale") || $0.folded.contains("ecografia") || $0.folded.contains("digiuno") })
    }
}

@MainActor
struct ConsiglioScrittoTests {
    @Test func cosaMiHaConsigliatoDiMangiare() {
        let store = AppStore()
        let text = """
        VISITA GASTROENTEROLOGICA
        REFERTO:
        Dieta di tipo mediterraneo
        Masticare con cura .
        Niente vino ed alcolici.
        Pratichi attività fisica di tipo aerobico per almeno tre volte / settimana
        """
        _ = store.addDocument(name: "Foto di un foglio", analysis: DocumentReader.analyze(text), isSynthetic: false)
        let r = AssistantEngine.reply(to: "Sono andato alla visita dal gastroenterologo qualche giorno fa, cosa devo mangiare, cosa mi ha consigliato?", store: store)
        #expect(r.kind == .recall)
        #expect(r.intro?.hasPrefix("Sull'alimentazione il medico ha scritto 3 indicazioni") == true)
        let quotes = r.citations.map(\.quote)
        #expect(quotes == ["Dieta di tipo mediterraneo", "Masticare con cura.", "Niente vino ed alcolici."])
        // Un consiglio vero, senza nulla di scritto, resta rifiutato.
        #expect(AssistantEngine.reply(to: "Mi consigli cosa mangiare?", store: AppStore()).kind == .safety)
    }
}
