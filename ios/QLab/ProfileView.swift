import SwiftUI
import UniformTypeIdentifiers

struct ProfileView: View {
    @EnvironmentObject var store: Store
    @State private var share: ShareItem?
    @State private var importing = false
    @State private var restoreData: (db: DB, exported: Double?)?
    @State private var restoreAsk = false
    @State private var goImport = false
    @State private var tool: ToolKind?
    @State private var wipeAsk = false
    @State private var wipeAsk2 = false
    @State private var errorText: String?

    var body: some View {
        let y = Cal.year(nowMs)
        let ws = store.done.filter { Cal.year($0.start) == y }
        let vol = ws.reduce(0) { $0 + store.stats($1).vol }
        let dur = ws.reduce(0) { $0 + store.stats($1).dur }
        let bp = store.bodyPoints()
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 10) {
                    Label("Mit træningsår \(String(y))", systemImage: "flame.fill").font(.footnote.weight(.bold)).foregroundStyle(Q.acc)
                    Text("Dit \(String(y)) i Q Lab").font(Q.title(28))
                    Heatmap(year: y, minutes: store.minutesPerDay(y))
                    HStack {
                        mini("\(ws.count)", "træninger"); mini(Fmt.n(dur / 3.6e6, 0), "timer"); mini(Fmt.vol(vol, store.unit), "løftet")
                    }
                    .padding(.vertical, 6)
                    NavigationLink(value: Route.year(y)) { Text("Se dit år") }.buttonStyle(PrimaryButton())
                }
                .padding(.vertical, 18)
                .card(18)

