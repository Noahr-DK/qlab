import Foundation

// MARK: - Backup (same format as the Q Lab web app, so backups move both ways)

struct Backup: Codable {
    var app = "qlab"
    var v = 1
    var exported: Double = nowMs
    var data: DB
}

enum BackupIO {
    static func makeFile(_ db: DB) throws -> URL {
        let enc = JSONEncoder()
        let data = try enc.encode(Backup(data: db))
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("QLab-backup-\(stamp()).json")
        try data.write(to: url, options: .atomic)
        return url
    }

    static func stamp() -> String {
        let d = dateOf(nowMs), c = Cal.cal
        return String(format: "%04d-%02d-%02d", c.component(.year, from: d), c.component(.month, from: d), c.component(.day, from: d))
    }

    /// Returns a DB if the data looks like a Q Lab backup (web or app).
    static func parse(_ data: Data) -> (db: DB, exported: Double?)? {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        let dec = JSONDecoder()
        if let inner = obj["data"] as? [String: Any], inner["workouts"] != nil,
           let b = try? dec.decode(Backup.self, from: data) {
            return (b.data, obj["exported"] as? Double)
        }
        if obj["workouts"] != nil, let db = try? dec.decode(DB.self, from: data) { return (db, nil) }
        return nil
    }

    static func csvFile(_ store: Store) throws -> URL {
        var rows: [[String]] = [["Dato", "Slut", "Træning", "Øvelse", "Muskelgruppe", "Sæt", "Type", "Vægt", "Reps", "Sekunder", "Km", "RPE", "Note", "Træningsnote", "Kropsvægt"]]
        func n(_ v: Double?) -> String { v.map { Fmt.input($0) } ?? "" }
        func dt(_ t: Double) -> String { "\(stampOf(t)) \(Fmt.clock(t).replacingOccurrences(of: ".", with: ":"))" }
        for w in store.done.reversed() {
            var first = true
            for it in w.items {
                let e = store.ex(it.exId)
                var k = 0
                for s in it.sets where perf(s, e.type) {
                    k += 1
                    rows.append([dt(w.start), dt(w.end ?? w.start), w.name, e.name, store.cat(e.cat).name, "\(k)", s.type.title,
                                 n(s.w), n(s.r), n(s.t), n(s.d), n(s.rpe), s.note, first ? w.note : "", first ? n(w.bw) : ""])
                    first = false
                }
            }
        }
        func cell(_ c: String) -> String {
            c.contains(where: { $0 == ";" || $0 == "\"" || $0 == "\n" || $0 == "\r" }) ? "\"" + c.replacingOccurrences(of: "\"", with: "\"\"") + "\"" : c
        }
        let text = "\u{FEFF}" + rows.map { $0.map(cell).joined(separator: ";") }.joined(separator: "\r\n")
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("QLab-\(stamp()).csv")
        try text.write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    static func stampOf(_ t: Double) -> String {
        let d = dateOf(t), c = Cal.cal
        return String(format: "%04d-%02d-%02d", c.component(.year, from: d), c.component(.month, from: d), c.component(.day, from: d))
    }
}

extension Store {
    func restore(_ src: DB, replace: Bool) {
        let snap = db
        if replace {
            var d = src
            if let a = d.active, !d.workouts.contains(where: { $0.id == a && $0.end == nil }) { d.active = nil }
            db = d
        } else {
            var d = db
            func merge<T: Identifiable>(_ a: inout [T], _ b: [T]) where T.ID == String {
                let have = Set(a.map(\.id)); a.append(contentsOf: b.filter { !have.contains($0.id) })
            }
            // Øvelser med samme navn er den samme øvelse – også selvom de er lavet på en anden enhed.
            var src = src
            let ids = Set(d.ex.map(\.id))
            let byName = Dictionary(d.ex.map { ($0.name.trimmingCharacters(in: .whitespaces).lowercased(), $0.id) }, uniquingKeysWith: { a, _ in a })
            var remap: [String: String] = [:]
            for e in src.ex where !ids.contains(e.id) {
                if let have = byName[e.name.trimmingCharacters(in: .whitespaces).lowercased()] { remap[e.id] = have }
            }
            if !remap.isEmpty {
                src.ex.removeAll { remap[$0.id] != nil }
                for i in src.routines.indices { for j in src.routines[i].items.indices { if let n = remap[src.routines[i].items[j].exId] { src.routines[i].items[j].exId = n } } }
                for i in src.workouts.indices { for j in src.workouts[i].items.indices { if let n = remap[src.workouts[i].items[j].exId] { src.workouts[i].items[j].exId = n } } }
            }
            merge(&d.cats, src.cats); merge(&d.ex, src.ex); merge(&d.routines, src.routines); merge(&d.splits, src.splits)
            merge(&d.workouts, src.workouts.filter { $0.end != nil }); merge(&d.body, src.body)
            db = d
        }
        rest.stop()
        say(replace ? "Backuppen er gendannet" : "Backuppen er flettet ind", undo: snap)
    }
}

// MARK: - CSV import (RepCount, Strong, Hevy, Q Lab)

final class CSVImport: ObservableObject {
    struct Field: Identifiable { let id: String; let title: String; let pattern: String; var required = false }
    static let fields: [Field] = [
        Field(id: "date", title: "Dato / starttid", pattern: "^(date|dato|start|start ?time|start ?date|workout ?start|workout ?start ?time|started|starttidspunkt|starttid|workout ?date|datetime|day|tidspunkt|time|timestamp)$", required: true),
        Field(id: "wname", title: "Træningens navn", pattern: "^(workout ?name|workout|workout ?title|routine|routine ?name|rutine|title|name|navn|session|træning|træningsnavn)$"),
        Field(id: "ex", title: "Øvelse", pattern: "^(exercise ?name|exercise|exercise ?title|øvelse|øvelsesnavn|movement|lift)$", required: true),
        Field(id: "cat", title: "Muskelgruppe", pattern: "^(category|kategori|muscle ?group|muscle|body ?part|muskelgruppe)$"),
        Field(id: "w", title: "Vægt", pattern: "^(weight|weight ?kg|weight ?lbs?|vægt|vægt ?kg|kg|lbs?|load)$"),
        Field(id: "r", title: "Reps", pattern: "^(reps|repetitions|gentagelser|rep|reps ?count)$"),
        Field(id: "type", title: "Sæt-type", pattern: "^(set ?type|type|settype|warm ?up|warmup|opvarmning|is ?warmup)$"),
        Field(id: "end", title: "Sluttid", pattern: "^(end|end ?time|end ?date|workout ?end|workout ?end ?time|ended|slut|sluttid|sluttidspunkt|finish)$"),
        Field(id: "dur", title: "Varighed", pattern: "^(duration|varighed|workout ?duration|length)$"),
        Field(id: "t", title: "Tid pr. sæt (sek.)", pattern: "^(seconds|duration ?seconds|duration ?s|sekunder|time ?seconds|set ?duration)$"),
        Field(id: "dist", title: "Distance (km)", pattern: "^(distance|distance ?km|km|distance ?meters?)$"),
        Field(id: "rpe", title: "RPE", pattern: "^(rpe)$"),
        Field(id: "note", title: "Sæt-note", pattern: "^(notes?|noter|note|set ?notes?|comment|comments)$"),
        Field(id: "wnote", title: "Træningsnote", pattern: "^(workout ?notes?|description|træningsnote)$"),
        Field(id: "bw", title: "Kropsvægt", pattern: "^(body ?weight|bodyweight|kropsvægt)$")
    ]

