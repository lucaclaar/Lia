//
//  Components.swift
//  Pulse224
//
//  Design system "Maestro" applicato secondo le Human Interface Guidelines:
//  - controlli e liste di sistema (insetGrouped), tipografia di sistema con Dynamic Type;
//  - colore primario #125A86 (AccentColor), sfondo #F4F7FA (Ground), raggio 6 per tag e riquadri;
//  - colori semantici con varianti per modalità scura e «Aumenta contrasto»;
//  - stati sempre scritti a parole + forma dell'icona, mai solo colore;
//  - azioni principali alte almeno 56 pt, con icona e testo.
//

import SwiftUI

enum Theme {
    // Identità Lia – design «Lia – Chiaro» (Sketch).
    static let navy = Color("BrandNavy")          // #2A2A72 testi e titoli
    static let green = Color("BrandGreen")        // #56C1A3 riempimenti (bolle, pulsanti)
    static let greenText = Color("BrandGreenText")// #2B8268 icone e link verdi leggibili
    static let ochre = Color("BrandOchre")        // #8F6420 icone e scadenze su panna
    static let cream = Color("BrandCream")        // #FAEAD2
    static let lavender = Color("BrandLavender")  // #9A9AE6 solo nell'anello della sfera
    static let chip = Color("BrandChip")          // #EFEBE4 capsule secondarie
    static let ink2 = Color("BrandInk2")          // #6B6B80 testo secondario
    static let primary = navy
    static let ground = Color("Ground")           // #FAF6F0
    static let surface = Color("Surface")         // bianco
    static let raised = chip
    static let cardRadius: CGFloat = 24
    static let radius: CGFloat = 6
    static let minTarget: CGFloat = 50
}

/// Icona SF Symbol in un cerchio tinto, come nel design (40 pt, fondo al 20%).
struct TintedIcon: View {
    enum Style { case ochre, green, navy }
    let systemImage: String
    var style: Style = .green
    var size: CGFloat = 40

    var body: some View {
        let (fg, bg): (Color, Color) = switch style {
        case .ochre: (Theme.ochre, Theme.cream.opacity(0.2))
        case .green: (Theme.greenText, Theme.green.opacity(0.2))
        case .navy: (Theme.navy, Theme.navy.opacity(0.2))
        }
        Image(systemName: systemImage)
            .font(.system(size: size * 0.48, weight: .semibold))
            .foregroundStyle(fg)
            .frame(width: size, height: size)
            .background(bg, in: .circle)
            .accessibilityHidden(true)
    }
}

/// Il logo Lia. `onDark` = versione crema per fondi blu.
struct LiaLogo: View {
    var onDark = false
    var height: CGFloat = 44
    var body: some View {
        Image(onDark ? "LiaLogo" : "LiaLogoNavy")
            .resizable().scaledToFit()
            .frame(height: height)
            .accessibilityLabel("Lia")
    }
}

/// Avatar con la figura del marchio Lia (asset «persona»), su cerchio colorato.
struct PersonAvatar: View {
    var tint: Color = Theme.green
    var size: CGFloat = 44
    var body: some View {
        Image("LiaPerson")
            .renderingMode(.template)
            .resizable().scaledToFit()
            .foregroundStyle(Theme.cream)
            .padding(size * 0.24)
            .frame(width: size, height: size)
            .background(tint, in: .circle)
            .accessibilityHidden(true)
    }
}

/// Compatibilità con il codice esistente.
enum Palette {
    static let primary = Theme.primary
    static let card = Theme.surface
}

// MARK: - Pulsanti

/// Contenuto di un'azione principale: icona + testo, centrato come i pulsanti di sistema.
struct BigButtonLabel: View {
    let title: String
    let systemImage: String

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // Con testi molto grandi l'icona va sopra, così il testo ha tutta la larghezza.
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 6))
            : AnyLayout(HStackLayout(spacing: 10))
        layout {
            Image(systemName: systemImage)
                .imageScale(.large)
                .accessibilityHidden(true)
            Text(title)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, typeSize.isAccessibilitySize ? 8 : 0)
        .font(.body.weight(.semibold))
        .frame(maxWidth: .infinity, minHeight: Theme.minTarget - 14)
        .accessibilityElement(children: .combine)
    }
}

/// Azione principale a tutta larghezza, ≥ 56 pt, stile di sistema.
struct BigButton: View {
    enum Style { case prominent, secondary, destructive }

    let title: String
    let systemImage: String
    var style: Style = .prominent
    var hint: String? = nil
    let action: () -> Void

