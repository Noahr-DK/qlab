import Foundation

// MARK: - Helpers

func newID() -> String {
    let t = String(UInt64(Date().timeIntervalSince1970 * 1000), radix: 36)
    let r = String(UInt64.random(in: 0..<2_176_782_336), radix: 36)
    return t + r
}

var nowMs: Double { Date().timeIntervalSince1970 * 1000 }
func dateOf(_ t: Double) -> Date { Date(timeIntervalSince1970: t / 1000) }
func msOf(_ d: Date) -> Double { d.timeIntervalSince1970 * 1000 }

/// Lenient decoding, so backups from the web version (and older app versions) always load.
extension KeyedDecodingContainer {
    func str(_ k: Key, _ d: String = "") -> String {
        (try? decodeIfPresent(String.self, forKey: k)).flatMap { $0 } ?? d
    }
    func ostr(_ k: Key) -> String? {
        let s = (try? decodeIfPresent(String.self, forKey: k)).flatMap { $0 }
        return (s?.isEmpty ?? true) ? nil : s
    }
    func num(_ k: Key) -> Double? {
        if let v = (try? decodeIfPresent(Double.self, forKey: k)).flatMap({ $0 }) { return v.isFinite ? v : nil }
        if let s = (try? decodeIfPresent(String.self, forKey: k)).flatMap({ $0 }) { return Fmt.parse(s) }
        return nil
    }
    func bool(_ k: Key, _ d: Bool = false) -> Bool {
        (try? decodeIfPresent(Bool.self, forKey: k)).flatMap { $0 } ?? d
    }
    func list<T: Decodable>(_ k: Key) -> [T]? {
        guard let items = (try? decodeIfPresent([Lossy<T>].self, forKey: k)).flatMap({ $0 }) else { return nil }
        return items.compactMap { $0.value }
    }
}

struct Lossy<T: Decodable>: Decodable {
    let value: T?
    init(from decoder: Decoder) throws { value = try? T(from: decoder) }
}

// MARK: - Enums

enum ExType: String, Codable, CaseIterable, Identifiable {
    case wr, r, t, dt
    var id: String { rawValue }
    var title: String {
        switch self {
        case .wr: return "Vægt + reps"
        case .r: return "Kun reps"
        case .t: return "Tid"
        case .dt: return "Distance + tid"
        }
    }
}

enum SetType: String, Codable, CaseIterable, Identifiable {
    case n, w, d, f
    var id: String { rawValue }
    var title: String {
        switch self {
        case .n: return "Normal"
        case .w: return "Opvarmning"
        case .d: return "Drop set"
        case .f: return "Til failure"
        }
    }
}

let equipment: [(String, String)] = [("bb", "Stang"), ("db", "Håndvægte"), ("ma", "Maskine"), ("ca", "Kabel"), ("bw", "Kropsvægt"), ("ot", "Andet")]
func equipName(_ k: String) -> String { equipment.first { $0.0 == k }?.1 ?? "Andet" }

// MARK: - Models

struct Settings: Codable, Equatable {
    var unit = "kg"
    var rest: Double = 120
    var autoRest = true
    var sound = true
    var awake = true
    var bar: Double = 20
    var plates: [Double] = [25, 20, 15, 10, 5, 2.5, 1.25]
    var inc: Double = 2.5
    var goal = 3
    var prefill = "last"
    var lastBackup: Double = 0
    var restNotify = true
    var haptics = true

    enum CodingKeys: String, CodingKey {
        case unit, rest, autoRest, sound, awake, bar, plates, inc, goal, prefill, lastBackup, restNotify, haptics
    }
    init() {}
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = Settings()
        unit = c.str(.unit, d.unit)
        rest = c.num(.rest) ?? d.rest
        autoRest = c.bool(.autoRest, d.autoRest)
        sound = c.bool(.sound, d.sound)
        awake = c.bool(.awake, d.awake)
        bar = c.num(.bar) ?? d.bar
        plates = (try? c.decodeIfPresent([Double].self, forKey: .plates)).flatMap { $0 } ?? d.plates
        inc = c.num(.inc) ?? d.inc
        goal = Int(c.num(.goal) ?? Double(d.goal))
        prefill = c.str(.prefill, d.prefill)
        lastBackup = c.num(.lastBackup) ?? 0
        restNotify = c.bool(.restNotify, d.restNotify)
        haptics = c.bool(.haptics, d.haptics)
    }
}