    let name: String
    let head: [String]
    let rows: [[String]]
    @Published var map: [String: Int] = [:]
    @Published var order = "auto"
    @Published var lbs = false

    struct Row { let ex: String; let cat: String; let t: Double; let start: String; let wname: String; let end: String; let dur: String; let w: Double?; let r: Double?
        let type: SetType; let st: Double?; let d: Double?; let rpe: Double?; let note: String; let wnote: String; let bw: Double? }

    init?(text: String, name: String) {
        let rows = CSVImport.parse(text)
        guard rows.count > 1 else { return nil }
        self.name = name
        head = rows[0].map { $0.trimmingCharacters(in: .whitespaces) }
        self.rows = Array(rows.dropFirst())
        let hn = head.map(CSVImport.norm)
        var used = Set<Int>()
        for f in CSVImport.fields {
            if let i = hn.indices.first(where: { !used.contains($0) && hn[$0].range(of: f.pattern, options: [.regularExpression, .caseInsensitive]) != nil }) {
                map[f.id] = i; used.insert(i)
            }
        }
        lbs = hn.contains { $0.range(of: "lbs?\\b", options: .regularExpression) != nil } && !hn.contains { $0.contains("kg") }
        // Har filen både start- og sluttid pr. træning (RepCount), er "Duration" tiden pr. sæt.
        if map["end"] != nil, map["t"] == nil, let i = map["dur"], hn[i] == "duration" { map["t"] = i; map["dur"] = nil }
    }

