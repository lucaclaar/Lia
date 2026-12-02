//
//  DocumentsView.swift
//  Pulse224
//
//  Elenco leggibile (nome, tipo, data), caricamento di un PDF e revisione:
//  frase originale accanto all'attività proposta, che la persona decide se aggiungere.
//

import SwiftUI
import UniformTypeIdentifiers
import PhotosUI

struct DocumentsView: View {
    @Environment(AppStore.self) private var store
    @State private var showAdd = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    BigButton(title: "Carica un documento", systemImage: "doc.badge.plus") { showAdd = true }
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                }
                Section {
                    ForEach(store.documents) { doc in
                        NavigationLink(value: doc.id) { DocumentRow(doc: doc) }
                    }
                } header: {
                    Text("I tuoi documenti · solo su questo dispositivo")
                } footer: {
                    Text("Documenti fittizi creati per la demo.")
                }
            }
            .groupedScreen()
            .navigationTitle("Archivio")
            .navigationDestination(for: UUID.self) { DocumentDetailView(documentID: $0) }
            .sheet(isPresented: $showAdd) { AddDocumentSheet() }
        }
    }
}

struct DocumentRow: View {
    let doc: HealthDocument

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            IconTile(systemImage: icon, tint: tint)
            VStack(alignment: .leading, spacing: 2) {
                Text(doc.name)
                    .font(.headline)
                    .fixedSize(horizontal: false, vertical: true)
                Text("\(doc.kind) · \(doc.date.itShort)")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }

    private var icon: String {
        switch doc.kind {
        case "Invito": "envelope.fill"
        case "Prenotazione": "calendar.badge.checkmark"
        case "Promemoria visita": "list.bullet.clipboard.fill"
        default: "doc.text.fill"
        }
    }
    private var tint: Color {
        switch doc.kind {
        case "Invito": Theme.navy
        case "Prenotazione": Theme.navy
        default: Theme.primary
        }
    }
}

struct DocumentDetailView: View {
    let documentID: UUID
    @Environment(AppStore.self) private var store

    var body: some View {
        List {
            if let doc = store.document(documentID) {
                Section {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(doc.name)
                            .font(.title2.bold())
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityAddTraits(.isHeader)
                    }
                    .padding(.vertical, 4)
                    LabeledContent("Tipo", value: doc.kind)
                    LabeledContent("Data", value: doc.date.itShort)
                    LabeledContent("Origine", value: doc.isSynthetic ? "Fittizio" : "Caricato da te")
                }
                let linked = store.sortedItems.filter { $0.source?.documentID == doc.id }
                if !linked.isEmpty {
                    Section("Attività nate da questo documento") {
                        ForEach(linked) { item in
                            VStack(alignment: .leading, spacing: 6) {
                                Text(item.title).font(.headline)
                                Text(item.whenText.capitalizedFirst).font(.subheadline).foregroundStyle(.secondary)
                                StatusBadge(status: item.status)
                            }
                            .padding(.vertical, 2)
                            .accessibilityElement(children: .combine)
                        }
                    }
                }
                DoctorNotesSection(notes: doc.sentences.filter { DocumentReader.isIndication($0.folded) })
            }
        }
        .groupedScreen()
        .navigationTitle("Documento")
        .inlineTitle()
    }
}

// MARK: - Caricamento

struct AddDocumentSheet: View {
    enum Step {
        case choose
        case reading
        case scanning
        case understanding
        case review(HealthDocument, DocumentAnalysis)
        case failed(String)
    }

    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var step: Step = .choose
    @State private var showImporter = false
    #if os(iOS)
    @State private var showCamera = false
    #endif
    @State private var showPhotoPicker = false
    @State private var photoItem: PhotosPickerItem?

