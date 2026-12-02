//
//  PreventionFeed.swift
//  Lia
//
//  Notizie da fonti pubbliche ufficiali (feed RSS aperti, senza account).
//  L'app fa solo una richiesta GET: non invia nulla della persona.
//  L'ultimo risultato è salvato sul dispositivo e mostrato anche senza internet.
//

import Foundation

struct PreventionNews: Identifiable, Codable, Hashable {
    var id: String { link }
    let title: String
    let link: String
    let date: Date?
    let source: String
}

struct PreventionSource: Sendable {
    let name: String
    let url: URL

    /// Fonti verificate: rispondono con RSS valido.
    static let all: [PreventionSource] = [
        PreventionSource(name: "AGENAS · Agenzia nazionale per i servizi sanitari regionali",
                         url: URL(string: "https://www.agenas.gov.it/?format=feed&type=rss")!),
        PreventionSource(name: "ECDC · Centro europeo per la prevenzione delle malattie",
                         url: URL(string: "https://www.ecdc.europa.eu/en/taxonomy/term/1307/feed")!),
    ]
}

@MainActor
@Observable
final class PreventionFeed {
    static let shared = PreventionFeed()

    private(set) var news: [PreventionNews] = []
    private(set) var updated: Date?
    private(set) var loading = false
    private(set) var failed = false

    private let cacheKey = "preventionNews.v1"
    private let dateKey = "preventionNews.updated"

    /// Parole legate alla prevenzione e all'invecchiamento in salute (italiano e inglese).
    private static let keywords = ["prevenz", "screening", "vaccin", "anzian", "invecchiam", "cronic", "cure palliative",
                                   "case della comunit", "casa della comunit", "telemedicina", "liste di attesa",
                                   "prevention", "screening", "vaccination", "older", "ageing", "aging", "antibiotic"]

    init() {
        if let data = UserDefaults.standard.data(forKey: cacheKey),
           let cached = try? JSONDecoder().decode([PreventionNews].self, from: data) {
            news = cached
        }
        updated = UserDefaults.standard.object(forKey: dateKey) as? Date
    }

    func refresh() async {
        guard !loading else { return }
        loading = true
        defer { loading = false }
        var all: [PreventionNews] = []
        for source in PreventionSource.all {
            var request = URLRequest(url: source.url, timeoutInterval: 12)
            request.setValue("application/rss+xml, application/xml", forHTTPHeaderField: "Accept")
            guard let (data, response) = try? await URLSession.shared.data(for: request),
                  (response as? HTTPURLResponse)?.statusCode == 200 else { continue }
            let host = source.url.host
            all += RSSParser.parse(data, source: source.name).filter {
                URL(string: $0.link)?.host == host
            }
        }
        guard !all.isEmpty else { failed = news.isEmpty; return }
        failed = false

        let relevant = all.filter { item in
            let t = item.title.lowercased()
            return Self.keywords.contains { t.contains($0) }
        }
        var seen = Set<String>()
        let chosen = relevant.sorted { ($0.date ?? .distantPast) > ($1.date ?? .distantPast) }
            .filter { seen.insert($0.id).inserted }
        news = Array(chosen.prefix(6))
        updated = .now
        if let data = try? JSONEncoder().encode(news) { UserDefaults.standard.set(data, forKey: cacheKey) }
        UserDefaults.standard.set(updated, forKey: dateKey)
    }
}

/// Lettore RSS 2.0 minimo: titolo, link, data.
nonisolated final class RSSParser: NSObject, XMLParserDelegate {
    private var items: [PreventionNews] = []
    private var current: [String: String]?
    private var text = ""
    private let source: String

    private init(source: String) { self.source = source }

    static func parse(_ data: Data, source: String) -> [PreventionNews] {
        let delegate = RSSParser(source: source)
        let parser = XMLParser(data: data)
        parser.delegate = delegate
        parser.parse()
        return delegate.items
    }

    private static let formatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "EEE, dd MMM yyyy HH:mm:ss Z"
        return f
    }()

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?,
                qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
        if elementName == "item" { current = [:] }
        text = ""
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) { text += string }

    func parser(_ parser: XMLParser, foundCDATA CDATABlock: Data) {
        text += String(data: CDATABlock, encoding: .utf8) ?? ""
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if elementName == "item", let c = current {
            if let title = c["title"], let link = c["link"], !title.isEmpty, link.hasPrefix("https://") {
                items.append(PreventionNews(title: title, link: link,
                                            date: c["pubDate"].flatMap { Self.formatter.date(from: $0) },
                                            source: source))
            }
            current = nil
        } else if current != nil, ["title", "link", "pubDate"].contains(elementName) {
            current?[elementName] = value
        }
        text = ""
    }
}
