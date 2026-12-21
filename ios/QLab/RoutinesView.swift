import SwiftUI

struct RoutinesView: View {
    @EnvironmentObject var store: Store
    @State private var path: Route?

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                if !store.db.splits.isEmpty {
                    SectionHead(title: "Splits", trailing: "Skiftes automatisk")
                    ForEach(store.db.splits) { s in splitCard(s) }
                    SectionHead(title: "Alle rutiner", trailing: "\(store.db.routines.count)")
                }
                if store.db.routines.isEmpty {
                    VStack(spacing: 12) {
                        Text("Ingen rutiner endnu").font(Q.title(20))
                        Text("En rutine er en fast træningsdag, fx Push, Pull eller Legs. Saml dem i et split, så ved Q Lab, hvad du skal træne næste gang.")
                            .font(.subheadline).foregroundStyle(Q.mu).multilineTextAlignment(.center)
                        Button { newRoutine() } label: { Label("Ny rutine", systemImage: "plus") }.buttonStyle(PrimaryButton())
                    }
                    .padding(.vertical, 24)
                    .card()
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(store.db.routines.enumerated()), id: \.element.id) { i, r in
                            if i > 0 { Divline() }
                            NavigationLink(value: Route.routine(r.id)) {
                                RowLabel(title: r.name, subtitle: subtitle(r))
                            }
                            .buttonStyle(.plain)
                            .contextMenu {
                                Button { store.startWorkout(routine: r.id) } label: { Label("Start træning", systemImage: "play.fill") }
                                    .disabled(store.activeWorkout != nil || r.items.isEmpty)
                                Button { _ = store.duplicateRoutine(r.id) } label: { Label("Duplikér", systemImage: "plus.square.on.square") }
                                Button(role: .destructive) { store.deleteRoutine(r.id) } label: { Label("Slet", systemImage: "trash") }
                            }
                        }
                    }
                    .card()
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .screenBackground()
        .navigationTitle("Rutiner")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button { newRoutine() } label: { Label("Ny rutine", systemImage: "square.stack.3d.up") }
                    Button { newSplit() } label: { Label("Nyt split", systemImage: "arrow.triangle.2.circlepath") }
                } label: { Image(systemName: "plus.circle.fill").font(.title3) }
            }
        }
        .navigationDestination(item: $path) { RouteView(route: $0) }
    }

    private func subtitle(_ r: Routine) -> String {
        let last = store.done.first { $0.rid == r.id }
        return "\(r.items.count) øvelser" + (last.map { " · sidst " + Fmt.ago($0.start) } ?? "")
    }

    private func splitCard(_ s: Split) -> some View {
        VStack(spacing: 0) {
            NavigationLink(value: Route.split(s.id)) {
                RowLabel(title: s.name, subtitle: s.ids.compactMap { store.r($0)?.name }.joined(separator: " → ").ifEmpty("Ingen rutiner endnu"))
            }
            .buttonStyle(.plain)
            if let nx = store.splitNext(s) {
                Divline()
                HStack {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Næste").font(.footnote).foregroundStyle(Q.mu)
                        Text(nx.name).font(.headline)
                    }
                    Spacer()
                    Button { start(nx.id) } label: { Label("Start", systemImage: "play.fill") }
                        .buttonStyle(PrimaryButton()).frame(width: 110)
                }
                .padding(.vertical, 10)
            }
        }
        .card()
    }

    private func start(_ rid: String) {
        if store.activeWorkout != nil { store.showWorkout = true } else { store.startWorkout(routine: rid) }
    }
    private func newRoutine() { path = .routine(store.newRoutine()) }
    private func newSplit() { path = .split(store.newSplit()) }
}

extension String {
    func ifEmpty(_ s: String) -> String { isEmpty ? s : self }
}

