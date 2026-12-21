import Foundation

struct WStats { var vol = 0.0; var sets = 0; var reps = 0.0; var dur = 0.0 }

struct Sess {
    let wid: String
    let t: Double
    var sets: [WSet]
    var e1 = 0.0, mw = 0.0, vol = 0.0, reps = 0.0, br = 0.0, bt = 0.0, bd = 0.0, tt = 0.0
    var n = 0

    mutating func compute() {
        e1 = 0; mw = 0; vol = 0; reps = 0; br = 0; bt = 0; bd = 0; tt = 0; n = 0
        for s in sets where isWork(s) {
            n += 1
            let w = s.w ?? 0, r = s.r ?? 0
            reps += r; vol += w * r
            mw = max(mw, w); br = max(br, r)
            e1 = max(e1, e1rm(w, r))
            bt = max(bt, s.t ?? 0); tt += s.t ?? 0; bd = max(bd, s.d ?? 0)
        }
    }

    func value(_ key: String) -> Double {
        switch key {
        case "e1": return e1
        case "mw": return mw
        case "vol": return vol
        case "reps": return reps
        case "br": return br
        case "bt": return bt
        case "bd": return bd
        case "tt": return tt
        default: return Double(n)
        }
    }
}

struct PR: Identifiable, Hashable {
    var id: String { ex + kind }
    let ex: String
    let kind: String
    let value: String
}

func perf(_ s: WSet, _ ty: ExType) -> Bool {
    switch ty {
    case .t: return (s.t ?? 0) > 0
    case .dt: return (s.d ?? 0) > 0 || (s.t ?? 0) > 0
    default: return (s.r ?? 0) > 0
    }
}
func isWork(_ s: WSet) -> Bool { s.type != .w }
func e1rm(_ w: Double, _ r: Double) -> Double {
    if w <= 0 || r <= 0 { return 0 }
    if r == 1 { return w }
    return w * (1 + min(r, 15) / 30)
}

func setText(_ s: WSet, _ ty: ExType) -> String {
    switch ty {
    case .wr: return "\(Fmt.input(s.w ?? 0))×\(Fmt.input(s.r ?? 0))"
    case .r: return (s.w.map { $0 > 0 ? "+\(Fmt.input($0))×" : "" } ?? "") + Fmt.input(s.r ?? 0)
    case .t: return Fmt.sec(s.t ?? 0)
    case .dt: return "\(Fmt.input(s.d ?? 0)) km" + (s.t.map { $0 > 0 ? " / \(Fmt.sec($0))" : "" } ?? "")
    }
}
func setsText(_ sets: [WSet], _ ty: ExType, max: Int = 99) -> String {
    var a = sets.prefix(max).map { setText($0, ty) }
    if sets.count > max { a.append("…") }
    return a.joined(separator: ", ") + (ty == .r ? " reps" : "")
}

// MARK: - Granularity / periods

enum Gran { case w, m, y, s }

func bKey(_ t: Double, _ g: Gran) -> Double {
    switch g {
    case .w: return Cal.wk0(t)
    case .m: return Cal.mo0(t)
    case .y: return Cal.yr0(t)
    case .s: return t
    }
}
func bLabel(_ t: Double, _ g: Gran) -> String {
    switch g {
    case .w, .s: return Fmt.shortDate(t)
    case .m: let m = Cal.month(t); return Fmt.MON[m] + (m == 0 ? " " + String(String(Cal.year(t)).suffix(2)) : "")
    case .y: return String(Cal.year(t))
    }
}
func bRange(_ t: Double, _ g: Gran) -> String {
    switch g {
    case .w:
        let e = Cal.addDays(t, 6)
        return "Uge \(Cal.isoWeek(t)) · \(Cal.dayOfMonth(t)). \(Fmt.MON[Cal.month(t)]). – \(Cal.dayOfMonth(e)). \(Fmt.MON[Cal.month(e)])."
    case .m: return "\(Fmt.cap(Fmt.MONL[Cal.month(t)])) \(Cal.year(t))"
    case .y: return String(Cal.year(t))
    case .s: return Fmt.day(t) + " " + String(Cal.year(t))
    }
}
func buckets(from: Double, _ g: Gran) -> [Double] {
    var out: [Double] = []
    var t = bKey(from, g)
    let now = nowMs
    while t <= now && out.count < 400 {
        out.append(t)
        switch g {
        case .w: t = Cal.addDays(t, 7)
        case .m: t = Cal.addMonths(t, 1)
        case .y: t = Cal.addMonths(t, 12)
        case .s: t = now + 1
        }
    }
    return out
}

