import SwiftUI
import Charts

// MARK: - Chart building blocks

struct ChartPt: Identifiable {
    let id: Int
    let x: String
    let y: Double?
    let lab: String
}

struct MetricChart: View {
    let pts: [ChartPt]
    let bar: Bool
    let fmt: (Double) -> String
    var trend = false
    var height: CGFloat = 210
    @State private var sel: String?

    private var selected: ChartPt? {
        if let s = sel, let i = Int(s), i < pts.count, pts[i].y != nil { return pts[i] }
        return pts.last(where: { $0.y != nil })
    }

    private var ticks: [String] {
        guard !pts.isEmpty else { return [] }
        let step = max(1, Int(ceil(Double(pts.count) / 5)))
        return stride(from: 0, to: pts.count, by: step).map { String($0) }
    }

    private var regression: (Double, Double)? {
        let v = pts.compactMap { p in p.y.map { (Double(p.id), $0) } }
        guard v.count > 2 else { return nil }
        let mx = v.map(\.0).reduce(0, +) / Double(v.count), my = v.map(\.1).reduce(0, +) / Double(v.count)
        var nu = 0.0, de = 0.0
        for (x, y) in v { nu += (x - mx) * (y - my); de += (x - mx) * (x - mx) }
        let b = de == 0 ? 0 : nu / de
        return (my - b * mx, b)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(selected.map { fmt($0.y ?? 0) } ?? "–").font(.system(size: 30, weight: .heavy, design: .rounded).width(.expanded)).monospacedDigit()
                Spacer()
                Text(selected?.lab ?? "").font(.subheadline).foregroundStyle(Q.mu).multilineTextAlignment(.trailing)
            }
            .padding(.horizontal, 4)
            if pts.allSatisfy({ $0.y == nil }) {
                Text("Ingen data i perioden").foregroundStyle(Q.dim).frame(maxWidth: .infinity, minHeight: height)
            } else {
                chart.frame(height: height)
            }
        }
        .padding(.vertical, 14)
        .card(12)
    }

    private var chart: some View {
        Chart {
            ForEach(pts) { p in
                if let y = p.y { mark(p, y) }
            }
            if trend, let reg = regression, let first = pts.first, let last = pts.last {
                LineMark(x: .value("i", String(first.id)), y: .value("v", reg.0 + reg.1 * Double(first.id)), series: .value("s", "trend"))
                    .foregroundStyle(Q.acc2).lineStyle(StrokeStyle(lineWidth: 1.6, dash: [5, 5]))
                LineMark(x: .value("i", String(last.id)), y: .value("v", reg.0 + reg.1 * Double(last.id)), series: .value("s", "trend"))
                    .foregroundStyle(Q.acc2).lineStyle(StrokeStyle(lineWidth: 1.6, dash: [5, 5]))
            }
            if let s = sel { RuleMark(x: .value("i", s)).foregroundStyle(Q.ink.opacity(0.3)) }
        }
        .chartXSelection(value: $sel)
        .chartXAxis {
            AxisMarks(values: ticks) { v in
                AxisValueLabel {
                    if let s = v.as(String.self), let i = Int(s), i < pts.count { Text(pts[i].x).font(.caption2).foregroundStyle(Q.dim) }
                }
            }
        }
        .chartYAxis {
            AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) { v in
                AxisGridLine().foregroundStyle(Q.ln)
                AxisValueLabel { if let d = v.as(Double.self) { Text(Fmt.short(d)).font(.caption2).foregroundStyle(Q.dim) } }
            }
        }
    }

    @ChartContentBuilder private func mark(_ p: ChartPt, _ y: Double) -> some ChartContent {
        if bar {
            BarMark(x: .value("i", String(p.id)), y: .value("v", y), width: .ratio(0.62))
                .foregroundStyle(p.id == pts.count - 1 ? Q.acc : Q.acc.opacity(0.55))
                .cornerRadius(5)
        } else {
            AreaMark(x: .value("i", String(p.id)), y: .value("v", y), series: .value("s", "main"))
                .foregroundStyle(LinearGradient(colors: [Q.acc.opacity(0.38), Q.acc.opacity(0)], startPoint: .top, endPoint: .bottom))
                .interpolationMethod(.monotone)
            LineMark(x: .value("i", String(p.id)), y: .value("v", y), series: .value("s", "main"))
                .foregroundStyle(Q.acc).lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round))
                .interpolationMethod(.monotone)
            if pts.count <= 36 {
                PointMark(x: .value("i", String(p.id)), y: .value("v", y)).foregroundStyle(Q.acc).symbolSize(26)
            }
        }
    }
}

