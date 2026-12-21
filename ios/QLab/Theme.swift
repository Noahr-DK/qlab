import SwiftUI
import UIKit

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255, opacity: opacity)
    }
    init(hexString: String) {
        let s = hexString.trimmingCharacters(in: CharacterSet(charactersIn: "# "))
        self.init(hex: UInt32(s, radix: 16) ?? 0x968B80)
    }
}

enum Q {
    static let bg = Color(hex: 0x100D0A)
    static let s1 = Color(hex: 0x1B1714)
    static let s2 = Color(hex: 0x26201B)
    static let s3 = Color(hex: 0x332B24)
    static let ln = Color(hex: 0x2C2520)
    static let ink = Color(hex: 0xF8F1E9)
    static let mu = Color(hex: 0xADA196)
    static let dim = Color(hex: 0x71675E)
    static let ghost = Color(hex: 0x6A6158)
    static let acc = Color(hex: 0xFF7A1F)
    static let acc2 = Color(hex: 0xFFB24D)
    static let gold = Color(hex: 0xFFCB5C)
    static let red = Color(hex: 0xFF5B4F)
    static let onAcc = Color(hex: 0x1D0E02)
    static let swatches: [String] = ["#FF7A1F", "#FFB24D", "#FF5B4F", "#F5C451", "#E98A5B", "#D7A26B", "#FF9F80", "#BF8456", "#FFDDB0", "#A97A5A", "#9DB9D5", "#8FD3B6", "#C9A3E6", "#968B80"]

    static func title(_ size: CGFloat = 22) -> Font { .system(size: size, weight: .heavy, design: .rounded).width(.expanded) }
    static func num(_ size: CGFloat = 22, _ weight: Font.Weight = .bold) -> Font { .system(size: size, weight: weight, design: .rounded).monospacedDigit() }

    static func setupAppearance() {
        func rounded(_ size: CGFloat, _ weight: UIFont.Weight, expanded: Bool = false) -> UIFont {
            var d = UIFont.systemFont(ofSize: size, weight: weight).fontDescriptor
            if let r = d.withDesign(.rounded) { d = r }
            if expanded { d = d.addingAttributes([.traits: [UIFontDescriptor.TraitKey.width: 0.15, UIFontDescriptor.TraitKey.weight: weight]]) }
            return UIFont(descriptor: d, size: size)
        }
        let ink = UIColor(Q.ink)
        let std = UINavigationBarAppearance()
        std.configureWithDefaultBackground()
        std.largeTitleTextAttributes = [.font: rounded(34, .heavy, expanded: true), .foregroundColor: ink]
        std.titleTextAttributes = [.font: rounded(17, .bold), .foregroundColor: ink]
        let edge = UINavigationBarAppearance()
        edge.configureWithTransparentBackground()
        edge.largeTitleTextAttributes = std.largeTitleTextAttributes
        edge.titleTextAttributes = std.titleTextAttributes
        UINavigationBar.appearance().standardAppearance = std
        UINavigationBar.appearance().scrollEdgeAppearance = edge
        UINavigationBar.appearance().compactAppearance = std
    }
}

// MARK: - Components

struct CardStyle: ViewModifier {
    var padding: CGFloat = 16
    func body(content: Content) -> some View {
        content
            .padding(.horizontal, padding)
            .background(Q.s1, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Color.white.opacity(0.04)))
    }
}

extension View {
    func card(_ padding: CGFloat = 16) -> some View { modifier(CardStyle(padding: padding)) }
}

struct SectionHead: View {
    let title: String
    var trailing: String? = nil
    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(.system(size: 20, weight: .bold, design: .rounded).width(.expanded))
            Spacer()
            if let trailing { Text(trailing).font(.subheadline).foregroundStyle(Q.mu) }
        }
        .padding(.horizontal, 4)
        .padding(.top, 18)
    }
}

struct Chip: View {
    let title: String
    let on: Bool
    var icon: String? = nil
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let icon { Image(systemName: icon).font(.caption.weight(.bold)) }
                Text(title)
            }
            .font(.subheadline.weight(.semibold))
            .padding(.horizontal, 14)
            .frame(minHeight: 36)
            .foregroundStyle(on ? Q.onAcc : Q.mu)
            .background(on ? Q.acc : Q.s2, in: Capsule())
        }
        .buttonStyle(.plain)
    }
}

struct ChipRow<T: Hashable>: View {
    let items: [(T, String)]
    @Binding var selection: T
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(items, id: \.0) { it in Chip(title: it.1, on: selection == it.0) { selection = it.0 } }
            }
            .padding(.horizontal, 2)
        }
    }
}

