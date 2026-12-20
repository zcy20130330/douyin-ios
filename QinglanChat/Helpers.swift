import Foundation
import UIKit

func openExternal(_ string: String, completion: ((Bool) -> Void)? = nil) {
    guard let url = URL(string: string) else {
        DispatchQueue.main.async { completion?(false) }
        return
    }
    DispatchQueue.main.async {
        UIApplication.shared.open(url, options: [:]) { ok in
            DispatchQueue.main.async { completion?(ok) }
        }
    }
}

struct QRInfo {
    let raw: String
    let qq: String?
    let group: String?
    let link: URL?
}

func parseQR(_ raw: String) -> QRInfo {
    let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    var qq: String?
    var group: String?
    var link: URL?
    if let comps = URLComponents(string: trimmed) {
        let items = comps.queryItems ?? []
        func val(_ names: [String]) -> String? {
            for n in names {
                if let v = items.first(where: { $0.name.lowercased() == n })?.value {
                    let t = v.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !t.isEmpty { return t }
                }
            }
            return nil
        }
        group = val(["group_code", "group_id", "gc", "gid"])
        var uin = val(["uin", "qq", "user_id", "uid"])
        let groupCard = (val(["card_type"])?.lowercased() == "group") || trimmed.lowercased().contains("card_type=group")
        if groupCard {
            if group == nil { group = uin }
            uin = nil
        }
        qq = uin
        let scheme = comps.scheme?.lowercased() ?? ""
        if scheme == "http" || scheme == "https" {
            link = URL(string: trimmed)
        }
    }
    if !trimmed.isEmpty && trimmed.allSatisfy({ $0.isNumber }) && trimmed.count >= 5 && trimmed.count <= 12 {
        qq = trimmed
        group = trimmed
    }
    return QRInfo(raw: trimmed, qq: qq, group: group, link: link)
}

/// 解码 CQ 码/富文本中常见的 HTML 实体（图片链接里的 `&amp;`、`&#44;` 等）
func decodeHTMLEntities(_ input: String) -> String {
    guard input.contains("&") else { return input }
    var out = input
    let named: [(String, String)] = [
        ("&amp;", "&"), ("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\""),
        ("&#39;", "'"), ("&apos;", "'"), ("&#44;", ","), ("&#91;", "["),
        ("&#93;", "]"), ("&#123;", "{"), ("&#125;", "}"), ("&#58;", ":"),
        ("&#61;", "="), ("&#38;", "&"), ("&#10;", "\n"), ("&#13;", "")
    ]
    for (k, v) in named { out = out.replacingOccurrences(of: k, with: v) }
    // 处理十进制/十六进制数字实体
    var result = ""
    var i = out.startIndex
    while i < out.endIndex {
        if out[i] == "&", let semi = out[i...].firstIndex(of: ";"),
           out.distance(from: i, to: semi) <= 10 {
            let body = String(out[out.index(after: i)..<semi])
            if body.hasPrefix("#") {
                let num = String(body.dropFirst())
                let scalarValue: UInt32?
                if num.lowercased().hasPrefix("x") {
                    scalarValue = UInt32(num.dropFirst(), radix: 16)
                } else {
                    scalarValue = UInt32(num, radix: 10)
                }
                if let v = scalarValue, let scalar = UnicodeScalar(v) {
                    result.append(Character(scalar))
                    i = out.index(after: semi)
                    continue
                }
            }
        }
        result.append(out[i])
        i = out.index(after: i)
    }
    return result
}
