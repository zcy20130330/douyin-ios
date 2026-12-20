import SwiftUI

enum Theme {
    /// 苹果系统蓝 #007AFF
    static let brand = Color(red: 0/255, green: 122/255, blue: 255/255)
    static let brandLight = Color(red: 100/255, green: 181/255, blue: 255/255)
    static let bg = Color(.systemGroupedBackground)
    static let bubbleMine = Color(red: 0/255, green: 122/255, blue: 255/255)
    static let bubbleOther = Color(.secondarySystemGroupedBackground)
    /// 所有消息气泡与聊天图片统一圆角：固定为单行消息气泡高度的一半（18pt），不随行数或相邻消息变化
    static let bubbleCornerRadius: CGFloat = 18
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

    private static let mdhmCN: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "MM月dd日 HH:mm"
        return f
    }()
    private static let ymdhmCN: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "yyyy年MM月dd日 HH:mm"
        return f
    }()

    /// 聊天消息 10 分钟时间分隔：今天 xx:xx / 昨天 xx:xx / 今年 xx月xx日 xx:xx / 去年及以前 xxxx年xx月xx日 xx:xx
    static func chatSeparator(_ ts: Int?) -> String {
        guard let ts = ts, ts > 0 else { return "" }
        let d = Date(timeIntervalSince1970: TimeInterval(ts))
        let cal = Calendar.current
        if cal.isDateInToday(d) { return hm.string(from: d) }
        if cal.isDateInYesterday(d) { return "昨天 " + hm.string(from: d) }
        if cal.component(.year, from: d) == cal.component(.year, from: Date()) {
            return mdhmCN.string(from: d)
        }
        return ymdhmCN.string(from: d)
    }

    static func full(_ ts: Int?) -> String {
        guard let ts = ts, ts > 0 else { return "" }
        let d = Date(timeIntervalSince1970: TimeInterval(ts))
        return ymd.string(from: d) + " " + hm.string(from: d)
    }
}
