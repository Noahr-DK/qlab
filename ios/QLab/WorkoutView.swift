import SwiftUI
import UIKit

// MARK: - Screens

struct WorkoutScreen: View {
    let id: String
    var body: some View {
        NavigationStack {
            WorkoutContent(id: id, active: true)
                .navigationDestination(for: Route.self) { RouteView(route: $0) }
        }
        .toastOverlay()
    }
}

struct WorkoutContent: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var rest: RestTimer
    @Environment(\.dismiss) private var dismiss
    let id: String
    let active: Bool

    @State private var picker: PickerCtx?
    @State private var showRest = false
    @State private var tool: ToolKind?
    @State private var finishAsk = false
    @State private var finishInfo: (open: Int, fillable: Bool) = (0, false)
    @State private var emptyAsk = false
    @State private var deleteAsk = false

    var body: some View {
        Group {
            if let w = store.w(id) { content(w) }
            else { ContentUnavailableView("Træningen findes ikke længere", systemImage: "trash") }
        }
        .screenBackground()
    }

    private func content(_ w: Workout) -> some View {
        ScrollView {
            LazyVStack(spacing: 12) {
                WorkoutHeader(w: w, active: active)
                WorkoutStrip(w: w, active: active)
                ForEach(blocks(w.items)) { b in blockView(w, b) }
                Button { picker = PickerCtx(host: .w(w.id), replace: nil) } label: {
                    Label("Tilføj øvelse", systemImage: "plus").font(.system(size: 18, weight: .bold, design: .rounded))
                        .foregroundStyle(Q.acc).frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 18)
                }
                .buttonStyle(.plain)
                .card(18)
                if !active {
                    let p = store.prs(w)
                    if !p.isEmpty { PRCard(prs: p) }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle(Fmt.cap(Fmt.day(w.start)))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { toolbar(w) }
        .safeAreaInset(edge: .bottom) { bottom(w) }
        .sheet(item: $picker) { ExercisePicker(ctx: $0) }
        .sheet(isPresented: $showRest) { RestSheet().presentationDetents([.medium, .large]) }
        .sheet(item: $tool) { ToolSheet(kind: $0) }
        .alert("Manglende vægt eller gentagelser", isPresented: $finishAsk) {
            if finishInfo.fillable { Button("Ja, udfyld automatisk") { finish(.fill) } }
            Button("Afslut alligevel") { finish(.drop) }
            Button("Fortsæt træning", role: .cancel) {}
        } message: {
            Text(finishInfo.fillable
                 ? "\(finishInfo.open) sæt er ikke udfyldt. Skal Q Lab udfylde dem automatisk med målvægten og gentagelserne?"
                 : "\(finishInfo.open) sæt er ikke udfyldt, og der er ingen mål at udfylde dem med. Afslutter du alligevel, gemmes kun de sæt, du har udfyldt.")
        }
        .alert("Intet logget", isPresented: $emptyAsk) {
            Button("Slet træningen", role: .destructive) { store.discardActive() }
            Button("Fortsæt træning", role: .cancel) {}
        } message: { Text("Der er ikke logget nogen sæt. Vil du slette træningen?") }
        .confirmationDialog(active ? "Kassér træningen?" : "Slet træningen?", isPresented: $deleteAsk, titleVisibility: .visible) {
            Button(active ? "Kassér" : "Slet", role: .destructive) {
                if active { store.discardActive() } else { store.deleteWorkout(w.id); dismiss() }
            }
        } message: { Text("Alle sæt i træningen forsvinder.") }
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Færdig") { hideKeyboard() }.fontWeight(.bold)
            }
        }
    }

    @ViewBuilder private func blockView(_ w: Workout, _ b: Block) -> some View {
        if let l = b.label {
            VStack(alignment: .leading, spacing: 8) {
                Label("Supersæt \(l)", systemImage: "link").font(.footnote.weight(.bold)).foregroundStyle(Q.acc2).padding(.horizontal, 8).padding(.top, 10)
                ForEach(Array(b.idx.enumerated()), id: \.element) { j, i in
                    ExerciseCard(host: .w(w.id), item: w.items[i], index: i, count: w.items.count, label: "\(l)\(j + 1)", workout: w)
                }
            }
            .padding(.horizontal, 6).padding(.bottom, 6)
            .background(LinearGradient(colors: [Q.acc.opacity(0.16), Q.acc.opacity(0.05)], startPoint: .top, endPoint: .bottom),
                        in: RoundedRectangle(cornerRadius: 28, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).stroke(Q.acc.opacity(0.3)))
        } else if let i = b.idx.first {
            ExerciseCard(host: .w(w.id), item: w.items[i], index: i, count: w.items.count, label: nil, workout: w)
        }
    }

    @ToolbarContentBuilder private func toolbar(_ w: Workout) -> some ToolbarContent {
        if active {
            ToolbarItem(placement: .topBarLeading) {
                Button { store.showWorkout = false } label: { Image(systemName: "chevron.down").fontWeight(.bold) }
                    .accessibilityLabel("Minimér")
            }
        }
        ToolbarItemGroup(placement: .topBarTrailing) {
            Button { showRest = true } label: { Image(systemName: "timer") }.accessibilityLabel("Pausetimer")
            Menu {
                Button { _ = store.saveAsRoutine(w.id) } label: { Label("Gem som rutine", systemImage: "square.stack.3d.up") }
                if !active {
                    Button { store.startWorkout(routine: nil, from: w) } label: { Label("Gentag træningen", systemImage: "arrow.clockwise") }
                        .disabled(store.activeWorkout != nil)
                }
                Button { UIPasteboard.general.string = store.workoutText(w); store.say("Kopieret") } label: { Label("Kopiér som tekst", systemImage: "doc.on.doc") }
                Button { tool = .plates(0) } label: { Label("Pladeberegner", systemImage: "circle.circle") }
                Button { tool = .oneRM } label: { Label("1RM-beregner", systemImage: "function") }
                Divider()
                Button(role: .destructive) { deleteAsk = true } label: { Label(active ? "Kassér træningen" : "Slet træningen", systemImage: "trash") }
            } label: { Image(systemName: "ellipsis.circle") }
        }
    }

    @ViewBuilder private func bottom(_ w: Workout) -> some View {
        VStack(spacing: 8) {
            RestBar()
            if active {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Varighed").font(.caption).foregroundStyle(Q.mu)
                        Text(timerInterval: dateOf(w.start)...Date.distantFuture, countsDown: false)
                            .font(Q.num(22, .heavy))
                    }
                    Spacer()
                    Button { askFinish(w) } label: { Label("Afslut", systemImage: "checkmark").padding(.horizontal, 10) }
                        .buttonStyle(PrimaryButton()).frame(width: 150)
                }
                .padding(.leading, 22).padding(.trailing, 8)
                .frame(height: 68)
                .background(.ultraThinMaterial, in: Capsule())
                .overlay(Capsule().stroke(Color.white.opacity(0.08)))
            }
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 4)
    }

    private func askFinish(_ w: Workout) {
        hideKeyboard()
        let info = store.openSets(w)
        if info.open > 0 { finishInfo = info; finishAsk = true } else { finish(.drop) }
    }

    private func finish(_ mode: Store.FinishMode) {
        if store.finish(id, mode) {
            store.showWorkout = false
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { store.summaryId = id }
        } else {
            emptyAsk = true
        }
    }
}