struct Sparkline: View {
    let values: [Double?]
    var body: some View {
        let v = values.enumerated().compactMap { i, y in y.map { (i, $0) } }
        Chart {
            ForEach(v, id: \.0) { p in
                AreaMark(x: .value("i", p.0), y: .value("v", p.1)).foregroundStyle(Q.acc.opacity(0.14)).interpolationMethod(.monotone)
                LineMark(x: .value("i", p.0), y: .value("v", p.1)).foregroundStyle(Q.acc).interpolationMethod(.monotone)
            }
        }
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .chartLegend(.hidden)
        .frame(height: 30)
    }
}

// MARK: - Statistics tab

struct StatsView: View {
    @EnvironmentObject var store: Store
    @AppStorage("stats.period") private var period = Period.m3.rawValue
    @AppStorage("stats.metric") private var metric = "n"
    @AppStorage("stats.trend") private var trend = false

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                VStack(spacing: 0) {
                    NavigationLink(value: Route.exercises(false)) { RowLabel(icon: "dumbbell.fill", title: "Øvelser", value: "\(store.exIdx.count)") }
                    Divline()
                    NavigationLink(value: Route.muscles) { RowLabel(icon: "figure.strengthtraining.traditional", title: "Muskelgrupper") }
                    Divline()
                    NavigationLink(value: Route.year(Cal.year(nowMs))) { RowLabel(icon: "calendar", title: "Dit træningsår") }
                    Divline()
                    NavigationLink(value: Route.body) { RowLabel(icon: "scalemass.fill", title: "Kropsvægt") }
                }
                .buttonStyle(.plain)
                .card()
                if store.done.isEmpty {
                    EmptyCard(title: "Her kommer dine tal", text: "Når du har logget et par træninger, viser Q Lab dine tendenser, rekorder og fremskridt over tid.")
                } else {
                    overallSection
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .screenBackground()
        .navigationTitle("Statistik")
    }

    @ViewBuilder private var overallSection: some View {
        let p = Period(rawValue: period) ?? .m3
        let o = store.overall(p)
        let m = overallMetrics.first { $0.id == metric } ?? overallMetrics[0]
        SectionHead(title: "Samlet statistik")
        Picker("Periode", selection: $period) { ForEach(Period.allCases) { Text($0.title).tag($0.rawValue) } }
            .pickerStyle(.segmented)
        HStack {
            Text("\(m.title) pr. \(o.g == .w ? "uge" : o.g == .m ? "måned" : "år")").font(.footnote.weight(.semibold)).foregroundStyle(Q.mu)
            Spacer()
            Chip(title: "Trendlinje", on: trend) { trend.toggle() }
        }
        .padding(.top, 4)
        let series = o.ser[m.id] ?? []
        MetricChart(pts: o.buckets.enumerated().map { i, b in ChartPt(id: i, x: bLabel(b, o.g), y: i < series.count ? series[i] : nil, lab: bRange(b, o.g)) },
                    bar: !m.avg, fmt: { store.fmtOverall(m.id, $0) }, trend: trend)
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible())], spacing: 10) {
            ForEach(overallMetrics) { om in
                Button { metric = om.id } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(om.title).font(.footnote).foregroundStyle(Q.mu)
                        Text(store.fmtOverall(om.id, o.tot[om.id] ?? nil)).font(.system(size: 22, weight: .heavy, design: .rounded)).monospacedDigit()
                            .lineLimit(1).minimumScaleFactor(0.6).foregroundStyle(Q.ink)
                        Sparkline(values: o.ser[om.id] ?? [])
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(om.id == m.id ? AnyShapeStyle(LinearGradient(colors: [Q.acc.opacity(0.18), Q.s1], startPoint: .topLeading, endPoint: .bottomTrailing)) : AnyShapeStyle(Q.s1),
                                in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(om.id == m.id ? Q.acc.opacity(0.7) : Color.white.opacity(0.04)))
                }
                .buttonStyle(.plain)
            }
        }
        breakdowns(o, p)
    }

    @ViewBuilder private func breakdowns(_ o: Overall, _ p: Period) -> some View {
        let tl = tally(o.ws)
        let cats = tl.0, exs = tl.1, wd = tl.2
        SectionHead(title: "Sæt pr. muskelgruppe", trailing: p.title)
        Bars(rows: cats.sorted { $0.value > $1.value }.map { BarRow(id: $0.key, label: store.cat($0.key).name, value: Double($0.value), color: Color(hexString: store.cat($0.key).color)) })
            .card()
        SectionHead(title: "Mest trænede øvelser")
        TopExercises(rows: exs.sorted { $0.value > $1.value }.prefix(6).map { BarRow(id: $0.key, label: store.ex($0.key).name, value: Double($0.value), text: "\($0.value) sæt") })
        SectionHead(title: "Ugedage")
        Bars(rows: (0..<7).map { i in BarRow(id: "\(i)", label: Fmt.cap(Fmt.WDL[(i + 1) % 7]), value: Double(wd[i])) }).card()
        let prs = o.ws.flatMap { w in store.prs(w).map { (w.start, $0) } }.prefix(8)
        if !prs.isEmpty {
            SectionHead(title: "Seneste rekorder")
            VStack(spacing: 0) {
                ForEach(Array(prs.enumerated()), id: \.offset) { i, x in
                    if i > 0 { Divline() }
                    NavigationLink(value: Route.exercise(x.1.ex, "pr")) {
                        HStack(spacing: 12) {
                            Image(systemName: "star.fill").foregroundStyle(Q.gold)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(store.ex(x.1.ex).name).font(.body.weight(.semibold)).foregroundStyle(Q.ink)
                                Text("\(x.1.kind) · \(Fmt.day(x.0))").font(.footnote).foregroundStyle(Q.mu)
                            }
                            Spacer()
                            Text(x.1.value).foregroundStyle(Q.mu).monospacedDigit()
                        }
                        .frame(minHeight: 56)
                    }
                    .buttonStyle(.plain)
                }
            }
            .card()
        }
    }

    private func tally(_ ws: [Workout]) -> ([String: Int], [String: Int], [Int]) {
        var cats: [String: Int] = [:], exs: [String: Int] = [:], wd = Array(repeating: 0, count: 7)
        for w in ws {
            wd[Cal.weekday0(w.start)] += 1
            for it in w.items {
                let e = store.ex(it.exId)
                let n = it.sets.filter { isWork($0) && perf($0, e.type) }.count
                cats[e.cat, default: 0] += n
                exs[e.id, default: 0] += n
            }
        }
        return (cats, exs, wd)
    }
}