struct Category: Codable, Identifiable, Hashable {
    var id: String
    var name: String
    var color: String

    enum CodingKeys: String, CodingKey { case id, name, color }
    init(id: String = newID(), name: String, color: String) { self.id = id; self.name = name; self.color = color }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.str(.id, newID()); name = c.str(.name, "Gruppe"); color = c.str(.color, "#968B80")
    }
}

struct Exercise: Codable, Identifiable, Hashable {
    var id: String
    var name: String
    var cat: String
    var eq: String
    var type: ExType
    var note: String
    var rest: Double?
    var hidden: Bool

    enum CodingKeys: String, CodingKey { case id, name, cat, eq, type, note, rest, hidden }
    init(id: String = newID(), name: String, cat: String, eq: String, type: ExType = .wr, note: String = "", rest: Double? = nil, hidden: Bool = false) {
        self.id = id; self.name = name; self.cat = cat; self.eq = eq; self.type = type; self.note = note; self.rest = rest; self.hidden = hidden
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.str(.id, newID()); name = c.str(.name, "Øvelse"); cat = c.str(.cat, "andet"); eq = c.str(.eq, "ot")
        type = ExType(rawValue: c.str(.type, "wr")) ?? .wr
        note = c.str(.note); rest = c.num(.rest); hidden = c.bool(.hidden)
    }
}

struct WSet: Codable, Identifiable, Hashable {
    var id: String = newID()
    var type: SetType = .n
    var w: Double?
    var r: Double?
    var t: Double?
    var d: Double?
    // ghost values (suggestions) shown as placeholders while training
    var pw: Double?
    var pr: Double?
    var pt: Double?
    var pd: Double?
    var tr: Double?          // target reps from the routine
    var done = false
    var rpe: Double?
    var note = ""

    enum CodingKeys: String, CodingKey { case id, type, w, r, t, d, pw, pr, pt, pd, tr, done, rpe, note }
    init(type: SetType = .n, w: Double? = nil, r: Double? = nil, t: Double? = nil, d: Double? = nil,
         pw: Double? = nil, pr: Double? = nil, pt: Double? = nil, pd: Double? = nil, tr: Double? = nil) {
        self.type = type; self.w = w; self.r = r; self.t = t; self.d = d
        self.pw = pw; self.pr = pr; self.pt = pt; self.pd = pd; self.tr = tr
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.str(.id, newID())
        type = SetType(rawValue: c.str(.type, "n")) ?? .n
        w = c.num(.w); r = c.num(.r); t = c.num(.t); d = c.num(.d)
        pw = c.num(.pw); pr = c.num(.pr); pt = c.num(.pt); pd = c.num(.pd); tr = c.num(.tr)
        done = c.bool(.done); rpe = c.num(.rpe); note = c.str(.note)
    }
}

struct WItem: Codable, Identifiable, Hashable {
    var id: String = newID()
    var exId: String
    var group: String?
    var note = ""
    var sets: [WSet] = []

    enum CodingKeys: String, CodingKey { case id, exId, group, note, sets }
    init(exId: String, group: String? = nil, note: String = "", sets: [WSet] = []) {
        self.exId = exId; self.group = group; self.note = note; self.sets = sets
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.str(.id, newID()); exId = c.str(.exId); group = c.ostr(.group); note = c.str(.note)
        sets = c.list(.sets) ?? []
    }
}

struct Routine: Codable, Identifiable, Hashable {
    var id: String = newID()
    var name: String
    var note = ""
    var prefill = "last"
    var items: [WItem] = []
    var demo = false