    var body: some View {
        Button(role: style == .destructive ? .destructive : nil, action: action) {
            BigButtonLabel(title: title, systemImage: systemImage)
        }
        .bigButtonStyle(style)
        .accessibilityHint(hint ?? "")
    }
}

/// Stile da applicare anche ai NavigationLink che devono apparire come pulsanti.
struct BigButtonStyle: ViewModifier {
    let style: BigButton.Style
    @Environment(\.dynamicTypeSize) private var typeSize

    func body(content: Content) -> some View {
        styled(content)
            .buttonBorderShape(typeSize.isAccessibilitySize ? .roundedRectangle(radius: 16) : .capsule)
    }

    @ViewBuilder private func styled(_ content: Content) -> some View {
        switch style {
        case .prominent:
            content.buttonStyle(.borderedProminent).controlSize(.large)
        case .secondary:
            content.buttonStyle(.bordered).controlSize(.large)
        case .destructive:
            content.buttonStyle(.bordered).controlSize(.large).tint(.red)
        }
    }
}

extension View {
    func bigButtonStyle(_ style: BigButton.Style) -> some View { modifier(BigButtonStyle(style: style)) }
}

// MARK: - Icone e righe

/// Icona su quadrato colorato, come nelle Impostazioni di sistema.
struct IconTile: View {
    let systemImage: String
    var tint: Color = Theme.primary
    @ScaledMetric(relativeTo: .body) private var size: CGFloat = 30

    var body: some View {
        Image(systemName: systemImage)
            .font(.system(size: size * 0.52, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(tint.gradient, in: .rect(cornerRadius: Theme.radius + 1))
            .accessibilityHidden(true)
    }
}

// MARK: - Stato

/// Stato scritto a parole + icona di forma diversa + colore semantico.
struct StatusBadge: View {
    let status: ItemStatus

    var body: some View {
        Label(status.rawValue, systemImage: icon)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(color.opacity(0.12), in: .rect(cornerRadius: Theme.radius))
            .accessibilityLabel("Stato: \(status.rawValue)")
    }

    private var icon: String {
        switch status {
        case .daFare: "circle"
        case .fatto: "checkmark.circle.fill"
        case .nonConfermato: "questionmark.circle"
        }
    }
    private var color: Color {
        switch status {
        case .daFare: Theme.navy
        case .fatto: Theme.green
        case .nonConfermato: .secondary
        }
    }
}

// MARK: - Fonte

/// La frase originale del documento, citata in modo riconoscibile.
struct SourceQuoteView: View {
    let quote: SourceQuote

    var body: some View {
        QuoteBlock(caption: quote.documentName, text: quote.text)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Frase originale dal documento \(quote.documentName): \(quote.text)")
    }
}

struct QuoteBlock: View {
    var caption: String?
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let caption {
                Label(caption, systemImage: "doc.text")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .labelStyle(.titleAndIcon)
            }
            Text(text)
                .font(.callout)
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 8)
        .padding(.leading, 12)
        .padding(.trailing, 8)
        .background(Theme.primary.opacity(0.06), in: .rect(cornerRadius: Theme.radius))
        .overlay(alignment: .leading) {
            UnevenRoundedRectangle(topLeadingRadius: Theme.radius, bottomLeadingRadius: Theme.radius)
                .fill(Theme.primary)
                .frame(width: 3)
        }
    }
}

// MARK: - Contenitori

/// Superficie per contenuti fuori da una List (raggio del design system).
struct Card<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) { content }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(Theme.surface, in: .rect(cornerRadius: 12))
    }
}

/// Etichetta discreta: è una demo con dati fittizi.
struct DemoBadge: View {
    var body: some View {
        Label("Demo con dati fittizi", systemImage: "info.circle")
            .font(.footnote)
            .foregroundStyle(.secondary)
            .accessibilityLabel("Versione dimostrativa con dati fittizi")
    }
}

/// Conferma dell'esito ("Richiesta inviata"), annunciata anche a VoiceOver.
struct ConfirmationBanner: View {
    let text: String

    var body: some View {
        Label {
            Text(text).font(.subheadline.weight(.semibold))
        } icon: {
            Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.greenText)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.regularMaterial, in: .rect(cornerRadius: 12))
        .shadow(color: .black.opacity(0.08), radius: 8, y: 2)
        .padding(.horizontal)
        .transition(.move(edge: .top).combined(with: .opacity))
        .accessibilityAddTraits(.isStaticText)
    }
}

extension View {
    /// Mostra il banner di conferma sopra il contenuto.
    func confirmationBanner(_ text: String?) -> some View {
        overlay(alignment: .top) {
            if let text { ConfirmationBanner(text: text).padding(.top, 4) }
        }
        .animation(.snappy, value: text)
    }
}