// MARK: - Header and strip

struct WorkoutHeader: View {
    @EnvironmentObject var store: Store
    let w: Workout
    let active: Bool
    var body: some View {
        VStack(spacing: 0) {
            TextField("Navn", text: Binding(get: { w.name }, set: { v in edit { $0.name = v } }))
                .font(Q.title(26))
                .padding(.vertical, 12)
            Divline()
            DatePicker("Starttidspunkt", selection: Binding(get: { dateOf(w.start) }, set: { d in setStart(msOf(d)) }),
                       displayedComponents: [.date, .hourAndMinute])
                .frame(minHeight: 52)
            if !active, let end = w.end {
                Divline()
                DatePicker("Sluttidspunkt", selection: Binding(get: { dateOf(end) }, set: { d in let t = msOf(d); if t > w.start { edit { $0.end = t } } }),
                           in: dateOf(w.start + 60000)..., displayedComponents: [.date, .hourAndMinute])
                    .frame(minHeight: 52)
            }
            Divline()
            HStack {
                Text("Kropsvægt")
                Spacer()
                NumField(label: nil, value: w.bw, placeholder: store.unit, kind: .decimal, size: 17, alignTrailing: true) { v in edit { $0.bw = v } }
                    .frame(width: 110)
            }
            .frame(minHeight: 52)
            Divline()
            TextField("Noter til træningen", text: Binding(get: { w.note }, set: { v in edit { $0.note = v } }), axis: .vertical)
                .lineLimit(1...6)
                .padding(.vertical, 14)
        }
        .card(18)
    }
    private func edit(_ f: (inout Workout) -> Void) { guard var x = store.w(w.id) else { return }; f(&x); store.saveW(x) }
    private func setStart(_ t: Double) {
        edit { x in
            if let e = x.end, t >= e { let d = e - x.start; x.start = t; x.end = t + d } else { x.start = t }
        }
    }
}