struct RoutineEditor: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    let id: String
    @State private var picker: PickerCtx?
    @State private var deleteAsk = false
    @State private var splitPick = false

    var body: some View {
        Group {
            if let r = store.r(id) { content(r) }
            else { ContentUnavailableView("Rutinen findes ikke længere", systemImage: "trash") }
        }
        .screenBackground()
    }

    private func content(_ r: Routine) -> some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                TextField("Navn", text: Binding(get: { r.name }, set: { v in edit { $0.name = v } }))
                    .font(Q.title(32))
                    .padding(.top, 4)
                Button { start() } label: { Label("Start træning", systemImage: "play.fill") }
                    .buttonStyle(PrimaryButton())
                    .disabled(r.items.isEmpty)
                    .opacity(r.items.isEmpty ? 0.45 : 1)
                VStack(spacing: 0) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Vægt og gentagelser")
                            Text(r.prefill == "routine" ? "Bruger tallene i rutinen" : "Bruger det, du løftede sidst").font(.footnote).foregroundStyle(Q.mu)
                        }
                        Spacer()
                        Picker("", selection: Binding(get: { r.prefill }, set: { v in edit { $0.prefill = v } })) {
                            Text("Senest").tag("last"); Text("Rutine").tag("routine")
                        }
                        .pickerStyle(.segmented)
                        .frame(width: 170)
                    }
                    .frame(minHeight: 60)
                    Divline()
                    TextField("Noter til rutinen", text: Binding(get: { r.note }, set: { v in edit { $0.note = v } }), axis: .vertical)
                        .lineLimit(1...5)
                        .padding(.vertical, 14)
                    if let last = store.done.first(where: { $0.rid == r.id }) {
                        Divline()
                        HStack { Text("Sidst trænet").foregroundStyle(Q.mu); Spacer(); Text(Fmt.ago(last.start)).foregroundStyle(Q.mu) }.frame(minHeight: 48)
                    }
                }
                .card(18)
                if !r.items.isEmpty {
                    Text("Tomme felter bliver udfyldt med det, du løftede sidst. Skriv mål-reps, så foreslår Q Lab mere vægt, når du rammer dem. Supersæt laver du under ⋯ på en øvelse eller ved at vælge flere øvelser på én gang.")
                        .font(.footnote).foregroundStyle(Q.mu).padding(.horizontal, 4)
                }
                ForEach(blocks(r.items)) { b in blockView(r, b) }
                Button { picker = PickerCtx(host: .r(r.id), replace: nil) } label: {
                    Label("Tilføj øvelse", systemImage: "plus").font(.system(size: 18, weight: .bold, design: .rounded))
                        .foregroundStyle(Q.acc).frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 18)
                }
                .buttonStyle(.plain)
                .card(18)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .scrollDismissesKeyboard(.interactively)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button { if let n = store.duplicateRoutine(r.id) { _ = n } } label: { Label("Duplikér rutinen", systemImage: "plus.square.on.square") }
                    Button { splitPick = true } label: { Label("Føj til et split", systemImage: "arrow.triangle.2.circlepath") }
                    Divider()
                    Button(role: .destructive) { deleteAsk = true } label: { Label("Slet rutinen", systemImage: "trash") }
                } label: { Image(systemName: "ellipsis.circle") }
            }
            ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("Færdig") { hideKeyboard() }.fontWeight(.bold) }
        }
        .sheet(item: $picker) { ExercisePicker(ctx: $0) }
        .confirmationDialog("Slet rutinen?", isPresented: $deleteAsk, titleVisibility: .visible) {
            Button("Slet", role: .destructive) { store.deleteRoutine(r.id); dismiss() }
        } message: { Text("Dine gamle træninger bliver liggende.") }
        .confirmationDialog("Føj til split", isPresented: $splitPick, titleVisibility: .visible) {
            ForEach(store.db.splits) { s in
                Button(s.name) { if var x = store.sp(s.id) { x.ids.append(r.id); store.saveS(x); store.say("Tilføjet til \(s.name)") } }
            }
            Button("Nyt split") { _ = store.newSplit(with: r.id); store.say("Nyt split oprettet under Rutiner") }
        }
    }

    @ViewBuilder private func blockView(_ r: Routine, _ b: Block) -> some View {
        if let l = b.label {
            VStack(alignment: .leading, spacing: 8) {
                Label("Supersæt \(l)", systemImage: "link").font(.footnote.weight(.bold)).foregroundStyle(Q.acc2).padding(.horizontal, 8).padding(.top, 10)
                ForEach(Array(b.idx.enumerated()), id: \.element) { j, i in
                    ExerciseCard(host: .r(r.id), item: r.items[i], index: i, count: r.items.count, label: "\(l)\(j + 1)", workout: nil)
                }
            }
            .padding(.horizontal, 6).padding(.bottom, 6)
            .background(LinearGradient(colors: [Q.acc.opacity(0.16), Q.acc.opacity(0.05)], startPoint: .top, endPoint: .bottom),
                        in: RoundedRectangle(cornerRadius: 28, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).stroke(Q.acc.opacity(0.3)))
        } else if let i = b.idx.first {
            ExerciseCard(host: .r(r.id), item: r.items[i], index: i, count: r.items.count, label: nil, workout: nil)
        }
    }

    private func edit(_ f: (inout Routine) -> Void) { guard var x = store.r(id) else { return }; f(&x); store.saveR(x) }
    private func start() {
        if store.activeWorkout != nil { store.showWorkout = true } else { store.startWorkout(routine: id) }
    }
}