    static func norm(_ h: String) -> String {
        var s = h.lowercased()
        for c in ["(", ")", "[", "]"] { s = s.replacingOccurrences(of: c, with: " ") }
        for c in ["_", "-", "/", "."] { s = s.replacingOccurrences(of: c, with: " ") }
        return s.split(separator: " ").joined(separator: " ")
    }

    static func parse(_ raw: String) -> [[String]] {
        let text = raw.hasPrefix("\u{FEFF}") ? String(raw.dropFirst()) : raw
        let first = text.split(whereSeparator: \.isNewline).first.map(String.init) ?? ""
        let delim: Character = [",", ";", "\t"].map { (c: Character) in (c, first.filter { $0 == c }.count) }.max { $0.1 < $1.1 }?.0 ?? ","
        var rows: [[String]] = [], row: [String] = [], f = "", q = false
        var it = Array(text.unicodeScalars).makeIterator()
        var pending: Unicode.Scalar?
        func next() -> Unicode.Scalar? { if let p = pending { pending = nil; return p }; return it.next() }
        while let c = next() {
            if q {
                if c == "\"" {
                    if let n = it.next() { if n == "\"" { f.unicodeScalars.append("\"") } else { q = false; pending = n } } else { q = false }
                } else { f.unicodeScalars.append(c) }
            } else if c == "\"" { q = true }
            else if Character(c) == delim { row.append(f); f = "" }
            else if c == "\n" || c == "\r" {
                if c == "\r", let n = it.next(), n != "\n" { pending = n }
                row.append(f); rows.append(row); row = []; f = ""
            } else { f.unicodeScalars.append(c) }
        }
        if !f.isEmpty || !row.isEmpty { row.append(f); rows.append(row) }
        return rows.filter { $0.contains { !$0.trimmingCharacters(in: .whitespaces).isEmpty } }
    }

    private func get(_ r: [String], _ f: String) -> String {
        guard let i = map[f], i < r.count else { return "" }
        return r[i].trimmingCharacters(in: .whitespaces)
    }

    var parsed: [Row?] {
        rows.map { r in
            let ex = get(r, "ex")
            guard !ex.isEmpty, let t = CSVImport.parseDate(get(r, "date"), order) else { return nil }
            var w = Fmt.parse(get(r, "w"))
            if let x = w, lbs { w = (x * 0.45359237 * 100).rounded() / 100 }
            let tv = get(r, "t")
            return Row(ex: ex, cat: get(r, "cat"), t: t, start: get(r, "date"), wname: get(r, "wname"), end: get(r, "end"), dur: get(r, "dur"), w: w, r: Fmt.parse(get(r, "r")),
                       type: CSVImport.parseType(get(r, "type")), st: tv.isEmpty ? nil : CSVImport.parseDur(tv), d: Fmt.parse(get(r, "dist")),
                       rpe: Fmt.parse(get(r, "rpe")), note: get(r, "note"), wnote: get(r, "wnote"), bw: Fmt.parse(get(r, "bw")))
        }
    }

    struct Group { var nm: String; var t0: Double; var t1: Double; var end: Double?; var dur: Double?; var note = ""; var bw: Double?; var rows: [Row] = [] }