struct WorkoutStrip: View {
    @EnvironmentObject var store: Store
    let w: Workout
    let active: Bool
    var body: some View {
        let st = store.stats(w)
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Varighed").font(.footnote).foregroundStyle(Q.mu)
                if active {
                    Text(timerInterval: dateOf(w.start)...Date.distantFuture, countsDown: false).font(Q.num(20, .heavy))
                } else {
                    Text(Fmt.dur(st.dur)).font(Q.num(20, .heavy)).lineLimit(1).minimumScaleFactor(0.6)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading).padding(14)
            .background(Q.s1, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            StatTile(title: "Sæt", value: "\(st.sets)")
            StatTile(title: "Mængde", value: Fmt.vol(st.vol, store.unit))
        }
    }
}

// MARK: - Exercise card (workouts and routines)

struct ExerciseCard: View {
    @EnvironmentObject var store: Store
    let host: Host
    let item: WItem
    let index: Int
    let count: Int
    let label: String?
    let workout: Workout?

    @State private var replace: PickerCtx?
    @State private var tool: ToolKind?
    @State private var editEx: ExEditCtx?
    @State private var noteAsk = false
    @State private var noteText = ""

    var body: some View {
        let e = store.ex(item.exId)
        let prev = previous()
        let labels = setLabels()
        VStack(alignment: .leading, spacing: 0) {
            header(e, prev)
            if !e.note.isEmpty { noteRow(e.note, icon: "info.circle") }
            if !item.note.isEmpty { noteRow(item.note, icon: "note.text") }
            if let sug = suggestion(e, prev) {
                Button { store.applySuggestion(host.id, item.id, sug) } label: {
                    Label("Du ramte dine reps sidst – prøv \(Fmt.input(sug)) \(store.unit)", systemImage: "arrow.up")
                        .font(.subheadline.weight(.bold)).foregroundStyle(Q.acc2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 14).padding(.vertical, 10)
                        .background(Q.acc.opacity(0.15), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 14).padding(.bottom, 8)
            }
            ForEach(Array(item.sets.enumerated()), id: \.element.id) { j, s in
                Divline()
                SetRow(host: host, itemId: item.id, set: s, label: j < labels.count ? labels[j] : "\(j + 1)", type: e.type,
                       prev: prev.flatMap { j < $0.sets.count ? $0.sets[j] : nil })
            }
            Divline()
            footer
        }
        .background(Q.s1, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Color.white.opacity(0.04)))
        .sheet(item: $replace) { ExercisePicker(ctx: $0) }
        .sheet(item: $tool) { ToolSheet(kind: $0) }
        .sheet(item: $editEx) { ExerciseEditor(exId: $0.exId) }
        .alert("Note", isPresented: $noteAsk) {
            TextField(host.isWorkout ? "Note til i dag" : "Note i rutinen", text: $noteText)
            Button("Gem") { store.editItem(host, item.id) { $0.note = noteText.trimmingCharacters(in: .whitespacesAndNewlines) } }
            Button("Annullér", role: .cancel) {}
        }
    }

    private func previous() -> Sess? {
        if let w = workout { return store.lastSess(item.exId, before: w.start + 1, skip: w.id) }
        return store.lastSess(item.exId)
    }

    private func setLabels() -> [String] {
        var n = 0
        return item.sets.map { s in
            switch s.type {
            case .w: return "W"
            case .d: return "D"
            default: n += 1; return "\(n)"
            }
        }
    }

    private func suggestion(_ e: Exercise, _ prev: Sess?) -> Double? {
        guard let w = workout, w.id == store.db.active, e.type == .wr, let prev else { return nil }
        let targets = item.sets.filter { $0.type != .w && ($0.tr ?? 0) > 0 }
        let pw = prev.sets.filter(isWork)
        guard !targets.isEmpty, !pw.isEmpty else { return nil }
        for (j, s) in pw.enumerated() where (s.r ?? 0) < (targets[min(j, targets.count - 1)].tr ?? 0) { return nil }
        let mw = pw.map { $0.w ?? 0 }.max() ?? 0
        guard mw > 0 else { return nil }
        let nw = ((mw + store.db.settings.inc) * 100).rounded() / 100
        if item.sets.contains(where: { $0.type != .w && (($0.w ?? $0.pw) ?? 0) >= nw }) { return nil }
        return nw
    }