    enum CodingKeys: String, CodingKey { case id, name, note, prefill, items, demo }
    init(name: String) { self.name = name }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.str(.id, newID()); name = c.str(.name, "Rutine"); note = c.str(.note); prefill = c.str(.prefill, "last")
        items = c.list(.items) ?? []; demo = c.bool(.demo)
    }
}

struct Split: Codable, Identifiable, Hashable {
    var id: String = newID()
    var name: String
    var ids: [String] = []
    var pos = 0
    var demo = false

    enum CodingKeys: String, CodingKey { case id, name, ids, pos, demo }
    init(name: String, ids: [String] = []) { self.name = name; self.ids = ids }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.str(.id, newID()); name = c.str(.name, "Split")
        ids = (try? c.decodeIfPresent([String].self, forKey: .ids)).flatMap { $0 } ?? []
        pos = Int(c.num(.pos) ?? 0); demo = c.bool(.demo)
    }
}

struct Workout: Codable, Identifiable, Hashable {
    var id: String = newID()
    var name: String
    var rid: String?
    var start: Double = nowMs
    var end: Double?
    var bw: Double?
    var note = ""
    var items: [WItem] = []
    var src: String?
    var demo = false

    enum CodingKeys: String, CodingKey { case id, name, rid, start, end, bw, note, items, src, demo }
    init(name: String, rid: String? = nil) { self.name = name; self.rid = rid }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.str(.id, newID()); name = c.str(.name, "Træning"); rid = c.ostr(.rid)
        start = c.num(.start) ?? nowMs; end = c.num(.end); bw = c.num(.bw); note = c.str(.note)
        items = c.list(.items) ?? []; src = c.ostr(.src); demo = c.bool(.demo)
    }
}

struct BodyEntry: Codable, Identifiable, Hashable {
    var id: String = newID()
    var t: Double
    var w: Double
    var fat: Double?
    var waist: Double?
    var demo = false

    enum CodingKeys: String, CodingKey { case id, t, w, fat, waist, demo }
    init(t: Double, w: Double, fat: Double? = nil, waist: Double? = nil) { self.t = t; self.w = w; self.fat = fat; self.waist = waist }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.str(.id, newID()); t = c.num(.t) ?? nowMs; w = c.num(.w) ?? 0
        fat = c.num(.fat); waist = c.num(.waist); demo = c.bool(.demo)
    }
}

struct DB: Codable {
    var v = 1
    var settings = Settings()
    var cats: [Category] = Seed.categories()
    var ex: [Exercise] = Seed.exercises()
    var routines: [Routine] = []
    var splits: [Split] = []
    var workouts: [Workout] = []
    var body: [BodyEntry] = []
    var active: String?
    var created: Double = nowMs

    enum CodingKeys: String, CodingKey { case v, settings, cats, ex, routines, splits, workouts, body, active, created }
    init() {}
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        v = Int(c.num(.v) ?? 1)
        settings = (try? c.decodeIfPresent(Settings.self, forKey: .settings)).flatMap { $0 } ?? Settings()
        let cs: [Category] = c.list(.cats) ?? []
        cats = cs.isEmpty ? Seed.categories() : cs
        ex = c.list(.ex) ?? Seed.exercises()
        routines = c.list(.routines) ?? []
        splits = c.list(.splits) ?? []
        workouts = c.list(.workouts) ?? []
        body = c.list(.body) ?? []
        active = c.ostr(.active)
        created = c.num(.created) ?? nowMs
        if let a = active, !workouts.contains(where: { $0.id == a && $0.end == nil }) { active = nil }
    }
}

// MARK: - Seed data

