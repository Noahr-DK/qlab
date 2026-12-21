import SwiftUI
import UIKit
import UserNotifications

enum Host: Hashable {
    case w(String)
    case r(String)
    var isWorkout: Bool { if case .w = self { return true }; return false }
    var id: String { switch self { case .w(let i): return i; case .r(let i): return i } }
}

struct Toast: Identifiable, Equatable {
    let id = UUID()
    let text: String
    var undo: DB? = nil
    static func == (a: Toast, b: Toast) -> Bool { a.id == b.id }
}

struct Ghost { var w, r, t, d: Double? }

enum SetKey { case w, r, t, d }

/// Derived data, rebuilt lazily whenever the database changes.
final class Cache {
    var rev = -1
    var exMap: [String: Exercise]?
    var catMap: [String: Category]?
    var done: [Workout]?
    var exIdx: [String: [Sess]]?
    var stats: [String: WStats] = [:]
    var prs: [String: [PR]] = [:]
    var misc: [String: Any] = [:]
    func reset(_ r: Int) { rev = r; exMap = nil; catMap = nil; done = nil; exIdx = nil; stats = [:]; prs = [:]; misc = [:] }
}

final class Store: ObservableObject {
    @Published var db: DB { didSet { rev &+= 1; scheduleSave() } }
    @Published var showWorkout = false
    @Published var summaryId: String?
    @Published var toast: Toast?
    @Published var pendingImport: CSVImport?

    private(set) var rev = 0
    let cache = Cache()
    let rest = RestTimer()
    private var saveItem: DispatchWorkItem?
    private var backedUp = false