    private func header(_ e: Exercise, _ prev: Sess?) -> some View {
        let isPR = workout.map { w in w.end != nil && store.prs(w).contains { $0.ex == item.exId } } ?? false
        let last = prev.map { $0.sets.filter(isWork) } ?? []
        return HStack(alignment: .top, spacing: 6) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    if let label {
                        Text(label).font(.caption.weight(.heavy)).foregroundStyle(Q.onAcc)
                            .padding(.horizontal, 7).frame(minWidth: 30, minHeight: 22)
                            .background(Q.acc, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                    }
                    Text(e.name).font(.system(size: 19, weight: .bold, design: .rounded))
                    if isPR { Image(systemName: "star.fill").foregroundStyle(Q.gold).font(.subheadline) }
                }
                Text(store.cat(e.cat).name + (last.isEmpty ? "" : " · \(host.isWorkout ? "Sidst" : "Senest"): " + setsText(last, e.type, max: 4)))
                    .font(.footnote).foregroundStyle(Q.mu).lineLimit(2)
            }
            Spacer(minLength: 4)
            menu(e)
        }
        .padding(.leading, 18).padding(.trailing, 6).padding(.top, 16).padding(.bottom, 10)
    }

    private func menu(_ e: Exercise) -> some View {
        let its = store.items(host)
        let ss = isSS(its, index)
        return Menu {
            Button { noteText = item.note; noteAsk = true } label: { Label(host.isWorkout ? "Note til i dag" : "Note i rutinen", systemImage: "note.text") }
            if ss || index < count - 1 {
                Button { store.toggleSuperset(host, item.id) } label: {
                    Label(ss ? "Fjern fra supersæt" : "Lav supersæt med næste øvelse", systemImage: ss ? "link.badge.plus" : "link")
                }
            }
            if index > 0 { Button { store.moveItem(host, item.id, -1) } label: { Label("Flyt op", systemImage: "arrow.up") } }
            if index < count - 1 { Button { store.moveItem(host, item.id, 1) } label: { Label("Flyt ned", systemImage: "arrow.down") } }
            Button { replace = PickerCtx(host: host, replace: item.id) } label: { Label("Erstat øvelse", systemImage: "arrow.triangle.2.circlepath") }
            if e.type == .wr { Button { tool = .warmup(host, item.id, workWeight()) } label: { Label("Lav opvarmningssæt", systemImage: "flame") } }
            if e.eq == "bb" { Button { tool = .plates(workWeight()) } label: { Label("Pladeberegner", systemImage: "circle.circle") } }
            Button { editEx = ExEditCtx(exId: item.exId) } label: { Label("Rediger øvelsen", systemImage: "pencil") }
            Divider()
            Button(role: .destructive) { store.removeItem(host, item.id) } label: {
                Label(host.isWorkout ? "Fjern fra træningen" : "Fjern fra rutinen", systemImage: "trash")
            }
        } label: {
            Image(systemName: "ellipsis").font(.body.weight(.bold)).foregroundStyle(Q.mu).frame(width: 44, height: 44)
        }
    }

    private func workWeight() -> Double {
        item.sets.filter(isWork).map { ($0.w ?? $0.pw) ?? 0 }.max() ?? 0
    }

    private func noteRow(_ t: String, icon: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: icon).foregroundStyle(Q.acc2).font(.footnote)
            Text(t).font(.subheadline).foregroundStyle(Q.ink.opacity(0.9))
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .background(Q.s2, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .padding(.horizontal, 16).padding(.bottom, 8)
    }

    private var footer: some View {
        HStack(spacing: 2) {
            Button { store.addSet(host, item.id) } label: {
                Label("Tilføj sæt", systemImage: "plus.circle").font(.system(size: 17, weight: .semibold, design: .rounded)).foregroundStyle(Q.acc)
                    .frame(minHeight: 44)
            }
            .buttonStyle(.plain)
            Spacer()
            NavigationLink(value: Route.exercise(item.exId, "hist")) { footIcon("clock.arrow.circlepath") }
            NavigationLink(value: Route.exercise(item.exId, "chart")) { footIcon("chart.bar.fill") }
            NavigationLink(value: Route.exercise(item.exId, "pr")) { footIcon("star.fill") }
        }
        .padding(.leading, 16).padding(.trailing, 6).padding(.vertical, 4)
    }
    private func footIcon(_ s: String) -> some View {
        Image(systemName: s).foregroundStyle(Q.acc).frame(width: 44, height: 44)
    }
}

struct ExEditCtx: Identifiable { let id = UUID(); let exId: String? }

// MARK: - Set row

struct SetRow: View {
    @EnvironmentObject var store: Store
    let host: Host
    let itemId: String
    let set: WSet
    let label: String
    let type: ExType
    let prev: WSet?

