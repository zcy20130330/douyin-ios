import SwiftUI

enum Theme {
    static let brand = Color(red: 47/255, green: 111/255, blue: 94/255)
    static let brandLight = Color(red: 127/255, green: 183/255, blue: 164/255)
    static let bg = Color(red: 247/255, green: 248/255, blue: 246/255)
    static let bubbleMine = Color(red: 47/255, green: 111/255, blue: 94/255)
    static let bubbleOther = Color(.systemBackground)
}

enum TimeFmt {
    private static let hm: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "HH:mm"
        return f
    }()
    private static let md: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "MM-dd"
        return f
    }()
    private static let ymd: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()
    private static let mdhm: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "MM-dd HH:mm"
        return f
    }()

    static func relative(_ ts: Int?) -> String {
        guard let ts = ts, ts > 0 else { return "" }
        let d = Date(timeIntervalSince1970: TimeInterval(ts))
        let cal = Calendar.current
        if cal.isDateInToday(d) { return hm.string(from: d) }
        if cal.isDateInYesterday(d) { return "昨天" }
        if cal.component(.year, from: d) == cal.component(.year, from: Date()) {
            return md.string(from: d)
        }
        return ymd.string(from: d)
    }

    static func chat(_ ts: Int?) -> String {
        guard let ts = ts, ts > 0 else { return "" }
        let d = Date(timeIntervalSince1970: TimeInterval(ts))
        let cal = Calendar.current
        if cal.isDateInToday(d) { return hm.string(from: d) }
        if cal.isDateInYesterday(d) { return "昨天 " + hm.string(from: d) }
        if cal.component(.year, from: d) == cal.component(.year, from: Date()) {
            return mdhm.string(from: d)
        }
        return ymd.string(from: d) + " " + hm.string(from: d)
    }

    static func full(_ ts: Int?) -> String {
        guard let ts = ts, ts > 0 else { return "" }
        let d = Date(timeIntervalSince1970: TimeInterval(ts))
        return ymd.string(from: d) + " " + hm.string(from: d)
    }
}
