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