    var body: some View {
        HStack(spacing: 8) {
            badge.frame(width: 40)
            fields
            if host.isWorkout { noteField.frame(maxWidth: .infinity) }
            setMenu
        }
        .padding(.leading, 14).padding(.trailing, 2).padding(.vertical, 8)
    }

    private var badge: some View {
        let done = set.done
        let stroke: Color = set.type == .f ? Q.red : set.type == .d ? Color(hex: 0xB66A4A) : (set.type == .w ? Q.acc2 : Q.dim)
        let circle = ZStack {
            Circle().fill(done ? Q.acc : Color.clear)
            Circle().strokeBorder(done ? Q.acc : stroke, style: StrokeStyle(lineWidth: 2, dash: set.type == .w && !done ? [4, 3] : []))
            Text(label).font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundStyle(done ? Q.onAcc : (set.type == .w ? Q.acc2 : Q.ink))
        }
        .frame(width: 38, height: 38)
        return Group {
            if host.isWorkout {
                Button { store.toggleSet(host.id, itemId, set.id) } label: { circle }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Sæt \(label)\(done ? ", udført" : "")")
            } else {
                Menu { typePicker } label: { circle }
            }
        }
    }

    private func ghost(_ k: SetKey) -> Double? {
        if host.isWorkout {
            switch k { case .w: return set.pw; case .r: return set.pr; case .t: return set.pt; case .d: return set.pd }
        }
        switch k { case .w: return prev?.w; case .r: return prev?.r; case .t: return prev?.t; case .d: return prev?.d }
    }

    private func ph(_ k: SetKey, minutes: Bool = false) -> String {
        guard let g = ghost(k) else { return "–" }
        return Fmt.input(minutes ? (g / 6).rounded() / 10 : g)
    }

    private func write(_ k: SetKey, _ v: Double?) { store.setValue(host, itemId, set.id, k, v) }

    @ViewBuilder private var fields: some View {
        let isW = host.isWorkout
        switch type {
        case .wr:
            NumField(label: "Vægt", value: set.w, placeholder: ph(.w), kind: .decimal) { write(.w, $0) }
            NumField(label: isW ? "Reps" : "Mål-reps", value: set.r, placeholder: ph(.r), kind: .int) { write(.r, $0) }
        case .r:
            NumField(label: isW ? "Reps" : "Mål-reps", value: set.r, placeholder: ph(.r), kind: .int) { write(.r, $0) }
            NumField(label: "+ Vægt", value: set.w, placeholder: ph(.w), kind: .decimal) { write(.w, $0) }
        case .t:
            NumField(label: "Sek.", value: set.t, placeholder: ph(.t), kind: .int) { write(.t, $0) }
            NumField(label: "+ Vægt", value: set.w, placeholder: ph(.w), kind: .decimal) { write(.w, $0) }
        case .dt:
            NumField(label: "Km", value: set.d, placeholder: ph(.d), kind: .decimal) { write(.d, $0) }
            NumField(label: "Min.", value: set.t.map { ($0 / 6).rounded() / 10 }, placeholder: ph(.t, minutes: true), kind: .decimal) { v in
                write(.t, v.map { ($0 * 60).rounded() })
            }
        }
    }

    private var noteField: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 4) {
                Text("Noter").font(.caption).foregroundStyle(Q.mu)
                if let r = set.rpe { Text("RPE \(Fmt.input(r))").font(.caption2.weight(.bold)).foregroundStyle(Q.acc2) }
            }
            TextField("", text: Binding(get: { set.note }, set: { v in store.editSet(host, itemId, set.id) { $0.note = v } }))
                .font(.system(size: 16, design: .rounded))
                .frame(minHeight: 28)
        }
    }

    private var typePicker: some View {
        Picker("Type", selection: Binding(get: { set.type }, set: { t in store.editSet(host, itemId, set.id) { $0.type = t } })) {
            ForEach(SetType.allCases) { Text($0.title).tag($0) }
        }
    }

    private var setMenu: some View {
        Menu {
            typePicker
            if host.isWorkout {
                Menu("RPE") {
                    Button("Ingen") { store.editSet(host, itemId, set.id) { $0.rpe = nil } }
                    ForEach([6, 7, 7.5, 8, 8.5, 9, 9.5, 10], id: \.self) { r in
                        Button(Fmt.input(r) + (set.rpe == r ? " ✓" : "")) { store.editSet(host, itemId, set.id) { $0.rpe = r } }
                    }
                }
            }
            Button { store.duplicateSet(host, itemId, set.id) } label: { Label("Duplikér sættet", systemImage: "plus.square.on.square") }
            Button(role: .destructive) { store.deleteSet(host, itemId, set.id) } label: { Label("Slet sættet", systemImage: "trash") }
        } label: {
            Image(systemName: "ellipsis").foregroundStyle(Q.dim).frame(width: 34, height: 44)
        }
    }
}

