import SwiftUI

struct LogView: View {
    @EnvironmentObject var store: Store
    @State private var showStart = false
    @State private var limit = 40

    var body: some View {
        let ws = store.done
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                if let a = store.activeWorkout { ActiveCard(w: a) }
                WeekCard()
                NextCards()
                if ws.isEmpty { firstRun }
                ForEach(groups(Array(ws.prefix(limit))), id: \.0) { g in
                    SectionHead(title: g.1, trailing: "\(count(ws, g.0)) træningspas")
                    VStack(spacing: 0) {
                        ForEach(Array(g.2.enumerated()), id: \.element.id) { i, w in
                            if i > 0 { Divline() }
                            WorkoutRow(w: w)
                        }
                    }
                    .card()
                }
                if ws.count > limit {
                    Button("Vis flere") { limit += 40 }.buttonStyle(SoftButton()).padding(.top, 4)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .screenBackground()
        .navigationTitle("Log")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink(value: Route.calendar) { Image(systemName: "calendar") }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button { startTapped() } label: { Image(systemName: "plus.circle.fill").font(.title3) }
            }
        }
        .sheet(isPresented: $showStart) { StartSheet().presentationDetents([.medium, .large]) }
    }

    private func startTapped() {
        if store.activeWorkout != nil { store.showWorkout = true } else { showStart = true }
    }

    private var firstRun: some View {
        VStack(spacing: 12) {
            Text("Klar til første træning?").font(Q.title(20))
            Text("Tryk på knappen og log dine sæt, mens du træner. Alt gemmes på din telefon.")
                .font(.subheadline).foregroundStyle(Q.mu).multilineTextAlignment(.center)
            Button { showStart = true } label: { Label("Start træning", systemImage: "plus") }.buttonStyle(PrimaryButton())
            Button("Prøv med eksempeldata") { DemoData.load(store) }.font(.subheadline.weight(.semibold)).foregroundStyle(Q.acc)
        }
        .padding(.vertical, 24)
        .frame(maxWidth: .infinity)
        .card()
    }

    private func groups(_ ws: [Workout]) -> [(Double, String, [Workout])] {
        var out: [(Double, String, [Workout])] = []
        for w in ws {
            let k = Cal.mo0(w.start)
            if let l = out.last, l.0 == k { out[out.count - 1].2.append(w) }
            else { out.append((k, "\(Fmt.cap(Fmt.MONL[Cal.month(k)])) \(Cal.year(k))", [w])) }
        }
        return out
    }
    private func count(_ ws: [Workout], _ k: Double) -> Int { ws.filter { Cal.mo0($0.start) == k }.count }
}

struct ActiveCard: View {
    @EnvironmentObject var store: Store
    let w: Workout
    var body: some View {
        Button { store.showWorkout = true } label: {
            HStack(spacing: 12) {
                Circle().fill(Q.onAcc).frame(width: 9, height: 9).modifier(Pulse())
                VStack(alignment: .leading, spacing: 2) {
                    Text("Træning i gang").font(.caption.weight(.semibold)).opacity(0.8)
                    Text(w.name).font(.system(size: 19, weight: .bold, design: .rounded))
                }
                Spacer()
                Text(timerInterval: dateOf(w.start)...Date.distantFuture, countsDown: false)
                    .font(.system(size: 22, weight: .heavy, design: .rounded)).monospacedDigit()
                Image(systemName: "chevron.right").font(.footnote.weight(.bold))
            }
            .foregroundStyle(Q.onAcc)
            .padding(16)
            .background(LinearGradient(colors: [Color(hex: 0xFF8A2A), Color(hex: 0xE5550A)], startPoint: .topLeading, endPoint: .bottomTrailing),
                        in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

struct WeekCard: View {
    @EnvironmentObject var store: Store
    var body: some View {
        let ws = store.thisWeek
        let g = store.db.settings.goal
        let days = Set(ws.map { Cal.weekday0($0.start) })
        let today = Cal.weekday0(nowMs)
        let streak = store.weekStreak
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 16) {
                Ring(progress: Double(ws.count) / Double(max(1, g)), label: "\(ws.count)/\(g)")
                VStack(alignment: .leading, spacing: 6) {
                    Text("Denne uge").font(.system(size: 18, weight: .bold, design: .rounded))
                    Text(ws.count >= g ? "Ugemålet er nået – flot!" : "\(g - ws.count) træning\(g - ws.count == 1 ? "" : "er") til ugemålet")
                        .font(.subheadline).foregroundStyle(Q.mu)
                    HStack(spacing: 6) {
                        ForEach(0..<7, id: \.self) { i in
                            Text(Fmt.WDS[i])
                                .font(.caption.weight(.bold))
                                .frame(width: 30, height: 30)
                                .foregroundStyle(days.contains(i) ? Q.onAcc : Q.mu)
                                .background(days.contains(i) ? Q.acc : Q.s2, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(i == today ? Q.acc : .clear, lineWidth: 2))
                        }
                    }
                }
            }
            if streak > 1 {
                Label("\(streak) uger i træk med ugemålet", systemImage: "flame.fill")
                    .font(.subheadline.weight(.semibold)).foregroundStyle(Q.acc2)
            }
        }
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }
}

struct NextCards: View {
    @EnvironmentObject var store: Store
    var body: some View {
        ForEach(store.db.splits.prefix(2)) { s in
            if let r = store.splitNext(s) {
                HStack(spacing: 14) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Næste i \(s.name)").font(.caption.weight(.semibold)).foregroundStyle(Q.acc2)
                        Text(r.name).font(Q.title(22))
                        Text(subtitle(r)).font(.footnote).foregroundStyle(Q.mu)
                    }
                    Spacer()
                    Button { start(r) } label: { Label("Start", systemImage: "play.fill").padding(.horizontal, 6) }
                        .buttonStyle(PrimaryButton()).frame(width: 110)
                }
                .padding(.vertical, 16)
                .card()
            }
        }
    }
    private func subtitle(_ r: Routine) -> String {
        let last = store.done.first { $0.rid == r.id }
        return "\(r.items.count) øvelser" + (last.map { " · sidst " + Fmt.ago($0.start) } ?? "")
    }
    private func start(_ r: Routine) {
        if store.activeWorkout != nil { store.showWorkout = true; return }
        store.startWorkout(routine: r.id)
    }
}