    func groups(_ list: [Row?]) -> [Group] {
        var g: [String: Group] = [:], keys: [String] = []
        for case let x? in list {
            // Med sluttid i filen har hver træning sin egen starttid – ellers grupperes pr. dag.
            let k = map["end"] != nil ? "\(x.start)|\(x.wname)" : "\(Cal.d0(x.t))|\(x.wname)"
            var a = g[k] ?? Group(nm: x.wname, t0: x.t, t1: x.t)
            if g[k] == nil { keys.append(k) }
            a.t0 = min(a.t0, x.t); a.t1 = max(a.t1, x.t)
            if !x.end.isEmpty, let te = CSVImport.parseDate(x.end, order) { a.end = max(a.end ?? 0, te) }
            if !x.dur.isEmpty, a.dur == nil, var s = CSVImport.parseDur(x.dur) {
                if Double(x.dur.replacingOccurrences(of: ",", with: ".")) != nil, s < 600 { s *= 60 }
                a.dur = s
            }
            if !x.wnote.isEmpty, a.note.isEmpty { a.note = x.wnote }
            if let b = x.bw { a.bw = b }
            a.rows.append(x)
            g[k] = a
        }
        return keys.compactMap { g[$0] }.sorted { $0.t0 < $1.t0 }
    }

    static func parseType(_ s: String) -> SetType {
        let v = s.lowercased().trimmingCharacters(in: .whitespaces)
        if v.isEmpty { return .n }
        if v.contains("warm") || v.contains("opvarm") || ["w", "true", "yes", "ja"].contains(v) { return .w }
        if v.contains("drop") || v == "d" { return .d }
        if v.contains("fail") || v == "f" { return .f }
        return .n
    }

