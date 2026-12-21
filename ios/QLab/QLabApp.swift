import SwiftUI

@main
struct QLabApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var store = Store()
    @Environment(\.scenePhase) private var phase

    init() { Q.setupAppearance() }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .environmentObject(store.rest)
                .preferredColorScheme(.dark)
                .tint(Q.acc)
                .fontDesign(.rounded)
                .onOpenURL { url in
                    if url.host == "workout", store.activeWorkout != nil { store.showWorkout = true }
                }
        }
        .onChange(of: phase) { _, p in
            if p == .background || p == .inactive { store.saveNow() }
            if p == .active { store.appBecameActive() }
        }
    }
}

enum Route: Hashable {
    case workout(String)
    case exercise(String, String)
    case routine(String)
    case split(String)
    case calendar
    case exercises(Bool)
    case muscles
    case year(Int)
    case body
    case settings
    case categories
    case importCSV
}

struct RouteView: View {
    let route: Route
    var body: some View {
        switch route {
        case .workout(let id): WorkoutContent(id: id, active: false)
        case .exercise(let id, let tab): ExerciseDetailView(id: id, initialTab: tab)
        case .routine(let id): RoutineEditor(id: id)
        case .split(let id): SplitEditor(id: id)
        case .calendar: CalendarView()
        case .exercises(let edit): ExerciseListView(edit: edit)
        case .muscles: MuscleGroupsView()
        case .year(let y): YearView(year: y)
        case .body: BodyView()
        case .settings: SettingsView()
        case .categories: CategoriesEditor()
        case .importCSV: ImportMappingView()
        }
    }
}

struct RootView: View {
    @EnvironmentObject var store: Store
    @State private var tab = 0

    var body: some View {
        TabView(selection: $tab) {
            tabStack { LogView() }
                .tabItem { Label("Log", systemImage: "list.bullet.rectangle.portrait") }.tag(0)
            tabStack { RoutinesView() }
                .tabItem { Label("Rutiner", systemImage: "square.stack.3d.up.fill") }.tag(1)
            tabStack { StatsView() }
                .tabItem { Label("Statistik", systemImage: "chart.bar.fill") }.tag(2)
            tabStack { ProfileView() }
                .tabItem { Label("Profil", systemImage: "person.crop.circle.fill") }.tag(3)
        }
        .fullScreenCover(isPresented: $store.showWorkout) {
            if let id = store.db.active { WorkoutScreen(id: id) }
            else { Color.clear.onAppear { store.showWorkout = false } }
        }
        .sheet(item: Binding(get: { store.summaryId.map { SummaryID(id: $0) } }, set: { store.summaryId = $0?.id })) { s in
            SummaryView(id: s.id)
        }
        .toastOverlay()
    }

    private func tabStack<V: View>(@ViewBuilder _ v: () -> V) -> some View {
        NavigationStack {
            v()
                .navigationDestination(for: Route.self) { RouteView(route: $0) }
                .safeAreaInset(edge: .bottom) { ActiveMiniBar() }
        }
    }
}

struct SummaryID: Identifiable { let id: String }

/// Shown above the tab bar while a workout is running.
struct ActiveMiniBar: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var rest: RestTimer
    var body: some View {
        if let w = store.activeWorkout {
            Button { store.showWorkout = true } label: {
                HStack(spacing: 10) {
                    Circle().fill(Q.onAcc).frame(width: 9, height: 9)
                        .modifier(Pulse())
                    Text(w.name).font(.system(size: 16, weight: .bold, design: .rounded)).lineLimit(1)
                    Spacer()
                    if rest.running, let s = rest.start, let e = rest.end, s < e {
                        Image(systemName: "timer").font(.footnote.weight(.bold))
                        Text(timerInterval: s...e, countsDown: true).monospacedDigit().font(.system(size: 16, weight: .heavy, design: .rounded))
                    } else {
                        Text(timerInterval: dateOf(w.start)...Date.distantFuture, countsDown: false)
                            .monospacedDigit().font(.system(size: 16, weight: .heavy, design: .rounded))
                    }
                    Image(systemName: "chevron.up").font(.footnote.weight(.bold))
                }
                .foregroundStyle(Q.onAcc)
                .padding(.horizontal, 18)
                .frame(height: 52)
                .background(Q.acc, in: Capsule())
                .shadow(color: Q.acc.opacity(0.3), radius: 12, y: 4)
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 12)
            .padding(.bottom, 6)
        }
    }
}

struct Pulse: ViewModifier {
    @State private var on = false
    func body(content: Content) -> some View {
        content.opacity(on ? 0.25 : 1)
            .onAppear { withAnimation(.easeInOut(duration: 0.8).repeatForever()) { on = true } }
    }
}
