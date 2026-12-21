import Foundation

enum Fmt {
    static let da = Locale(identifier: "da_DK")
    static let MON = ["jan", "feb", "mar", "apr", "maj", "jun", "jul", "aug", "sep", "okt", "nov", "dec"]
    static let MONL = ["januar", "februar", "marts", "april", "maj", "juni", "juli", "august", "september", "oktober", "november", "december"]
    /// Indexed by Calendar weekday - 1 (0 = Sunday)
    static let WD = ["søn.", "man.", "tirs.", "ons.", "tors.", "fre.", "lør."]
    static let WDL = ["søndag", "mandag", "tirsdag", "onsdag", "torsdag", "fredag", "lørdag"]
    /// Monday first
    static let WDS = ["M", "T", "O", "T", "F", "L", "S"]

    private static var formatters: [Int: NumberFormatter] = [:]
    private static func nf(_ d: Int) -> NumberFormatter {
        if let f = formatters[d] { return f }
        let f = NumberFormatter()
        f.locale = da
        f.numberStyle = .decimal
        f.maximumFractionDigits = d
        f.minimumFractionDigits = 0
        formatters[d] = f
        return f
    }

    static func n(_ v: Double?, _ d: Int = 1) -> String {
        guard let v, v.isFinite else { return "–" }
        return nf(d).string(from: NSNumber(value: v)) ?? String(v)
    }

    /// Value for an input field: "82,5", no thousands separator.
    static func input(_ v: Double?) -> String {
        guard let v, v.isFinite else { return "" }
        let r = (v * 1000).rounded() / 1000
        if r == r.rounded(), abs(r) < 1e12 { return String(Int(r)) }
        return String(r).replacingOccurrences(of: ".", with: ",")
    }

    static func parse(_ s: String) -> Double? {
        let t = s.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: " ", with: "").replacingOccurrences(of: ",", with: ".")
        guard !t.isEmpty, let v = Double(t), v.isFinite else { return nil }
        return v
    }

    static func sec(_ s: Double?) -> String {
        guard let s, s.isFinite else { return "" }
        let x = Int(s.rounded()), h = x / 3600, m = (x % 3600) / 60, r = x % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, r) : String(format: "%d:%02d", m, r)
    }

    static func dur(_ ms: Double) -> String {
        let m = max(0, Int((ms / 60000).rounded()))
        if m < 60 { return "\(m) min" }
        return m % 60 == 0 ? "\(m / 60) t" : "\(m / 60) t \(m % 60) min"
    }

    static func hours(_ ms: Double) -> String {
        let h = ms / 3.6e6
        return h < 10 ? n(h, 1) + " t" : n(h, 0) + " t"
    }

    static func vol(_ v: Double, _ unit: String) -> String {
        if v >= 10000 { return n(v / 1000, 1) + (unit == "kg" ? " ton" : "k lb") }
        return n(v, 0) + " " + unit
    }

    static func short(_ v: Double) -> String {
        if abs(v) >= 10000 { return n(v / 1000, 0) + "k" }
        if abs(v) >= 1000 { return n(v / 1000, 1) + "k" }
        return n(v, 1)
    }

    static func day(_ t: Double) -> String {
        let d = dateOf(t), c = Cal.cal
        return "\(WD[c.component(.weekday, from: d) - 1]) \(c.component(.day, from: d)). \(MON[c.component(.month, from: d) - 1])."
    }

    static func date(_ t: Double) -> String {
        let d = dateOf(t), c = Cal.cal
        return "\(c.component(.day, from: d)). \(MON[c.component(.month, from: d) - 1]). \(c.component(.year, from: d))"
    }

    static func shortDate(_ t: Double) -> String {
        let d = dateOf(t), c = Cal.cal
        return "\(c.component(.day, from: d))/\(c.component(.month, from: d))"
    }

    static func clock(_ t: Double) -> String {
        let d = dateOf(t), c = Cal.cal
        return String(format: "%02d.%02d", c.component(.hour, from: d), c.component(.minute, from: d))
    }

    static func ago(_ t: Double) -> String {
        let days = Int(((Cal.d0(nowMs) - Cal.d0(t)) / 864e5).rounded())
        if days <= 0 { return "i dag" }
        if days == 1 { return "i går" }
        if days < 7 { return "for \(days) dage siden" }
        if days < 60 { return "for \(Int((Double(days) / 7).rounded())) uger siden" }
        return date(t)
    }

    static func cap(_ s: String) -> String { s.prefix(1).uppercased() + s.dropFirst() }
}

enum Cal {
    static let cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.locale = Fmt.da
        c.firstWeekday = 2
        c.minimumDaysInFirstWeek = 4
        return c
    }()

    static func d0(_ t: Double) -> Double { msOf(cal.startOfDay(for: dateOf(t))) }
    static func wk0(_ t: Double) -> Double {
        let d = cal.startOfDay(for: dateOf(t))
        let back = (cal.component(.weekday, from: d) + 5) % 7
        return msOf(cal.date(byAdding: .day, value: -back, to: d) ?? d)
    }
    static func mo0(_ t: Double) -> Double {
        let c = cal.dateComponents([.year, .month], from: dateOf(t))
        return msOf(cal.date(from: c) ?? dateOf(t))
    }
    static func yr0(_ t: Double) -> Double {
        let c = cal.dateComponents([.year], from: dateOf(t))
        return msOf(cal.date(from: c) ?? dateOf(t))
    }
    static func addDays(_ t: Double, _ n: Int) -> Double { msOf(cal.date(byAdding: .day, value: n, to: dateOf(t)) ?? dateOf(t)) }
    static func addMonths(_ t: Double, _ n: Int) -> Double {
        let m = mo0(t)
        return msOf(cal.date(byAdding: .month, value: n, to: dateOf(m)) ?? dateOf(m))
    }
    /// 0 = Monday … 6 = Sunday
    static func weekday0(_ t: Double) -> Int { (cal.component(.weekday, from: dateOf(t)) + 5) % 7 }
    static func year(_ t: Double) -> Int { cal.component(.year, from: dateOf(t)) }
    static func month(_ t: Double) -> Int { cal.component(.month, from: dateOf(t)) - 1 }
    static func dayOfMonth(_ t: Double) -> Int { cal.component(.day, from: dateOf(t)) }
    static func isoWeek(_ t: Double) -> Int { cal.component(.weekOfYear, from: dateOf(t)) }
    static func make(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 0, _ mi: Int = 0, _ s: Int = 0) -> Double? {
        var c = DateComponents(); c.year = y; c.month = m; c.day = d; c.hour = h; c.minute = mi; c.second = s
        guard let date = cal.date(from: c) else { return nil }
        return msOf(date)
    }
}