    var body: some View {
        NavigationStack {
            Group {
                switch step {
                case .choose, .failed:
                    chooseView
                case .reading, .scanning, .understanding:
                    VStack(spacing: 16) {
                        ProgressView().controlSize(.large)
                        Text(progressText).font(.headline)
                        if case .understanding = step {
                            Label("Intelligenza artificiale su questo iPhone", systemImage: "sparkles")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Theme.ground)
                    .accessibilityElement(children: .combine)
                case .review(let doc, let analysis):
                    DocumentReviewView(document: doc, analysis: analysis) { dismiss() }
                }
            }
            .navigationTitle("Carica un documento")
            .inlineTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Chiudi") { dismiss() }
                }
            }
            #if os(iOS)
            .fullScreenCover(isPresented: $showCamera) {
                DocumentCameraView(onFinish: { images in
                    showCamera = false
                    loadScan(images)
                }, onCancel: { showCamera = false }, onError: {
                    showCamera = false
                    step = .failed("La fotocamera non è disponibile. Puoi scegliere una foto o usare il PDF di esempio.")
                })
                .ignoresSafeArea()
            }
            #endif
            .photosPicker(isPresented: $showPhotoPicker, selection: $photoItem, matching: .images)
            .onChange(of: photoItem) { _, item in loadPhoto(item) }
            .fileImporter(isPresented: $showImporter, allowedContentTypes: [.pdf]) { result in
                switch result {
                case .success(let url): load(url: url, name: DocumentReader.displayName(for: url), synthetic: false)
                case .failure: step = .failed("Non è stato possibile aprire il file.")
                }
            }
        }
    }

    private var chooseView: some View {
        List {
            Section {
                Text("Fai una foto al foglio: Lia legge date e cose da fare e ti mostra le frasi originali.")
                    .font(.body)
                    .fixedSize(horizontal: false, vertical: true)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 0, leading: 8, bottom: 8, trailing: 8))
                if case .failed(let message) = step {
                    Label(message, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(Theme.navy)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            // Azione principale: fotografa il foglio, lo legge e lo riconosce da solo.
            Section {
                Button {
                    #if os(iOS)
                    if DocumentCameraView.isSupported { showCamera = true } else { showPhotoPicker = true }
                    #else
                    showPhotoPicker = true
                    #endif
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "doc.viewfinder")
                        Text("Fotografa un foglio")
                    }
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 36)
                }
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.capsule)
                .controlSize(.large)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            }

            Section {
                Button { showImporter = true } label: {
                    Label("Scegli un PDF", systemImage: "folder")
                }
                Button { showPhotoPicker = true } label: {
                    Label("Scegli una foto", systemImage: "photo")
                }
            } footer: {
                Text("Il documento viene letto su questo dispositivo. Per la demo usa solo documenti fittizi.")
            }

            Section {
                Button("Usa un documento di esempio") {
                    if let url = DocumentReader.samplePDFURL {
                        load(url: url, name: "Promemoria visita di controllo", synthetic: true)
                    } else {
                        review(text: Demo.sampleDocumentText, name: "Promemoria visita di controllo", synthetic: true)
                    }
                }
                .accessibilityIdentifier("document.example")
                .font(.subheadline)
                .frame(maxWidth: .infinity)
                .listRowBackground(Color.clear)
            }
        }
        .groupedScreen()
        .onAppear {
            #if DEBUG
            if let path = UserDefaults.standard.string(forKey: "demoPDF") {
                let url = URL(fileURLWithPath: path)
                load(url: url, name: DocumentReader.displayName(for: url), synthetic: false)
            }
            if UserDefaults.standard.bool(forKey: "demoSample"), let url = DocumentReader.samplePDFURL {
                load(url: url, name: "Promemoria visita di controllo", synthetic: true)
            }
            #endif
        }
    }

    /// Foto scattate o scelte: testo letto sul dispositivo, poi lo stesso analizzatore dei PDF.
    private func loadScan(_ images: [CGImage]) {
        guard !images.isEmpty else { step = .choose; return }
        step = .scanning
        Task {
            do {
                let text = try await ScanReader.recognizeText(in: images)
                guard text.trimmingCharacters(in: .whitespacesAndNewlines).count > 10 else {
                    step = .failed("Non riesco a leggere il foglio. Prova con più luce, tenendo il telefono fermo.")
                    return
                }
                // Foundation Models sul dispositivo capisce il foglio; se non c'è, valgono le regole.
                step = .understanding
                let analysis = await DocumentAI.analyze(text) ?? DocumentReader.analyze(text)
                let name = analysis.visitTitle.map { "Foto: \($0)" } ?? "Foto di un foglio"
                showReview(analysis, name: name, synthetic: false)
            } catch {
                step = .failed("Non riesco a leggere il foglio. Riprova.")
            }
        }
    }

    private func loadPhoto(_ item: PhotosPickerItem?) {
        guard let item else { return }
        step = .scanning
        Task {
            guard let data = try? await item.loadTransferable(type: Data.self),
                  let image = DocumentReader.image(from: data) else {
                photoItem = nil
                step = .failed("Non è stato possibile aprire la foto.")
                return
            }
            photoItem = nil
            loadScan([image])
        }
    }

    private var progressText: String {
        switch step {
        case .scanning: "Leggo il testo della foto…"
        case .understanding: "Cerco date e cose da fare…"
        default: "Sto leggendo il documento…"
        }
    }

    private func load(url: URL, name: String, synthetic: Bool) {
        step = .reading
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            let text = try DocumentReader.text(fromPDF: url)
            if synthetic {
                review(text: text, name: name, synthetic: true)
            } else {
                // PDF vero: stessa analisi delle foto (AI sul dispositivo, regole come rete di sicurezza).
                step = .understanding
                Task {
                    let analysis = await DocumentAI.analyze(text) ?? DocumentReader.analyze(text)
                    showReview(analysis, name: name, synthetic: false)
                }
            }
        } catch {
            if synthetic {
                review(text: Demo.sampleDocumentText, name: name, synthetic: true)
            } else {
                step = .failed(error.localizedDescription)
            }
        }
    }

    private func review(text: String, name: String, synthetic: Bool) {
        showReview(DocumentReader.analyze(text), name: name, synthetic: synthetic)
    }

    private func showReview(_ analysis: DocumentAnalysis, name: String, synthetic: Bool) {
        let document = store.addDocument(name: name, analysis: analysis, isSynthetic: synthetic)
        withAnimation { step = .review(document, analysis) }
        Announce.say("Documento letto. Attività da verificare: \(analysis.proposals.count).")
    }
}