struct TopExercises: View {
    let rows: [BarRow]
    var body: some View {
        let mx = max(1, rows.map(\.value).max() ?? 1)
        VStack(spacing: 4) {
            ForEach(rows) { r in
                NavigationLink(value: Route.exercise(r.id, "chart")) {
                    HStack(spacing: 10) {
                        Text(r.label).font(.subheadline).foregroundStyle(Q.ink).lineLimit(1).frame(width: 110, alignment: .leading)
                        GeometryReader { g in
                            ZStack(alignment: .leading) {
                                Capsule().fill(Q.s2)
                                Capsule().fill(r.color).frame(width: max(4, g.size.width * r.value / mx))
                            }
                        }
                        .frame(height: 12)
                        Text(r.text ?? Fmt.n(r.value, 0)).font(.subheadline).foregroundStyle(Q.mu).monospacedDigit().frame(minWidth: 44, alignment: .trailing)
                    }
                    .frame(minHeight: 34)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.vertical, 10)
        .card()
    }
}

// MARK: - Exercises

struct ExerciseListView: View {
    @EnvironmentObject var store: Store
    let edit: Bool
    @State private var q = ""
    @State private var cat = ""
    @State private var editing: ExEditCtx?

    var body: some View {
        let idx = store.exIdx
        let nq = q.lowercased()
        let list = store.db.ex
            .filter { (edit || !$0.hidden) && (cat.isEmpty || $0.cat == cat) && (nq.isEmpty || $0.name.lowercased().contains(nq)) }
            .sorted { a, b in
                if edit { return a.name.localizedCaseInsensitiveCompare(b.name) == .orderedAscending }
                let ta = idx[a.id]?.last?.t ?? 0, tb = idx[b.id]?.last?.t ?? 0
                return ta != tb ? ta > tb : a.name.localizedCaseInsensitiveCompare(b.name) == .orderedAscending
            }
        return ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                ChipRow(items: [("", "Alle")] + store.db.cats.map { ($0.id, $0.name) }, selection: $cat)
                if list.isEmpty { Text("Ingen øvelser fundet.").foregroundStyle(Q.mu).frame(maxWidth: .infinity).padding(.top, 20) }
                else {
                    LazyVStack(spacing: 0) {
                        ForEach(Array(list.enumerated()), id: \.element.id) { i, e in
                            if i > 0 { Divline() }
                            row(e, idx[e.id])
                        }
                    }
                    .card()
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .screenBackground()
        .searchable(text: $q, prompt: "Søg i øvelser")
        .navigationTitle(edit ? "Rediger øvelser" : "Øvelser")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { Button { editing = ExEditCtx(exId: nil) } label: { Image(systemName: "plus.circle.fill") } }
        }
        .sheet(item: $editing) { ExerciseEditor(exId: $0.exId) }
    }

    @ViewBuilder private func row(_ e: Exercise, _ ss: [Sess]?) -> some View {
        let best = (ss ?? []).map(\.e1).max() ?? 0
        let content = HStack(spacing: 12) {
            Circle().fill(Color(hexString: store.cat(e.cat).color)).frame(width: 10, height: 10)
            VStack(alignment: .leading, spacing: 2) {
                Text(e.name).font(.body.weight(.semibold)).foregroundStyle(Q.ink).opacity(e.hidden ? 0.5 : 1)
                Text(ss.map { "\($0.count) gange · sidst \(Fmt.ago($0.last?.t ?? 0))" } ?? store.cat(e.cat).name + (e.hidden ? " · skjult" : ""))
                    .font(.footnote).foregroundStyle(Q.mu)
            }
            Spacer()
            if e.type == .wr && best > 0 {
                VStack(alignment: .trailing, spacing: 0) {
                    Text(Fmt.n(best, 1)).foregroundStyle(Q.mu).monospacedDigit()
                    Text("est. 1RM").font(.caption2).foregroundStyle(Q.dim)
                }
            }
            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Q.dim)
        }
        .frame(minHeight: 58)
        .contentShape(Rectangle())
        if edit {
            Button { editing = ExEditCtx(exId: e.id) } label: { content }.buttonStyle(.plain)
        } else {
            NavigationLink(value: Route.exercise(e.id, "chart")) { content }.buttonStyle(.plain)
        }
    }
}

struct ExerciseDetailView: View {
    @EnvironmentObject var store: Store
    let id: String
    let initialTab: String
    @State private var tab = ""
    @State private var metric = ""
    @State private var gran: Gran?
    @State private var trend = true
    @State private var year = 0
    @State private var editing: ExEditCtx?

