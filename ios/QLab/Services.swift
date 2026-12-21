import SwiftUI
import UIKit
import UserNotifications
#if canImport(ActivityKit)
import ActivityKit
#endif

// MARK: - Rest timer

final class RestTimer: ObservableObject {
    @Published private(set) var end: Date?
    @Published private(set) var total: Double = 0
    @Published var flash = false
    var onChange: (() -> Void)?
    private var tick: Timer?
    private var haptics = true
    private let key = "qlab.rest"

    init() {
        if let d = UserDefaults.standard.dictionary(forKey: key),
           let e = d["end"] as? Double, let t = d["total"] as? Double, e > Date().timeIntervalSince1970 {
            end = Date(timeIntervalSince1970: e); total = t
            startTick()
        }
    }

    var start: Date? { end.map { $0.addingTimeInterval(-total) } }
    var running: Bool { (end ?? .distantPast) > Date() }

    func start(_ sec: Double, body: String, sound: Bool, notify: Bool, haptics: Bool) {
        guard sec > 0 else { return }
        self.haptics = haptics
        total = sec
        end = Date().addingTimeInterval(sec)
        persist()
        schedule(body: body, sound: sound, notify: notify)
        startTick()
        onChange?()
    }

    func add(_ sec: Double) {
        guard let e = end else { return }
        let ne = e.addingTimeInterval(sec)
        if ne <= Date() { stop(); return }
        end = ne
        total = max(1, total + sec)
        persist()
        reschedule()
        onChange?()
    }

    func stop() {
        guard end != nil else { return }
        end = nil
        tick?.invalidate(); tick = nil
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["rest"])
        persist()
        onChange?()
    }

    func check() {
        guard let e = end else { return }
        if Date() >= e { fire() }
    }

    private func fire() {
        end = nil
        tick?.invalidate(); tick = nil
        persist()
        if haptics, UIApplication.shared.applicationState == .active {
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
        }
        flash = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in self?.flash = false }
        onChange?()
    }

    private func startTick() {
        tick?.invalidate()
        tick = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in self?.check() }
    }

    private func persist() {
        if let e = end { UserDefaults.standard.set(["end": e.timeIntervalSince1970, "total": total], forKey: key) }
        else { UserDefaults.standard.removeObject(forKey: key) }
    }

    private var lastBody = "", lastSound = true, lastNotify = true
    private func schedule(body: String, sound: Bool, notify: Bool) {
        lastBody = body; lastSound = sound; lastNotify = notify
        reschedule()
    }
    private func reschedule() {
        let c = UNUserNotificationCenter.current()
        c.removePendingNotificationRequests(withIdentifiers: ["rest"])
        guard lastNotify, let e = end else { return }
        let content = UNMutableNotificationContent()
        content.title = "Pausen er slut"
        content.body = lastBody
        if lastSound { content.sound = .default }
        content.interruptionLevel = .active
        let secs = max(1, e.timeIntervalSinceNow)
        let req = UNNotificationRequest(identifier: "rest", content: content, trigger: UNTimeIntervalNotificationTrigger(timeInterval: secs, repeats: false))
        c.add(req)
    }
}

// MARK: - Live Activity

final class LiveActivityController {
    static let shared = LiveActivityController()

    #if canImport(ActivityKit)
    private var current: Activity<WorkoutActivityAttributes>?
    private var last: WorkoutActivityAttributes.ContentState?
    #endif

    func sync(_ store: Store) {
        #if canImport(ActivityKit)
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        guard let w = store.activeWorkout else { endAll(); return }
        let ls = store.liveState(w)
        let state = WorkoutActivityAttributes.ContentState(
            name: w.name.isEmpty ? "Træning" : w.name,
            start: dateOf(w.start),
            exercise: ls.exercise,
            detail: ls.detail,
            restStart: store.rest.running ? store.rest.start : nil,
            restEnd: store.rest.running ? store.rest.end : nil,
            setsDone: ls.done,
            setsTotal: ls.total
        )
        for a in Activity<WorkoutActivityAttributes>.activities where a.attributes.workoutId != w.id {
            Task { await a.end(nil, dismissalPolicy: .immediate) }
        }
        if current == nil || current?.attributes.workoutId != w.id {
            current = Activity<WorkoutActivityAttributes>.activities.first { $0.attributes.workoutId == w.id }
            last = nil
        }
        if let cur = current, cur.activityState == .active || cur.activityState == .stale {
            guard state != last else { return }
            last = state
            Task { await cur.update(ActivityContent(state: state, staleDate: nil)) }
        } else {
            do {
                current = try Activity<WorkoutActivityAttributes>.request(
                    attributes: WorkoutActivityAttributes(workoutId: w.id),
                    content: ActivityContent(state: state, staleDate: nil),
                    pushType: nil)
                last = state
            } catch {
                print("Live Activity failed: \(error)")
            }
        }
        #endif
    }

    func endAll() {
        #if canImport(ActivityKit)
        current = nil; last = nil
        for a in Activity<WorkoutActivityAttributes>.activities { Task { await a.end(nil, dismissalPolicy: .immediate) } }
        #endif
    }
}

// MARK: - App expiry (free Apple ID apps expire after 7 days)

enum ProvisionInfo {
    static let expiry: Date? = {
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
              let data = try? Data(contentsOf: url),
              let s = String(data: data, encoding: .isoLatin1),
              let a = s.range(of: "<?xml"), let b = s.range(of: "</plist>") else { return nil }
        let xml = String(s[a.lowerBound..<b.upperBound])
        guard let d = xml.data(using: .isoLatin1),
              let plist = try? PropertyListSerialization.propertyList(from: d, format: nil) as? [String: Any] else { return nil }
        return plist["ExpirationDate"] as? Date
    }()
}

// MARK: - Notifications in foreground

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.sound])
    }
}

// MARK: - Share sheet

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController { UIActivityViewController(activityItems: items, applicationActivities: nil) }
    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}

struct ShareItem: Identifiable {
    let id = UUID()
    let url: URL
}

func hideKeyboard() {
    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
}