    private static let rxDur = try? NSRegularExpression(pattern: "(\\d+(?:[.,]\\d+)?)\\s*(hours?|h|timer|time|t|minutes?|minutter|min|m|seconds?|sek|sec|s)\\b")
    private static var rxCache: [String: NSRegularExpression] = [:]
    static func rx(_ p: String) -> NSRegularExpression? {
        if let r = rxCache[p] { return r }
        let r = try? NSRegularExpression(pattern: p, options: .caseInsensitive)
        rxCache[p] = r
        return r
    }
    private static let isoFrac: ISO8601DateFormatter = { let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]; return f }()
    private static let iso: ISO8601DateFormatter = { let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime]; return f }()

    /// Oversætter en muskelgruppe fra en anden app (RepCount, Strong, Hevy …) til Q Labs kategorier.
    static func mapCat(_ raw: String, _ cats: [Category]) -> String? {
        let v = raw.lowercased().trimmingCharacters(in: .whitespaces)
        if v.isEmpty { return nil }
        if let c = cats.first(where: { $0.name.lowercased() == v || $0.id == v }) { return c.id }
        let table: [(String, [String])] = [
            ("bryst", ["chest", "pecs", "pectorals"]), ("ryg", ["back", "lats", "upper back", "lower back", "traps"]),
            ("skuldre", ["shoulders", "shoulder", "delts", "deltoids"]), ("biceps", ["bicep", "arms"]), ("triceps", ["tricep"]),
            ("ben", ["legs", "leg", "quads", "quadriceps", "hamstrings", "thighs", "adductors"]), ("baller", ["glutes", "glute", "abductors"]),
            ("laegge", ["calves", "calf", "lægge"]), ("mave", ["abs", "core", "abdominals", "obliques"]),
            ("underarme", ["forearms", "forearm"]), ("kardio", ["cardio", "conditioning"]), ("andet", ["other", "full body", "olympic"])
        ]
        for (id, names) in table where names.contains(v) { return cats.contains { $0.id == id } ? id : nil }
        return nil
    }

    static func parseDur(_ s: String) -> Double? {
        let v = s.lowercased().trimmingCharacters(in: .whitespaces)
        if v.isEmpty { return nil }
        let parts = v.split(separator: ":").map { Double($0) }
        if parts.count >= 2, parts.allSatisfy({ $0 != nil }) {
            let p = parts.map { $0! }
            return p.count == 3 ? p[0] * 3600 + p[1] * 60 + p[2] : p[0] * 60 + p[1]
        }
        var tot = 0.0, hit = false
        let rx = rxDur
        let ns = v as NSString
        rx?.enumerateMatches(in: v, range: NSRange(location: 0, length: ns.length)) { m, _, _ in
            guard let m else { return }
            hit = true
            let n = Double(ns.substring(with: m.range(at: 1)).replacingOccurrences(of: ",", with: ".")) ?? 0
            let u = ns.substring(with: m.range(at: 2))
            tot += u.hasPrefix("h") || u.hasPrefix("t") ? n * 3600 : u.hasPrefix("m") ? n * 60 : n
        }
        return hit ? tot : Fmt.parse(v)
    }

    static func parseDate(_ s0: String, _ order: String) -> Double? {
        let s = s0.trimmingCharacters(in: .whitespaces)
        if s.isEmpty { return nil }
        if s.range(of: "^\\d{10,13}$", options: .regularExpression) != nil, let n = Double(s) { return n < 1e12 ? n * 1000 : n }
        if s.range(of: "T.*(Z|[+-]\\d\\d:?\\d\\d)$", options: .regularExpression) != nil {
            if let d = isoFrac.date(from: s) { return msOf(d) }
            if let d = iso.date(from: s) { return msOf(d) }
        }
        func groups(_ pattern: String) -> [String]? {
            guard let rx = CSVImport.rx(pattern) else { return nil }
            let ns = s as NSString
            guard let m = rx.firstMatch(in: s, range: NSRange(location: 0, length: ns.length)) else { return nil }
            return (0..<m.numberOfRanges).map { i in m.range(at: i).location == NSNotFound ? "" : ns.substring(with: m.range(at: i)) }
        }
        if let g = groups("^(\\d{4})[-/.](\\d{1,2})[-/.](\\d{1,2})(?:[ T,]+(\\d{1,2})[:.](\\d{2})(?:[:.](\\d{2}))?)?") {
            return Cal.make(Int(g[1])!, Int(g[2])!, Int(g[3])!, Int(g[4]) ?? 12, Int(g[5]) ?? 0, Int(g[6]) ?? 0)
        }
        if let g = groups("^(\\d{1,2})[/.\\-](\\d{1,2})[/.\\-](\\d{2,4})(?:[ T,]+(\\d{1,2})[:.](\\d{2})(?:[:.](\\d{2}))?\\s*(am|pm)?)?") {
            let a = Int(g[1])!, b = Int(g[2])!
            var y = Int(g[3])!; if y < 100 { y += 2000 }
            let mdy = order == "mdy" || (order != "dmy" && b > 12 && a <= 12)
            var h = Int(g[4]) ?? 12
            if !g[7].isEmpty { let pm = g[7].lowercased() == "pm"; if pm && h < 12 { h += 12 }; if !pm && h == 12 { h = 0 } }
            return Cal.make(y, mdy ? a : b, mdy ? b : a, h, Int(g[5]) ?? 0, Int(g[6]) ?? 0)
        }
        let months = ["jan": 1, "feb": 2, "mar": 3, "apr": 4, "may": 5, "maj": 5, "jun": 6, "jul": 7, "aug": 8, "sep": 9, "oct": 10, "okt": 10, "nov": 11, "dec": 12]
        if let g = groups("^(\\d{1,2})\\.?\\s+([a-zæøå]{3})[a-zæøå]*\\.?,?\\s+(\\d{4})(?:,?\\s+(\\d{1,2})[:.](\\d{2}))?"),
           let m = months[g[2].lowercased()] {
            return Cal.make(Int(g[3])!, m, Int(g[1])!, Int(g[4]) ?? 12, Int(g[5]) ?? 0)
        }
        return nil
    }

    static func guessCat(_ n: String) -> String {
        let rules: [(String, String)] = [
            ("kardio", "\\b(run|running|løb|bike|cykel|cycling|treadmill|stair|elliptical|cardio|romaskine|rowing machine|walk)"),
            ("mave", "crunch|plank|\\babs?\\b|core|leg raise|mave|sit.?up|twist|ab wheel"),
            ("laegge", "calf|læg"), ("baller", "hip thrust|glute|abduct|kickback"),
            ("ben", "squat|\\bleg\\b|leg curl|leg ext|leg press|lunge|hack|rdl|romanian|\\bben\\b"),
            ("biceps", "curl|bicep"), ("triceps", "tricep|push ?down|skull"),
            ("skuldre", "shoulder|military|overhead|lateral|delt|face ?pull|skulder|upright"),
            ("bryst", "bench|chest|bryst|fly|pec|push.?up|dip"),
            ("ryg", "row|pull ?down|pulldown|pull.?up|chin|deadlift|\\blat\\b|ryg|back|shrug|\\bpd\\b"),
            ("underarme", "wrist|forearm|farmer")
        ]
        for (c, p) in rules where n.range(of: p, options: [.regularExpression, .caseInsensitive]) != nil { return c }
        return "andet"
    }

    static func guessEq(_ n: String) -> String {
        let rules: [(String, String)] = [("bb", "barbell|stang|\\bbb\\b"), ("db", "dumb|\\bdb\\b|håndvægt"), ("ca", "cable|kabel|push ?down|pull ?down|pulldown"),
                                         ("ma", "machine|maskine|leg press|hack|pec deck|plate"), ("bw", "push.?up|pull.?up|chin|dip|plank|crunch|leg raise")]
        for (c, p) in rules where n.range(of: p, options: [.regularExpression, .caseInsensitive]) != nil { return c }
        return "ot"
    }
}