struct SplitEditor: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    let id: String
    @State private var deleteAsk = false

    var body: some View {
        Group {
            if let s = store.sp(id) { content(s) }
            else { ContentUnavailableView("Splittet findes ikke længere", systemImage: "trash") }
        }
        .screenBackground()
    }

    private func content(_ s: Split) -> some View {
        let pos = s.ids.isEmpty ? 0 : s.pos % s.ids.count
        return ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                TextField("Navn", text: Binding(get: { s.name }, set: { v in edit { $0.name = v } })).font(Q.title(32))
                Text("Rutinerne kører i rækkefølge. Når du afslutter en af dem, rykker “Næste” automatisk videre. Tryk på en dag for at gøre den til den næste.")
                    .font(.subheadline).foregroundStyle(Q.mu)
                VStack(spacing: 0) {
                    if s.ids.isEmpty { Text("Tilføj rutiner herunder.").foregroundStyle(Q.mu).frame(maxWidth: .infinity, minHeight: 56) }
                    ForEach(Array(s.ids.enumerated()), id: \.offset) { i, rid in
                        if i > 0 { Divline() }
                        HStack(spacing: 12) {
                            Button { edit { $0.pos = i } } label: {
                                HStack(spacing: 12) {
                                    Text("\(i + 1)").font(.caption.weight(.heavy)).frame(width: 30, height: 24)
                                        .foregroundStyle(i == pos ? Q.onAcc : Q.mu)
                                        .background(i == pos ? Q.acc : Q.s3, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                                    Text(store.r(rid)?.name ?? "Slettet rutine").font(.body.weight(.semibold)).foregroundStyle(Q.ink)
                                    if i == pos { Text("Næste").font(.footnote.weight(.semibold)).foregroundStyle(Q.acc2) }
                                    Spacer()
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            Button { edit { x in if i > 0 { x.ids.swapAt(i, i - 1) } } } label: { Image(systemName: "arrow.up").frame(width: 40, height: 44) }
                                .disabled(i == 0).foregroundStyle(Q.mu)
                            Button { edit { x in x.ids.remove(at: i); if x.pos >= x.ids.count { x.pos = 0 } } } label: { Image(systemName: "xmark").frame(width: 40, height: 44) }
                                .foregroundStyle(Q.mu)
                        }
                        .frame(minHeight: 56)
                    }
                }
                .card()
                Menu {
                    ForEach(store.db.routines) { r in Button(r.name) { edit { $0.ids.append(r.id) } } }
                } label: {
                    Label("Tilføj rutine", systemImage: "plus").font(.system(size: 18, weight: .bold, design: .rounded))
                        .foregroundStyle(Q.acc).frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 18).card(18)
                }
                .disabled(store.db.routines.isEmpty)
                if store.db.routines.isEmpty { Text("Lav en rutine først under Rutiner.").font(.footnote).foregroundStyle(Q.mu) }
                if let nx = store.splitNext(s) {
                    Button { if store.activeWorkout != nil { store.showWorkout = true } else { store.startWorkout(routine: nx.id) } } label: {
                        Label("Start \(nx.name)", systemImage: "play.fill")
                    }
                    .buttonStyle(PrimaryButton())
                }
            }
            .padding(16)
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(role: .destructive) { deleteAsk = true } label: { Image(systemName: "trash") }
            }
        }
        .confirmationDialog("Slet splittet?", isPresented: $deleteAsk, titleVisibility: .visible) {
            Button("Slet", role: .destructive) { store.deleteSplit(id); dismiss() }
        } message: { Text("Rutinerne bliver liggende.") }
    }

    private func edit(_ f: (inout Split) -> Void) { guard var x = store.sp(id) else { return }; f(&x); store.saveS(x) }
}