                VStack(spacing: 0) {
                    Stepper(value: $store.db.settings.goal, in: 1...7) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Ugemål: \(store.db.settings.goal) træninger")
                            Text(store.weekStreak > 1 ? "\(store.weekStreak) uger i træk" : "Træninger pr. uge").font(.footnote).foregroundStyle(Q.mu)
                        }
                    }
                    .frame(minHeight: 60)
                    Divline()
                    NavigationLink(value: Route.body) {
                        RowLabel(icon: "scalemass.fill", title: "Kropsvægt", subtitle: bp.last.map { "\(Fmt.n($0.w, 1)) \(store.unit) · \(Fmt.ago($0.t))" } ?? "Ingen målinger endnu")
                    }
                    .buttonStyle(.plain)
                }
                .card()

                SectionHead(title: "Dine data")
                dataCard

                SectionHead(title: "Bibliotek og værktøjer")
                VStack(spacing: 0) {
                    NavigationLink(value: Route.exercises(true)) { RowLabel(icon: "dumbbell.fill", title: "Rediger øvelser", value: "\(store.db.ex.count)") }
                    Divline()
                    NavigationLink(value: Route.categories) { RowLabel(icon: "figure.strengthtraining.traditional", title: "Rediger muskelgrupper") }
                    Divline()
                    Button { tool = .oneRM } label: { RowLabel(icon: "function", title: "1RM-beregner", chevron: false) }
                    Divline()
                    Button { tool = .plates(0) } label: { RowLabel(icon: "circle.circle", title: "Pladeberegner", chevron: false) }
                    Divline()
                    NavigationLink(value: Route.settings) { RowLabel(icon: "slider.horizontal.3", title: "Indstillinger") }
                }
                .buttonStyle(.plain)
                .card()

                VStack(spacing: 0) {
                    if store.db.workouts.contains(where: { $0.demo }) {
                        Button { store.removeDemo() } label: { RowLabel(icon: "xmark.circle", title: "Fjern eksempeldata", chevron: false) }
                        Divline()
                    } else if store.db.workouts.isEmpty {
                        Button { DemoData.load(store) } label: {
                            RowLabel(icon: "play.circle", title: "Prøv med eksempeldata", subtitle: "Se grafer og rekorder med det samme. Kan fjernes igen.", chevron: false)
                        }
                        Divline()
                    }
                    Button { wipeAsk = true } label: { RowLabel(icon: "trash", title: "Slet alle data", chevron: false, tint: Q.red) }
                }
                .buttonStyle(.plain)
                .card()

                Text("Q Lab gemmer alt lokalt på denne telefon. Intet sendes nogen steder hen, og der er ingen konto. Derfor er backup vigtig: mister du telefonen, er det din backup-fil, der redder historikken.")
                    .font(.footnote).foregroundStyle(Q.dim).padding(.horizontal, 4)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .screenBackground()
        .navigationTitle("Profil")
        .toolbar { ToolbarItem(placement: .topBarTrailing) { NavigationLink(value: Route.settings) { Image(systemName: "slider.horizontal.3") } } }
        .sheet(item: $share) { ShareSheet(items: [$0.url]).presentationDetents([.medium, .large]) }
        .sheet(item: $tool) { ToolSheet(kind: $0) }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json, .commaSeparatedText, .plainText, .text, .data]) { handleFile($0) }
        .navigationDestination(isPresented: $goImport) { ImportMappingView() }
        .confirmationDialog("Gendan backup", isPresented: $restoreAsk, titleVisibility: .visible) {
            Button("Flet med det, jeg har") { if let r = restoreData { store.restore(r.db, replace: false) } }
            Button("Erstat alt på telefonen", role: .destructive) { if let r = restoreData { store.restore(r.db, replace: true) } }
        } message: {
            if let r = restoreData {
                Text("Backuppen har \(r.db.workouts.count) træninger og \(r.db.routines.count) rutiner" + (r.exported.map { " (fra \(Fmt.date($0)))" } ?? "") + ".")
            }
        }
        .confirmationDialog("Slet alle data?", isPresented: $wipeAsk, titleVisibility: .visible) {
            Button("Slet alt", role: .destructive) { wipeAsk2 = true }
        } message: { Text("Alle træninger, rutiner og målinger forsvinder fra telefonen. Tag en backup først, hvis du er i tvivl.") }
        .alert("Er du helt sikker?", isPresented: $wipeAsk2) {
            Button("Ja, slet alt", role: .destructive) { store.wipe() }
            Button("Nej", role: .cancel) {}
        } message: { Text("Det kan ikke fortrydes.") }
        .alert("Kunne ikke læse filen", isPresented: Binding(get: { errorText != nil }, set: { if !$0 { errorText = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(errorText ?? "") }
    }

    private func mini(_ v: String, _ l: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(v).font(.system(size: 20, weight: .heavy, design: .rounded)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
            Text(l).font(.footnote).foregroundStyle(Q.mu)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var dataCard: some View {
        let lb = store.db.settings.lastBackup
        let old = lb == 0 || nowMs - lb > 14 * 864e5
        return VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Backup").font(.headline)
                Text((lb > 0 ? "Sidste backup \(Fmt.ago(lb))" : "Du har ikke taget en backup endnu") + (old ? " – tag en nu og gem den i Filer eller iCloud" : ""))
                    .font(.footnote).foregroundStyle(old ? Q.acc2 : Q.mu)
                if let exp = ProvisionInfo.expiry {
                    let days = Int(ceil(exp.timeIntervalSinceNow / 86400))
                    Text(days > 0 ? "Appen er fornyet til \(Fmt.date(msOf(exp))) (\(days) dage)" : "Appen skal fornyes")
                        .font(.footnote).foregroundStyle(days <= 2 ? Q.acc2 : Q.mu).padding(.top, 4)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 60, alignment: .leading)
            Divline()
            Button { backup() } label: { RowLabel(icon: "square.and.arrow.up", title: "Tag backup", chevron: false) }
            Divline()
            Button { importing = true } label: { RowLabel(icon: "square.and.arrow.down", title: "Gendan backup eller importér CSV", subtitle: "Virker med Q Labs backup, RepCount, Strong og Hevy", chevron: false) }
            Divline()
            Button { exportCSV() } label: { RowLabel(icon: "tablecells", title: "Eksportér til regneark (CSV)", chevron: false) }
        }
        .buttonStyle(.plain)
        .card()
    }

    private func backup() {
        do {
            store.saveNow()
            share = ShareItem(url: try BackupIO.makeFile(store.db))
            store.db.settings.lastBackup = nowMs
        } catch { errorText = error.localizedDescription }
    }

    private func exportCSV() {
        guard !store.done.isEmpty else { store.say("Der er ingen træninger at eksportere endnu"); return }
        do { share = ShareItem(url: try BackupIO.csvFile(store)) } catch { errorText = error.localizedDescription }
    }

    private func handleFile(_ result: Result<URL, Error>) {
        guard case .success(let url) = result else { return }
        let ok = url.startAccessingSecurityScopedResource()
        defer { if ok { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url) else { errorText = "Filen kunne ikke åbnes."; return }
        if let r = BackupIO.parse(data) { restoreData = r; restoreAsk = true; return }
        let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) ?? ""
        if text.trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix("{") { errorText = "Det ligner ikke en Q Lab-backup."; return }
        guard let imp = CSVImport(text: text, name: url.lastPathComponent) else { errorText = "Fandt ingen rækker i filen."; return }
        store.pendingImport = imp
        goImport = true
    }
}

// MARK: - CSV mapping

struct ImportMappingView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        if let imp = store.pendingImport { ImportMappingForm(imp: imp) { dismiss() } }
        else { ContentUnavailableView("Ingen fil valgt", systemImage: "doc") }
    }
}