enum Period: String, CaseIterable, Identifiable {
    case w4, m3, m12, y, all
    var id: String { rawValue }
    var title: String {
        switch self {
        case .w4: return "4 uger"
        case .m3: return "3 mdr."
        case .m12: return "12 mdr."
        case .y: return "I år"
        case .all: return "Alt"
        }
    }
}

struct OverallMetric: Identifiable { let id: String; let title: String; let avg: Bool }
let overallMetrics: [OverallMetric] = [
    .init(id: "n", title: "Træninger", avg: false), .init(id: "dur", title: "Varighed (gns.)", avg: true),
    .init(id: "time", title: "Tid i alt", avg: false), .init(id: "vol", title: "Mængde", avg: false),
    .init(id: "sets", title: "Sæt i alt", avg: false), .init(id: "reps", title: "Gentagelser i alt", avg: false),
    .init(id: "rps", title: "Gentagelser pr. sæt", avg: true)
]

struct Overall {
    var buckets: [Double] = []
    var g: Gran = .w
    var ws: [Workout] = []
    var ser: [String: [Double?]] = [:]
    var tot: [String: Double?] = [:]
}

struct XMetric: Identifiable { let id: String; let title: String; let kind: String; let sum: Bool }
func xMetrics(_ ty: ExType) -> [XMetric] {
    switch ty {
    case .wr: return [.init(id: "e1", title: "Est. 1RM", kind: "w", sum: false), .init(id: "mw", title: "Tungeste vægt", kind: "w", sum: false),
                      .init(id: "vol", title: "Mængde", kind: "vol", sum: true), .init(id: "reps", title: "Gentagelser", kind: "n", sum: true),
                      .init(id: "n", title: "Sæt", kind: "n", sum: true)]
    case .r: return [.init(id: "br", title: "Flest reps", kind: "n", sum: false), .init(id: "reps", title: "Gentagelser i alt", kind: "n", sum: true),
                     .init(id: "n", title: "Sæt", kind: "n", sum: true)]
    case .t: return [.init(id: "bt", title: "Længste tid", kind: "s", sum: false), .init(id: "tt", title: "Tid i alt", kind: "s", sum: true),
                     .init(id: "n", title: "Sæt", kind: "n", sum: true)]
    case .dt: return [.init(id: "bd", title: "Længste distance", kind: "km", sum: false), .init(id: "tt", title: "Tid i alt", kind: "s", sum: true),
                      .init(id: "n", title: "Sæt", kind: "n", sum: true)]
    }
}

// MARK: - Store analytics

extension Store {
    var done: [Workout] {
        ensure()
        if let d = cache.done { return d }
        let d = db.workouts.filter { $0.end != nil }.sorted { $0.start > $1.start }
        cache.done = d
        return d
    }

    func stats(_ w: Workout) -> WStats {
        ensure()
        if w.end != nil, let s = cache.stats[w.id] { return s }
        var st = WStats()
        for it in w.items {
            let ty = ex(it.exId).type
            for s in it.sets where perf(s, ty) && isWork(s) {
                st.sets += 1; st.reps += s.r ?? 0
                if ty == .wr { st.vol += (s.w ?? 0) * (s.r ?? 0) }
            }
        }
        st.dur = (w.end ?? nowMs) - w.start
        if w.end != nil { cache.stats[w.id] = st }
        return st
    }

    var exIdx: [String: [Sess]] {
        ensure()
        if let m = cache.exIdx { return m }
        var m: [String: [Sess]] = [:]
        for w in done.reversed() {
            for it in w.items {
                let ty = ex(it.exId).type
                let sets = it.sets.filter { perf($0, ty) }
                if sets.isEmpty { continue }
                var arr = m[it.exId] ?? []
                if let l = arr.last, l.wid == w.id { arr[arr.count - 1].sets.append(contentsOf: sets) }
                else { arr.append(Sess(wid: w.id, t: w.start, sets: sets)) }
                m[it.exId] = arr
            }
        }
        for k in m.keys { for i in m[k]!.indices { m[k]![i].compute() } }
        cache.exIdx = m
        return m
    }