// MARK: - Number field

enum NumKind { case decimal, int }

struct NumField: View {
    let label: String?
    let value: Double?
    let placeholder: String
    var kind: NumKind = .decimal
    var size: CGFloat = 22
    var alignTrailing = false
    let onChange: (Double?) -> Void

    @State private var text = ""
    @State private var loaded = false

    var body: some View {
        VStack(alignment: alignTrailing ? .trailing : .leading, spacing: 0) {
            if let label { Text(label).font(.caption).foregroundStyle(Q.mu) }
            TextField("", text: $text, prompt: Text(placeholder).foregroundColor(Q.ghost))
                .keyboardType(kind == .int ? .numberPad : .decimalPad)
                .font(Q.num(size))
                .multilineTextAlignment(alignTrailing ? .trailing : .leading)
                .onChange(of: text) { _, t in
                    let v = Fmt.parse(t)
                    if v != value { onChange(v) }
                }
        }
        .frame(maxWidth: .infinity, alignment: alignTrailing ? .trailing : .leading)
        .onAppear { if !loaded { text = Fmt.input(value); loaded = true } }
        .onChange(of: value) { _, v in if Fmt.parse(text) != v { text = Fmt.input(v) } }
    }
}

// MARK: - Rest timer UI

struct RestBar: View {
    @EnvironmentObject var rest: RestTimer
    var body: some View {
        if rest.running, let s = rest.start, let e = rest.end, s < e {
            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    Image(systemName: "timer").foregroundStyle(Q.acc)
                    Text(timerInterval: s...e, countsDown: true).font(Q.num(26, .heavy))
                    Spacer()
                    Button("−15") { rest.add(-15) }.buttonStyle(RestBtn())
                    Button("+15") { rest.add(15) }.buttonStyle(RestBtn())
                    Button { rest.stop() } label: { Image(systemName: "xmark") }.buttonStyle(RestBtn())
                }
                .padding(.leading, 18).padding(.trailing, 7)
                .frame(height: 58)
                ProgressView(timerInterval: s...e, countsDown: true) { EmptyView() } currentValueLabel: { EmptyView() }
                    .tint(Q.acc)
                    .padding(.horizontal, 22).padding(.bottom, 6).padding(.top, -6)
            }
            .background(Q.s2, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).stroke(Q.acc.opacity(0.45)))
            .shadow(color: .black.opacity(0.35), radius: 12, y: 4)
        } else if rest.flash {
            Label("Pausen er slut – næste sæt!", systemImage: "bell.fill")
                .font(.system(size: 17, weight: .heavy, design: .rounded))
                .foregroundStyle(Q.onAcc)
                .frame(maxWidth: .infinity, minHeight: 56)
                .background(Q.acc, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
                .transition(.scale.combined(with: .opacity))
        }
    }
}

struct RestBtn: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .bold, design: .rounded))
            .frame(minWidth: 50, minHeight: 44)
            .background(Color.white.opacity(configuration.isPressed ? 0.16 : 0.08), in: Capsule())
    }
}

struct RestSheet: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var rest: RestTimer
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            Form {
                Section("Start en pause") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 4), spacing: 10) {
                        ForEach([30, 60, 90, 120, 150, 180, 240, 300], id: \.self) { s in
                            Button { store.startRest(Double(s)); dismiss() } label: {
                                Text(Fmt.sec(Double(s))).font(Q.num(18, .bold)).frame(maxWidth: .infinity, minHeight: 48)
                                    .background(Q.s2, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 6)
                }
                Section {
                    Toggle("Start automatisk, når du afkrydser et sæt", isOn: $store.db.settings.autoRest)
                    Stepper(value: $store.db.settings.rest, in: 15...900, step: 15) {
                        HStack { Text("Standardpause"); Spacer(); Text(Fmt.sec(store.db.settings.rest)).foregroundStyle(Q.mu).monospacedDigit() }
                    }
                    Toggle("Besked når pausen er slut", isOn: $store.db.settings.restNotify)
                    Toggle("Med lyd", isOn: $store.db.settings.sound)
                } footer: { Text("Hver øvelse kan have sin egen pausetid – sæt den under “Rediger øvelsen”.") }
                if rest.running {
                    Section { Button("Stop timeren", role: .destructive) { rest.stop(); dismiss() } }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Q.bg)
            .navigationTitle("Pausetimer")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Færdig") { dismiss() } } }
        }
    }
}