struct Ring: View {
    let progress: Double
    let label: String
    var size: CGFloat = 64
    var body: some View {
        ZStack {
            Circle().stroke(Q.s3, lineWidth: 7)
            Circle().trim(from: 0, to: min(1, max(0, progress)))
                .stroke(Q.acc, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text(label).font(.system(size: 17, weight: .heavy, design: .rounded))
        }
        .frame(width: size, height: size)
    }
}

struct PrimaryButton: ButtonStyle {
    var color: Color = Q.acc
    var fg: Color = Q.onAcc
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 17, weight: .bold, design: .rounded))
            .frame(maxWidth: .infinity, minHeight: 52)
            .foregroundStyle(fg)
            .background(color.opacity(configuration.isPressed ? 0.8 : 1), in: Capsule())
    }
}

struct SoftButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 17, weight: .bold, design: .rounded))
            .frame(maxWidth: .infinity, minHeight: 52)
            .foregroundStyle(Q.ink)
            .background(Q.s2.opacity(configuration.isPressed ? 0.7 : 1), in: Capsule())
    }
}

struct RowLabel: View {
    var icon: String? = nil
    let title: String
    var subtitle: String? = nil
    var value: String? = nil
    var chevron = true
    var tint: Color = Q.acc
    var body: some View {
        HStack(spacing: 14) {
            if let icon { Image(systemName: icon).font(.body.weight(.semibold)).foregroundStyle(tint).frame(width: 24) }
            VStack(alignment: .leading, spacing: 2) {
                Text(title).foregroundStyle(Q.ink)
                if let subtitle { Text(subtitle).font(.footnote).foregroundStyle(Q.mu) }
            }
            Spacer(minLength: 8)
            if let value { Text(value).foregroundStyle(Q.mu).monospacedDigit() }
            if chevron { Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Q.dim) }
        }
        .frame(minHeight: 54)
        .contentShape(Rectangle())
    }
}

struct Divline: View { var body: some View { Rectangle().fill(Q.ln).frame(height: 1) } }

struct StatTile: View {
    let title: String
    let value: String
    var sub: String? = nil
    var on = false
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.footnote).foregroundStyle(Q.mu)
            Text(value).font(.system(size: 22, weight: .heavy, design: .rounded)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
            if let sub { Text(sub).font(.caption).foregroundStyle(Q.mu) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(on ? AnyShapeStyle(LinearGradient(colors: [Q.acc.opacity(0.18), Q.s1], startPoint: .topLeading, endPoint: .bottomTrailing)) : AnyShapeStyle(Q.s1),
                    in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(on ? Q.acc.opacity(0.7) : Color.white.opacity(0.04)))
    }
}

struct EmptyCard: View {
    let title: String
    let text: String
    var body: some View {
        VStack(spacing: 8) {
            Text(title).font(Q.title(20)).multilineTextAlignment(.center)
            Text(text).font(.subheadline).foregroundStyle(Q.mu).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
        .card()
    }
}

struct BarRow: Identifiable {
    let id: String
    let label: String
    let value: Double
    var text: String? = nil
    var color: Color = Q.acc
}

struct Bars: View {
    let rows: [BarRow]
    var onTap: ((String) -> Void)? = nil
    var body: some View {
        let mx = max(1, rows.map(\.value).max() ?? 1)
        VStack(spacing: 4) {
            ForEach(rows) { r in
                Button { onTap?(r.id) } label: {
                    HStack(spacing: 10) {
                        Text(r.label).font(.subheadline).lineLimit(1).frame(width: 110, alignment: .leading)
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
                .disabled(onTap == nil)
            }
        }
        .padding(.vertical, 10)
    }
}

struct ToastOverlay: ViewModifier {
    @EnvironmentObject var store: Store
    func body(content: Content) -> some View {
        content.overlay(alignment: .top) {
            if let t = store.toast {
                HStack(spacing: 16) {
                    Text(t.text).font(.subheadline.weight(.semibold))
                    if t.undo != nil {
                        Button("Fortryd") { store.undo(t) }.font(.subheadline.weight(.heavy)).foregroundStyle(Q.acc)
                    }
                }
                .padding(.horizontal, 18).padding(.vertical, 12)
                .background(Color(hex: 0x2C251F), in: Capsule())
                .overlay(Capsule().stroke(Color.white.opacity(0.1)))
                .shadow(color: .black.opacity(0.4), radius: 14, y: 6)
                .padding(.top, 6)
                .transition(.move(edge: .top).combined(with: .opacity))
                .id(t.id)
                .task(id: t.id) {
                    try? await Task.sleep(nanoseconds: t.undo == nil ? 2_400_000_000 : 5_000_000_000)
                    if store.toast?.id == t.id { withAnimation { store.toast = nil } }
                }
            }
        }
        .animation(.spring(duration: 0.3), value: store.toast)
    }
}

extension View {
    func toastOverlay() -> some View { modifier(ToastOverlay()) }
    func screenBackground() -> some View { background(Q.bg.ignoresSafeArea()) }
}