    var body: some View {
        let e = store.ex(id)
        let ss = store.exIdx[id] ?? []
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        Chip(title: store.cat(e.cat).name, on: false) {}
                        Chip(title: equipName(e.eq), on: false) {}
                        Chip(title: "\(ss.count) træninger", on: false) {}
                    }
                }
                if !e.note.isEmpty {
                    Label(e.note, systemImage: "info.circle").font(.subheadline).padding(12).frame(maxWidth: .infinity, alignment: .leading)
                        .background(Q.s2, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                Picker("", selection: $tab) {
                    Text("Grafer").tag("chart"); Text("Rekorder").tag("pr"); Text("Historik").tag("hist")
                }
                .pickerStyle(.segmented)
                if ss.isEmpty {
                    EmptyCard(title: "Ingen data endnu", text: "Når du har lavet \(e.name) i en træning, dukker grafer og rekorder op her.")
                } else if tab == "pr" {
                    prTab(e, ss)
                } else if tab == "hist" {
                    histTab(e, ss)
                } else {
                    chartTab(e, ss)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .screenBackground()
        .navigationTitle(e.name)
        .navigationBarTitleDisplayMode(.large)
        .toolbar { ToolbarItem(placement: .topBarTrailing) { Button { editing = ExEditCtx(exId: id) } label: { Image(systemName: "pencil") } } }
        .sheet(item: $editing) { ExerciseEditor(exId: $0.exId) }
        .onAppear { if tab.isEmpty { tab = initialTab } }
    }

    @ViewBuilder private func chartTab(_ e: Exercise, _ ss: [Sess]) -> some View {
        let ms = xMetrics(e.type)
        let m = ms.first { $0.id == metric } ?? ms[0]
        let g = gran ?? (ss.count > 40 ? .w : .s)
        let pts = points(ss, m, g)
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) { ForEach(ms) { x in Chip(title: x.title, on: x.id == m.id) { metric = x.id } } }
        }
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Chip(title: "Pr. træning", on: g == .s) { gran = .s }
                Chip(title: "Uge", on: g == .w) { gran = .w }
                Chip(title: "Måned", on: g == .m) { gran = .m }
                Chip(title: "År", on: g == .y) { gran = .y }
                Chip(title: "Trend", on: trend) { trend.toggle() }
            }
        }
        MetricChart(pts: pts, bar: m.sum && g != .s, fmt: { store.fmtX(m.kind, $0) }, trend: trend, height: 220)
        let vals = pts.compactMap(\.y)
        let first = vals.first ?? 0, last = vals.last ?? 0
        let change = first > 0 ? (last - first) / first * 100 : 0
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible())], spacing: 10) {
            StatTile(title: "Bedste", value: store.fmtX(m.kind, vals.max() ?? 0))
            StatTile(title: "Seneste", value: store.fmtX(m.kind, last))
            StatTile(title: "Udvikling", value: (change > 0 ? "+" : "") + Fmt.n(change, 0) + " %")
            StatTile(title: "Første gang", value: Fmt.date(ss[0].t))
        }
    }

    private func points(_ ss: [Sess], _ m: XMetric, _ g: Gran) -> [ChartPt] {
        if g == .s { return ss.enumerated().map { i, x in ChartPt(id: i, x: bLabel(x.t, .s), y: x.value(m.id), lab: bRange(x.t, .s)) } }
        var keys: [Double] = [], vals: [Double: Double] = [:]
        for x in ss {
            let k = bKey(x.t, g), v = x.value(m.id)
            if let c = vals[k] { vals[k] = m.sum ? c + v : max(c, v) } else { vals[k] = v; keys.append(k) }
        }
        return keys.enumerated().map { i, k in ChartPt(id: i, x: bLabel(k, g), y: vals[k], lab: bRange(k, g)) }
    }

    @ViewBuilder private func prTab(_ e: Exercise, _ ss: [Sess]) -> some View {
        let years = Array(Set(ss.map { Cal.year($0.t) })).sorted(by: >)
        let sub = year == 0 ? ss : ss.filter { Cal.year($0.t) == year }
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Chip(title: "Alle tider", on: year == 0) { year = 0 }
                ForEach(years, id: \.self) { y in Chip(title: String(y), on: year == y) { year = y } }
            }
        }
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible())], spacing: 10) {
            ForEach(prTiles(e, sub), id: \.0) { t in
                NavigationLink(value: Route.workout(t.3)) { StatTile(title: t.0, value: t.1, sub: t.2) }.buttonStyle(.plain)
            }
        }
        if e.type == .wr {
            let best = repRecords(sub)
            SectionHead(title: "Rep-rekorder" + (year == 0 ? "" : " \(year)"))
            Text("Tungeste vægt løftet til mindst så mange reps.").font(.footnote).foregroundStyle(Q.mu).padding(.horizontal, 4)
            VStack(spacing: 0) {
                HStack { Text("Reps").frame(width: 50, alignment: .leading); Text("Vægt"); Spacer(); Text("Fra sættet"); Text("Dato").frame(width: 80, alignment: .trailing) }
                    .font(.caption.weight(.semibold)).foregroundStyle(Q.mu).frame(minHeight: 36)
                ForEach(best, id: \.0) { r in
                    Divline()
                    NavigationLink(value: Route.workout(r.4)) {
                        HStack {
                            Text("\(r.0)").bold().frame(width: 50, alignment: .leading)
                            Text("\(Fmt.n(r.1, 2)) \(store.unit)").bold()
                            Spacer()
                            Text("\(Fmt.input(r.1))×\(Fmt.input(r.2))").foregroundStyle(Q.mu)
                            Text(Cal.year(r.3) == Cal.year(nowMs) ? Fmt.shortDate(r.3) : Fmt.date(r.3)).foregroundStyle(Q.mu).frame(width: 80, alignment: .trailing)
                        }
                        .monospacedDigit().foregroundStyle(Q.ink).frame(minHeight: 44)
                    }
                    .buttonStyle(.plain)
                }
            }
            .card()
        }
    }

    private func prTiles(_ e: Exercise, _ sub: [Sess]) -> [(String, String, String, String)] {
        func top(_ k: String) -> Sess? { sub.max { $0.value(k) < $1.value(k) } }
        var out: [(String, String, String, String)] = []
        func add(_ title: String, _ k: String, _ f: (Double) -> String) {
            if let s = top(k), s.value(k) > 0 { out.append((title, f(s.value(k)), Fmt.date(s.t), s.wid)) }
        }
        switch e.type {
        case .wr:
            add("Est. 1RM", "e1") { store.fmtX("w", $0) }
            add("Tungeste vægt", "mw") { store.fmtX("w", $0) }
            add("Mest mængde i én træning", "vol") { Fmt.vol($0, store.unit) }
            add("Flest reps i ét sæt", "br") { Fmt.n($0, 0) + " reps" }
        case .r: add("Flest reps", "br") { Fmt.n($0, 0) + " reps" }; add("Flest sæt", "n") { Fmt.n($0, 0) + " sæt" }
        case .t: add("Længste tid", "bt") { Fmt.sec($0) }; add("Flest sæt", "n") { Fmt.n($0, 0) + " sæt" }
        case .dt: add("Længste distance", "bd") { Fmt.n($0, 2) + " km" }; add("Mest tid", "tt") { Fmt.sec($0) }
        }
        return out
    }

    private func repRecords(_ sub: [Sess]) -> [(Int, Double, Double, Double, String)] {
        var best: [Int: (Double, Double, Double, String)] = [:]
        for x in sub {
            for s in x.sets where isWork(s) {
                guard let w = s.w, let r = s.r, w > 0, r > 0 else { continue }
                for n in 1...min(Int(r), 12) where (best[n]?.0 ?? -1) < w { best[n] = (w, r, x.t, x.wid) }
            }
        }
        return best.keys.sorted().map { n in let b = best[n]!; return (n, b.0, b.1, b.2, b.3) }
    }

    private func histTab(_ e: Exercise, _ ss: [Sess]) -> some View {
        LazyVStack(spacing: 0) {
            ForEach(Array(ss.reversed().enumerated()), id: \.element.wid) { i, x in
                if i > 0 { Divline() }
                NavigationLink(value: Route.workout(x.wid)) {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(Fmt.cap(Fmt.day(x.t)) + (Cal.year(x.t) != Cal.year(nowMs) ? " \(Cal.year(x.t))" : "")).font(.body.weight(.bold))
                            Spacer()
                            Text(e.type == .wr ? "\(Fmt.n(x.e1, 1)) 1RM · \(Fmt.vol(x.vol, store.unit))" : "\(x.n) sæt").font(.footnote).foregroundStyle(Q.mu)
                        }
                        Text(x.sets.map { ($0.type == .w ? "W " : $0.type == .d ? "D " : "") + setText($0, e.type) }.joined(separator: " · "))
                            .font(.subheadline).foregroundStyle(Q.ink.opacity(0.88)).monospacedDigit().multilineTextAlignment(.leading)
                    }
                    .foregroundStyle(Q.ink)
                    .padding(.vertical, 12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.plain)
            }
        }
        .card()
    }
}