// MARK: - Summary

struct PRCard: View {
    @EnvironmentObject var store: Store
    let prs: [PR]
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionHead(title: "Nye rekorder", trailing: "\(prs.count)").padding(.bottom, 8)
            VStack(spacing: 0) {
                ForEach(Array(prs.enumerated()), id: \.element.id) { i, p in
                    if i > 0 { Divline() }
                    NavigationLink(value: Route.exercise(p.ex, "pr")) {
                        HStack(spacing: 12) {
                            Image(systemName: "star.fill").foregroundStyle(Q.gold)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(store.ex(p.ex).name).font(.body.weight(.semibold)).foregroundStyle(Q.ink)
                                Text(p.kind).font(.footnote).foregroundStyle(Q.mu)
                            }
                            Spacer()
                            Text(p.value).foregroundStyle(Q.mu).monospacedDigit()
                        }
                        .frame(minHeight: 56)
                    }
                    .buttonStyle(.plain)
                }
            }
            .card()
        }
    }
}

struct SummaryView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    let id: String
    var body: some View {
        NavigationStack {
            ScrollView {
                if let w = store.w(id) {
                    let st = store.stats(w)
                    let wk = store.thisWeek.count
                    let g = store.db.settings.goal
                    VStack(spacing: 14) {
                        ZStack {
                            Circle().fill(LinearGradient(colors: [Q.acc2, Color(hex: 0xE5550A)], startPoint: .topLeading, endPoint: .bottomTrailing))
                            Image(systemName: "checkmark").font(.system(size: 52, weight: .heavy)).foregroundStyle(Q.onAcc)
                        }
                        .frame(width: 120, height: 120)
                        .padding(.top, 10)
                        Text("Godt gået!").font(Q.title(36))
                        Text("\(w.name) · \(Fmt.day(w.start))").foregroundStyle(Q.mu)
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible())], spacing: 10) {
                            StatTile(title: "Varighed", value: Fmt.dur(st.dur))
                            StatTile(title: "Mængde", value: Fmt.vol(st.vol, store.unit))
                            StatTile(title: "Sæt", value: "\(st.sets)")
                            StatTile(title: "Gentagelser", value: Fmt.n(st.reps, 0))
                        }
                        let p = store.prs(w)
                        if !p.isEmpty { PRCard(prs: p) }
                        HStack(spacing: 16) {
                            Ring(progress: Double(wk) / Double(max(1, g)), label: "\(wk)/\(g)")
                            VStack(alignment: .leading) {
                                Text("Denne uge").font(.headline)
                                Text(wk >= g ? "Ugemålet er nået" : "\(g - wk) til ugemålet").foregroundStyle(Q.mu)
                            }
                            Spacer()
                        }
                        .padding(.vertical, 16)
                        .card()
                        Button("Færdig") { dismiss() }.buttonStyle(PrimaryButton()).padding(.top, 6)
                    }
                    .padding(16)
                }
            }
            .screenBackground()
            .navigationDestination(for: Route.self) { RouteView(route: $0) }
        }
    }
}

// MARK: - Tools

enum ToolKind: Identifiable {
    case warmup(Host, String, Double)
    case plates(Double)
    case oneRM
    var id: String {
        switch self {
        case .warmup(_, let i, _): return "w" + i
        case .plates: return "p"
        case .oneRM: return "1"
        }
    }
}