    static var dir: URL { FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0] }
    static var file: URL { dir.appendingPathComponent("qlab.json") }
    static var bakFile: URL { dir.appendingPathComponent("qlab.backup.json") }

    init() {
        db = Store.loadDB()
        rest.onChange = { [weak self] in self?.syncLive() }
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            if self.db.active != nil && self.db.settings.restNotify { self.requestNotifications() }
            self.syncLive(); self.applyIdle()
        }
    }

    // MARK: persistence

    static func loadDB() -> DB {
        let fm = FileManager.default
        if let d = try? Data(contentsOf: file) {
            if let db = try? JSONDecoder().decode(DB.self, from: d) { return db }
            try? fm.removeItem(at: dir.appendingPathComponent("qlab.corrupt.json"))
            try? fm.copyItem(at: file, to: dir.appendingPathComponent("qlab.corrupt.json"))
        }
        if let d = try? Data(contentsOf: bakFile), let db = try? JSONDecoder().decode(DB.self, from: d) { return db }
        return DB()
    }

    func scheduleSave() {
        saveItem?.cancel()
        let it = DispatchWorkItem { [weak self] in self?.saveNow() }
        saveItem = it
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: it)
    }

    func saveNow() {
        saveItem?.cancel(); saveItem = nil
        let fm = FileManager.default
        do {
            try fm.createDirectory(at: Store.dir, withIntermediateDirectories: true)
            let data = try JSONEncoder().encode(db)
            if !backedUp, fm.fileExists(atPath: Store.file.path) {
                try? fm.removeItem(at: Store.bakFile)
                try? fm.copyItem(at: Store.file, to: Store.bakFile)
                backedUp = true
            }
            try data.write(to: Store.file, options: .atomic)
        } catch {
            print("Save failed: \(error)")
        }
        syncLive(); applyIdle()
    }

    func appBecameActive() { syncLive(); applyIdle(); rest.check() }

    // MARK: lookups

    func ensure() { if cache.rev != rev { cache.reset(rev) } }
    var exMap: [String: Exercise] {
        ensure()
        if let m = cache.exMap { return m }
        let m = Dictionary(db.ex.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        cache.exMap = m
        return m
    }
    var catMap: [String: Category] {
        ensure()
        if let m = cache.catMap { return m }
        let m = Dictionary(db.cats.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        cache.catMap = m
        return m
    }
    func w(_ id: String) -> Workout? { db.workouts.first { $0.id == id } }
    func r(_ id: String) -> Routine? { db.routines.first { $0.id == id } }
    func sp(_ id: String) -> Split? { db.splits.first { $0.id == id } }
    func ex(_ id: String) -> Exercise { exMap[id] ?? Exercise(id: id, name: "Slettet øvelse", cat: "andet", eq: "ot") }
    func cat(_ id: String) -> Category { catMap[id] ?? Category(id: "andet", name: "Andet", color: "#968B80") }
    var unit: String { db.settings.unit }
    var activeWorkout: Workout? { db.active.flatMap { w($0) }.flatMap { $0.end == nil ? $0 : nil } }

    func saveW(_ x: Workout) { if let i = db.workouts.firstIndex(where: { $0.id == x.id }) { db.workouts[i] = x } }
    func saveR(_ x: Routine) { if let i = db.routines.firstIndex(where: { $0.id == x.id }) { db.routines[i] = x } }
    func saveS(_ x: Split) { if let i = db.splits.firstIndex(where: { $0.id == x.id }) { db.splits[i] = x } }
    func saveEx(_ x: Exercise) { if let i = db.ex.firstIndex(where: { $0.id == x.id }) { db.ex[i] = x } else { db.ex.append(x) } }

    // MARK: feedback

    func say(_ text: String, undo: DB? = nil) { toast = Toast(text: text, undo: undo) }
    func undo(_ t: Toast) { if let u = t.undo { db = u; toast = Toast(text: "Fortrudt") } }

    func haptic(_ style: UIImpactFeedbackGenerator.FeedbackStyle = .light) {
        guard db.settings.haptics else { return }
        UIImpactFeedbackGenerator(style: style).impactOccurred()
    }
    func hapticSuccess() {
        guard db.settings.haptics else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    func applyIdle() { UIApplication.shared.isIdleTimerDisabled = db.settings.awake && activeWorkout != nil }

    private var askedNotifications = false
    func requestNotifications() {
        guard !askedNotifications else { return }
        askedNotifications = true
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    func syncLive() { LiveActivityController.shared.sync(self) }

    // MARK: start / finish

    func mkSet(_ type: SetType, _ g: Ghost?, tr: Double? = nil) -> WSet {
        WSet(type: type, pw: g?.w, pr: g?.r, pt: g?.t, pd: g?.d, tr: tr)
    }

    func mkItem(_ exId: String, plan: WItem? = nil, mode: String = "last", group: String? = nil, note: String = "",
                before: Double = .infinity, skip: String? = nil) -> WItem {
        let ps = lastSess(exId, before: before, skip: skip)?.sets ?? []
        var sets: [WSet]
        if let plan, !plan.sets.isEmpty {
            let routineFirst = mode == "routine"
            sets = plan.sets.enumerated().map { (i, s) in
                let la: WSet? = i < ps.count ? ps[i] : nil
                let w = routineFirst ? (s.w ?? la?.w) : (la?.w ?? s.w)
                let r = routineFirst ? (s.r ?? la?.r) : (la?.r ?? s.r)
                return mkSet(s.type, Ghost(w: w, r: r, t: la?.t, d: la?.d), tr: s.r)
            }
        } else if !ps.isEmpty {
            sets = ps.map { mkSet($0.type, Ghost(w: $0.w, r: $0.r, t: $0.t, d: $0.d)) }
        } else {
            sets = [mkSet(.n, nil)]
        }
        return WItem(exId: exId, group: group, note: note, sets: sets)
    }

    func mkRoutineItem(_ exId: String, group: String?) -> WItem {
        let prev = lastSess(exId)
        let n = prev.map { max(1, $0.sets.filter(isWork).count) } ?? 3
        return WItem(exId: exId, group: group, sets: (0..<n).map { _ in WSet() })
    }

    func startWorkout(routine rid: String?, from src: Workout? = nil) {
        if let a = db.active { db.workouts.removeAll { $0.id == a && $0.end == nil }; db.active = nil; rest.stop() }
        let r = rid.flatMap { self.r($0) }
        var w = Workout(name: r?.name ?? src?.name ?? "Træning", rid: r?.id ?? src?.rid)
        if let r {
            let known = exMap
            w.items = r.items.filter { known[$0.exId] != nil }
                .map { mkItem($0.exId, plan: $0, mode: r.prefill, group: $0.group, note: $0.note) }
        } else if let src {
            w.items = src.items.map { it in
                var x = mkItem(it.exId, group: it.group)
                let ty = ex(it.exId).type
                let ss = it.sets.filter { perf($0, ty) }
                if !ss.isEmpty { x.sets = ss.map { mkSet($0.type, Ghost(w: $0.w, r: $0.r, t: $0.t, d: $0.d)) } }
                return x
            }
        }
        db.workouts.append(w)
        db.active = w.id
        if db.settings.restNotify { requestNotifications() }
        showWorkout = true
    }

    func discardActive() {
        if let a = db.active { db.workouts.removeAll { $0.id == a }; db.active = nil }
        rest.stop()
        showWorkout = false
    }

    func openSets(_ w: Workout) -> (open: Int, fillable: Bool) {
        var open = 0, fill = false
        for it in w.items {
            let ty = ex(it.exId).type
            for s in it.sets where !perf(s, ty) {
                open += 1
                var f = s; f.w = f.w ?? f.pw; f.r = f.r ?? f.pr; f.t = f.t ?? f.pt; f.d = f.d ?? f.pd
                if perf(f, ty) { fill = true }
            }
        }
        return (open, fill)
    }

    enum FinishMode { case fill, drop }

    /// Returns false (and changes nothing) if nothing was logged.
    func finish(_ wid: String, _ mode: FinishMode) -> Bool {
        guard var w = w(wid) else { return false }
        for i in w.items.indices {
            let ty = ex(w.items[i].exId).type
            w.items[i].sets = w.items[i].sets.compactMap { s0 in
                var s = s0
                if mode == .fill && !perf(s, ty) { s.w = s.w ?? s.pw; s.r = s.r ?? s.pr; s.t = s.t ?? s.pt; s.d = s.d ?? s.pd }
                guard perf(s, ty) else { return nil }
                s.done = true; s.pw = nil; s.pr = nil; s.pt = nil; s.pd = nil; s.tr = nil
                return s
            }
        }
        w.items.removeAll { $0.sets.isEmpty }
        guard !w.items.isEmpty else { return false }
        w.end = nowMs
        saveW(w)
        db.active = nil
        if let rid = w.rid {
            for i in db.splits.indices {
                if let j = db.splits[i].ids.firstIndex(of: rid) { db.splits[i].pos = (j + 1) % max(1, db.splits[i].ids.count) }
            }
        }
        rest.stop()
        hapticSuccess()
        saveNow()
        return true
    }

    // MARK: items (workouts and routines share the same item model)

    func items(_ h: Host) -> [WItem] {
        switch h {
        case .w(let id): return w(id)?.items ?? []
        case .r(let id): return r(id)?.items ?? []
        }
    }
    func setItems(_ h: Host, _ its: [WItem]) {
        switch h {
        case .w(let id): if let i = db.workouts.firstIndex(where: { $0.id == id }) { db.workouts[i].items = its }
        case .r(let id): if let i = db.routines.firstIndex(where: { $0.id == id }) { db.routines[i].items = its }
        }
    }
    func editItems(_ h: Host, _ f: (inout [WItem]) -> Void) { var its = items(h); f(&its); setItems(h, its) }
    func editItem(_ h: Host, _ iid: String, _ f: (inout WItem) -> Void) {
        editItems(h) { its in if let i = its.firstIndex(where: { $0.id == iid }) { f(&its[i]) } }
    }
    func editSet(_ h: Host, _ iid: String, _ sid: String, _ f: (inout WSet) -> Void) {
        editItem(h, iid) { it in if let j = it.sets.firstIndex(where: { $0.id == sid }) { f(&it.sets[j]) } }
    }

    func addExercises(_ h: Host, _ ids: [String], superset: Bool) {
        let g: String? = superset && ids.count > 1 ? newID() : nil
        var new: [WItem] = []
        switch h {
        case .w(let wid):
            let start = w(wid)?.start ?? nowMs
            new = ids.map { mkItem($0, group: g, before: start + 1, skip: wid) }
        case .r:
            new = ids.map { mkRoutineItem($0, group: g) }
        }
        editItems(h) { $0.append(contentsOf: new) }
    }

    func replaceExercise(_ h: Host, _ iid: String, with exId: String) {
        guard let old = items(h).first(where: { $0.id == iid }) else { return }
        var x: WItem
        switch h {
        case .w(let wid):
            x = mkItem(exId, before: (w(wid)?.start ?? nowMs) + 1, skip: wid)
            let n = max(1, old.sets.count)
            while x.sets.count < n { let l = x.sets.last; x.sets.append(mkSet(.n, Ghost(w: l?.pw, r: l?.pr, t: l?.pt, d: l?.pd))) }
            x.sets = Array(x.sets.prefix(n))
        case .r:
            x = old; x.exId = exId
        }
        x.id = old.id; x.group = old.group; x.note = old.note
        editItem(h, iid) { $0 = x }
    }

    func moveItem(_ h: Host, _ iid: String, _ d: Int) {
        editItems(h) { its in
            guard let i = its.firstIndex(where: { $0.id == iid }) else { return }
            let j = i + d
            guard j >= 0, j < its.count else { return }
            its.swapAt(i, j)
        }
    }

    func removeItem(_ h: Host, _ iid: String) {
        let snap = db
        editItems(h) { $0.removeAll { $0.id == iid } }
        say("Øvelsen er fjernet", undo: snap)
    }

    func toggleSuperset(_ h: Host, _ iid: String) {
        editItems(h) { its in
            guard let i = its.firstIndex(where: { $0.id == iid }) else { return }
            if isSS(its, i) {
                let g = its[i].group
                its[i].group = nil
                let rest = its.indices.filter { its[$0].group == g }
                if rest.count < 2 { for k in rest { its[k].group = nil } }
            } else if i + 1 < its.count {
                let g = (isSS(its, i + 1) ? its[i + 1].group : nil) ?? newID()
                its[i].group = g; its[i + 1].group = g
            }
        }
    }

    func setValue(_ h: Host, _ iid: String, _ sid: String, _ key: SetKey, _ v: Double?) {
        editSet(h, iid, sid) { s in
            switch key { case .w: s.w = v; case .r: s.r = v; case .t: s.t = v; case .d: s.d = v }
        }
    }

    func addSet(_ h: Host, _ iid: String) {
        guard let it = items(h).first(where: { $0.id == iid }) else { return }
        let l = it.sets.last
        var ns: WSet
        switch h {
        case .w(let wid):
            let prev = lastSess(it.exId, before: (w(wid)?.start ?? nowMs) + 1, skip: wid)
            let wk = prev?.sets.filter(isWork) ?? []
            let idx = it.sets.filter(isWork).count
            if idx < wk.count { let p = wk[idx]; ns = mkSet(.n, Ghost(w: p.w, r: p.r, t: p.t, d: p.d), tr: l?.tr) }
            else if let l { ns = mkSet(l.type == .d ? .d : .n, Ghost(w: l.w ?? l.pw, r: l.r ?? l.pr, t: l.t ?? l.pt, d: l.d ?? l.pd), tr: l.tr) }
            else { ns = mkSet(.n, nil) }
        case .r:
            ns = WSet(type: .n, w: l?.w, r: l?.r)
        }
        editItem(h, iid) { $0.sets.append(ns) }
    }

    func duplicateSet(_ h: Host, _ iid: String, _ sid: String) {
        editItem(h, iid) { it in
            guard let j = it.sets.firstIndex(where: { $0.id == sid }) else { return }
            var c = it.sets[j]; c.id = newID(); c.done = false
            it.sets.insert(c, at: j + 1)
        }
    }

    func deleteSet(_ h: Host, _ iid: String, _ sid: String) {
        let snap = db
        editItem(h, iid) { $0.sets.removeAll { $0.id == sid } }
        say("Sættet er slettet", undo: snap)
    }

    func addWarmups(_ h: Host, _ iid: String, _ sets: [(Double, Double)]) {
        let new: [WSet] = sets.map { h.isWorkout ? mkSet(.w, Ghost(w: $0.0, r: $0.1)) : WSet(type: .w, w: $0.0, r: $0.1) }
        editItem(h, iid) { it in
            it.sets.removeAll { $0.type == .w && !$0.done && $0.w == nil }
            if !h.isWorkout { it.sets.removeAll { $0.type == .w } }
            it.sets.insert(contentsOf: new, at: 0)
        }
        say("\(new.count) opvarmningssæt tilføjet")
    }

    func applySuggestion(_ wid: String, _ iid: String, _ weight: Double) {
        editItem(.w(wid), iid) { it in
            for j in it.sets.indices where it.sets[j].type != .w && !it.sets[j].done {
                it.sets[j].pw = weight
                if it.sets[j].w != nil { it.sets[j].w = weight }
            }
        }
        say("Sat op til \(Fmt.input(weight)) \(unit)")
    }

    /// Tap on the set badge: completes the set (filling in the suggestion) and starts the rest timer.
    func toggleSet(_ wid: String, _ iid: String, _ sid: String) {
        guard let w = w(wid), let ii = w.items.firstIndex(where: { $0.id == iid }),
              let si = w.items[ii].sets.firstIndex(where: { $0.id == sid }) else { return }
        let it = w.items[ii], e = ex(it.exId)
        var s = it.sets[si]
        if s.done {
            s.done = false
            editSet(.w(wid), iid, sid) { $0 = s }
            return
        }
        s.w = s.w ?? s.pw; s.r = s.r ?? s.pr; s.t = s.t ?? s.pt; s.d = s.d ?? s.pd
        guard perf(s, e.type) else {
            say(e.type == .t ? "Skriv tiden først" : e.type == .dt ? "Skriv distance eller tid først" : "Skriv antal reps først")
            return
        }
        s.done = true
        editSet(.w(wid), iid, sid) { $0 = s }
        haptic(.medium)
        if wid == db.active && db.settings.autoRest {
            let inSS = isSS(w.items, ii)
            let lastInGroup = !inSS || ii + 1 >= w.items.count || w.items[ii + 1].group != it.group
            if lastInGroup { startRest(e.rest ?? db.settings.rest) }
        }
    }

    func startRest(_ sec: Double) {
        var body = "Tid til næste sæt"
        if let w = activeWorkout { let st = liveState(w); body = "\(st.exercise) · \(st.detail)" }
        rest.start(sec, body: body, sound: db.settings.sound, notify: db.settings.restNotify, haptics: db.settings.haptics)
    }

    /// What the Live Activity and rest notification show: the next set to do.
    func liveState(_ w: Workout) -> (exercise: String, detail: String, done: Int, total: Int) {
        var done = 0, total = 0
        for it in w.items { for s in it.sets { total += 1; if s.done { done += 1 } } }
        for it in w.items {
            guard let j = it.sets.firstIndex(where: { !$0.done }) else { continue }
            let s = it.sets[j]
            let same = it.sets.filter { ($0.type == .w) == (s.type == .w) }
            let k = (same.firstIndex(where: { $0.id == s.id }) ?? 0) + 1
            let detail = s.type == .w ? "Opvarmning \(k) af \(same.count)" : "Sæt \(k) af \(same.count)"
            return (ex(it.exId).name, detail, done, total)
        }
        if let last = w.items.last { return (ex(last.exId).name, "Alle sæt er klaret", done, total) }
        return ("Klar til at træne", "Tilføj din første øvelse", done, total)
    }

    // MARK: workouts

    func deleteWorkout(_ id: String) {
        let snap = db
        db.workouts.removeAll { $0.id == id }
        if db.active == id { db.active = nil; rest.stop(); showWorkout = false }
        say("Træningen er slettet", undo: snap)
    }

    func saveAsRoutine(_ wid: String) -> String? {
        guard let w = w(wid) else { return nil }
        var r = Routine(name: w.name.isEmpty ? "Ny rutine" : w.name)
        r.items = w.items.compactMap { it in
            let ty = ex(it.exId).type
            let sets = it.sets.filter { perf($0, ty) || $0.pr != nil || $0.pw != nil }
                .map { WSet(type: $0.type, w: $0.w ?? $0.pw, r: $0.r ?? $0.pr) }
            return sets.isEmpty ? nil : WItem(exId: it.exId, group: it.group, sets: sets)
        }
        db.routines.append(r)
        say("Gemt som rutine")
        return r.id
    }

    func workoutText(_ w: Workout) -> String {
        var lines = ["\(w.name) – \(Fmt.day(w.start))" + (w.end.map { " (\(Fmt.dur($0 - w.start)))" } ?? "")]
        for it in w.items {
            let e = ex(it.exId)
            let s = it.sets.filter { perf($0, e.type) }
            if !s.isEmpty { lines.append("\(e.name): \(setsText(s, e.type))") }
        }
        let st = stats(w)
        lines.append("Mængde: \(Fmt.vol(st.vol, unit)) · \(st.sets) sæt")
        return lines.joined(separator: "\n")
    }

    // MARK: routines & splits

    func newRoutine() -> String { let r = Routine(name: "Ny rutine"); db.routines.append(r); return r.id }

    func duplicateRoutine(_ id: String) -> String? {
        guard var c = r(id) else { return nil }
        c.id = newID(); c.name += " (kopi)"; c.demo = false
        var gm: [String: String] = [:]
        for i in c.items.indices {
            c.items[i].id = newID()
            if let g = c.items[i].group { if gm[g] == nil { gm[g] = newID() }; c.items[i].group = gm[g] }
            for j in c.items[i].sets.indices { c.items[i].sets[j].id = newID() }
        }
        db.routines.append(c)
        say("Rutinen er kopieret")
        return c.id
    }

    func deleteRoutine(_ id: String) {
        let snap = db
        db.routines.removeAll { $0.id == id }
        for i in db.splits.indices {
            db.splits[i].ids.removeAll { $0 == id }
            if db.splits[i].pos >= db.splits[i].ids.count { db.splits[i].pos = 0 }
        }
        say("Rutinen er slettet", undo: snap)
    }

    func newSplit(with rid: String? = nil) -> String {
        let s = Split(name: "Mit split", ids: rid.map { [$0] } ?? [])
        db.splits.append(s)
        return s.id
    }

    func deleteSplit(_ id: String) { let snap = db; db.splits.removeAll { $0.id == id }; say("Splittet er slettet", undo: snap) }

    func splitNext(_ s: Split) -> Routine? {
        let valid = s.ids.filter { r($0) != nil }
        guard !valid.isEmpty, !s.ids.isEmpty else { return nil }
        return r(s.ids[s.pos % s.ids.count]) ?? r(valid[0])
    }

    // MARK: exercises

    func deleteExercise(_ id: String) {
        let snap = db
        db.ex.removeAll { $0.id == id }
        for i in db.workouts.indices { db.workouts[i].items.removeAll { $0.exId == id } }
        for i in db.routines.indices { db.routines[i].items.removeAll { $0.exId == id } }
        let act = db.active
        db.workouts.removeAll { $0.items.isEmpty && $0.id != act }
        say("Øvelsen er slettet", undo: snap)
    }

    func mergeExercise(_ src: String, into dst: String) {
        let snap = db
        for i in db.workouts.indices { for j in db.workouts[i].items.indices where db.workouts[i].items[j].exId == src { db.workouts[i].items[j].exId = dst } }
        for i in db.routines.indices { for j in db.routines[i].items.indices where db.routines[i].items[j].exId == src { db.routines[i].items[j].exId = dst } }
        db.ex.removeAll { $0.id == src }
        say("Øvelserne er flettet", undo: snap)
    }

    func usageCount(_ exId: String) -> Int { exIdx[exId]?.count ?? 0 }

    // MARK: data

    func wipe() {
        rest.stop()
        db = DB()
        showWorkout = false
        say("Alt er slettet")
    }

    func removeDemo() {
        db.routines.removeAll { $0.demo }
        db.splits.removeAll { $0.demo }
        db.workouts.removeAll { $0.demo }
        db.body.removeAll { $0.demo }
        if let a = db.active, w(a) == nil { db.active = nil }
        say("Eksempeldata er fjernet")
    }
}

// MARK: - Superset helpers

func isSS(_ its: [WItem], _ i: Int) -> Bool {
    guard i >= 0, i < its.count, let g = its[i].group else { return false }
    return (i > 0 && its[i - 1].group == g) || (i + 1 < its.count && its[i + 1].group == g)
}

struct Block: Identifiable {
    let id: String
    let label: String?
    let idx: [Int]
}

func blocks(_ its: [WItem]) -> [Block] {
    var raw: [(g: String?, idx: [Int])] = []
    for (i, it) in its.enumerated() {
        if let g = it.group, let last = raw.last, last.g == g { raw[raw.count - 1].idx.append(i) }
        else { raw.append((it.group, [i])) }
    }
    var letter = 0
    return raw.map { b in
        if b.g != nil && b.idx.count > 1 {
            let l = String(UnicodeScalar(UInt8(65 + letter % 26)))
            letter += 1
            return Block(id: its[b.idx[0]].id, label: l, idx: b.idx)
        }
        return Block(id: its[b.idx[0]].id, label: nil, idx: b.idx)
    }
}