struct WorkoutRow: View {
    @EnvironmentObject var store: Store
    let w: Workout
    @State private var confirmDelete = false
    var body: some View {
        NavigationLink(value: Route.workout(w.id)) {
            HStack(alignment: .top, spacing: 14) {
                VStack(spacing: 0) {
                    Text(Fmt.WD[Cal.cal.component(.weekday, from: dateOf(w.start)) - 1]).font(.caption).foregroundStyle(Q.mu)
                    Text("\(Cal.dayOfMonth(w.start)).").font(.system(size: 22, weight: .heavy, design: .rounded))
                }
                .frame(width: 54, height: 58)
                .background(Q.s2, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                VStack(alignment: .leading, spacing: 3) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(w.name.isEmpty ? "Træning" : w.name).font(.system(size: 18, weight: .bold, design: .rounded))
                        Spacer()
                        Text(Fmt.dur((w.end ?? w.start) - w.start)).font(.subheadline).foregroundStyle(Q.mu)
                    }
                    ForEach(w.items.prefix(8)) { it in
                        let e = store.ex(it.exId)
                        Text("\(it.sets.filter { perf($0, e.type) }.count)× \(e.name)")
                            .font(.subheadline).foregroundStyle(Q.ink.opacity(0.88)).lineLimit(1)
                    }
                    if w.items.count > 8 { Text("+\(w.items.count - 8) flere").font(.subheadline).foregroundStyle(Q.mu) }
                    let prs = store.prExerciseCount(w)
                    if prs > 0 {
                        Label("Rekord i \(prs) \(prs == 1 ? "øvelse" : "øvelser")", systemImage: "star.fill")
                            .font(.footnote.weight(.bold)).foregroundStyle(Q.gold).padding(.top, 2)
                    }
                }
            }
            .padding(.vertical, 14)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button { store.startWorkout(routine: nil, from: w) } label: { Label("Gentag træningen", systemImage: "arrow.clockwise") }
                .disabled(store.activeWorkout != nil)
            Button { _ = store.saveAsRoutine(w.id) } label: { Label("Gem som rutine", systemImage: "square.stack.3d.up") }
            Button(role: .destructive) { store.deleteWorkout(w.id) } label: { Label("Slet træningen", systemImage: "trash") }
        }
    }
}