// MARK: - Muscle groups

struct MuscleGroupsView: View {
    @EnvironmentObject var store: Store
    @State private var selected: String?

    var body: some View {
        let from = Cal.wk0(Cal.addDays(nowMs, -77))
        let bs = buckets(from: from, .w)
        var per: [String: [Double]] = [:]
        var exs: [String: Int] = [:]
        for w in store.done where w.start >= from {
            guard let j = bs.firstIndex(of: Cal.wk0(w.start)) else { continue }
            for it in w.items {
                let e = store.ex(it.exId)
                let n = it.sets.filter { isWork($0) && perf($0, e.type) }.count
                if per[e.cat] == nil { per[e.cat] = Array(repeating: 0, count: bs.count) }
                per[e.cat]![j] += Double(n)
                if selected == e.cat { exs[e.id, default: 0] += n }
            }
        }
        let rows = per.map { kv in (kv.key, kv.value, kv.value.suffix(4).reduce(0, +) / 4) }.sorted { $0.2 > $1.2 }
        return ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                Text("Arbejdssæt pr. uge i gennemsnit over de sidste 4 uger. Tryk på en gruppe for at se udviklingen.")
                    .font(.subheadline).foregroundStyle(Q.mu)
                if rows.isEmpty { EmptyCard(title: "Ingen sæt endnu", text: "De sidste 12 ugers træning vises her.") }
                else {
                    Bars(rows: rows.map { BarRow(id: $0.0, label: store.cat($0.0).name, value: $0.2, text: Fmt.n($0.2, 1), color: Color(hexString: store.cat($0.0).color)) }) { id in
                        selected = selected == id ? nil : id
                    }
                    .card()
                }
                if let s = selected, let a = per[s] {
                    SectionHead(title: store.cat(s).name, trailing: "sæt pr. uge, 12 uger")
                    MetricChart(pts: bs.enumerated().map { i, b in ChartPt(id: i, x: bLabel(b, .w), y: a[i], lab: bRange(b, .w)) },
                                bar: true, fmt: { Fmt.n($0, 0) + " sæt" })
                    if !exs.isEmpty {
                        TopExercises(rows: exs.sorted { $0.value > $1.value }.map { BarRow(id: $0.key, label: store.ex($0.key).name, value: Double($0.value), text: "\($0.value) sæt") })
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .screenBackground()
        .navigationTitle("Muskelgrupper")
        .toolbar { ToolbarItem(placement: .topBarTrailing) { NavigationLink(value: Route.categories) { Image(systemName: "pencil") } } }
    }
}

// MARK: - Year

struct Heatmap: View {
    let year: Int
    let minutes: [Double: Double]
    var body: some View {
        let start = Cal.wk0(Cal.make(year, 1, 1) ?? nowMs)
        let endT = Cal.make(year, 12, 31) ?? nowMs
        let cols = Int(((Cal.wk0(endT) - start) / (7 * 864e5)).rounded()) + 1
        let today = Cal.d0(nowMs)
        VStack(spacing: 6) {
            Canvas { ctx, size in
                let s = size.width / CGFloat(cols)
                let cell = s - 2.2
                for c in 0..<cols {
                    for r in 0..<7 {
                        let t = Cal.addDays(start, c * 7 + r)
                        if Cal.year(t) != year { continue }
                        let m = minutes[t]
                        let color: Color
                        switch m {
                        case nil: color = Color(hex: 0x2A231E)
                        case let v? where v < 35: color = Color(hex: 0x6E3511)
                        case let v? where v < 60: color = Color(hex: 0xB14F0F)
                        case let v? where v < 90: color = Q.acc
                        default: color = Q.acc2
                        }
                        let rect = CGRect(x: CGFloat(c) * s, y: CGFloat(r) * s, width: cell, height: cell)
                        ctx.fill(Path(roundedRect: rect, cornerRadius: cell * 0.25), with: .color(t > today ? color.opacity(0.35) : color))
                        if t == today { ctx.stroke(Path(roundedRect: rect, cornerRadius: cell * 0.25), with: .color(Q.ink), lineWidth: 1.2) }
                    }
                }
            }
            .aspectRatio(CGFloat(cols) / 7, contentMode: .fit)
            HStack(spacing: 0) {
                ForEach(0..<12, id: \.self) { i in Text(Fmt.MON[i]).font(.system(size: 10)).foregroundStyle(Q.dim).frame(maxWidth: .infinity, alignment: .leading) }
            }
        }
    }
}

struct YearView: View {
    @EnvironmentObject var store: Store
    let year: Int
    @State private var y = 0

    var body: some View {
        let yy = y == 0 ? year : y
        let ws = store.done.filter { Cal.year($0.start) == yy }
        let years = Array(Set(store.done.map { Cal.year($0.start) } + [Cal.year(nowMs)])).sorted(by: >)
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) { ForEach(years, id: \.self) { v in Chip(title: String(v), on: v == yy) { y = v } } }
                }
                Text(String(yy))
                    .font(.system(size: 120, weight: .black, design: .rounded).width(.expanded))
                    .minimumScaleFactor(0.5).lineLimit(1)
                    .foregroundStyle(LinearGradient(colors: [Q.acc2, Q.acc, Color(hex: 0xC2410C)], startPoint: .topLeading, endPoint: .bottomTrailing))
                Text("Dit træningsår i Q Lab").font(.title3.weight(.bold))
                if ws.isEmpty { EmptyCard(title: "Ingen træninger i \(String(yy))", text: "Log din første, så fylder året sig op.") }
                else { YearBody(ws: ws, year: yy) }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .screenBackground()
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct YearBody: View {
    @EnvironmentObject var store: Store
    let ws: [Workout]
    let year: Int
    var body: some View {
        var vol = 0.0, sets = 0, reps = 0.0, dur = 0.0, prs = 0
        var mo = Array(repeating: 0, count: 12), wd = Array(repeating: 0, count: 7)
        var exs: [String: Int] = [:]
        var heavy: (Double, String)?
        for w in ws {
            let s = store.stats(w)
            vol += s.vol; sets += s.sets; reps += s.reps; dur += s.dur; prs += store.prExerciseCount(w)
            mo[Cal.month(w.start)] += 1; wd[Cal.weekday0(w.start)] += 1
            for it in w.items {
                let e = store.ex(it.exId)
                for st in it.sets where isWork(st) && perf(st, e.type) {
                    exs[e.id, default: 0] += 1
                    if e.type == .wr, let x = st.w, x > (heavy?.0 ?? 0) { heavy = (x, e.id) }
                }
            }
        }
        let weeks = Set(ws.map { Cal.wk0($0.start) })
        var best = 0, run = 0
        var t = Cal.wk0(Cal.make(year, 1, 1) ?? nowMs)
        let stop = min(nowMs, Cal.make(year, 12, 31) ?? nowMs)
        while t <= stop { if weeks.contains(t) { run += 1; best = max(best, run) } else { run = 0 }; t = Cal.addDays(t, 7) }
        let mx = max(1, mo.max() ?? 1)
        let fav = wd.firstIndex(of: wd.max() ?? 0) ?? 0
        let bm = mo.firstIndex(of: mo.max() ?? 0) ?? 0
        return VStack(alignment: .leading, spacing: 12) {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible())], spacing: 10) {
                StatTile(title: "Træninger", value: "\(ws.count)")
                StatTile(title: "Timer i salen", value: Fmt.n(dur / 3.6e6, 0))
                StatTile(title: "Løftet i alt", value: Fmt.vol(vol, store.unit))
                StatTile(title: "Rekorder", value: "\(prs)")
                StatTile(title: "Sæt", value: Fmt.n(Double(sets), 0))
                StatTile(title: "Gentagelser", value: Fmt.n(reps, 0))
            }
            Heatmap(year: year, minutes: store.minutesPerDay(year)).padding(.vertical, 16).card()
            SectionHead(title: "Måned for måned")
            HStack(alignment: .bottom, spacing: 5) {
                ForEach(0..<12, id: \.self) { i in
                    VStack(spacing: 4) {
                        Text(mo[i] > 0 ? "\(mo[i])" : " ").font(.caption2).foregroundStyle(Q.dim)
                        RoundedRectangle(cornerRadius: 4).fill(mo[i] > 0 ? Q.acc : Q.s2)
                            .frame(height: max(3, 110 * CGFloat(mo[i]) / CGFloat(mx)))
                        Text(String(Fmt.MON[i].prefix(1)).uppercased()).font(.caption2).foregroundStyle(Q.dim)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 150, alignment: .bottom)
            .padding(.vertical, 12)
            .card()
            VStack(spacing: 0) {
                fact("Mest aktive måned", Fmt.cap(Fmt.MONL[bm]))
                Divline(); fact("Yndlingsdag", Fmt.cap(Fmt.WDL[(fav + 1) % 7]))
                Divline(); fact("Længste stribe", "\(best) uger i træk")
                Divline(); fact("Gns. træning", Fmt.dur(dur / Double(max(1, ws.count))))
                if let h = heavy { Divline(); fact("Tungeste løft", "\(Fmt.n(h.0, 2)) \(store.unit) · \(store.ex(h.1).name)") }
            }
            .card()
            SectionHead(title: "Dine top-øvelser")
            TopExercises(rows: exs.sorted { $0.value > $1.value }.prefix(5).map { BarRow(id: $0.key, label: store.ex($0.key).name, value: Double($0.value), text: "\($0.value) sæt") })
        }
    }
    private func fact(_ a: String, _ b: String) -> some View {
        HStack { Text(a); Spacer(); Text(b).bold().multilineTextAlignment(.trailing) }.frame(minHeight: 52)
    }
}

// MARK: - Body weight

struct BodyView: View {
    @EnvironmentObject var store: Store
    @State private var date = Date()
    @State private var w = ""
    @State private var fat = ""
    @State private var waist = ""