struct DocumentReviewView: View {
    let document: HealthDocument
    let analysis: DocumentAnalysis
    let onDone: () -> Void

    @Environment(AppStore.self) private var store
    @State private var imported = false

    var body: some View {
        let mine = store.items.filter { $0.source?.documentID == document.id }
        List {
            Section {
                HStack(spacing: 12) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.title)
                        .foregroundStyle(Theme.greenText)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(mine.isEmpty ? "Documento salvato" : "Ho organizzato tutto").font(.headline)
                        Text(document.kind).font(.subheadline).foregroundStyle(.secondary)
                        Text(document.name).font(.subheadline).foregroundStyle(.secondary)
                        if analysis.extractedByAI {
                            Label("Capito con l'AI su questo iPhone", systemImage: "sparkles")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Theme.navy)
                        }
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("document.review")
            } footer: {
                if !mine.isEmpty {
                    Text("Ogni cosa è nel suo giorno. Ti avviso la mattina di quel giorno, e la sera prima della visita.")
                }
            }

            if mine.isEmpty {
                Section { Text("Non ho trovato appuntamenti o cose da fare in questo documento. Lo trovi nell'Archivio.").foregroundStyle(.secondary) }
            }

            ForEach(DayGroup.make(mine), id: \.title) { group in
                Section(group.title) {
                    ForEach(group.items) { item in
                        DisclosureGroup {
                            if let q = item.source?.text {
                                QuoteBlock(caption: "Nel documento c'è scritto", text: q)
                            }
                        } label: {
                            Label {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.title).font(.headline)
                                    if item.kind == .visita || item.hasTime {
                                        Text(item.whenText.capitalizedFirst).font(.subheadline).foregroundStyle(.secondary)
                                    }
                                }
                            } icon: {
                                Image(systemName: item.kind == .visita ? "stethoscope" : "checklist")
                                    .foregroundStyle(Theme.navy)
                            }
                        }
                        .swipeActions {
                            Button("Togli", role: .destructive) { withAnimation { store.removeItem(item.id) } }
                        }
                    }
                }
            }

            DoctorNotesSection(notes: analysis.notes)

            if !analysis.skippedTherapySentences.isEmpty {
                Section {
                    Label("\(analysis.skippedTherapySentences.count) frasi parlano di farmaci o terapie: non le trasformo in attività. Per queste indicazioni fai riferimento al medico o al farmacista.",
                          systemImage: "cross.case")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }

            Section {
                Button(action: onDone) {
                    Text("Fine").font(.headline).frame(maxWidth: .infinity, minHeight: 36)
                }
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.capsule)
                .controlSize(.large)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            }
        }
        .groupedScreen()
        .onAppear {
            guard !imported else { return }
            imported = true
            store.importDocument(analysis, doc: document)
            Announce.say("Ho messo in agenda le cose da fare, giorno per giorno.")
            #if DEBUG
            if UserDefaults.standard.bool(forKey: "demoAutoDone") {
                Task { try? await Task.sleep(for: .seconds(2)); onDone() }
            }
            #endif
        }
    }
}