extension Store {
    /// Imports the parsed CSV. Returns (added, skipped).
    func runImport(_ imp: CSVImport) -> (Int, Int) {
        let snap = db
        let gs = imp.groups(imp.parsed)
        var byName = Dictionary(db.ex.map { ($0.name.lowercased(), $0) }, uniquingKeysWith: { a, _ in a })
        var fresh = Set<String>()
        var added = 0, skipped = 0
        var d = db
        for g in gs {
            if d.workouts.contains(where: { $0.end != nil && abs($0.start - g.t0) < 60000 }) { skipped += 1; continue }
            var end = g.t1 > g.t0 + 60000 ? g.t1 : g.t0 + 3.6e6
            if let dsec = g.dur { end = g.t0 + dsec * 1000 }
            if let e = g.end, e > g.t0 { end = e }
            var w = Workout(name: g.nm.isEmpty ? "Træning" : g.nm)
            w.start = g.t0; w.end = end; w.bw = g.bw; w.note = g.note; w.src = "csv"
            var itemIndex: [String: Int] = [:]
            for x in g.rows {
                guard (x.r ?? 0) > 0 || (x.st ?? 0) > 0 || (x.d ?? 0) > 0 else { continue }
                let key = x.ex.lowercased()
                var e = byName[key]
                if e == nil {
                    let ne = Exercise(name: x.ex, cat: CSVImport.mapCat(x.cat, d.cats) ?? CSVImport.guessCat(x.ex), eq: CSVImport.guessEq(x.ex))
                    d.ex.append(ne); byName[key] = ne; fresh.insert(ne.id); e = ne
                }
                guard let ex = e else { continue }
                var s = WSet(type: x.type, w: x.w, r: x.r, t: x.st, d: x.d)
                s.rpe = x.rpe; s.note = x.note; s.done = true
                if let i = itemIndex[ex.id] { w.items[i].sets.append(s) }
                else { itemIndex[ex.id] = w.items.count; w.items.append(WItem(exId: ex.id, sets: [s])) }
            }
            if !w.items.isEmpty { d.workouts.append(w); added += 1 }
        }
        for i in d.ex.indices where fresh.contains(d.ex[i].id) {
            let id = d.ex[i].id
            let all = d.workouts.flatMap { $0.items.filter { $0.exId == id }.flatMap(\.sets) }
            let hw = all.contains { ($0.w ?? 0) > 0 }, hr = all.contains { ($0.r ?? 0) > 0 }
            let ht = all.contains { ($0.t ?? 0) > 0 }, hd = all.contains { ($0.d ?? 0) > 0 }
            d.ex[i].type = hd && !hr ? .dt : ht && !hr ? .t : hr && !hw ? .r : .wr
        }
        db = d
        say("\(added) træninger importeret" + (skipped > 0 ? ", \(skipped) fandtes allerede" : ""), undo: snap)
        return (added, skipped)
    }
}

// MARK: - Demo data