    func lastSess(_ exId: String, before: Double = .infinity, skip: String? = nil) -> Sess? {
        guard let a = exIdx[exId] else { return nil }
        return a.last(where: { $0.t < before && $0.wid != skip })
    }

    func prs(_ w: Workout) -> [PR] {
        ensure()
        if let p = cache.prs[w.id] { return p }
        var out: [PR] = [], seen = Set<String>()
        let idx = exIdx, u = unit
        for it in w.items where !seen.contains(it.exId) {
            seen.insert(it.exId)
            guard let a = idx[it.exId], let cur = a.first(where: { $0.wid == w.id }) else { continue }
            let prev = a.filter { $0.t < w.start }
            if prev.isEmpty { continue }
            func best(_ k: String) -> Double { prev.map { $0.value(k) }.max() ?? 0 }
            switch ex(it.exId).type {
            case .wr:
                if cur.e1 > best("e1") + 1e-9 { out.append(PR(ex: it.exId, kind: "Est. 1RM", value: Fmt.n(cur.e1, 1) + " " + u)) }
                if cur.mw > best("mw") + 1e-9 { out.append(PR(ex: it.exId, kind: "Tungeste vægt", value: Fmt.n(cur.mw, 2) + " " + u)) }
                if cur.vol > best("vol") + 1e-9 { out.append(PR(ex: it.exId, kind: "Mængde", value: Fmt.vol(cur.vol, u))) }
            case .r: if cur.br > best("br") { out.append(PR(ex: it.exId, kind: "Flest reps", value: Fmt.n(cur.br, 0) + " reps")) }
            case .t: if cur.bt > best("bt") { out.append(PR(ex: it.exId, kind: "Længste tid", value: Fmt.sec(cur.bt))) }
            case .dt: if cur.bd > best("bd") { out.append(PR(ex: it.exId, kind: "Længste distance", value: Fmt.n(cur.bd, 2) + " km")) }
            }
        }
        cache.prs[w.id] = out
        return out
    }

    func prExerciseCount(_ w: Workout) -> Int { Set(prs(w).map(\.ex)).count }

    var weekStreak: Int {
        let g = db.settings.goal
        var c: [Double: Int] = [:]
        for w in done { c[Cal.wk0(w.start), default: 0] += 1 }
        var t = Cal.wk0(nowMs)
        var s = (c[t] ?? 0) >= g ? 1 : 0
        t = Cal.addDays(t, -7)
        while (c[t] ?? 0) >= g { s += 1; t = Cal.addDays(t, -7) }
        return s
    }

    var thisWeek: [Workout] { let t0 = Cal.wk0(nowMs); return done.filter { $0.start >= t0 } }

    func recentEx(_ n: Int) -> [String] {
        var out: [String] = []
        let known = exMap
        for w in done { for it in w.items where !out.contains(it.exId) && known[it.exId] != nil { out.append(it.exId); if out.count >= n { return out } } }
        return out
    }

    func periodRange(_ p: Period) -> (Double, Gran) {
        let now = nowMs
        switch p {
        case .w4: return (Cal.wk0(Cal.addDays(now, -21)), .w)
        case .m3: return (Cal.wk0(Cal.addDays(now, -84)), .w)
        case .m12: return (Cal.addMonths(now, -11), .m)
        case .y: return (Cal.yr0(now), .m)
        case .all:
            let first = done.last?.start ?? now
            return (Cal.mo0(first), now - first > 3 * 365 * 864e5 ? .y : .m)
        }
    }

