import WidgetKit
import SwiftUI
import ActivityKit

@main
struct QLabWidgetsBundle: WidgetBundle {
    var body: some Widget {
        WorkoutLiveActivity()
    }
}

private let orange = Color(red: 1, green: 0.478, blue: 0.122)
private let amber = Color(red: 1, green: 0.698, blue: 0.302)
private let darkInk = Color(red: 0.114, green: 0.055, blue: 0.008)

struct QBadge: View {
    var size: CGFloat = 26
    var body: some View {
        ZStack {
            Circle().fill(orange)
            Image(systemName: "dumbbell.fill")
                .font(.system(size: size * 0.46, weight: .bold))
                .foregroundStyle(darkInk)
        }
        .frame(width: size, height: size)
    }
}

extension WorkoutActivityAttributes.ContentState {
    var restRange: ClosedRange<Date>? {
        guard let s = restStart, let e = restEnd, s < e, e > Date() else { return nil }
        return s...e
    }
    var elapsedRange: ClosedRange<Date> { start...max(start.addingTimeInterval(1), Date.distantFuture) }
}

struct RestLine: View {
    let range: ClosedRange<Date>
    var body: some View {
        VStack(spacing: 5) {
            HStack(spacing: 6) {
                Image(systemName: "timer")
                Text("Pause")
                Spacer()
                Text(timerInterval: range, countsDown: true)
                    .monospacedDigit()
                    .multilineTextAlignment(.trailing)
                    .frame(maxWidth: 80, alignment: .trailing)
            }
            .font(.system(size: 15, weight: .semibold, design: .rounded))
            .foregroundStyle(amber)
            ProgressView(timerInterval: range, countsDown: true) { EmptyView() } currentValueLabel: { EmptyView() }
                .tint(orange)
        }
    }
}

struct LockScreenLiveView: View {
    let state: WorkoutActivityAttributes.ContentState
    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                QBadge(size: 28)
                Text(state.name)
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                    .lineLimit(1)
                Spacer(minLength: 8)
                Text(timerInterval: state.elapsedRange, countsDown: false)
                    .font(.system(size: 15, weight: .medium, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.white.opacity(0.85))
                    .multilineTextAlignment(.trailing)
                    .frame(maxWidth: 90, alignment: .trailing)
            }
            VStack(spacing: 2) {
                Text(state.exercise)
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text(state.detail)
                    .font(.system(size: 19, weight: .regular, design: .rounded))
                    .foregroundStyle(.white.opacity(0.9))
            }
            .frame(maxWidth: .infinity)
            if let r = state.restRange { RestLine(range: r) }
        }
        .foregroundStyle(.white)
        .padding(16)
    }
}

struct WorkoutLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: WorkoutActivityAttributes.self) { context in
            LockScreenLiveView(state: context.state)
                .activityBackgroundTint(Color.black.opacity(0.82))
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    HStack(spacing: 8) {
                        QBadge(size: 28)
                        Text(context.state.name)
                            .font(.system(size: 16, weight: .bold, design: .rounded))
                            .lineLimit(1)
                    }
                    .padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text(timerInterval: context.state.elapsedRange, countsDown: false)
                        .font(.system(size: 16, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white.opacity(0.8))
                        .multilineTextAlignment(.trailing)
                        .frame(maxWidth: 80, alignment: .trailing)
                        .padding(.trailing, 4)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: 4) {
                        Text(context.state.exercise)
                            .font(.system(size: 20, weight: .bold, design: .rounded))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        Text(context.state.detail)
                            .font(.system(size: 15, design: .rounded))
                            .foregroundStyle(.white.opacity(0.8))
                        if let r = context.state.restRange { RestLine(range: r).padding(.top, 4) }
                    }
                    .frame(maxWidth: .infinity)
                }
            } compactLeading: {
                QBadge(size: 22)
            } compactTrailing: {
                CompactTimer(state: context.state)
            } minimal: {
                QBadge(size: 22)
            }
            .widgetURL(URL(string: "qlab://workout"))
            .keylineTint(orange)
        }
    }
}

struct CompactTimer: View {
    let state: WorkoutActivityAttributes.ContentState
    var body: some View {
        if let r = state.restRange {
            Text(timerInterval: r, countsDown: true)
                .monospacedDigit()
                .foregroundStyle(orange)
                .multilineTextAlignment(.trailing)
                .frame(width: 48)
        } else {
            Text(timerInterval: state.elapsedRange, countsDown: false)
                .monospacedDigit()
                .multilineTextAlignment(.trailing)
                .frame(width: 52)
        }
    }
}