enum Announce {
    /// Fa leggere un messaggio a VoiceOver (es. «Richiesta inviata»).
    static func say(_ text: String) {
        AccessibilityNotification.Announcement(text).post()
    }
}

/// Avviso fisso sui limiti dell'assistente.
struct SafetyNote: View {
    var body: some View {
        Text("Non faccio diagnosi e non do indicazioni sui farmaci. Per i dubbi: medico, farmacista o SSN. Emergenze: **112**.")
            .font(.footnote)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// Riga di lista con icona, titolo e sottotitolo (gerarchia: headline → subheadline).
struct InfoRow: View {
    let systemImage: String
    var tint: Color = Theme.primary
    let title: String
    var subtitle: String? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            IconTile(systemImage: systemImage, tint: tint)
                .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 5 }
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.body)
                if let subtitle {
                    Text(subtitle).font(.subheadline).foregroundStyle(.secondary)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Modificatori di schermata

extension ToolbarItemPlacement {
    #if os(macOS)
    static var liaLeading: Self { .navigation }
    static var liaTrailing: Self { .primaryAction }
    #else
    static var liaLeading: Self { .topBarLeading }
    static var liaTrailing: Self { .topBarTrailing }
    #endif
}

extension View {
    /// Lista raggruppata di sistema su sfondo «Ground».
    func groupedScreen() -> some View {
        #if os(iOS)
        self.listStyle(.insetGrouped)
        #else
        self
        #endif
    }

    /// Titolo piccolo nella barra (schermate di dettaglio).
    func inlineTitle() -> some View {
        #if os(iOS)
        self.navigationBarTitleDisplayMode(.inline)
        #else
        self
        #endif
    }
}

// MARK: - Pulse (design di Sketch)

/// Card scura arrotondata, come nel design.
struct PulseCard<Content: View>: View {
    var padding: CGFloat = 16
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) { content }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(padding)
            .background(Theme.surface, in: .rect(cornerRadius: Theme.cardRadius))
    }
}

/// L'orb dell'assistente: anello a gradiente con l'onda al centro.
struct AssistantOrb: View {
    var size: CGFloat = 112
    var listening = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var spin = false

    private let colors: [Color] = [Theme.green, Theme.cream, Theme.lavender, Theme.green]

    var body: some View {
        ZStack {
            Circle()
                .fill(AngularGradient(colors: colors, center: .center))
                .blur(radius: size * 0.16)
                .opacity(listening ? 0.8 : 0.45)
                .scaleEffect(listening ? 1.2 : 1.13)
            Circle()
                .fill(AngularGradient(colors: colors, center: .center))
                .rotationEffect(.degrees(spin ? 360 : 0))
                .padding(size * 0.059)
            Circle()
                .fill(LinearGradient(colors: [.white, Color(red: 0.945, green: 0.925, blue: 0.894)], startPoint: .top, endPoint: .bottom))
                .padding(size * 0.1)
            Image(systemName: "waveform")
                .font(.system(size: size * 0.26, weight: .medium))
                .foregroundStyle(Theme.navy)
                .symbolEffect(.variableColor.iterative, isActive: listening && !reduceMotion)
        }
        .frame(width: size, height: size)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.linear(duration: 8).repeatForever(autoreverses: false)) { spin = true }
        }
        .animation(.easeInOut(duration: 0.4), value: listening)
        .accessibilityHidden(true)
    }
}

/// Una frase esatta con chi l'ha detta o scritta, quando e come.
struct CitationView: View {
    let citation: Citation

    private var tint: Color {
        if case .voice = citation.channel { return Theme.navy }
        return Theme.greenText
    }

    private var icon: String {
        if case .voice = citation.channel { return "person.fill" }
        return "stethoscope"
    }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            RoundedRectangle(cornerRadius: 1.5).fill(tint).frame(width: 3)
            VStack(alignment: .leading, spacing: 4) {
                Text("«\(citation.quote)»")
                    .font(.body)
                    .fixedSize(horizontal: false, vertical: true)
                Label(citation.caption, systemImage: icon)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(tint)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(citation.lead) \(citation.quote). Fonte: \(citation.caption)")
    }
}

/// Piccola etichetta «Solo su questo iPhone».
struct OnDeviceChip: View {
    var text = "Solo su questo iPhone"
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "lock.fill").foregroundStyle(Theme.greenText)
            Text(text).foregroundStyle(Theme.navy)
        }
        .font(.caption.weight(.medium))
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(.white, in: .capsule)
        .overlay(Capsule().strokeBorder(Theme.navy.opacity(0.1)))
    }
}