struct ImportMappingForm: View {
    @EnvironmentObject var store: Store
    @ObservedObject var imp: CSVImport
    let done: () -> Void

    var body: some View {
        let list = imp.parsed
        let ok = list.compactMap { $0 }
        let okv = ok.filter(Self.valid)
        let gs = imp.groups(list).filter { $0.rows.contains(where: Self.valid) }
        Form {
            Section {
                Text("\(imp.rows.count) rækker i \(imp.name). Q Lab har gættet, hvilke kolonner der er hvad. Ret dem, hvis det ser forkert ud.")
                    .font(.subheadline).foregroundStyle(Q.mu)
            }
            Section("Kolonner") {
                ForEach(CSVImport.fields) { f in
                    Picker(selection: Binding(get: { imp.map[f.id] ?? -1 }, set: { v in imp.map[f.id] = v < 0 ? nil : v })) {
                        Text("— ikke med —").tag(-1)
                        ForEach(imp.head.indices, id: \.self) { i in Text(imp.head[i].isEmpty ? "Kolonne \(i + 1)" : imp.head[i]).tag(i) }
                    } label: { Text(f.title + (f.required ? " *" : "")) }
                }
            }
            Section {
                Picker("Datoformat", selection: $imp.order) { Text("Auto").tag("auto"); Text("D/M").tag("dmy"); Text("M/D").tag("mdy") }
                Toggle("Vægtene er i pund (omregn til kg)", isOn: $imp.lbs)
            }
            Section("Forhåndsvisning · \(okv.count) sæt · \(gs.count) træninger") {
                if ok.isEmpty { Text("Vælg mindst kolonnerne for dato og øvelse.").foregroundStyle(Q.mu) }
                ForEach(Array(okv.prefix(6).enumerated()), id: \.offset) { _, x in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(x.ex).bold()
                            Text("\(Fmt.day(x.t)) \(String(Cal.year(x.t))) · \(Fmt.clock(x.t))" + (x.wname.isEmpty ? "" : " · \(x.wname)")).font(.footnote).foregroundStyle(Q.mu)
                        }
                        Spacer()
                        Text(preview(x)).foregroundStyle(Q.mu).monospacedDigit()
                    }
                }
                if ok.count < list.count { Text("\(list.count - ok.count) rækker mangler dato eller øvelse og springes over.").font(.footnote).foregroundStyle(Q.mu) }
            }
            Section {
                Button { _ = store.runImport(imp); store.pendingImport = nil; done() } label: { Label("Importér \(gs.count) træninger", systemImage: "square.and.arrow.down") }
                    .disabled(gs.isEmpty)
            } footer: {
                Text("Øvelser med samme navn som dine bliver slået sammen, nye bliver oprettet. Træninger, du allerede har, springes over. Hedder en øvelse noget andet end hos dig, kan du flette dem bagefter under Rediger øvelser.")
            }
        }
        .scrollContentBackground(.hidden)
        .background(Q.bg)
        .navigationTitle("Importér")
        .navigationBarTitleDisplayMode(.inline)
    }

    static func valid(_ x: CSVImport.Row) -> Bool { (x.r ?? 0) > 0 || (x.st ?? 0) > 0 || (x.d ?? 0) > 0 }

    private func preview(_ x: CSVImport.Row) -> String {
        var s = ""
        if let r = x.r, r > 0 { s = (x.w.map { Fmt.input($0) + " × " } ?? "") + Fmt.input(r) }
        if let t = x.st { s += " " + Fmt.sec(t) }
        if let d = x.d, d > 0 { s += " " + Fmt.input(d) + " km" }
        return s
    }
}

// MARK: - Settings

