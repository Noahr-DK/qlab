import SwiftUI

struct PickerCtx: Identifiable {
    let id = UUID()
    let host: Host
    let replace: String?
}

struct ExercisePicker: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    let ctx: PickerCtx
    @State private var q = ""
    @State private var cat = ""
    @State private var sel: [String] = []
    @State private var creating: ExEditCtx?

    var body: some View {
        NavigationStack {
            List {
                let showRecent = q.isEmpty && cat.isEmpty
                let recent = store.recentEx(8).map { store.ex($0) }.filter { !$0.hidden }
                if showRecent && !recent.isEmpty {
                    Section("Senest brugt") { ForEach(recent) { row($0) } }
                }
                Section(showRecent ? "Alle øvelser" : "Resultater") {
                    ForEach(filtered) { row($0) }
                    if filtered.isEmpty {
                        Button { creating = ExEditCtx(exId: nil) } label: { Label("Opret “\(q)”", systemImage: "plus") }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(Q.bg)
            .searchable(text: $q, placement: .navigationBarDrawer(displayMode: .always), prompt: "Søg i øvelser")
            .safeAreaInset(edge: .top, spacing: 0) {
                ChipRow(items: [("", "Alle")] + store.db.cats.map { ($0.id, $0.name) }, selection: $cat)
                    .padding(.horizontal, 16).padding(.vertical, 8)
                    .background(Q.bg)
            }
            .safeAreaInset(edge: .bottom) { bottomBar }
            .navigationTitle(ctx.replace == nil ? "Tilføj øvelse" : "Erstat øvelse")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annullér") { dismiss() } }
                ToolbarItem(placement: .primaryAction) { Button { creating = ExEditCtx(exId: nil) } label: { Label("Ny øvelse", systemImage: "plus") } }
            }
            .sheet(item: $creating) { _ in
                ExerciseEditor(exId: nil, initialName: q, initialCat: cat.isEmpty ? "andet" : cat) { newId in picked(newId) }
            }
        }
    }

    private var filtered: [Exercise] {
        let nq = q.lowercased().trimmingCharacters(in: .whitespaces)
        return store.db.ex.filter { e in
            !e.hidden && (cat.isEmpty || e.cat == cat) && (nq.isEmpty || e.name.lowercased().contains(nq))
        }
        .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    private func row(_ e: Exercise) -> some View {
        let on = sel.contains(e.id)
        return Button { toggle(e.id) } label: {
            HStack(spacing: 12) {
                Circle().fill(Color(hexString: store.cat(e.cat).color)).frame(width: 10, height: 10)
                VStack(alignment: .leading, spacing: 2) {
                    Text(e.name).foregroundStyle(Q.ink).font(.body.weight(.semibold))
                    Text("\(store.cat(e.cat).name) · \(equipName(e.eq))").font(.footnote).foregroundStyle(Q.mu)
                }
                Spacer()
                if ctx.replace == nil {
                    Image(systemName: on ? "checkmark.circle.fill" : "circle")
                        .font(.title2).foregroundStyle(on ? Q.acc : Q.dim)
                }
            }
            .contentShape(Rectangle())
        }
        .listRowBackground(Q.s1)
    }

    private func toggle(_ id: String) {
        if ctx.replace != nil { picked(id); return }
        if let i = sel.firstIndex(of: id) { sel.remove(at: i) } else { sel.append(id) }
    }

    private func picked(_ id: String) {
        if let r = ctx.replace { store.replaceExercise(ctx.host, r, with: id); dismiss(); return }
        if !sel.contains(id) { sel.append(id) }
        if creating != nil { creating = nil }
    }

    @ViewBuilder private var bottomBar: some View {
        if ctx.replace == nil && !sel.isEmpty {
            VStack(spacing: 6) {
                HStack(spacing: 10) {
                    Button("Tilføj \(sel.count)") { add(false) }.buttonStyle(PrimaryButton())
                    Button { add(true) } label: { Label("Som supersæt", systemImage: "link") }
                        .buttonStyle(SoftButton())
                        .disabled(sel.count < 2)
                        .opacity(sel.count < 2 ? 0.45 : 1)
                }
                if sel.count < 2 {
                    Text("Vælg 2 eller flere for at lave et supersæt.").font(.footnote).foregroundStyle(Q.mu)
                }
            }
            .padding(.horizontal, 16).padding(.top, 10).padding(.bottom, 6)
            .background(.ultraThinMaterial)
        }
    }

    private func add(_ superset: Bool) {
        store.addExercises(ctx.host, sel, superset: superset)
        store.haptic()
        dismiss()
    }
}

// MARK: - Exercise editor

struct ExerciseEditor: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    let exId: String?
    var initialName = ""
    var initialCat = "andet"
    var onCreate: ((String) -> Void)? = nil

    @State private var name = ""
    @State private var cat = "andet"
    @State private var eq = "ma"
    @State private var type: ExType = .wr
    @State private var restText = ""
    @State private var note = ""
    @State private var hidden = false
    @State private var loaded = false
    @State private var deleteAsk = false
    @State private var merging = false
    @State private var errorText: String?

    var body: some View {
        NavigationStack {
            Form {
                Section { TextField("Navn", text: $name).font(.title3.weight(.semibold)) }
                Section {
                    Picker("Muskelgruppe", selection: $cat) { ForEach(store.db.cats) { Text($0.name).tag($0.id) } }
                    Picker("Udstyr", selection: $eq) { ForEach(equipment, id: \.0) { Text($0.1).tag($0.0) } }
                    Picker("Hvad logger du?", selection: $type) { ForEach(ExType.allCases) { Text($0.title).tag($0) } }
                }
                Section {
                    HStack {
                        Text("Pause for øvelsen (sek.)")
                        TextField("\(Int(store.db.settings.rest))", text: $restText).keyboardType(.numberPad).multilineTextAlignment(.trailing)
                    }
                    TextField("Faste noter – teknik, sæde-indstilling osv.", text: $note, axis: .vertical).lineLimit(2...6)
                } footer: { Text("Noterne vises på øvelsen, hver gang du træner den.") }
                if let exId {
                    let used = store.usageCount(exId)
                    Section {
                        Toggle("Skjul fra lister", isOn: $hidden)
                        Button { merging = true } label: { Label("Flet med en anden øvelse", systemImage: "arrow.triangle.merge") }
                        Button(role: .destructive) { deleteAsk = true } label: {
                            Label("Slet øvelsen" + (used > 0 ? " (brugt i \(used) træninger)" : ""), systemImage: "trash")
                        }
                    }
                    .confirmationDialog("Slet øvelsen?", isPresented: $deleteAsk, titleVisibility: .visible) {
                        if used > 0 { Button("Skjul den i stedet") { hidden = true; save() } }
                        Button("Slet" + (used > 0 ? " med historik" : ""), role: .destructive) { store.deleteExercise(exId); dismiss() }
                    } message: {
                        Text(used > 0 ? "Øvelsen er brugt i \(used) træninger. Sletter du den, forsvinder de sæt også fra din historik." : "Øvelsen fjernes fra dit bibliotek og dine rutiner.")
                    }
                }
                if let errorText { Section { Text(errorText).foregroundStyle(Q.red) } }
            }
            .scrollContentBackground(.hidden)
            .background(Q.bg)
            .navigationTitle(exId == nil ? "Ny øvelse" : "Rediger øvelse")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annullér") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Gem") { save() }.fontWeight(.bold) }
            }
            .sheet(isPresented: $merging) { if let exId { MergePicker(src: exId) { dismiss() } } }
            .onAppear(perform: load)
        }
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        if let exId {
            let e = store.ex(exId)
            name = e.name; cat = e.cat; eq = e.eq; type = e.type; note = e.note; hidden = e.hidden
            restText = e.rest.map { Fmt.input($0) } ?? ""
        } else {
            name = initialName; cat = initialCat
        }
    }

    private func save() {
        let n = name.trimmingCharacters(in: .whitespaces)
        guard !n.isEmpty else { errorText = "Giv øvelsen et navn"; return }
        if store.db.ex.contains(where: { $0.name.lowercased() == n.lowercased() && $0.id != exId }) {
            errorText = "Der findes allerede en øvelse med det navn"; return
        }
        var e = exId.map { store.ex($0) } ?? Exercise(name: n, cat: cat, eq: eq)
        e.name = n; e.cat = cat; e.eq = eq; e.type = type; e.note = note.trimmingCharacters(in: .whitespacesAndNewlines)
        e.rest = Fmt.parse(restText); e.hidden = hidden
        store.saveEx(e)
        if exId == nil { onCreate?(e.id); store.say("\(n) er oprettet") } else { store.say("Gemt") }
        dismiss()
    }
}

struct MergePicker: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    let src: String
    let done: () -> Void
    @State private var target: Exercise?
    @State private var q = ""
    var body: some View {
        NavigationStack {
            List {
                ForEach(store.db.ex.filter { $0.id != src && (q.isEmpty || $0.name.lowercased().contains(q.lowercased())) }
                    .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }) { e in
                    Button { target = e } label: { Text(e.name).foregroundStyle(Q.ink) }.listRowBackground(Q.s1)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Q.bg)
            .searchable(text: $q, prompt: "Søg")
            .navigationTitle("Flet ind i …")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Annullér") { dismiss() } } }
            .confirmationDialog("Flet øvelserne?", isPresented: Binding(get: { target != nil }, set: { if !$0 { target = nil } }), titleVisibility: .visible) {
                Button("Flet") {
                    if let t = target { store.mergeExercise(src, into: t.id) }
                    dismiss(); done()
                }
            } message: { Text("\(store.ex(src).name) bliver til \(target?.name ?? "") alle steder, også i historikken.") }
        }
    }
}