enum DemoData {
    static func load(_ store: Store) {
        var d = store.db
        func id(_ n: String) -> String? { d.ex.first { $0.name == n }?.id }
        func routine(_ name: String, _ list: [(String, Int, Double)]) -> Routine {
            var r = Routine(name: name); r.demo = true
            r.items = list.compactMap { x in id(x.0).map { WItem(exId: $0, sets: (0..<x.1).map { _ in WSet(r: x.2) }) } }
            return r
        }
        let push = routine("Push", [("Bench Press", 4, 8), ("Incline Dumbbell Press", 3, 10), ("Lateral Raise", 3, 12), ("Triceps Pushdown", 3, 12)])
        var pull = routine("Pull", [("Lat Pulldown", 3, 10), ("Barbell Row", 4, 8), ("Face Pull", 3, 15), ("Barbell Curl", 3, 10)])
        let legs = routine("Legs", [("Squat", 4, 6), ("Romanian Deadlift", 3, 8), ("Leg Press", 3, 12), ("Lying Leg Curl", 3, 12), ("Standing Calf Raise", 3, 15)])
        if pull.items.count >= 4 { let g = newID(); pull.items[2].group = g; pull.items[3].group = g }
        d.routines += [push, pull, legs]
        var sp = Split(name: "Push Pull Legs", ids: [push.id, pull.id, legs.id]); sp.demo = true
        let base: [String: Double] = ["Bench Press": 60, "Incline Dumbbell Press": 20, "Lateral Raise": 8, "Triceps Pushdown": 25, "Lat Pulldown": 50,
                                      "Barbell Row": 50, "Face Pull": 20, "Barbell Curl": 25, "Squat": 70, "Romanian Deadlift": 70, "Leg Press": 120,
                                      "Lying Leg Curl": 35, "Standing Calf Raise": 60]
        let now = nowMs, w0 = Cal.addDays(Cal.wk0(now), -15 * 7)
        let seq = [push, pull, legs]
        var k = 0
        var last: Routine?
        for wk in 0..<16 {
            for dd in [0, 2, 4] + (wk % 3 == 1 ? [5] : []) {
                var start = Cal.addDays(w0, wk * 7 + dd) + Double(16 + dd % 2) * 3.6e6 + Double((wk * 7 + dd * 11) % 50) * 6e4
                if start > now - 2 * 3.6e6 { continue }
                start = start.rounded()
                let r = seq[k % 3]; k += 1
                let prog = Double(wk) / 15
                var w = Workout(name: r.name, rid: r.id)
                w.start = start; w.end = start + Double(50 + (wk * 7 + dd) % 22) * 6e4; w.demo = true
                if dd == 0 { w.bw = ((82.6 - Double(wk) * 0.17 + Double(wk % 3 - 1) * 0.3) * 10).rounded() / 10 }
                for ri in r.items {
                    guard let e = d.ex.first(where: { $0.id == ri.exId }) else { continue }
                    let b = base[e.name] ?? 20
                    let inc = e.eq == "db" || b < 30 ? 1.0 : 2.5
                    let wt = max(inc, (b * (1 + 0.2 * prog) / inc).rounded() * inc)
                    let sets: [WSet] = ri.sets.enumerated().map { j, s in
                        var x = WSet(w: wt, r: max(1, (s.r ?? 8) + (wk % 4 == 3 ? 1 : 0) - ((j > 1 && (wk + j) % 3 == 0) ? 1 : 0)))
                        x.done = true
                        return x
                    }
                    w.items.append(WItem(exId: ri.exId, group: ri.group, sets: sets))
                }
                d.workouts.append(w)
                last = r
            }
        }
        if let last, let i = sp.ids.firstIndex(of: last.id) { sp.pos = (i + 1) % sp.ids.count }
        d.splits.append(sp)
        for wk in 0..<16 {
            var e = BodyEntry(t: Cal.addDays(w0, wk * 7 + 1) + 8 * 3.6e6, w: ((82.4 - Double(wk) * 0.18 + sin(Double(wk)) * 0.3) * 10).rounded() / 10)
            e.demo = true
            if e.t < now { d.body.append(e) }
        }
        store.db = d
        store.say("Eksempeldata er indlæst")
    }
}