struct SettingsView: View {
    @EnvironmentObject var store: Store
    var body: some View {
        Form {
            Section("Træning") {
                Stepper(value: $store.db.settings.rest, in: 15...900, step: 15) {
                    HStack { Text("Standardpause"); Spacer(); Text(Fmt.sec(store.db.settings.rest)).foregroundStyle(Q.mu).monospacedDigit() }
                }
                Toggle("Start pausetimer, når et sæt afkrydses", isOn: $store.db.settings.autoRest)
                Toggle("Besked når pausen er slut", isOn: $store.db.settings.restNotify)
                Toggle("Lyd ved besked", isOn: $store.db.settings.sound)
                Toggle("Vibration", isOn: $store.db.settings.haptics)
                Toggle("Hold skærmen tændt under træning", isOn: $store.db.settings.awake)
                Picker("Nye rutiner udfylder fra", selection: $store.db.settings.prefill) { Text("Senest").tag("last"); Text("Rutine").tag("routine") }
            }
            Section {
                Picker("Enhed", selection: $store.db.settings.unit) { Text("kg").tag("kg"); Text("lb").tag("lb") }
                Picker("Spring ved forslag om mere vægt", selection: $store.db.settings.inc) {
                    ForEach([1.0, 1.25, 2.0, 2.5, 5.0], id: \.self) { Text("\(Fmt.input($0)) \(store.unit)").tag($0) }
                }
                HStack {
                    Text("Stangens vægt")
                    Spacer()
                    NumField(label: nil, value: store.db.settings.bar, placeholder: "20", kind: .decimal, size: 17, alignTrailing: true) { v in
                        if let v { store.db.settings.bar = v }
                    }
                    .frame(width: 90)
                }
            } header: { Text("Vægt") } footer: { Text("Enheden ændrer kun visningen. Tal bliver ikke omregnet.") }
            Section("Plader du har adgang til") {
                ForEach([25.0, 20, 15, 10, 5, 2.5, 2, 1.25, 1, 0.5], id: \.self) { p in
                    Toggle("\(Fmt.input(p)) \(store.unit)", isOn: Binding(get: { store.db.settings.plates.contains(p) }, set: { on in
                        var a = store.db.settings.plates.filter { $0 != p }
                        if on { a.append(p) }
                        store.db.settings.plates = a.sorted(by: >)
                    }))
                }
            }
            Section("Om") {
                HStack { Text("Version"); Spacer(); Text(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0").foregroundStyle(Q.mu) }
                HStack { Text("Træninger gemt"); Spacer(); Text("\(store.done.count)").foregroundStyle(Q.mu) }
                if let exp = ProvisionInfo.expiry {
                    HStack { Text("Appen er fornyet til"); Spacer(); Text(Fmt.date(msOf(exp))).foregroundStyle(Q.mu) }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Q.bg)
        .navigationTitle("Indstillinger")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Categories

struct CategoriesEditor: View {
    @EnvironmentObject var store: Store
    @State private var deleting: Category?
    var body: some View {
        List {
            Section {
                ForEach(store.db.cats) { c in
                    HStack(spacing: 14) {
                        Button { cycle(c) } label: { Circle().fill(Color(hexString: c.color)).frame(width: 30, height: 30) }.buttonStyle(.plain)
                        TextField("Navn", text: Binding(get: { store.cat(c.id).name }, set: { v in
                            if let i = store.db.cats.firstIndex(where: { $0.id == c.id }) { store.db.cats[i].name = v }
                        }))
                        Spacer()
                        Text("\(store.db.ex.filter { $0.cat == c.id }.count)").foregroundStyle(Q.mu)
                    }
                    .listRowBackground(Q.s1)
                    .swipeActions {
                        if c.id != "andet" { Button(role: .destructive) { deleting = c } label: { Label("Slet", systemImage: "trash") } }
                    }
                }
            } footer: { Text("Tryk på farven for at skifte den. Swipe til venstre for at slette.") }
        }
        .scrollContentBackground(.hidden)
        .background(Q.bg)
        .navigationTitle("Muskelgrupper")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { store.db.cats.append(Category(name: "Ny gruppe", color: Q.swatches[store.db.cats.count % Q.swatches.count])) } label: { Image(systemName: "plus.circle.fill") }
            }
        }
        .confirmationDialog("Slet muskelgruppen?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), titleVisibility: .visible) {
            Button("Slet", role: .destructive) {
                if let c = deleting {
                    var d = store.db
                    for i in d.ex.indices where d.ex[i].cat == c.id { d.ex[i].cat = "andet" }
                    d.cats.removeAll { $0.id == c.id }
                    store.db = d
                }
            }
        } message: { Text("Øvelserne i gruppen flyttes til “Andet”.") }
    }
    private func cycle(_ c: Category) {
        guard let i = store.db.cats.firstIndex(where: { $0.id == c.id }) else { return }
        let k = Q.swatches.firstIndex(of: c.color.uppercased()) ?? -1
        store.db.cats[i].color = Q.swatches[(k + 1) % Q.swatches.count]
    }
}