struct ToolSheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    let kind: ToolKind
    @State private var a = ""
    @State private var b = ""

    var body: some View {
        NavigationStack {
            Form { content }
                .scrollContentBackground(.hidden)
                .background(Q.bg)
                .navigationTitle(title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Færdig") { dismiss() } } }
                .onAppear {
                    switch kind {
                    case .warmup(_, _, let w): a = w > 0 ? Fmt.input(w) : ""
                    case .plates(let w): a = w > 0 ? Fmt.input(w) : ""
                    case .oneRM: break
                    }
                }
        }
        .presentationDetents([.medium, .large])
    }

    private var title: String {
        switch kind { case .warmup: return "Opvarmning"; case .plates: return "Pladeberegner"; case .oneRM: return "1RM-beregner" }
    }

    @ViewBuilder private var content: some View {
        let s = store.db.settings
        switch kind {
        case .oneRM:
            Section {
                HStack { Text("Vægt (\(s.unit))"); TextField("80", text: $a).keyboardType(.decimalPad).multilineTextAlignment(.trailing) }
                HStack { Text("Reps"); TextField("6", text: $b).keyboardType(.numberPad).multilineTextAlignment(.trailing) }
            }
            if let w = Fmt.parse(a), let r = Fmt.parse(b), w > 0, r > 0 {
                let m = e1rm(w, r)
                Section {
                    VStack(alignment: .leading) {
                        Text("\(Fmt.n(m, 1)) \(s.unit)").font(Q.title(40)).foregroundStyle(Q.acc)
                        Text("Anslået 1RM (Epley-formlen)").foregroundStyle(Q.mu)
                    }
                }
                Section("Procent af 1RM") {
                    ForEach([100, 95, 90, 85, 80, 75, 70, 65, 60, 50], id: \.self) { p in
                        HStack {
                            Text("\(p) %").frame(width: 60, alignment: .leading)
                            Text("\(Fmt.n(((m * Double(p) / 100) / 1.25).rounded() * 1.25, 2)) \(s.unit)").bold()
                            Spacer()
                            Text("≈ \(p == 100 ? 1 : max(1, Int((30 * (100 / Double(p) - 1)).rounded()))) reps").foregroundStyle(Q.mu)
                        }
                        .monospacedDigit()
                    }
                }
            }
        case .plates:
            Section {
                HStack { Text("Samlet vægt (\(s.unit))"); TextField("100", text: $a).keyboardType(.decimalPad).multilineTextAlignment(.trailing) }
            } footer: { Text("Stang: \(Fmt.input(s.bar)) \(s.unit). Stang og plader ændrer du under Indstillinger.") }
            if let t = Fmt.parse(a), t > 0 {
                Section {
                    if t < s.bar { Text("Vægten er lavere end stangen.").foregroundStyle(Q.mu) }
                    else {
                        let res = plateBreakdown(target: t, bar: s.bar, plates: s.plates)
                        PlateBar(plates: res.plates).frame(height: 150)
                        Text("Pr. side: " + (res.plates.isEmpty ? "ingen plader – bare stangen" : res.plates.map { Fmt.input($0) }.joined(separator: " + ")))
                            .font(.headline)
                        if res.rest > 0 { Text("\(Fmt.input(res.rest * 2)) \(s.unit) kan ikke lægges på med dine plader.").foregroundStyle(Q.mu) }
                    }
                }
            }
        case .warmup(let host, let iid, _):
            Section {
                HStack { Text("Arbejdsvægt (\(s.unit))"); TextField("80", text: $a).keyboardType(.decimalPad).multilineTextAlignment(.trailing) }
            }
            if let w = Fmt.parse(a), w > 0 {
                let sets = warmupSets(work: w, bar: s.bar, inc: s.inc)
                Section {
                    if sets.isEmpty { Text("Vægten er så let, at du ikke behøver opvarmningssæt.").foregroundStyle(Q.mu) }
                    ForEach(Array(sets.enumerated()), id: \.offset) { i, x in
                        HStack { Text("W\(i + 1)").foregroundStyle(Q.acc2).bold(); Spacer(); Text("\(Fmt.input(x.0)) \(s.unit) × \(Fmt.input(x.1))").monospacedDigit() }
                    }
                }
                if !sets.isEmpty {
                    Section {
                        Button { store.addWarmups(host, iid, sets); dismiss() } label: { Label("Tilføj som opvarmningssæt", systemImage: "flame.fill") }
                    }
                }
            }
        }
    }
}

struct PlateBar: View {
    let plates: [Double]
    private func color(_ p: Double) -> Color {
        switch p {
        case 25: return Q.red
        case 20: return Q.acc
        case 15: return Q.acc2
        case 10: return Color(hex: 0xF5C451)
        case 5: return Color(hex: 0xE8DCCB)
        default: return Color(hex: 0xBFB3A6)
        }
    }
    var body: some View {
        HStack(spacing: 3) {
            Spacer()
            RoundedRectangle(cornerRadius: 3).fill(Color(hex: 0x8A8178)).frame(width: 70, height: 12)
            ForEach(Array(plates.enumerated()), id: \.offset) { _, p in
                RoundedRectangle(cornerRadius: 5).fill(color(p))
                    .frame(width: 22, height: min(140, 40 + p * 3.6))
                    .overlay(Text(Fmt.input(p)).font(.system(size: 10, weight: .heavy)).foregroundStyle(Q.onAcc).rotationEffect(.degrees(-90)).fixedSize())
            }
            RoundedRectangle(cornerRadius: 2).fill(Color(hex: 0x8A8178)).frame(width: 10, height: 30)
            Spacer()
        }
    }
}