private struct ProposalSection: View {
    @Binding var proposal: TaskProposal
    let onDecide: (TaskProposal.Decision) -> Void

    var body: some View {
        Section {
            QuoteBlock(caption: "Nel documento c'è scritto", text: proposal.quote)
                .listRowInsets(EdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12))
                .accessibilityElement(children: .combine)

            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "arrow.turn.down.right")
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(proposal.title)
                        .font(.headline)
                        .fixedSize(horizontal: false, vertical: true)
                    if let d = proposal.dueDate {
                        Text("Entro \(d.itWeekdayDayMonth)").font(.subheadline).foregroundStyle(.secondary)
                    }
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Attività proposta: \(proposal.title)")

            switch proposal.decision {
            case .pending:
                Button { onDecide(.added) } label: {
                    Label("Aggiungi alle cose da fare", systemImage: "plus.circle.fill")
                        .font(.body.weight(.semibold))
                        .frame(minHeight: 44)
                }
                .accessibilityIdentifier("document.addProposal")
                Button { onDecide(.dismissed) } label: {
                    Label("Non serve", systemImage: "xmark.circle")
                        .frame(minHeight: 44)
                }
                .tint(.secondary)
            case .added:
                Label("Aggiunta alle cose da fare", systemImage: "checkmark.circle.fill")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Theme.greenText)
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("document.proposalAdded")
            case .dismissed:
                Label("Non aggiunta", systemImage: "minus.circle")
                    .foregroundStyle(.secondary)
                    .frame(minHeight: 44)
            }
        }
    }
}

struct DoctorNotesSection: View {
    let notes: [String]
    var body: some View {
        if !notes.isEmpty {
            Section {
                ForEach(notes, id: \.self) { n in
                    HStack(alignment: .top, spacing: 10) {
                        RoundedRectangle(cornerRadius: 1.5).fill(Theme.green).frame(width: 3)
                        Text("«\(n.trimmingCharacters(in: .whitespaces))»")
                            .font(.callout)
                            .foregroundStyle(Theme.navy)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            } header: {
                Text("Indicazioni scritte dal medico")
            } footer: {
                Text("Le riporto come sono scritte, senza aggiungere nulla. Per qualsiasi dubbio chiedi al medico.")
            }
        }
    }
}