    func overall(_ p: Period) -> Overall {
        ensure()
        if let o = cache.misc["ov" + p.rawValue] as? Overall { return o }
        let (from, g) = periodRange(p)
        let ws = done.filter { $0.start >= from }
        let bs = buckets(from: from, g)
        var acc: [Double: (n: Int, d: Double, vol: Double, sets: Int, reps: Double)] = [:]
        for b in bs { acc[b] = (0, 0, 0, 0, 0) }
        for w in ws {
            let k = bKey(w.start, g)
            guard var a = acc[k] else { continue }
            let s = stats(w)
            a.n += 1; a.d += s.dur; a.vol += s.vol; a.sets += s.sets; a.reps += s.reps
            acc[k] = a
        }
        let A = bs.map { acc[$0]! }
        var o = Overall(buckets: bs, g: g, ws: ws)
        o.ser["n"] = A.map { Double($0.n) }
        o.ser["dur"] = A.map { $0.n > 0 ? $0.d / Double($0.n) / 6e4 : nil }
        o.ser["time"] = A.map { $0.d / 3.6e6 }
        o.ser["vol"] = A.map { $0.vol }
        o.ser["sets"] = A.map { Double($0.sets) }
        o.ser["reps"] = A.map { $0.reps }
        o.ser["rps"] = A.map { $0.sets > 0 ? $0.reps / Double($0.sets) : nil }
        let n = A.reduce(0) { $0 + $1.n }, d = A.reduce(0.0) { $0 + $1.d }, sets = A.reduce(0) { $0 + $1.sets }, reps = A.reduce(0.0) { $0 + $1.reps }
        o.tot["n"] = Double(n)
        o.tot["dur"] = n > 0 ? d / Double(n) / 6e4 : nil
        o.tot["time"] = d / 3.6e6
        o.tot["vol"] = A.reduce(0.0) { $0 + $1.vol }
        o.tot["sets"] = Double(sets)
        o.tot["reps"] = reps
        o.tot["rps"] = sets > 0 ? reps / Double(sets) : nil
        cache.misc["ov" + p.rawValue] = o
        return o
    }

    func fmtOverall(_ key: String, _ v: Double?) -> String {
        guard let v else { return "–" }
        switch key {
        case "dur": return Fmt.n(v, 0) + " min"
        case "time": return Fmt.n(v, 1) + " t"
        case "vol": return Fmt.vol(v, unit)
        case "rps": return Fmt.n(v, 1)
        default: return Fmt.n(v, 0)
        }
    }

    func fmtX(_ kind: String, _ v: Double) -> String {
        switch kind {
        case "w": return Fmt.n(v, 1) + " " + unit
        case "vol": return Fmt.vol(v, unit)
        case "s": return Fmt.sec(v)
        case "km": return Fmt.n(v, 2) + " km"
        default: return Fmt.n(v, 0)
        }
    }

    /// Year heatmap data: minutes trained per day.
    func minutesPerDay(_ year: Int) -> [Double: Double] {
        var m: [Double: Double] = [:]
        for w in done where Cal.year(w.start) == year { m[Cal.d0(w.start), default: 0] += ((w.end ?? w.start) - w.start) / 6e4 }
        return m
    }

    func bodyPoints() -> [BodyEntry] {
        var a = db.body
        for w in done { if let bw = w.bw { var e = BodyEntry(t: w.start, w: bw); e.id = "w-" + w.id; a.append(e) } }
        return a.sorted { $0.t < $1.t }
    }
}

// MARK: - Tools

func plateBreakdown(target: Double, bar: Double, plates: [Double]) -> (plates: [Double], rest: Double) {
    var side = (target - bar) / 2
    guard side >= 0 else { return ([], 0) }
    var out: [Double] = []
    for p in plates.sorted(by: >) { while side >= p - 1e-9 { out.append(p); side -= p } }
    return (out, (side * 1000).rounded() / 1000)
}

func warmupSets(work: Double, bar: Double, inc: Double) -> [(Double, Double)] {
    var out: [(Double, Double)] = []
    let step = inc > 0 ? inc : 2.5
    for (p, r) in [(0.0, 10.0), (0.4, 8.0), (0.6, 5.0), (0.75, 3.0), (0.85, 2.0)] {
        let w = p == 0 ? bar : max(bar, (work * p / step).rounded() * step)
        if w >= work { continue }
        if let l = out.last, l.0 >= w { continue }
        out.append((w, r))
    }
    return out
}