    var body: some View {
        let pts = store.bodyPoints()
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                if !pts.isEmpty {
                    MetricChart(pts: pts.enumerated().map { i, p in ChartPt(id: i, x: Fmt.shortDate(p.t), y: p.w, lab: Fmt.date(p.t)) },
                                bar: false, fmt: { Fmt.n($0, 1) + " " + store.unit }, trend: pts.count > 3)
                }
                SectionHead(title: "Ny måling")
                VStack(spacing: 0) {
                    DatePicker("Dato", selection: $date, in: ...Date(), displayedComponents: .date).frame(minHeight: 50)
                    Divline()
                    field("Vægt (\(store.unit))", $w, pts.last.map { Fmt.input($0.w) } ?? "")
                    Divline()
                    field("Fedt % (valgfri)", $fat, "")
                    Divline()
                    field("Talje cm (valgfri)", $waist, "")
                    Button("Gem måling") { add() }.buttonStyle(PrimaryButton()).padding(.vertical, 12)
                }
                .card()
                if !pts.isEmpty {
                    SectionHead(title: "Målinger")
                    VStack(spacing: 0) {
                        ForEach(Array(pts.reversed().prefix(80).enumerated()), id: \.element.id) { i, p in
                            if i > 0 { Divline() }
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("\(Fmt.n(p.w, 1)) \(store.unit)").bold()
                                    Text(detail(p)).font(.footnote).foregroundStyle(Q.mu)
                                }
                                Spacer()
                                if !p.id.hasPrefix("w-") {
                                    Button { let snap = store.db; store.db.body.removeAll { $0.id == p.id }; store.say("Slettet", undo: snap) } label: {
                                        Image(systemName: "trash").foregroundStyle(Q.mu).frame(width: 44, height: 44)
                                    }
                                }
                            }
                            .frame(minHeight: 56)
                        }
                    }
                    .card()
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .screenBackground()
        .navigationTitle("Kropsvægt")
        .toolbar { ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("Færdig") { hideKeyboard() } } }
    }

    private func detail(_ p: BodyEntry) -> String {
        var s = Fmt.date(p.t)
        if let f = p.fat { s += " · \(Fmt.n(f, 1)) % fedt" }
        if let x = p.waist { s += " · talje \(Fmt.n(x, 1)) cm" }
        if p.id.hasPrefix("w-") { s += " · fra træning" }
        return s
    }

    private func field(_ title: String, _ b: Binding<String>, _ ph: String) -> some View {
        HStack { Text(title); TextField(ph, text: b).keyboardType(.decimalPad).multilineTextAlignment(.trailing) }.frame(minHeight: 50)
    }

    private func add() {
        guard let v = Fmt.parse(w) else { store.say("Skriv din vægt"); return }
        var t = msOf(Cal.cal.startOfDay(for: date)) + 8 * 3.6e6
        if Cal.d0(t) == Cal.d0(nowMs) { t = nowMs }
        store.db.body.append(BodyEntry(t: t, w: v, fat: Fmt.parse(fat), waist: Fmt.parse(waist)))
        w = ""; fat = ""; waist = ""
        hideKeyboard()
        store.say("Målingen er gemt")
    }
}