enum Seed {
    static func categories() -> [Category] {
        [("bryst", "Bryst", "#FF7A1F"), ("ryg", "Ryg", "#FFB24D"), ("skuldre", "Skuldre", "#FF5B4F"), ("biceps", "Biceps", "#F5C451"),
         ("triceps", "Triceps", "#E98A5B"), ("ben", "Ben", "#D7A26B"), ("baller", "Baller", "#FF9F80"), ("laegge", "Lægge", "#BF8456"),
         ("mave", "Mave", "#FFDDB0"), ("underarme", "Underarme", "#A97A5A"), ("kardio", "Kardio", "#9DB9D5"), ("andet", "Andet", "#968B80")]
            .map { Category(id: $0.0, name: $0.1, color: $0.2) }
    }

    static let list = """
    Bench Press|bryst|bb
    Incline Bench Press|bryst|bb
    Decline Bench Press|bryst|bb
    Dumbbell Bench Press|bryst|db
    Incline Dumbbell Press|bryst|db
    Chest Press Machine|bryst|ma
    Pec Deck|bryst|ma
    Cable Fly|bryst|ca
    Incline Cable Fly|bryst|ca
    Dumbbell Fly|bryst|db
    Push-up|bryst|bw|r
    Dips|bryst|bw|r
    Deadlift|ryg|bb
    Barbell Row|ryg|bb
    Dumbbell Row|ryg|db
    Seated Cable Row|ryg|ca
    Lat Pulldown|ryg|ca
    Wide Grip Pulldown|ryg|ca
    Reverse Grip Pulldown|ryg|ca
    Pull-up|ryg|bw|r
    Chin-up|ryg|bw|r
    T-Bar Row|ryg|bb
    Machine Row|ryg|ma
    Straight Arm Pulldown|ryg|ca
    Back Extension|ryg|bw
    Shrugs|ryg|db
    Overhead Press|skuldre|bb
    Dumbbell Shoulder Press|skuldre|db
    Machine Shoulder Press|skuldre|ma
    Lateral Raise|skuldre|db
    Cable Lateral Raise|skuldre|ca
    Rear Delt Fly|skuldre|ma
    Face Pull|skuldre|ca
    Front Raise|skuldre|db
    Barbell Curl|biceps|bb
    Dumbbell Curl|biceps|db
    Hammer Curl|biceps|db
    Preacher Curl|biceps|ma
    Cable Curl|biceps|ca
    Incline Dumbbell Curl|biceps|db
    Triceps Pushdown|triceps|ca
    Overhead Triceps Extension|triceps|ca
    Skull Crusher|triceps|bb
    Close Grip Bench Press|triceps|bb
    Dumbbell Triceps Extension|triceps|db
    Squat|ben|bb
    Front Squat|ben|bb
    Hack Squat|ben|ma
    Leg Press|ben|ma
    Bulgarian Split Squat|ben|db
    Walking Lunges|ben|db
    Goblet Squat|ben|db
    Leg Extension|ben|ma
    Lying Leg Curl|ben|ma
    Seated Leg Curl|ben|ma
    Romanian Deadlift|ben|bb
    Hip Thrust|baller|bb
    Glute Bridge|baller|bb
    Cable Kickback|baller|ca
    Hip Abduction|baller|ma
    Standing Calf Raise|laegge|ma
    Seated Calf Raise|laegge|ma
    Crunch|mave|bw|r
    Cable Crunch|mave|ca
    Hanging Leg Raise|mave|bw|r
    Leg Raises|mave|bw|r
    Ab Wheel|mave|bw|r
    Plank|mave|bw|t
    Russian Twist|mave|bw|r
    Wrist Curl|underarme|db
    Farmer's Walk|underarme|db
    Løb|kardio|ot|dt
    Cykel|kardio|ma|dt
    Romaskine|kardio|ma|dt
    Gang på løbebånd|kardio|ma|dt
    Stairmaster|kardio|ma|t
    """

    static func exercises() -> [Exercise] {
        list.split(separator: "\n").map { line in
            let p = line.trimmingCharacters(in: .whitespaces).split(separator: "|").map(String.init)
            return Exercise(name: p[0], cat: p[1], eq: p[2], type: p.count > 3 ? (ExType(rawValue: p[3]) ?? .wr) : .wr)
        }
    }
}