struct StartSheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button { go(nil) } label: { Label("Tom træning", systemImage: "plus.circle.fill").font(.headline) }
                }
                let next = store.db.splits.compactMap { s in store.splitNext(s).map { (s, $0) } }
                if !next.isEmpty {
                    Section("Næste i dine splits") {
                        ForEach(next, id: \.0.id) { pair in
                            Button { go(pair.1.id) } label: {
                                HStack {
                                    Image(systemName: "arrow.triangle.2.circlepath").foregroundStyle(Q.acc)
                                    VStack(alignment: .leading) { Text(pair.1.name).foregroundStyle(Q.ink); Text(pair.0.name).font(.footnote).foregroundStyle(Q.mu) }
                                    Spacer()
                                    Image(systemName: "play.fill").foregroundStyle(Q.acc)
                                }
                            }
                        }
                    }
                }
                if store.db.routines.isEmpty {
                    Section { Text("Tip: Lav rutiner under Rutiner, så kan du starte dem med ét tryk og se dine sidste vægte med det samme.").font(.footnote).foregroundStyle(Q.mu) }
                } else {
                    Section("Rutiner") {
                        ForEach(store.db.routines) { r in
                            Button { go(r.id) } label: {
                                HStack { Text(r.name).foregroundStyle(Q.ink); Spacer(); Text("\(r.items.count) øvelser").font(.footnote).foregroundStyle(Q.mu) }
                            }
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Q.bg)
            .navigationTitle("Start træning")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Luk") { dismiss() } } }
        }
    }
    private func go(_ rid: String?) {
        dismiss()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { store.startWorkout(routine: rid) }
    }
}

struct CalendarView: View {
    @EnvironmentObject var store: Store
    @State private var offset = 0
    @State private var selected: Double?
    var body: some View {
        let m0 = Cal.addMonths(nowMs, offset)
        let next = Cal.addMonths(m0, 1)
        let lead = Cal.weekday0(m0)
        let dim = Int((Cal.d0(Cal.addDays(next, -1)) - m0) / 864e5 + 1.5)
        var byDay: [Double: [Workout]] = [:]
        for w in store.done { byDay[Cal.d0(w.start), default: []].append(w) }
        let mws = store.done.filter { $0.start >= m0 && $0.start < next }
        let today = Cal.d0(nowMs)
        let list = selected.map { byDay[$0] ?? [] } ?? mws
        return ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Button { offset -= 1; selected = nil } label: { Image(systemName: "chevron.left").frame(width: 44, height: 44) }
                    Spacer()
                    Text("\(Fmt.cap(Fmt.MONL[Cal.month(m0)])) \(Cal.year(m0))").font(Q.title(20))
                    Spacer()
                    Button { offset += 1; selected = nil } label: { Image(systemName: "chevron.right").frame(width: 44, height: 44) }.disabled(offset >= 0)
                }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 7), spacing: 6) {
                    ForEach(0..<7, id: \.self) { i in Text(Fmt.WDS[i]).font(.caption.weight(.bold)).foregroundStyle(Q.dim) }
                    ForEach(0..<lead, id: \.self) { i in Color.clear.frame(height: 40).id("l\(i)") }
                    ForEach(1...max(1, dim), id: \.self) { d in
                        let t = Cal.addDays(m0, d - 1)
                        let has = byDay[t] != nil
                        Button { selected = selected == t ? nil : t } label: {
                            Text("\(d)").font(.system(size: 16, weight: .semibold, design: .rounded))
                                .frame(maxWidth: .infinity).frame(height: 40)
                                .foregroundStyle(has ? Q.onAcc : Q.ink)
                                .background(has ? Q.acc : .clear, in: Circle())
                                .overlay(Circle().stroke(t == today ? Q.acc : (t == selected ? Q.ink : .clear), lineWidth: 2))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 14)
                .card()
                HStack(spacing: 8) {
                    StatTile(title: "Træninger", value: "\(mws.count)")
                    StatTile(title: "Tid", value: Fmt.hours(mws.reduce(0) { $0 + store.stats($1).dur }))
                    StatTile(title: "Mængde", value: Fmt.vol(mws.reduce(0) { $0 + store.stats($1).vol }, store.unit))
                }
                if list.isEmpty {
                    Text(selected == nil ? "Ingen træninger i denne måned." : "Ingen træning den dag.").foregroundStyle(Q.mu).frame(maxWidth: .infinity).padding(.top, 12)
                } else {
                    SectionHead(title: selected.map { Fmt.cap(Fmt.day($0)) } ?? "Hele måneden")
                    VStack(spacing: 0) {
                        ForEach(Array(list.enumerated()), id: \.element.id) { i, w in
                            if i > 0 { Divline() }
                            WorkoutRow(w: w)
                        }
                    }
                    .card()
                }
            }
            .padding(16)
        }
        .screenBackground()
        .navigationTitle("Kalender")
        .navigationBarTitleDisplayMode(.inline)
    }
}
