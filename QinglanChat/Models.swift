import Foundation

// MARK: - 通用响应包装

struct APIErrorBody: Decodable {
    let code: String?
    let message: String?
}

struct APIEnvelope<T: Decodable>: Decodable {
    let ok: Bool
    let data: T?
    let error: APIErrorBody?
}

// MARK: - 弹性数值解码

func flexInt64<K: CodingKey>(_ c: KeyedDecodingContainer<K>, _ k: K) -> Int64? {
    if let v = try? c.decode(Int64.self, forKey: k) { return v }
    if let d = try? c.decode(Double.self, forKey: k) { return Int64(d) }
    if let s = try? c.decode(String.self, forKey: k) {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        if let i = Int64(t) { return i }
        if let d = Double(t) { return Int64(d) }
    }
    return nil
}

func flexInt<K: CodingKey>(_ c: KeyedDecodingContainer<K>, _ k: K) -> Int? {
    return flexInt64(c, k).map { Int($0) }
}

func flexBool<K: CodingKey>(_ c: KeyedDecodingContainer<K>, _ k: K) -> Bool? {
    if let v = try? c.decode(Bool.self, forKey: k) { return v }
    if let i = try? c.decode(Int.self, forKey: k) { return i != 0 }
    if let s = try? c.decode(String.self, forKey: k) { return s == "true" || s == "1" }
    return nil
}

// MARK: - 自己 / 群 / 好友

struct MeData: Codable, Equatable {
    let userId: Int64?
    let nickname: String?
    let avatar: String?
    let online: Bool?
    let latestSeq: Int?
    let serverTime: Int?
}

struct GroupsData: Decodable {
    let groups: [GroupItem]
    let count: Int?
    let latestSeq: Int?
}

struct GroupItem: Codable, Identifiable, Hashable {
    let groupId: Int64
    var groupName: String?
    var remark: String?
    let avatar: String?
    let memberCount: Int?
    let maxMemberCount: Int?
    var lastMessageAt: Int?
    var lastSeq: Int?
    var lastText: String?
    var lastSenderName: String?
    var lastFromSelf: Bool?

    var id: Int64 { groupId }
    var displayName: String {
        if let r = remark, !r.trimmingCharacters(in: .whitespaces).isEmpty { return r }
        if let n = groupName, !n.isEmpty { return n }
        return "群 \(groupId)"
    }
}

struct FriendsData: Decodable {
    let friends: [FriendItem]
    let count: Int?
}

struct FriendItem: Codable, Identifiable, Hashable {
    let userId: Int64
    let nickname: String?
    var remark: String?
    let avatar: String?
    var lastMessageAt: Int?
    var lastSeq: Int?
    var lastText: String?
    var lastSenderName: String?
    var lastFromSelf: Bool?

    enum CodingKeys: String, CodingKey {
        case userId, uin, qq, nickname, remark, avatar
        case lastMessageAt, lastSeq, lastText, lastSenderName, lastFromSelf
    }

    init(userId: Int64, nickname: String?, remark: String?, avatar: String?,
         lastMessageAt: Int? = nil, lastSeq: Int? = nil, lastText: String? = nil,
         lastSenderName: String? = nil, lastFromSelf: Bool? = nil) {
        self.userId = userId
        self.nickname = nickname
        self.remark = remark
        self.avatar = avatar
        self.lastMessageAt = lastMessageAt
        self.lastSeq = lastSeq
        self.lastText = lastText
        self.lastSenderName = lastSenderName
        self.lastFromSelf = lastFromSelf
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard let uid = flexInt64(c, .userId) ?? flexInt64(c, .uin) ?? flexInt64(c, .qq) else {
            throw DecodingError.dataCorruptedError(forKey: .userId, in: c,
                                                   debugDescription: "好友缺少 QQ 号字段")
        }
        self.userId = uid
        self.nickname = try? c.decodeIfPresent(String.self, forKey: .nickname)
        self.remark = try? c.decodeIfPresent(String.self, forKey: .remark)
        self.avatar = try? c.decodeIfPresent(String.self, forKey: .avatar)
        self.lastMessageAt = flexInt(c, .lastMessageAt)
        self.lastSeq = flexInt(c, .lastSeq)
        self.lastText = try? c.decodeIfPresent(String.self, forKey: .lastText)
        self.lastSenderName = try? c.decodeIfPresent(String.self, forKey: .lastSenderName)
        self.lastFromSelf = flexBool(c, .lastFromSelf)
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(userId, forKey: .userId)
        try c.encodeIfPresent(nickname, forKey: .nickname)
        try c.encodeIfPresent(remark, forKey: .remark)
        try c.encodeIfPresent(avatar, forKey: .avatar)
        try c.encodeIfPresent(lastMessageAt, forKey: .lastMessageAt)
        try c.encodeIfPresent(lastSeq, forKey: .lastSeq)
        try c.encodeIfPresent(lastText, forKey: .lastText)
        try c.encodeIfPresent(lastSenderName, forKey: .lastSenderName)
        try c.encodeIfPresent(lastFromSelf, forKey: .lastFromSelf)
    }

    var id: Int64 { userId }
    var displayName: String {
        let r = (remark ?? "").trimmingCharacters(in: .whitespaces)
        if !r.isEmpty { return r }
        if let n = nickname, !n.isEmpty { return n }
        return "QQ \(userId)"
    }
}

/// 好友公开资料（来自 OneBot get_stranger_info，可本地缓存）
struct FriendProfile: Codable, Hashable {
    let userId: Int64
    var nickname: String?
    var remark: String?
    var sex: String?
    var age: Int?
    var birthdayYear: Int?
    var birthdayMonth: Int?
    var birthdayDay: Int?
    var avatar: String?

    enum CodingKeys: String, CodingKey {
        case userId, nickname, remark, sex, age
        case birthdayYear, birthdayMonth, birthdayDay, avatar
    }

    init(userId: Int64, nickname: String? = nil, remark: String? = nil, sex: String? = nil,
         age: Int? = nil, birthdayYear: Int? = nil, birthdayMonth: Int? = nil,
         birthdayDay: Int? = nil, avatar: String? = nil) {
        self.userId = userId
        self.nickname = nickname
        self.remark = remark
        self.sex = sex
        self.age = age
        self.birthdayYear = birthdayYear
        self.birthdayMonth = birthdayMonth
        self.birthdayDay = birthdayDay
        self.avatar = avatar
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.userId = flexInt64(c, .userId) ?? 0
        self.nickname = try? c.decodeIfPresent(String.self, forKey: .nickname)
        self.remark = try? c.decodeIfPresent(String.self, forKey: .remark)
        self.sex = try? c.decodeIfPresent(String.self, forKey: .sex)
        self.age = flexInt(c, .age)
        self.birthdayYear = flexInt(c, .birthdayYear)
        self.birthdayMonth = flexInt(c, .birthdayMonth)
        self.birthdayDay = flexInt(c, .birthdayDay)
        self.avatar = try? c.decodeIfPresent(String.self, forKey: .avatar)
    }

    /// 性别：仅 male/female 视为有效，unknown/空不显示
    var sexText: String? {
        switch (sex ?? "").lowercased() {
        case "male": return "男"
        case "female": return "女"
        default: return nil
        }
    }

    var validAge: Int? {
        guard let a = age, a > 0, a < 150 else { return nil }
        return a
    }

    var birthdayText: String? {
        guard let m = birthdayMonth, let d = birthdayDay, (1...12).contains(m), (1...31).contains(d) else { return nil }
        return "\(m)月\(d)日"
    }

    /// 星座由生日月日本地推算（OneBot 不返回星座字段）
    var constellation: String? {
        guard let m = birthdayMonth, let d = birthdayDay, (1...12).contains(m), (1...31).contains(d) else { return nil }
        let edges: [(month: Int, day: Int, name: String)] = [
            (1, 20, "水瓶座"), (2, 19, "双鱼座"), (3, 21, "白羊座"), (4, 20, "金牛座"),
            (5, 21, "双子座"), (6, 22, "巨蟹座"), (7, 23, "狮子座"), (8, 23, "处女座"),
            (9, 23, "天秤座"), (10, 24, "天蝎座"), (11, 23, "射手座"), (12, 22, "摩羯座")
        ]
        // 先找当月分界：生日 >= 分界日取后一个星座，否则取前一个星座
        for (idx, e) in edges.enumerated() where e.month == m {
            if d >= e.day { return e.name }
            return idx == 0 ? "摩羯座" : edges[idx - 1].name
        }
        return nil
    }

    var constellationText: String? {
        guard let c = constellation else { return nil }
        return c
    }
}

struct FriendRemarkResult: Decodable {
    let userId: Int64
    let remark: String
}

// MARK: - 消息段

struct DynamicCodingKey: CodingKey {
    var stringValue: String
    var intValue: Int?
    init?(stringValue: String) { self.stringValue = stringValue; self.intValue = nil }
    init?(intValue: Int) { self.stringValue = String(intValue); self.intValue = intValue }
}

/// 用于保留消息段里的嵌套对象/数组（例如 inline_keyboard.rows），序列化为紧凑 JSON 字符串存入 values
enum JSONValue: Codable, Hashable {
    case string(String)
    case number(Double)
    case bool(Bool)
    case null
    case array([JSONValue])
    case object([String: JSONValue])

    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .null }
        else if let b = try? c.decode(Bool.self) { self = .bool(b) }
        else if let n = try? c.decode(Double.self) { self = .number(n) }
        else if let s = try? c.decode(String.self) { self = .string(s) }
        else if let a = try? c.decode([JSONValue].self) { self = .array(a) }
        else if let o = try? c.decode([String: JSONValue].self) { self = .object(o) }
        else { self = .null }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .string(let s): try c.encode(s)
        case .number(let n): try c.encode(n)
        case .bool(let b): try c.encode(b)
        case .null: try c.encodeNil()
        case .array(let a): try c.encode(a)
        case .object(let o): try c.encode(o)
        }
    }

    var compactJSON: String {
        let enc = JSONEncoder()
        enc.outputFormatting = [.withoutEscapingSlashes]
        guard let data = try? enc.encode(self) else { return "" }
        return String(data: data, encoding: .utf8) ?? ""
    }
}

struct SegmentData: Codable, Hashable {
    var values: [String: String]

    init(values: [String: String] = [:]) { self.values = values }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: DynamicCodingKey.self)
        var out: [String: String] = [:]
        for key in c.allKeys {
            if let s = try? c.decode(String.self, forKey: key) {
                out[key.stringValue] = s
            } else if let i = try? c.decode(Int64.self, forKey: key) {
                out[key.stringValue] = String(i)
            } else if let b = try? c.decode(Bool.self, forKey: key) {
                out[key.stringValue] = b ? "true" : "false"
            } else if let d = try? c.decode(Double.self, forKey: key) {
                out[key.stringValue] = String(d)
            } else if let nested = try? c.decode(JSONValue.self, forKey: key),
                      nested != .null {
                out[key.stringValue] = nested.compactJSON
            }
        }
        self.values = out
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: DynamicCodingKey.self)
        for (k, v) in values {
            guard let key = DynamicCodingKey(stringValue: k) else { continue }
            try c.encode(v, forKey: key)
        }
    }
}

struct MessageSegment: Codable, Hashable {
    var type: String
    var data: SegmentData

    enum CodingKeys: String, CodingKey { case type, data }

    init(type: String, data: SegmentData) {
        self.type = type
        self.data = data
    }

    init(type: String, file: String) {
        self.type = type
        self.data = SegmentData(values: ["file": file])
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.type = (try? c.decode(String.self, forKey: .type)) ?? ""
        self.data = (try? c.decode(SegmentData.self, forKey: .data)) ?? SegmentData()
    }
}

// MARK: - 消息

struct MessageSender: Codable, Hashable {
    let userId: Int64?
    let nickname: String?
    let card: String?
    let role: String?
    let avatar: String?

    enum CodingKeys: String, CodingKey {
        case userId, nickname, card, role, avatar
    }

    init(userId: Int64?, nickname: String?, card: String? = nil, role: String? = nil, avatar: String? = nil) {
        self.userId = userId
        self.nickname = nickname
        self.card = card
        self.role = role
        self.avatar = avatar
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.userId = flexInt64(c, .userId)
        self.nickname = try? c.decode(String.self, forKey: .nickname)
        self.card = try? c.decode(String.self, forKey: .card)
        self.role = try? c.decode(String.self, forKey: .role)
        self.avatar = try? c.decode(String.self, forKey: .avatar)
    }

    var displayName: String {
        if let card = card, !card.isEmpty { return card }
        if let nickname = nickname, !nickname.isEmpty { return nickname }
        if let uid = userId { return "QQ \(uid)" }
        return "未知"
    }
}

enum QQFaceCatalog {
    struct Face: Hashable {
        let id: String
        let name: String
        /// QQ 空间表情 CDN（qzonestyle.gtimg.cn/qzone/em/e{编号}.gif）里的编号
        let em: String
    }

    /// 来源：QQ 系统表情 ID 对照（共 299 个，实测 qzonestyle.gtimg.cn 可直接访问）
    private static let rawTable =
        "0|惊讶|114;1|撇嘴|101;2|色|102;3|发呆|103;4|得意|104;5|流泪|105;6|害羞|106;7|闭嘴|107;8|睡|108;9|大哭|109;10|尴尬|110;11|发怒|111;" +
        "12|调皮|112;13|呲牙|113;14|微笑|100;15|难过|115;16|酷|116;18|抓狂|118;19|吐|119;20|偷笑|120;21|可爱|121;22|白眼|122;23|傲慢|123;" +
        "24|饥饿|124;25|困|125;26|惊恐|126;27|流汗|127;28|憨笑|128;29|悠闲|129;30|奋斗|130;31|咒骂|131;32|疑问|132;33|嘘|133;34|晕|134;" +
        "35|折磨|135;36|衰|136;37|骷髅|137;38|敲打|138;39|再见|139;41|发抖|193;42|爱情|190;43|跳跳|192;46|猪头|162;49|拥抱|178;53|蛋糕|168;" +
        "56|刀|171;59|便便|174;60|咖啡|160;63|玫瑰|163;64|凋谢|164;66|爱心|166;67|心碎|167;74|太阳|176;75|月亮|175;76|赞|179;77|踩|180;" +
        "78|握手|181;79|胜利|182;85|飞吻|191;86|怄火|194;89|西瓜|156;96|冷汗|117;97|擦汗|140;98|抠鼻|141;99|鼓掌|142;100|糗大了|143;" +
        "101|坏笑|144;102|左哼哼|145;103|右哼哼|146;104|哈欠|147;105|鄙视|148;106|委屈|149;107|快哭了|150;108|阴险|151;109|左亲亲|152;" +
        "110|吓|153;111|可怜|154;112|菜刀|155;114|篮球|158;116|示爱|165;118|抱拳|183;119|勾引|184;120|拳头|185;121|差劲|186;123|NO|188;" +
        "124|OK|189;125|转圈|195;129|挥手|199;137|鞭炮|121002;144|喝彩|121009;146|爆筋|121011;147|棒棒糖|121012;169|手枪|121034;" +
        "171|茶|241;172|眨眼睛|242;173|泪奔|243;174|无奈|244;175|卖萌|245;176|小纠结|246;177|喷血|247;178|斜眼笑|248;179|doge|249;" +
        "181|戳一戳|251;182|笑哭|252;183|我最美|253;185|羊驼|255;187|幽灵|257;201|点赞|271;212|托腮|282;262|脑阔疼|10262;263|沧桑|10263;" +
        "264|捂脸|10264;265|辣眼睛|10265;266|哦哟|10266;267|头秃|10267;268|问号脸|10268;269|暗中观察|10269;270|emm|10270;271|吃瓜|10271;" +
        "272|呵呵哒|10272;273|我酸了|10273;277|汪汪|10277;281|无眼笑|10281;282|敬礼|10282;283|狂笑|10283;284|面无表情|10284;285|摸鱼|10285;" +
        "286|魔鬼笑|10286;287|哦|10287;289|睁眼|10289;293|摸锦鲤|10293;294|期待|10294;295|拿到红包|10295;297|拜谢|10297;298|元宝|10298;" +
        "299|牛啊|10299;300|胖三斤|10300;302|左拜年|10302;303|右拜年|10303;305|右亲亲|10305;306|牛气冲天|10306;307|喵喵|10307;" +
        "311|打call|10311;312|变形|10312;314|仔细分析|10314;317|菜汪|10317;318|崇拜|10318;319|比心|10319;320|庆祝|10320;323|嫌弃|10323;" +
        "324|吃糖|10324;325|惊吓|10325;326|生气|10326;332|举牌牌|10332;333|烟花|10333;334|虎虎生威|10334;336|豹富|10336;337|花朵脸|10337;" +
        "338|我想开了|10338;339|舔屏|10339;341|打招呼|10341;342|酸Q|10342;343|我方了|10343;344|大怨种|10344;345|红包多多|10345;" +
        "346|你真棒棒|10346;347|大展宏兔|10347;349|坚强|10349;350|贴贴|10350;351|敲敲|10351;352|咦|10352;353|拜托|10353;354|尊嘟假嘟|10354;" +
        "355|耶|10355;356|666|10356;357|裂开|10357;358|骰子|10358;359|包剪锤|10359;360|亲亲|10360;361|狗狗笑哭|10361;362|好兄弟|10362;" +
        "363|狗狗可怜|10363;364|超级赞|10364;365|狗狗生气|10365;366|芒狗|10366;367|狗狗疑问|10367;368|奥特笑哭|10368;369|彩虹|10369;" +
        "370|祝贺|10370;371|冒泡|10371;372|气呼呼|10372;373|忙|10373;374|波波流泪|10374;375|超级鼓掌|10375;376|跺脚|10376;377|嗨|10377;" +
        "378|企鹅笑哭|10378;379|企鹅流泪|10379;380|真棒|10380;381|路过|10381;382|emo|10382;383|企鹅爱心|10383;384|晚安|10384;" +
        "385|太气了|10385;386|呜呜呜|10386;387|太好笑|10387;388|太头疼|10388;389|太赞了|10389;390|太头秃|10390;391|太沧桑|10391;" +
        "392|龙年快乐|10392;393|新年中龙|10393;394|新年大龙|10394;395|略略略|10395;396|狼狗|10396;397|抛媚眼|10397;398|超级ok|10398;" +
        "399|tui|10399;400|快乐|10400;401|超级转圈|10401;402|别说话|10402;403|出去玩|10403;404|闪亮登场|10404;405|好运来|10405;" +
        "406|姐是女王|10406;407|我听听|10407;408|臭美|10408;409|送你花花|10409;410|么么哒|10410;411|一起嗨|10411;412|开心|10412;" +
        "413|摇起来|10413;415|划龙舟|10415;416|中龙舟|10416;417|大龙舟|10417;419|火车|10419;420|中火车|10420;421|大火车|10421;" +
        "422|粽于等到你|10422;423|复兴号|10423;424|续标识|10424;425|求放过|10425;426|玩火|10426;427|偷感|10427;428|收到|10428;" +
        "429|蛇年快乐|10429;430|蛇身|10430;431|蛇尾|10431;432|灵蛇献瑞|10432;450|撇嘴|10450;451|色|10451;452|微笑|10452;453|发呆|10453;" +
        "454|得意|10454;455|害羞|10455;456|闭嘴|10456;457|睡|10457;458|我吗|10458;459|优雅|10459;460|硬撑|10460;461|宕机|10461;" +
        "462|无语|10462;463|新年快乐|10463;464|马上到|10464;465|拆红包|10465;466|羞羞哒|10466;467|摇花手|10467;468|失眠|10468;469|坚毅|10469;" +
        "470|马到成功|10470;472|心动|10472;474|给你一拳|10474;475|干饭|10475;476|不是吧|10476;477|你懂的|10477;478|对的对的|10478;" +
        "479|不对不对|10479;480|散味儿|10480;481|学习|10481;482|热化了|10482;483|略|10483;484|比爱心|10484;488|开学大吉|10488;" +
        "494|举杯邀月|10494;495|兔来|10495;496|阴晴圆缺|10496;497|休假了|10497;498|中!|10498;499|观月C位|10499;500|秋秋赏月|10500;" +
        "501|秋秋之约|10501;502|秋秋泛舟|10502;503|秋愿达成|10503;508|马可波罗|10508;509|李白|10509;510|妲己|10510;512|王者召唤|10512;" +
        "515|王者再战|10515;524|朵莉亚|10524"

    private static let store: (byID: [String: Face], byName: [String: Face]) = {
        var byID: [String: Face] = [:]
        var byName: [String: Face] = [:]
        for row in rawTable.split(separator: ";") {
            let parts = row.split(separator: "|", omittingEmptySubsequences: false)
            guard parts.count == 3 else { continue }
            let face = Face(id: String(parts[0]), name: String(parts[1]), em: String(parts[2]))
            byID[face.id] = face
            byName[face.name] = face
        }
        return (byID, byName)
    }()

    static func face(id: String) -> Face? { store.byID[id] }
    static func face(name: String) -> Face? { store.byName[name] }

    /// QQ 表情 CDN 的高清 2x 图（56/64px），原版 e{em}.gif 只有 24px，放大后明显发糊
    static func imageURL(forEm em: String) -> URL? {
        URL(string: "https://qzonestyle.gtimg.cn/qzone/em/e\(em)@2x.gif")
    }

    /// 2x 资源缺失时的兜底原图
    static func fallbackImageURL(forEm em: String) -> URL? {
        URL(string: "https://qzonestyle.gtimg.cn/qzone/em/e\(em).gif")
    }

    /// 把文本里的 [表情] 占位按顺序替换成对应 QQ 表情名（如 [微笑]），
    /// 让预览/引用等纯文本场景也能看到表情名称
    static func normalizeFaceTokens(_ text: String, faceIDs: [String]) -> String {
        guard !text.isEmpty else { return text }
        var out = text
        var queue = faceIDs
        while let range = out.range(of: "[表情]"), !queue.isEmpty {
            let id = queue.removeFirst()
            let name = face(id: id)?.name ?? "表情"
            out.replaceSubrange(range, with: "[\(name)]")
        }
        if !queue.isEmpty {
            let tail = queue.compactMap { id -> String? in
                guard let f = face(id: id) else { return nil }
                return "[\(f.name)]"
            }.joined()
            if !tail.isEmpty { out += tail }
        }
        return out
    }
}

struct ChatMessage: Codable, Hashable, Identifiable {
    let seq: Int?
    let messageId: Int64?
    let messageSeq: Int?
    let messageType: String?
    let groupId: Int64?
    let groupName: String?
    let userId: Int64?
    let selfId: Int64?
    let sender: MessageSender?
    let time: Int?
    let text: String?
    let rawMessage: String?
    let segments: [MessageSegment]?
    let replyTo: Int64?
    let isSelf: Bool?
    let peerId: Int64?
    /// 群事件（入群/退群/禁言/撤回通知等）使用的系统图标；普通消息为 nil
    let systemEventIcon: String?
    /// 本地乐观消息的稳定 id：发送前创建，服务器回执后仍保留，避免气泡重插和勾选动画跳变
    let localId: Int?

    enum CodingKeys: String, CodingKey {
        case seq, messageId, messageSeq, messageType, groupId, groupName
        case userId, selfId, sender, time, text, rawMessage, segments
        case replyTo, isSelf, peerId, systemEventIcon, localId
    }

    init(seq: Int? = nil, messageId: Int64? = nil, messageSeq: Int? = nil, messageType: String? = "group", groupId: Int64? = nil, groupName: String? = nil, userId: Int64? = nil, selfId: Int64? = nil, sender: MessageSender? = nil, time: Int? = nil, text: String? = nil, rawMessage: String? = nil, segments: [MessageSegment]? = nil, replyTo: Int64? = nil, isSelf: Bool? = nil, peerId: Int64? = nil, systemEventIcon: String? = nil, localId: Int? = nil) {
        self.seq = seq
        self.messageId = messageId
        self.messageSeq = messageSeq
        self.messageType = messageType
        self.groupId = groupId
        self.groupName = groupName
        self.userId = userId
        self.selfId = selfId
        self.sender = sender
        self.time = time
        self.text = text
        self.rawMessage = rawMessage
        self.segments = segments
        self.replyTo = replyTo
        self.isSelf = isSelf
        self.peerId = peerId
        self.systemEventIcon = systemEventIcon
        self.localId = localId
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.seq = flexInt(c, .seq)
        self.messageId = flexInt64(c, .messageId)
        self.messageSeq = flexInt(c, .messageSeq)
        self.messageType = try? c.decode(String.self, forKey: .messageType)
        self.groupId = flexInt64(c, .groupId)
        self.groupName = try? c.decode(String.self, forKey: .groupName)
        self.userId = flexInt64(c, .userId)
        self.selfId = flexInt64(c, .selfId)
        self.sender = try? c.decode(MessageSender.self, forKey: .sender)
        self.time = flexInt(c, .time)
        self.text = try? c.decode(String.self, forKey: .text)
        self.rawMessage = try? c.decode(String.self, forKey: .rawMessage)
        self.segments = try? c.decode([MessageSegment].self, forKey: .segments)
        self.replyTo = flexInt64(c, .replyTo)
        self.isSelf = flexBool(c, .isSelf)
        self.peerId = flexInt64(c, .peerId)
        self.systemEventIcon = try? c.decode(String.self, forKey: .systemEventIcon)
        self.localId = nil
    }

    /// 保留本地稳定 id 生成新副本（用于回执替换、实时回声更新）
    func withLocalId(_ localId: Int?) -> ChatMessage {
        ChatMessage(seq: seq, messageId: messageId, messageSeq: messageSeq, messageType: messageType,
                    groupId: groupId, groupName: groupName, userId: userId, selfId: selfId,
                    sender: sender, time: time, text: text, rawMessage: rawMessage,
                    segments: segments, replyTo: replyTo, isSelf: isSelf, peerId: peerId,
                    systemEventIcon: systemEventIcon, localId: localId)
    }

    var id: Int { localId ?? seq ?? Int(messageId ?? 0) }
    var isSystemEvent: Bool { systemEventIcon != nil }
    var isMine: Bool {
        if let isSelf = isSelf { return isSelf }
        if let selfId = selfId {
            if let userId = userId, userId == selfId { return true }
            if let senderId = sender?.userId, senderId == selfId { return true }
        }
        return false
    }

    /// 服务端/OneBot 的 message_sent 或 AI 同账号自动消息可能把 is_self 标成 false，
    /// 这里结合当前登录 QQ 号与 sender 再兜底判定为自己。
    func markingSelf(meId: Int64?) -> ChatMessage {
        guard let me = meId, me > 0 else { return self }
        let senderId = sender?.userId ?? userId
        let isMineNow = isSelf == true
            || senderId == me
            || userId == me
            || (selfId != nil && selfId == senderId)
        guard isMineNow, isSelf != true else { return self }
        return copy(isSelf: true)
    }

    /// 保留全部字段生成副本（用于 AstrBot 合并、消息改写）
    func copy(isSelf: Bool? = nil, text: String? = nil, rawMessage: String? = nil) -> ChatMessage {
        ChatMessage(seq: seq, messageId: messageId, messageSeq: messageSeq, messageType: messageType,
                    groupId: groupId, groupName: groupName, userId: userId, selfId: selfId,
                    sender: sender, time: time, text: text ?? self.text,
                    rawMessage: rawMessage ?? self.rawMessage,
                    segments: segments, replyTo: replyTo, isSelf: isSelf ?? self.isSelf,
                    peerId: peerId, systemEventIcon: systemEventIcon, localId: localId)
    }

    func withDisplayText(_ value: String) -> ChatMessage {
        copy(text: value)
    }

    private var baseDisplayText: String {
        if let contact = contactCard {
            return contact.kind == .group ? "[群名片]" : "[个人名片]"
        }
        if let card = card {
            return card.headline
        }
        if let md = markdownCard {
            return md.previewText
        }
        if forwardSegment != nil {
            return "[聊天记录]"
        }
        if recordSegment != nil {
            return "[语音]"
        }
        if videoSegment != nil {
            return "[视频]"
        }
        if imageSegment != nil {
            return "[图片]"
        }
        if let seg = fileSegment {
            let name = seg.data.values["name"]
                ?? seg.data.values["file"].map { ($0 as NSString).lastPathComponent }
                ?? ""
            return name.isEmpty ? "[文件]" : "[文件] \(name)"
        }
        let raw = text ?? ""
        // 兜底：服务端只给了原始 CQ 码时，把 face 段转成占位符再交给表情目录规范化
        if raw.contains("[CQ:face,") {
            let cleaned = raw.replacingOccurrences(of: "\\[CQ:face,[^\\]]*\\]", with: "[表情]", options: .regularExpression)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !cleaned.isEmpty { return cleaned }
        }
        // 旧服务端会把纯空格文本误标成 [非文本消息]，这里从原始 text 段恢复
        if raw == "[非文本消息]",
           let segText = segments?.first(where: { $0.type == "text" })?.data.values["text"] {
            return segText
        }
        if !raw.isEmpty {
            if raw.contains(where: { !$0.isWhitespace }) {
                return raw.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            // 纯空格也是普通文本消息，保留原样，不再回退成 “[消息]”
            return raw
        }
        if let segText = segments?.first(where: { $0.type == "text" })?.data.values["text"], !segText.isEmpty {
            return segText
        }
        if let seg = segments?.first(where: { $0.type == "contact" }) {
            return (seg.data.values["type"]?.lowercased() == "group") ? "[群名片]" : "[个人名片]"
        }
        if !faceIDs.isEmpty {
            return "[表情]"
        }
        return "[消息]"
    }

    /// 展示文本：把 face 段占位 [表情] 还原成 QQ 表情名（如 [微笑]），供气泡/引用/列表使用
    var displayText: String {
        QQFaceCatalog.normalizeFaceTokens(baseDisplayText, faceIDs: faceIDs)
    }

    /// 消息里的 QQ 系统表情 ID（face 段；缺失时从原始 CQ 码兜底解析）
    var faceIDs: [String] {
        let segIDs = (segments ?? []).filter { $0.type == "face" }.compactMap { $0.data.values["id"] }
        if !segIDs.isEmpty { return segIDs }
        guard let raw = rawMessage ?? text, raw.contains("[CQ:face,") else { return [] }
        guard let re = try? NSRegularExpression(pattern: "\\[CQ:face,[^\\]]*?id=([0-9]+)", options: [.caseInsensitive]) else { return [] }
        let ns = raw as NSString
        let matches = re.matches(in: raw, range: NSRange(location: 0, length: ns.length))
        return matches.compactMap { m in
            m.numberOfRanges > 1 ? ns.substring(with: m.range(at: 1)) : nil
        }
    }

    /// 是否为表情包 / 贴图（OneBot image 段的 sub_type == 1 / summary 标注为表情 / 带 emoji_id）
    var isStickerImage: Bool {
        guard let seg = imageSegment else { return false }
        let subType = seg.data.values["sub_type"] ?? seg.data.values["subtype"] ?? ""
        // QQ 图片子类型：0 普通图片，1 动画表情 / 贴图，7 商城表情
        if subType == "1" || subType == "7" { return true }
        if let summary = seg.data.values["summary"],
           summary.contains("表情") || summary.contains("贴图") { return true }
        if seg.data.values["emoji_id"] != nil || seg.data.values["emoji_package_id"] != nil { return true }
        return false
    }
    var imageSegment: MessageSegment? {
        segments?.first(where: { $0.type == "image" })
    }
    var videoSegment: MessageSegment? {
        segments?.first(where: { $0.type == "video" })
    }
    var fileSegment: MessageSegment? {
        segments?.first(where: { $0.type == "file" })
    }
    var recordSegment: MessageSegment? {
        segments?.first(where: { $0.type == "record" || $0.type == "voice" })
    }
    var forwardSegment: MessageSegment? {
        segments?.first(where: { $0.type == "forward" })
    }
    var replySegment: MessageSegment? {
        segments?.first(where: { $0.type == "reply" })
    }
    var replyMessageId: Int64? {
        if let r = replyTo { return r }
        return replySegment?.data.values["id"].flatMap { Int64($0) }
    }
    var recordURL: String? {
        guard let seg = recordSegment else { return nil }
        return Self.normalizedMediaURL(seg.data.values["url"])
            ?? Self.normalizedMediaURL(seg.data.values["file"])
    }
    var forwardId: String? {
        guard let seg = forwardSegment else { return nil }
        let id = (seg.data.values["id"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return id.isEmpty ? nil : id
    }
    var card: QQCard? { QQCard.parse(from: self) }
    var contactCard: QQContactCard? { QQContactCard.parse(from: self) }
    var markdownCard: QQMarkdownCard? { QQMarkdownCard.parse(from: self) }

    static func normalizedMediaURL(_ raw: String?) -> String? {
        guard let s = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty else { return nil }
        if s.hasPrefix("//") { return "https:" + s }
        if s.lowercased().hasPrefix("http://") || s.lowercased().hasPrefix("https://") { return s }
        if s.hasPrefix("cpmedia:") {
            let id = String(s.dropFirst("cpmedia:".count))
            let base = SettingsStore.shared.normalizedBase.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            return "\(base)/edge/v1/client/media/\(id)?key=\(SettingsStore.shared.edgeKey)"
        }
        if s.hasPrefix("/") {
            let base = SettingsStore.shared.normalizedBase.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            return base + s
        }
        return nil
    }
}

// MARK: - AstrBot 结构化输出解析

/// 解析 AstrBot 的结构化输出协议（如 {"speak":true,"reply":{...},"text":"..."}）。
/// 某些情况下协议 JSON 会被按换行拆成多条消息，这里支持把连续片段合并后再提取 text。
enum AstrbotMessageParser {
    struct Result {
        let text: String
        let complete: Bool
    }

    private static let fencePrefix = try! NSRegularExpression(pattern: "^```(?:json)?\\s*", options: [.caseInsensitive])

    private static func normalize(_ raw: String) -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("```") {
            let ns = s as NSString
            if let m = fencePrefix.firstMatch(in: s, options: [], range: NSRange(location: 0, length: ns.length)) {
                s = ns.replacingCharacters(in: m.range, with: "")
            }
            if let end = s.range(of: "```", options: .backwards) {
                s = String(s[..<end.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        return s
    }

    private static func looksLikeAstrbot(_ s: String) -> Bool {
        if !s.hasPrefix("{") && !s.contains("{\"speak\"") && !s.contains("{ \"speak\"") { return false }
        return s.contains("\"speak\"")
            || s.contains("\"mood_update\"")
            || s.contains("\"personality_update\"")
            || (s.contains("\"text\"") && s.contains("\"reply\""))
    }

    private static func isAstrbotObject(_ obj: [String: Any]) -> Bool {
        if obj["speak"] != nil { return true }
        return obj["text"] != nil && (
            obj["reply"] != nil || obj["mood_update"] != nil
                || obj["personality_update"] != nil || obj["target"] != nil
        )
    }

    private static func cleanupText(_ s: String) -> String {
        s.replacingOccurrences(of: "\r\n", with: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func parse(_ raw: String) -> Result? {
        let normalized = normalize(raw)
        guard looksLikeAstrbot(normalized) else { return nil }
        guard let start = normalized.firstIndex(of: "{") else { return nil }
        let body = String(normalized[start...]).trimmingCharacters(in: .whitespacesAndNewlines)
        if let data = body.data(using: .utf8),
           let obj = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]) as? [String: Any],
           isAstrbotObject(obj) {
            let text = (obj["text"] as? String) ?? ""
            return Result(text: cleanupText(text), complete: true)
        }
        guard let extracted = extractTextField(body) else { return nil }
        return Result(text: cleanupText(extracted), complete: body.hasSuffix("}"))
    }

    static func displayText(_ raw: String) -> String? {
        parse(raw)?.text
    }

    /// 从一个可能被截断的 JSON 字符串中尽量取出 "text" 字段内容
    private static func extractTextField(_ s: String) -> String? {
        guard let keyRange = s.range(of: "\"text\"") else { return nil }
        guard let colon = s.range(of: ":", range: keyRange.upperBound..<s.endIndex) else { return nil }
        var p = colon.upperBound
        while p < s.endIndex, s[p].isWhitespace { p = s.index(after: p) }
        guard p < s.endIndex, s[p] == "\"" else { return nil }
        var out = ""
        var i = s.index(after: p)
        var escaped = false
        while i < s.endIndex {
            let c = s[i]
            if escaped {
                switch c {
                case "n": out.append("\n")
                case "r": out.append("\r")
                case "t": out.append("\t")
                case "\"": out.append("\"")
                case "\\": out.append("\\")
                case "/": out.append("/")
                case "u":
                    let next = s.index(i, offsetBy: 5, limitedBy: s.endIndex)
                    if let next {
                        let hex = String(s[s.index(after: i)..<next])
                        if let code = UInt32(hex, radix: 16), let scalar = UnicodeScalar(code) {
                            out.append(Character(scalar))
                            i = next
                        } else {
                            out.append("u")
                        }
                    } else {
                        out.append("u")
                    }
                default:
                    out.append(c)
                }
                escaped = false
            } else if c == "\\" {
                escaped = true
            } else if c == "\"" {
                break
            } else {
                out.append(c)
            }
            i = s.index(after: i)
        }
        return out
    }

    /// 连续的同发送者消息中，如果第一条是未闭合的 AstrBot JSON 片段，
    /// 则向后拼接后续文本消息直到 JSON 完整，并合并成一条只显示 text 的消息。
    static func mergeMessages(_ messages: [ChatMessage],
                              sameSender: (ChatMessage, ChatMessage) -> Bool) -> [ChatMessage] {
        guard !messages.isEmpty else { return messages }
        var changed = false
        var out: [ChatMessage] = []
        var i = 0
        while i < messages.count {
            let m = messages[i]
            let first = m.systemEventIcon == nil ? parse(m.displayText) : nil
            guard let first else {
                out.append(m)
                i += 1
                continue
            }
            if first.complete {
                if first.text != m.displayText {
                    out.append(m.withDisplayText(first.text))
                    changed = true
                } else {
                    out.append(m)
                }
                i += 1
                continue
            }
            var combined = m.displayText
            var parsed = first
            var consumed = 1
            var j = i + 1
            while j < messages.count && j - i <= 8 {
                let nxt = messages[j]
                if nxt.systemEventIcon != nil || !sameSender(m, nxt) { break }
                if (nxt.segments ?? []).contains(where: { $0.type != "text" }) { break }
                combined += "\n" + nxt.displayText
                if let candidate = parse(combined) {
                    parsed = candidate
                    consumed = j - i + 1
                    if candidate.complete { break }
                }
                j += 1
            }
            if consumed > 1 && parsed.complete {
                out.append(m.withDisplayText(parsed.text))
                changed = true
                i += consumed
            } else {
                out.append(m.withDisplayText(first.text))
                changed = true
                i += 1
            }
        }
        return changed ? out : messages
    }
}

// MARK: - OneBot message_sent / 原始事件消息解析

private func qlObjString(_ v: Any?) -> String? {
    if let s = v as? String { return s }
    if let n = v as? NSNumber { return n.stringValue }
    return nil
}

private func qlObjInt64(_ v: Any?) -> Int64? {
    if let i = v as? Int64 { return i }
    if let i = v as? Int { return Int64(i) }
    if let n = v as? NSNumber { return n.int64Value }
    if let s = v as? String { return Int64(s.trimmingCharacters(in: .whitespacesAndNewlines)) }
    return nil
}

private func qlObjInt(_ v: Any?) -> Int? { qlObjInt64(v).map { Int($0) } }

private func qlObjBool(_ v: Any?) -> Bool? {
    if let b = v as? Bool { return b }
    if let n = v as? NSNumber { return n.intValue != 0 }
    if let s = v as? String { return s == "true" || s == "1" }
    return nil
}

private func qlCQDecode(_ raw: String) -> String {
    var s = raw
    let pairs = [("&#44;", ","), ("&#91;", "["), ("&#93;", "]"), ("&#95;", "_"),
                 ("&#39;", "'"), ("&#039;", "'"), ("&quot;", "\""),
                 ("&lt;", "<"), ("&gt;", ">"), ("&amp;", "&")]
    for _ in 0..<2 {
        for (k, v) in pairs { s = s.replacingOccurrences(of: k, with: v) }
    }
    return s
}

private func qlValueString(_ v: Any) -> String? {
    if let s = v as? String { return s }
    if let n = v as? NSNumber { return n.stringValue }
    if JSONSerialization.isValidJSONObject(v),
       let data = try? JSONSerialization.data(withJSONObject: v),
       let s = String(data: data, encoding: .utf8) {
        return s
    }
    return nil
}

extension MessageSegment {
    static func parseAnySegments(_ raw: Any?) -> [MessageSegment]? {
        guard let arr = raw as? [[String: Any]] else { return nil }
        return arr.compactMap { obj in
            let type = qlObjString(obj["type"]) ?? ""
            guard !type.isEmpty else { return nil }
            var values: [String: String] = [:]
            if let data = obj["data"] as? [String: Any] {
                for (k, v) in data {
                    if let s = qlValueString(v) { values[k] = s }
                }
            } else if let s = obj["data"] as? String {
                values["data"] = s
            }
            return MessageSegment(type: type, data: SegmentData(values: values))
        }
    }

    static func parseCQString(_ raw: String) -> [MessageSegment] {
        var out: [MessageSegment] = []
        var cursor = raw.startIndex
        while let start = raw.range(of: "[CQ:", range: cursor..<raw.endIndex) {
            if start.lowerBound > cursor {
                let text = qlCQDecode(String(raw[cursor..<start.lowerBound]))
                if !text.isEmpty {
                    out.append(MessageSegment(type: "text", data: SegmentData(values: ["text": text])))
                }
            }
            guard let end = raw.range(of: "]", range: start.upperBound..<raw.endIndex) else {
                let text = qlCQDecode(String(raw[start.lowerBound...]))
                if !text.isEmpty {
                    out.append(MessageSegment(type: "text", data: SegmentData(values: ["text": text])))
                }
                return out
            }
            let body = String(raw[start.upperBound..<end.lowerBound])
            let parts = body.split(separator: ",", omittingEmptySubsequences: false).map(String.init)
            let type = (parts.first ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            var values: [String: String] = [:]
            for part in parts.dropFirst() {
                guard let eq = part.firstIndex(of: "=") else { continue }
                let key = String(part[..<eq]).trimmingCharacters(in: .whitespacesAndNewlines)
                let value = qlCQDecode(String(part[part.index(after: eq)...]))
                values[key] = value
            }
            if !type.isEmpty {
                out.append(MessageSegment(type: type, data: SegmentData(values: values)))
            }
            cursor = end.upperBound
        }
        if cursor < raw.endIndex {
            let text = qlCQDecode(String(raw[cursor...]))
            if !text.isEmpty {
                out.append(MessageSegment(type: "text", data: SegmentData(values: ["text": text])))
            }
        }
        return out
    }

    static func plainText(fromCQ raw: String) -> String {
        parseCQString(raw).compactMap { seg -> String? in
            switch seg.type {
            case "text": return seg.data.values["text"]
            case "face":
                let name = seg.data.values["id"].flatMap { QQFaceCatalog.face(id: $0)?.name } ?? "表情"
                return "[\(name)]"
            case "image": return "[图片]"
            case "record", "voice": return "[语音]"
            case "video": return "[视频]"
            case "file": return seg.data.values["name"].map { "[文件] \($0)" } ?? "[文件]"
            case "forward": return "[聊天记录]"
            case "json", "markdown", "xml": return "[卡片消息]"
            default: return nil
            }
        }.joined()
    }
}

extension ChatMessage {
    /// 兼容 OneBot message_sent / 原始 message 数组 / 纯 CQ 文本事件。
    static func fromOneBotEvent(_ ev: [String: Any], forceSelf: Bool = false, meId: Int64? = nil) -> ChatMessage? {
        let groupId = qlObjInt64(ev["group_id"]) ?? qlObjInt64(ev["groupId"])
        let userId = qlObjInt64(ev["user_id"]) ?? qlObjInt64(ev["userId"])
        let selfId = qlObjInt64(ev["self_id"])
        let messageType = qlObjString(ev["message_type"]) ?? (groupId != nil ? "group" : "private")

        var segments: [MessageSegment]? = nil
        if let segs = MessageSegment.parseAnySegments(ev["segments"]), !segs.isEmpty {
            segments = segs
        } else if let segs = MessageSegment.parseAnySegments(ev["message"]), !segs.isEmpty {
            segments = segs
        } else if let raw = qlObjString(ev["raw_message"]) ?? (ev["message"] as? String) {
            let segs = MessageSegment.parseCQString(raw)
            if !segs.isEmpty { segments = segs }
        }

        let segmentText = (segments ?? []).compactMap { seg -> String? in
            guard seg.type == "text" else { return nil }
            return seg.data.values["text"]
        }.joined()
        let rawMessage = qlObjString(ev["raw_message"]) ?? (ev["message"] as? String)
        let rawText = qlObjString(ev["text"])
            ?? (segmentText.isEmpty ? nil : segmentText)
            ?? rawMessage.map { MessageSegment.plainText(fromCQ: $0) }

        let senderDict = ev["sender"] as? [String: Any]
        let sender = senderDict.map { d in
            MessageSender(userId: qlObjInt64(d["user_id"]) ?? qlObjInt64(d["userId"]),
                          nickname: qlObjString(d["nickname"]),
                          card: qlObjString(d["card"]),
                          role: qlObjString(d["role"]),
                          avatar: qlObjString(d["avatar"]))
        }
        let senderId = sender?.userId ?? userId
        let isSelfValue = forceSelf || qlObjBool(ev["is_self"]) == true
            || (meId != nil && (senderId == meId || userId == meId))
            || (selfId != nil && senderId == selfId)

        let messageId = qlObjInt64(ev["message_id"])
        let seq = qlObjInt(ev["seq"] ?? ev["message_seq"])
        if segments == nil && rawText == nil && messageId == nil && seq == nil { return nil }
        let peerId = qlObjInt64(ev["target_id"]) ?? qlObjInt64(ev["peer_id"])
            ?? ((messageType.lowercased() == "private" && userId != nil && userId != selfId && userId != meId) ? userId : nil)
        let reply = (segments ?? []).first(where: { $0.type == "reply" })
        let replyTo = qlObjInt64(ev["reply_to"]) ?? reply?.data.values["id"].flatMap { Int64($0) }
        return ChatMessage(seq: seq, messageId: messageId, messageSeq: seq,
                           messageType: messageType, groupId: groupId, groupName: nil,
                           userId: userId, selfId: selfId, sender: sender,
                           time: qlObjInt(ev["time"]), text: rawText,
                           rawMessage: rawMessage, segments: segments,
                           replyTo: replyTo, isSelf: isSelfValue, peerId: peerId,
                           systemEventIcon: nil, localId: nil)
    }
}

// MARK: - QQ 机器人 Markdown 卡片（markdown + inline_keyboard）

struct QQMarkdownButton: Hashable, Identifiable {
    let label: String
    let data: String?
    let visitedLabel: String?

    var id: String { "\(label)#\(data ?? "")#\(visitedLabel ?? "")" }
}

struct QQMarkdownCard: Hashable {
    /// 已去除版本 token、图片和链接语法的正文（保留强调/引用等轻量 Markdown）
    let content: String
    let imageURL: URL?
    let rows: [[QQMarkdownButton]]

    var previewText: String {
        let lines = content.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        guard let first = lines.first else {
            return rows.isEmpty ? "[Markdown 卡片]" : "[机器人卡片]"
        }
        let clean = first
            .replacingOccurrences(of: "**", with: "")
            .replacingOccurrences(of: "__", with: "")
            .replacingOccurrences(of: "`", with: "")
            .trimmingCharacters(in: CharacterSet(charactersIn: "# "))
        return clean.isEmpty ? "[机器人卡片]" : clean
    }

    static func parse(from message: ChatMessage) -> QQMarkdownCard? {
        guard let seg = message.segments?.first(where: { $0.type == "markdown" }) else { return nil }
        let raw = seg.data.values["content"] ?? ""
        guard !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        var text = raw

        // 去掉 QQ Markdown 版本声明：[](%7B%22version%22%3A2%7D)
        text = replaceRegex("^\\[\\]\\([^)]*\\)\\s*", in: text, with: "", options: [.anchorsMatchLines])

        // 图片：记录首个尺寸合适的图片作为卡片预览，并从正文中移除
        var bestImage: (url: String, width: Int)?
        let imagePattern = "!\\[([^\\]]*)\\]\\(([^)]+)\\)"
        if let re = try? NSRegularExpression(pattern: imagePattern) {
            let ns = text as NSString
            let matches = re.matches(in: text, range: NSRange(location: 0, length: ns.length))
            for m in matches.reversed() {
                guard m.numberOfRanges >= 3 else { continue }
                let alt = ns.substring(with: m.range(at: 1))
                let url = ns.substring(with: m.range(at: 2)).trimmingCharacters(in: .whitespacesAndNewlines)
                let width = firstInt(in: alt) ?? 0
                if bestImage == nil || (width >= 48 && width > (bestImage?.width ?? 0)) {
                    if bestImage == nil || width >= 48 { bestImage = (url, width) }
                }
                text = (text as NSString).replacingCharacters(in: m.range, with: "")
            }
        }

        // 链接只保留可读文字：[@某人](mqqapi://...) / [按钮文字](mqqapi://...)
        let linkPattern = "\\[((?:\\\\.|[^\\]])*)\\]\\([^)]+\\)"
        if let re = try? NSRegularExpression(pattern: linkPattern) {
            var guardCount = 0
            while guardCount < 400 {
                guardCount += 1
                let ns = text as NSString
                guard let m = re.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)),
                      m.numberOfRanges >= 2 else { break }
                var label = ns.substring(with: m.range(at: 1))
                label = label.replacingOccurrences(of: "\\[", with: "[")
                    .replacingOccurrences(of: "\\]", with: "]")
                text = (text as NSString).replacingCharacters(in: m.range, with: label)
            }
        }

        // 解码少量 HTML 实体
        let pairs = [("&amp;", "&"), ("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\""), ("&#39;", "'")]
        for (k, v) in pairs { text = text.replacingOccurrences(of: k, with: v) }
        text = text.replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        var finalLines = text.components(separatedBy: "\n").map { line -> String in
            var l = line
            while l.hasSuffix(" ") || l.hasSuffix("\t") { l.removeLast() }
            return l
        }
        while let first = finalLines.first, first.trimmingCharacters(in: .whitespaces).isEmpty { finalLines.removeFirst() }
        while let last = finalLines.last, last.trimmingCharacters(in: .whitespaces).isEmpty { finalLines.removeLast() }
        text = finalLines.joined(separator: "\n")
        guard !text.isEmpty || bestImage != nil else { return nil }

        let rows = parseRows(from: message)
        let img = bestImage.flatMap { normalizedImageURL($0.url) }
        return QQMarkdownCard(content: text, imageURL: img, rows: rows)
    }

    private static func parseRows(from message: ChatMessage) -> [[QQMarkdownButton]] {
        guard let kb = message.segments?.first(where: { $0.type == "inline_keyboard" }),
              let raw = kb.data.values["rows"],
              let data = raw.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data, options: []),
              let rawRows = obj as? [[String: Any]] else { return [] }
        return rawRows.compactMap { row -> [QQMarkdownButton]? in
            let buttons = row["buttons"] as? [[String: Any]] ?? []
            let mapped = buttons.compactMap { b -> QQMarkdownButton? in
                let label = (b["label"] as? String) ?? ""
                guard !label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
                let dataValue: String?
                if let s = b["data"] as? String { dataValue = s }
                else if let n = b["data"] as? NSNumber { dataValue = n.stringValue }
                else { dataValue = nil }
                return QQMarkdownButton(label: label, data: dataValue,
                                        visitedLabel: b["visited_label"] as? String)
            }
            return mapped.isEmpty ? nil : mapped
        }
    }

    private static func normalizedImageURL(_ raw: String) -> URL? {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return nil }
        if s.hasPrefix("//") { s = "https:" + s }
        if s.hasPrefix("http://") { s = "https://" + String(s.dropFirst(7)) }
        else if !s.contains("://") { s = "https://" + s }
        return URL(string: s)
    }

    private static func replaceRegex(_ pattern: String, in text: String, with replacement: String,
                                     options: NSRegularExpression.Options = []) -> String {
        guard let re = try? NSRegularExpression(pattern: pattern, options: options) else { return text }
        let ns = text as NSString
        return re.stringByReplacingMatches(in: text, range: NSRange(location: 0, length: ns.length), withTemplate: replacement)
    }

    private static func firstInt(in text: String) -> Int? {
        guard let re = try? NSRegularExpression(pattern: "([0-9]+)px", options: [.caseInsensitive]) else { return nil }
        let ns = text as NSString
        guard let m = re.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)),
              m.numberOfRanges > 1 else { return nil }
        return Int(ns.substring(with: m.range(at: 1)))
    }
}

struct QQCard: Hashable {
    let title: String
    let desc: String
    let tag: String
    let previewURL: URL?
    let jumpURL: URL?

    var headline: String {
        if !title.isEmpty { return title }
        if !desc.isEmpty { return desc }
        return tag.isEmpty ? "卡片消息" : tag
    }

    static func parse(from message: ChatMessage) -> QQCard? {
        if let seg = message.segments?.first(where: { $0.type == "json" || $0.type == "xml" }) {
            let payload = seg.data.values["data"] ?? seg.data.values["content"] ?? seg.data.values["url"] ?? ""
            if seg.type == "json" {
                if let card = parseJSON(payload) { return card }
            } else if let card = parseXML(payload) {
                return card
            }
        }
        if let raw = message.rawMessage, !raw.isEmpty {
            if raw.contains("[CQ:json") || raw.contains("[CQ:xml"),
               let card = parseCQCard(raw) { return card }
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.hasPrefix("{"), let card = parseJSON(trimmed) { return card }
            if trimmed.contains("<msg"), let card = parseXML(trimmed) { return card }
        }
        if let raw = message.text {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.hasPrefix("{"), let card = parseJSON(trimmed) { return card }
            if trimmed.contains("<msg"), let card = parseXML(trimmed) { return card }
        }
        return nil
    }

    // MARK: - JSON 卡片

    private static func parseJSON(_ raw: String) -> QQCard? {
        let cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty, let data = cleaned.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]) else { return nil }
        if let str = obj as? String { return parseJSON(str) }
        guard let root = obj as? [String: Any] else { return nil }
        guard root["meta"] != nil || root["prompt"] != nil || root["app"] != nil else { return nil }

        var meta: [String: Any] = [:]
        var metaKey = ""
        if let metaRoot = root["meta"] as? [String: Any] {
            for key in metaRoot.keys.sorted() {
                guard let dict = metaRoot[key] as? [String: Any] else { continue }
                meta = dict
                metaKey = key
                if dict["title"] == nil, dict["desc"] == nil,
                   let inner = dict.values.compactMap({ $0 as? [String: Any] }).first {
                    meta = inner
                }
                break
            }
        }

        var title = stringValue(meta, ["title"])
        var desc = stringValue(meta, ["desc", "summary", "description"])
        var tag = stringValue(meta, ["tag", "tagName", "source", "appName", "app_name"])
        let preview = stringValue(meta, ["preview", "cover", "picUrl", "pic", "image"])
        let jumpPrimary = stringValue(meta, ["jumpUrl", "qqdocurl", "jump_url", "url", "musicUrl"])
        let jumpFallback = stringValue(meta, ["legacyUrl", "pcJumpUrl"])
        let app = (root["app"] as? String)?.lowercased() ?? ""
        let view = (root["view"] as? String)?.lowercased() ?? ""
        let metaKeyLower = metaKey.lowercased()

        // 群公告卡片（com.tencent.mannounce）：title / text 是 Base64 编码的 UTF-8 文本
        if app.contains("mannounce") || metaKeyLower.contains("mannounce") {
            let decodedTitle = decodeBase64Text(stringValue(meta, ["title"]))
            let decodedBody = decodeBase64Text(stringValue(meta, ["text", "desc", "summary", "content"]))
            if let t = decodedTitle, !t.isEmpty { title = t }
            if let b = decodedBody, !b.isEmpty { desc = b }
            if tag.isEmpty { tag = "群公告" }
        }

        // 腾讯频道 / 群相册卡片（com.tencent.feed.lua）
        if app.contains("feed") || metaKeyLower == "feed" {
            if desc.isEmpty {
                desc = stringValue(meta, ["forwardMessage", "subTitle", "tip"])
            }
            if desc.isEmpty, let isVideo = meta["isVideo"] as? Bool, isVideo {
                desc = "视频"
            }
        }

        // QQ 空间说说（com.tencent.miniapp.lua）
        if app.contains("miniapp.lua") || metaKeyLower == "miniapp" {
            let source = stringValue(meta, ["source"])
            if !source.isEmpty {
                if tag.isEmpty { tag = source }
                else if !tag.contains(source) { tag = "\(tag) · \(source)" }
            }
        }

        // 链接优先取 http(s)，避免 mqzone:// / mqqapi:// 在浏览器无法打开
        let jump: String
        if jumpPrimary.lowercased().hasPrefix("http") {
            jump = jumpPrimary
        } else if jumpFallback.lowercased().hasPrefix("http") {
            jump = jumpFallback
        } else if !jumpPrimary.isEmpty {
            jump = jumpPrimary
        } else {
            jump = jumpFallback
        }

        let isMini = metaKey.hasPrefix("detail") || app.contains("miniapp") || view.contains("miniapp")
        if isMini, !title.isEmpty, !desc.isEmpty {
            // 小程序卡片：title 是应用名（例如“哔哩哔哩”），desc 才是正文标题
            if tag.isEmpty { tag = title }
            title = desc
            desc = ""
        } else if title.isEmpty, desc.isEmpty {
            let prompt = stripPromptPrefix(stringValue(root, ["prompt"]))
            if !prompt.isEmpty { title = prompt }
        }
        if title.isEmpty, !desc.isEmpty {
            title = desc
            desc = ""
        }
        guard !title.isEmpty || !desc.isEmpty else { return nil }
        return QQCard(title: title, desc: desc, tag: tag,
                      previewURL: normalizedURL(preview), jumpURL: normalizedURL(jump))
    }

    // MARK: - XML 卡片（structmsg）

    private static func parseXML(_ raw: String) -> QQCard? {
        let decoded = decodeEntities(raw)
        guard decoded.contains("<msg") || decoded.contains("<item") else { return nil }
        let titleRaw = firstMatch("<title[^>]*>(.*?)</title>", in: decoded) ?? ""
        let summaryRaw = firstMatch("<summary[^>]*>(.*?)</summary>", in: decoded) ?? ""
        let title = cleanXMLText(titleRaw)
        let desc = cleanXMLText(summaryRaw)
        let source = decodeEntities(firstMatch("<source[^>]*name=\"([^\"]*)\"", in: decoded) ?? "")
        let cover = firstMatch("<picture[^>]*cover=\"([^\"]*)\"", in: decoded) ?? ""
        let url = firstMatch("<msg[^>]*url=\"([^\"]*)\"", in: decoded) ?? ""
        let brief = decodeEntities(firstMatch("<msg[^>]*brief=\"([^\"]*)\"", in: decoded) ?? "")
        let action = firstMatch("<msg[^>]*actionData=\"([^\"]*)\"", in: decoded) ?? ""
        let jump = !url.isEmpty ? url : action
        if title.isEmpty && desc.isEmpty && brief.isEmpty && cover.isEmpty { return nil }
        let finalTitle = title.isEmpty ? stripPromptPrefix(brief) : title
        return QQCard(title: finalTitle, desc: desc, tag: source,
                      previewURL: normalizedURL(cover), jumpURL: normalizedURL(jump))
    }

    // MARK: - 兜底：原始 CQ 码

    private static func parseCQCard(_ raw: String) -> QQCard? {
        guard let re = try? NSRegularExpression(pattern: "\\[CQ:(json|xml),([^\\]]*)\\]", options: [.caseInsensitive]) else { return nil }
        let ns = raw as NSString
        guard let m = re.firstMatch(in: raw, options: [], range: NSRange(location: 0, length: ns.length)),
              m.numberOfRanges >= 3 else { return nil }
        let type = ns.substring(with: m.range(at: 1)).lowercased()
        let body = ns.substring(with: m.range(at: 2))
        guard let r = body.range(of: "data=") else { return nil }
        let payload = decodeEntities(String(body[r.upperBound...]))
        return type == "json" ? parseJSON(payload) : parseXML(payload)
    }

    // MARK: - 工具

    private static func stringValue(_ dict: [String: Any], _ keys: [String]) -> String {
        for key in keys {
            if let s = dict[key] as? String {
                let v = decodeEntities(s).trimmingCharacters(in: .whitespacesAndNewlines)
                if !v.isEmpty { return v }
            }
        }
        return ""
    }

    private static func decodeBase64Text(_ raw: String) -> String? {
        let t = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard t.count >= 4 else { return nil }
        let compact = t.replacingOccurrences(of: "\\s+", with: "", options: .regularExpression)
        guard let data = Data(base64Encoded: compact, options: [.ignoreUnknownCharacters]),
              let text = String(data: data, encoding: .utf8),
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return text
    }

    private static func stripPromptPrefix(_ raw: String) -> String {
        let t = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard t.hasPrefix("[") else { return t }
        if let close = t.firstIndex(of: "]") {
            return String(t[t.index(after: close)...]).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return t
    }

    private static func cleanXMLText(_ raw: String) -> String {
        var s = raw
        s = s.replacingOccurrences(of: "<![CDATA[", with: "")
        s = s.replacingOccurrences(of: "]]>", with: "")
        s = s.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
        return decodeEntities(s).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func decodeEntities(_ raw: String) -> String {
        var s = raw
        let pairs = [("&#44;", ","), ("&#91;", "["), ("&#93;", "]"), ("&#95;", "_"),
                     ("&#39;", "'"), ("&#039;", "'"), ("&quot;", "\""),
                     ("&lt;", "<"), ("&gt;", ">"), ("&amp;", "&")]
        for _ in 0..<2 {
            for (k, v) in pairs { s = s.replacingOccurrences(of: k, with: v) }
        }
        return s
    }

    private static func normalizedURL(_ raw: String) -> URL? {
        var s = decodeEntities(raw).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return nil }
        if s.hasPrefix("//") { s = "https:" + s }
        if s.hasPrefix("http://") { s = "https://" + String(s.dropFirst(7)) }
        else if !s.contains("://") { s = "https://" + s }
        return URL(string: s)
    }

    private static func firstMatch(_ pattern: String, in text: String) -> String? {
        guard let re = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive, .dotMatchesLineSeparators]) else { return nil }
        let ns = text as NSString
        guard let m = re.firstMatch(in: text, options: [], range: NSRange(location: 0, length: ns.length)),
              m.numberOfRanges > 1 else { return nil }
        return ns.substring(with: m.range(at: 1))
    }
}

// MARK: - 合并转发聊天记录

struct QQForwardNode: Hashable, Identifiable {
    let senderName: String
    let senderAvatar: String?
    let time: Int
    let text: String
    let imageURL: String?
    let recordFile: String?
    let recordURL: String?

    var id: String {
        "\(senderName)#\(time)#\(text)#\(imageURL ?? "")#\(recordFile ?? "")"
    }

    static func parseList(from data: Any) -> [QQForwardNode] {
        let arr: [[String: Any]]
        if let list = data as? [[String: Any]] {
            arr = list
        } else if let dict = data as? [String: Any] {
            arr = (dict["messages"] as? [[String: Any]]) ?? (dict["message"] as? [[String: Any]]) ?? []
        } else {
            return []
        }
        return arr.map { obj in
            let sender = obj["sender"] as? [String: Any]
            let senderName = nonEmpty(sender?["card"] as? String)
                ?? nonEmpty(sender?["nickname"] as? String)
                ?? (sender?["user_id"].flatMap { jsonInt64($0) }.map { "QQ \($0)" })
                ?? "成员"
            let avatarRaw = nonEmpty(sender?["avatar"] as? String)
            var text = ""
            var imageURL: String?
            var recordFile: String?
            var recordURL: String?
            let segArr = obj["message"] as? [[String: Any]]
            if let segArr {
                for seg in segArr {
                    let type = (seg["type"] as? String ?? "").lowercased()
                    let d = seg["data"] as? [String: Any] ?? [:]
                    switch type {
                    case "text":
                        text += (d["text"] as? String) ?? ""
                    case "face":
                        let name = (d["id"] as? String).flatMap { QQFaceCatalog.face(id: $0)?.name }
                            ?? (d["id"].flatMap { jsonInt64($0) }.flatMap { QQFaceCatalog.face(id: String($0))?.name })
                            ?? (d["text"] as? String)?.trimmingCharacters(in: CharacterSet(charactersIn: "[]"))
                            ?? "表情"
                        text += "[\(name)]"
                    case "image":
                        if imageURL == nil {
                            imageURL = normalizeForwardURL(d["url"] as? String) ?? normalizeForwardURL(d["file"] as? String)
                        }
                        text += "[图片]"
                    case "record":
                        if recordFile == nil { recordFile = d["file"] as? String }
                        if recordURL == nil {
                            recordURL = normalizeForwardURL(d["url"] as? String) ?? normalizeForwardURL(d["file"] as? String)
                        }
                        text += "[语音]"
                    case "video":
                        text += "[视频]"
                    case "file":
                        let name = (d["name"] as? String)
                            ?? (d["file"] as? String)?.components(separatedBy: "/").last
                            ?? ""
                        text += name.isEmpty ? "[文件]" : "[文件] \(name)"
                    case "json", "markdown":
                        text += "[卡片消息]"
                    case "xml":
                        let raw = (d["data"] as? String) ?? ""
                        if let brief = firstRegex("brief=\"([^\"]+)\"", in: raw), !brief.isEmpty {
                            text += brief
                        } else {
                            text += "[聊天记录]"
                        }
                    case "forward":
                        text += "[聊天记录]"
                    default:
                        break
                    }
                }
            } else {
                let raw = (obj["raw_message"] as? String) ?? (obj["content"] as? String) ?? ""
                if !raw.isEmpty {
                    text += raw.replacingOccurrences(of: "\\[CQ:[^\\]]*\\]", with: "[消息]", options: .regularExpression)
                }
            }
            let cleanText = text.trimmingCharacters(in: .whitespacesAndNewlines)
            return QQForwardNode(senderName: senderName,
                                 senderAvatar: avatarRaw,
                                 time: obj["time"].flatMap { jsonInt($0) } ?? 0,
                                 text: cleanText.isEmpty ? "[消息]" : cleanText,
                                 imageURL: imageURL,
                                 recordFile: recordFile,
                                 recordURL: recordURL)
        }
    }

    private static func nonEmpty(_ s: String?) -> String? {
        guard let t = s?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty else { return nil }
        return t
    }

    private static func jsonInt64(_ v: Any?) -> Int64? {
        if let i = v as? Int64 { return i }
        if let i = v as? Int { return Int64(i) }
        if let n = v as? NSNumber { return n.int64Value }
        if let s = v as? String { return Int64(s.trimmingCharacters(in: .whitespacesAndNewlines)) }
        return nil
    }

    private static func jsonInt(_ v: Any?) -> Int? { jsonInt64(v).map { Int($0) } }

    private static func normalizeForwardURL(_ raw: String?) -> String? {
        guard let t = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty else { return nil }
        if t.hasPrefix("cpmedia:") {
            let id = String(t.dropFirst("cpmedia:".count))
            let base = SettingsStore.shared.normalizedBase.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            return "\(base)/edge/v1/client/media/\(id)?key=\(SettingsStore.shared.edgeKey)"
        }
        if t.hasPrefix("//") { return "https:" + t }
        if t.lowercased().hasPrefix("http://") || t.lowercased().hasPrefix("https://") { return t }
        if t.hasPrefix("/") {
            let base = SettingsStore.shared.normalizedBase.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            return base + t
        }
        return nil
    }

    private static func firstRegex(_ pattern: String, in text: String) -> String? {
        guard let re = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
        let ns = text as NSString
        guard let m = re.firstMatch(in: text, options: [], range: NSRange(location: 0, length: ns.length)),
              m.numberOfRanges > 1 else { return nil }
        return ns.substring(with: m.range(at: 1))
    }
}

// MARK: - QQ 个人名片 / 群名片

enum QQContactKind: String, Hashable {
    case qq
    case group

    var label: String { self == .group ? "群名片" : "个人名片" }
    var segmentType: String { rawValue }
}

struct QQContactCard: Hashable {
    let kind: QQContactKind
    let id: Int64
    let name: String?
    let avatar: String?

    var kindLabel: String { kind.label }
    var subtitle: String { kind == .group ? "群号 \(id)" : "QQ \(id)" }
    var segment: MessageSegment {
        MessageSegment(type: "contact", data: SegmentData(values: [
            "type": kind.segmentType,
            "id": String(id)
        ]))
    }

    static func parse(from message: ChatMessage) -> QQContactCard? {
        if let seg = message.segments?.first(where: { $0.type == "contact" }) {
            let rawType = (seg.data.values["type"] ?? "qq").lowercased()
            let kind: QQContactKind = rawType.contains("group") ? .group : .qq
            let rawId = seg.data.values["id"] ?? seg.data.values["qq"] ?? seg.data.values["group_id"]
                ?? seg.data.values["uin"] ?? seg.data.values["user_id"] ?? ""
            if let id = parseID(rawId), id > 0 {
                let name = clean(seg.data.values["name"] ?? seg.data.values["nickname"] ?? seg.data.values["title"])
                let avatar = clean(seg.data.values["avatar"] ?? seg.data.values["url"])
                return QQContactCard(kind: kind, id: id, name: name, avatar: avatar)
            }
        }
        if let seg = message.segments?.first(where: { $0.type == "json" }) {
            let payload = seg.data.values["data"] ?? seg.data.values["content"] ?? ""
            if let card = parseJSON(payload) { return card }
        }
        if let raw = message.rawMessage, !raw.isEmpty {
            if raw.contains("[CQ:contact") { return parseCQContact(raw) }
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.hasPrefix("{"), let card = parseJSON(trimmed) { return card }
            if trimmed.contains("<msg"), let card = parseXMLContact(trimmed) { return card }
        }
        if let raw = message.text {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.hasPrefix("{"), let card = parseJSON(trimmed) { return card }
            if trimmed.contains("<msg"), let card = parseXMLContact(trimmed) { return card }
        }
        return nil
    }

    // MARK: - JSON（SnowLuma / com.tencent.contact.lua / 推荐联系人卡片）

    private static func parseJSON(_ raw: String) -> QQContactCard? {
        let cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty, let data = cleaned.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]) else { return nil }
        if let str = obj as? String { return parseJSON(str) }
        guard let root = obj as? [String: Any] else { return nil }
        let app = (root["app"] as? String)?.lowercased() ?? ""
        let view = (root["view"] as? String)?.lowercased() ?? ""
        let prompt = (root["prompt"] as? String) ?? ""
        let descText = (root["desc"] as? String) ?? ""

        var meta: [String: Any] = [:]
        var metaKey = ""
        if let metaRoot = root["meta"] as? [String: Any] {
            if let c = metaRoot["contact"] as? [String: Any] {
                meta = c; metaKey = "contact"
            } else {
                for key in metaRoot.keys.sorted() {
                    guard let dict = metaRoot[key] as? [String: Any] else { continue }
                    meta = dict; metaKey = key
                    break
                }
            }
        }
        let contactLike = view.contains("contact") || app.contains("contact")
            || metaKey.lowercased().contains("contact")
            || prompt.contains("推荐联系人") || prompt.contains("推荐好友") || prompt.contains("推荐群")
            || prompt.contains("个人名片") || prompt.contains("群名片") || descText.contains("推荐联系人")
        guard contactLike else { return nil }

        let typeRaw = stringValue(meta, ["type", "contactType", "kind"]).lowercased()
        let tagRaw = stringValue(meta, ["tag"])
        let nameRaw = stringValue(meta, ["nickname", "name", "title", "group_name", "groupName"])
        let avatarRaw = stringValue(meta, ["avatar", "preview", "icon", "head", "picUrl"])
        let jumpRaw = stringValue(meta, ["jumpUrl"])
        let pcJumpRaw = stringValue(meta, ["pcJumpUrl"])
        let legacyRaw = stringValue(meta, ["legacyUrl"])

        // QQ 真实群名片/个人名片：jumpUrl / legacyUrl 里带 uin / group_code / card_type；
        // SnowLuma 推荐联系人卡片：meta 里直接带 id/type，或旧格式把 id 放在 meta.contact。
        var idValue: Int64?
        for key in ["id", "uin", "qq", "user_id", "group_id", "groupCode", "group_code", "groupId"] {
            if idValue == nil, let v = strictID(stringValue(meta, [key])) { idValue = v }
        }
        if idValue == nil {
            for url in [jumpRaw, pcJumpRaw, legacyRaw] {
                if idValue != nil { break }
                for key in ["uin", "group_code", "groupCode", "group_id", "groupId"] {
                    if let rawValue = urlParam(url, key), let v = strictID(rawValue) {
                        idValue = v; break
                    }
                }
            }
        }
        if idValue == nil, let v = strictID(stringValue(meta, ["contact"])) { idValue = v }
        if idValue == nil, let nested = meta.values.compactMap({ $0 as? [String: Any] }).first {
            for key in ["id", "uin", "qq", "user_id", "group_id", "groupCode", "group_code", "groupId"] {
                if idValue == nil, let v = strictID(stringValue(nested, [key])) { idValue = v }
            }
        }
        guard let id = idValue, id > 0 else { return nil }

        let hint = [typeRaw, tagRaw, prompt, jumpRaw, pcJumpRaw, legacyRaw]
            .joined(separator: " ").lowercased()
        let isGroup = hint.contains("group") || hint.contains("群")
        let kind: QQContactKind = isGroup ? .group : .qq
        return QQContactCard(kind: kind, id: id,
                             name: clean(nameRaw.isEmpty ? nil : nameRaw),
                             avatar: clean(avatarRaw.isEmpty ? nil : avatarRaw))
    }

    // MARK: - XML 兜底

    private static func parseXMLContact(_ raw: String) -> QQContactCard? {
        let decoded = raw
            .replacingOccurrences(of: "&#44;", with: ",")
            .replacingOccurrences(of: "&#91;", with: "[")
            .replacingOccurrences(of: "&#93;", with: "]")
            .replacingOccurrences(of: "&amp;", with: "&")
        let lower = decoded.lowercased()
        let contactLike = lower.contains("推荐联系人") || lower.contains("个人名片") || lower.contains("群名片")
            || lower.contains("contact.lua") || lower.contains("type=\"contact\"") || lower.contains("qq号")
            || lower.contains("群号")
        guard contactLike, decoded.contains("<msg") else { return nil }
        let title = cleanXMLText(firstMatch("<title[^>]*>(.*?)</title>", in: decoded) ?? "")
        let summary = cleanXMLText(firstMatch("<summary[^>]*>(.*?)</summary>", in: decoded) ?? "")
        let brief = cleanXMLText(firstMatch("brief=\"([^\"]*)\"", in: decoded) ?? "")
        let idSource = summary + " " + brief + " " + decoded
        guard let id = firstID(in: idSource) else { return nil }
        let isGroup = summary.contains("群") || brief.contains("群") || lower.contains("group")
        let cover = clean(firstMatch("<picture[^>]*cover=\"([^\"]*)\"", in: decoded) ?? "") ?? ""
        return QQContactCard(kind: isGroup ? .group : .qq, id: id,
                             name: title.isEmpty ? nil : title,
                             avatar: cover.isEmpty ? nil : cover)
    }

    // MARK: - 原始 CQ 码兜底

    private static func parseCQContact(_ raw: String) -> QQContactCard? {
        guard let re = try? NSRegularExpression(pattern: "\\[CQ:contact,([^\\]]*)\\]", options: [.caseInsensitive]) else { return nil }
        let ns = raw as NSString
        guard let m = re.firstMatch(in: raw, options: [], range: NSRange(location: 0, length: ns.length)),
              m.numberOfRanges > 1 else { return nil }
        let body = ns.substring(with: m.range(at: 1))
        var params: [String: String] = [:]
        for pair in body.components(separatedBy: ",") {
            guard let eq = pair.firstIndex(of: "=") else { continue }
            let k = String(pair[..<eq]).trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let v = String(pair[pair.index(after: eq)...])
            params[k] = v
        }
        guard let id = parseID(params["id"] ?? params["qq"] ?? params["group_id"] ?? "") else { return nil }
        let kind: QQContactKind = (params["type"] ?? "").lowercased().contains("group") ? .group : .qq
        return QQContactCard(kind: kind, id: id, name: nil, avatar: nil)
    }

    // MARK: - 工具

    private static func strictID(_ raw: String) -> Int64? {
        let t = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return nil }
        return Int64(t)
    }

    private static func urlParam(_ url: String, _ name: String) -> String? {
        guard let q = url.firstIndex(of: "?") else { return nil }
        let query = String(url[url.index(after: q)...])
        for pair in query.split(separator: "&") {
            let parts = pair.split(separator: "=", maxSplits: 1).map(String.init)
            guard parts.count == 2 else { continue }
            let k = parts[0].removingPercentEncoding ?? parts[0]
            if k.caseInsensitiveCompare(name) == .orderedSame {
                return parts[1].removingPercentEncoding ?? parts[1]
            }
        }
        return nil
    }

    private static func parseID(_ raw: String) -> Int64? {
        let t = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let v = Int64(t) { return v }
        return firstID(in: t)
    }

    private static func firstID(in text: String) -> Int64? {
        guard let re = try? NSRegularExpression(pattern: "(?<![0-9])([0-9]{5,12})(?![0-9])") else { return nil }
        let ns = text as NSString
        guard let m = re.firstMatch(in: text, options: [], range: NSRange(location: 0, length: ns.length)),
              m.numberOfRanges > 1 else { return nil }
        return Int64(ns.substring(with: m.range(at: 1)))
    }

    private static func clean(_ raw: String?) -> String? {
        guard let raw = raw else { return nil }
        let v = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return v.isEmpty ? nil : v
    }

    private static func stringValue(_ dict: [String: Any], _ keys: [String]) -> String {
        for key in keys {
            if let s = dict[key] as? String {
                let v = s.trimmingCharacters(in: .whitespacesAndNewlines)
                if !v.isEmpty { return v }
            } else if let n = dict[key] as? NSNumber {
                return n.stringValue
            }
        }
        return ""
    }

    private static func cleanXMLText(_ raw: String) -> String {
        var s = raw
        s = s.replacingOccurrences(of: "<![CDATA[", with: "")
        s = s.replacingOccurrences(of: "]]>", with: "")
        s = s.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
        return s.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func firstMatch(_ pattern: String, in text: String) -> String? {
        guard let re = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive, .dotMatchesLineSeparators]) else { return nil }
        let ns = text as NSString
        guard let m = re.firstMatch(in: text, options: [], range: NSRange(location: 0, length: ns.length)),
              m.numberOfRanges > 1 else { return nil }
        return ns.substring(with: m.range(at: 1))
    }
}

// MARK: - OneBot 群事件（WebSocket type=event）

struct OneBotEventFile: Decodable, Hashable {
    let id: String?
    let name: String?
    let size: Int64?
    let busid: Int?
}

/// 兼容 OneBot v11 的 notice / request 事件；解码器使用 convertFromSnakeCase
struct OneBotEvent: Decodable, Hashable {
    let postType: String?
    let messageType: String?
    let subType: String?
    let noticeType: String?
    let requestType: String?
    let groupId: Int64?
    let userId: Int64?
    let operatorId: Int64?
    let targetId: Int64?
    let selfId: Int64?
    let messageId: Int64?
    let time: Int?
    let duration: Int?
    let card: String?
    let comment: String?
    let title: String?
    let file: OneBotEventFile?

    enum CodingKeys: String, CodingKey {
        case postType, messageType, subType, noticeType, requestType
        case groupId, userId, operatorId, targetId, selfId, messageId
        case time, duration, card, comment, title, file
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.postType = try? c.decode(String.self, forKey: .postType)
        self.messageType = try? c.decode(String.self, forKey: .messageType)
        self.subType = try? c.decode(String.self, forKey: .subType)
        self.noticeType = try? c.decode(String.self, forKey: .noticeType)
        self.requestType = try? c.decode(String.self, forKey: .requestType)
        self.groupId = flexInt64(c, .groupId)
        self.userId = flexInt64(c, .userId)
        self.operatorId = flexInt64(c, .operatorId)
        self.targetId = flexInt64(c, .targetId)
        self.selfId = flexInt64(c, .selfId)
        self.messageId = flexInt64(c, .messageId)
        self.time = flexInt(c, .time)
        self.duration = flexInt(c, .duration)
        self.card = try? c.decode(String.self, forKey: .card)
        self.comment = try? c.decode(String.self, forKey: .comment)
        self.title = try? c.decode(String.self, forKey: .title)
        self.file = try? c.decode(OneBotEventFile.self, forKey: .file)
    }
}

struct MessagesData: Decodable {
    let messages: [ChatMessage]
    let hasMore: Bool?
    let nextSeq: Int?
    let latestSeq: Int?
    let groupId: Int64?
    let userId: Int64?
}

struct HistoryData: Decodable {
    let messages: [ChatMessage]
    let count: Int?
}

struct SendResultData: Decodable {
    let messageId: Int64?
    let seq: Int?
    let message: ChatMessage?
}

struct MediaUploadData: Decodable {
    let id: String
    let filename: String?
    let contentType: String?
    let size: Int?
    let kind: String?
    let url: String?
    let onebotPath: String?
    let segment: MessageSegment
}

struct DeleteResultData: Decodable {
    let messageId: Int64?
}

// MARK: - 群成员

struct MemberItem: Codable, Identifiable, Hashable {
    let userId: Int64
    let nickname: String?
    let card: String?
    let avatar: String?
    let role: String?
    let title: String?
    /// 禁言到期时间戳（秒）；0 或已过期表示当前未被禁言
    let shutUpTimestamp: Int64?

    enum CodingKeys: String, CodingKey {
        case userId, nickname, card, avatar, role, title, shutUpTimestamp
    }

    init(userId: Int64, nickname: String? = nil, card: String? = nil, avatar: String? = nil, role: String? = nil, title: String? = nil, shutUpTimestamp: Int64? = nil) {
        self.userId = userId
        self.nickname = nickname
        self.card = card
        self.avatar = avatar
        self.role = role
        self.title = title
        self.shutUpTimestamp = shutUpTimestamp
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.userId = flexInt64(c, .userId) ?? 0
        self.nickname = try? c.decode(String.self, forKey: .nickname)
        self.card = try? c.decode(String.self, forKey: .card)
        self.avatar = try? c.decode(String.self, forKey: .avatar)
        self.role = try? c.decode(String.self, forKey: .role)
        self.title = try? c.decode(String.self, forKey: .title)
        self.shutUpTimestamp = flexInt64(c, .shutUpTimestamp)
    }

    var isBanned: Bool {
        (shutUpTimestamp ?? 0) > Int64(Date().timeIntervalSince1970)
    }

    var id: Int64 { userId }

    var displayName: String {
        if let card = card, !card.trimmingCharacters(in: .whitespaces).isEmpty { return card }
        if let nickname = nickname, !nickname.isEmpty { return nickname }
        return "QQ \(userId)"
    }

    var subtitle: String? {
        if let nickname = nickname, !nickname.isEmpty, nickname != displayName { return nickname }
        if let title = title, !title.isEmpty { return "头衔：\(title)" }
        return nil
    }

    var roleBadge: String? {
        switch role {
        case "owner": return "群主"
        case "admin": return "管理员"
        default: return nil
        }
    }
}

struct GroupMembersData: Decodable {
    let groupId: Int64?
    let members: [MemberItem]
    let count: Int?
}

// MARK: - 群详情 / 群公告 / 精华消息

struct GroupExtraInfo: Codable {
    let groupName: String?
    let groupRemark: String?
    let memberCount: Int
    let maxMemberCount: Int
    let description: String?
    let allShut: Bool
}

struct GroupFileItem: Identifiable, Hashable, Codable {
    let id: String
    let fileId: String
    let busid: Int
    let name: String
    let size: Int64
    let uploadTime: Int
    let uploaderName: String
}

struct GroupFolderItem: Identifiable, Hashable, Codable {
    let id: String
    let folderId: String
    let name: String
    let totalFileCount: Int
    let createTime: Int
    let creatorName: String
}

struct GroupNoticeItem: Identifiable, Hashable, Codable {
    let id: String
    let senderId: Int64?
    let publishTime: Int
    let text: String
    let imageURLs: [String]
}

struct EssenceMessageItem: Identifiable, Hashable, Codable {
    let id: Int64
    let senderId: Int64?
    let senderNick: String
    let time: Int
    let text: String
    let imageURL: String?
}


// MARK: - 控制台概览 / Token / API Key

struct ConsoleOverview: Codable, Equatable {
    let serverTime: Int?
    let bot: ConsoleBotInfo
    let tokens: ConsoleTokens
    let messages: ConsoleMessageStats
    let providers: [ConsoleProvider]

    static let demo = ConsoleOverview(
        serverTime: 1797743200,
        bot: ConsoleBotInfo(
            online: true, userId: 2681167798, nickname: "可乐味の雷碧", onebotOk: true,
            onebotVersion: "SnowLuma 2.2.1", upstreamConnected: true,
            astrbot: ConsoleAstrbotInfo(state: "active", subState: "running", pid: 18422,
                                         uptimeS: 338400, memoryMb: 486.2,
                                         startedAt: "", snowluma: ConsoleSnowlumaInfo(status: "running", startedAt: "")),
            gateway: ConsoleGatewayInfo(uptimeS: 48220, wsClients: 1, upstreamConnected: true, latestSeq: 5140)
        ),
        tokens: ConsoleTokens(
            today: ConsoleTokenUsage(input: 1417595, inputUncached: 883963, inputCached: 533632,
                                     output: 1088, total: 1418683, calls: 28),
            total: ConsoleTokenUsage(input: 86320412, inputUncached: 61590311, inputCached: 24730101,
                                     output: 628840, total: 86949252, calls: 2523),
            last7: [
                ConsoleTokenDay(date: "2026-12-14", input: 8123400, inputCached: 2100400, output: 68020, total: 8191420, calls: 241),
                ConsoleTokenDay(date: "2026-12-15", input: 10223110, inputCached: 3120800, output: 75410, total: 10298520, calls: 318),
                ConsoleTokenDay(date: "2026-12-16", input: 9632100, inputCached: 2890400, output: 70110, total: 9702210, calls: 296),
                ConsoleTokenDay(date: "2026-12-18", input: 11884220, inputCached: 3620800, output: 84220, total: 11968440, calls: 355),
                ConsoleTokenDay(date: "2026-12-19", input: 9902100, inputCached: 3217020, output: 80120, total: 9982220, calls: 301),
                ConsoleTokenDay(date: "2026-12-20", input: 1417595, inputCached: 533632, output: 1088, total: 1418683, calls: 28)
            ]
        ),
        messages: ConsoleMessageStats(gatewayTotal: 5138, gatewayToday: 1122, gatewayApiSent: 0,
                                      gatewayGroups: 28, latestSeq: 5140, repliesBotTotal: 624,
                                      repliesBotToday: 25, llmCompletedTotal: 2523, llmCompletedToday: 25,
                                      llmErrorTotal: 74, incomingPlatformTotal: 12207, incomingPlatformToday: 95),
        providers: [
            ConsoleProvider(target: "provider:deepseek:api_key", providerId: "deepseek", kind: "provider_inline",
                            label: "deepseek", type: "openai_chat_completion", apiBase: "https://api.deepseek.com",
                            model: "deepseek-chat", field: "api_key", keyMasked: "sk-2…eae0（35 位）", keySet: true, enable: true),
            ConsoleProvider(target: "provider:workbuddy:api_key", providerId: "workbuddy", kind: "provider_inline",
                            label: "workbuddy", type: "openai_chat_completion", apiBase: "https://api.workbuddy.cn",
                            model: "workbuddy-large", field: "api_key", keyMasked: "wbk_…5b35（52 位）", keySet: true, enable: true),
            ConsoleProvider(target: "source:openai-responses", providerId: "openai-responses", kind: "provider_source",
                            label: "openai-responses", type: "openai_responses", apiBase: "https://api.openai.com/v1",
                            model: "gpt-5", field: "key", keyMasked: "sk-R…A5z7（51 位）", keySet: true, enable: true)
        ]
    )
}

struct ConsoleBotInfo: Codable, Equatable {
    let online: Bool?
    let userId: Int64?
    let nickname: String?
    let onebotOk: Bool?
    let onebotVersion: String?
    let upstreamConnected: Bool?
    let astrbot: ConsoleAstrbotInfo
    let gateway: ConsoleGatewayInfo
}

struct ConsoleAstrbotInfo: Codable, Equatable {
    let state: String?
    let subState: String?
    let pid: Int?
    let uptimeS: Int?
    let memoryMb: Double?
    let startedAt: String?
    let snowluma: ConsoleSnowlumaInfo?
}

struct ConsoleSnowlumaInfo: Codable, Equatable {
    let status: String?
    let startedAt: String?
}

struct ConsoleGatewayInfo: Codable, Equatable {
    let uptimeS: Int?
    let wsClients: Int?
    let upstreamConnected: Bool?
    let latestSeq: Int?
}

struct ConsoleTokens: Codable, Equatable {
    let today: ConsoleTokenUsage?
    let total: ConsoleTokenUsage?
    let last7: [ConsoleTokenDay]?
}

struct ConsoleTokenUsage: Codable, Equatable {
    let input: Int64?
    let inputUncached: Int64?
    let inputCached: Int64?
    let output: Int64?
    let total: Int64?
    let calls: Int?
}

struct ConsoleTokenDay: Codable, Equatable, Identifiable {
    let date: String
    let input: Int64?
    let inputCached: Int64?
    let output: Int64?
    let total: Int64?
    let calls: Int?
    var id: String { date }
}

struct ConsoleMessageStats: Codable, Equatable {
    let gatewayTotal: Int?
    let gatewayToday: Int?
    let gatewayApiSent: Int?
    let gatewayGroups: Int?
    let latestSeq: Int?
    let repliesBotTotal: Int?
    let repliesBotToday: Int?
    let llmCompletedTotal: Int?
    let llmCompletedToday: Int?
    let llmErrorTotal: Int?
    let incomingPlatformTotal: Int?
    let incomingPlatformToday: Int?
}

struct ConsoleProvider: Codable, Equatable, Identifiable, Hashable {
    let target: String
    let providerId: String?
    let kind: String?
    let label: String?
    let type: String?
    let apiBase: String?
    let model: String?
    let field: String?
    let keyMasked: String?
    let keySet: Bool?
    let enable: Bool?

    enum CodingKeys: String, CodingKey {
        case target, label, type, apiBase, model, field, keyMasked, keySet, enable, kind
        case providerId = "id"
    }

    var id: String { target }
    var displayLabel: String {
        let l = (label ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return l.isEmpty ? (providerId ?? target) : l
    }
    var fieldLabel: String {
        switch field {
        case "api_key": return "API Key"
        case "embedding_api_key": return "Embedding Key"
        case "rerank_api_key": return "Rerank Key"
        case "key": return "Key"
        default: return field ?? "Key"
        }
    }
}

struct ConsoleProviderKeyResult: Decodable {
    let target: String?
    let description: String?
    let keyMasked: String?
    let backup: String?
    let restarted: Bool?
    let restartMessage: String?
}

// MARK: - 入群申请

struct GroupJoinRequestsData: Decodable {
    let requests: [GroupJoinRequestItem]
    let count: Int?
}

struct GroupJoinRequestItem: Codable, Identifiable, Hashable {
    let flag: String
    let userId: Int64
    let nickname: String?
    let avatar: String?
    let message: String?
    let time: Int?
    let requestId: String?

    enum CodingKeys: String, CodingKey {
        case flag, userId, nickname, avatar, message, time, requestId
    }

    init(flag: String, userId: Int64, nickname: String?, avatar: String?,
         message: String?, time: Int? = nil, requestId: String? = nil) {
        self.flag = flag
        self.userId = userId
        self.nickname = nickname
        self.avatar = avatar
        self.message = message
        self.time = time
        self.requestId = requestId
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.flag = (try? c.decode(String.self, forKey: .flag)) ?? ""
        self.userId = flexInt64(c, .userId) ?? 0
        self.nickname = try? c.decodeIfPresent(String.self, forKey: .nickname)
        self.avatar = try? c.decodeIfPresent(String.self, forKey: .avatar)
        self.message = try? c.decodeIfPresent(String.self, forKey: .message)
        self.time = flexInt(c, .time)
        self.requestId = try? c.decodeIfPresent(String.self, forKey: .requestId)
    }

    var id: String { flag }
    var displayName: String {
        let n = (nickname ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return n.isEmpty ? "QQ \(userId)" : n
    }
    var applicationText: String {
        let m = (message ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return m.isEmpty ? "未填写申请信息" : m
    }

    static let demo: [GroupJoinRequestItem] = [
        GroupJoinRequestItem(flag: "demo-1", userId: 2487991427, nickname: "可乐",
                             avatar: "https://q1.qlogo.cn/g?b=qq&nk=2487991427&s=100",
                             message: "我是晚风拉进来的，想进群学一下建筑和红石。", time: 1797742800),
        GroupJoinRequestItem(flag: "demo-2", userId: 3136560962, nickname: "小北",
                             avatar: "https://q1.qlogo.cn/g?b=qq&nk=3136560962&s=100",
                             message: "朋友推荐来的，平时主要玩生存和模组，希望能加入一起玩。", time: 1797741900),
        GroupJoinRequestItem(flag: "demo-3", userId: 3319085316, nickname: "松饼",
                             avatar: "https://q1.qlogo.cn/g?b=qq&nk=3319085316&s=100",
                             message: "想进群看一下群文件和整合包，谢谢管理员。", time: 1797741000)
    ]
}

struct GroupJoinDecisionResult: Decodable {
    let flag: String?
    let approved: Bool?
}

// MARK: - 好友申请

struct FriendRequestsData: Decodable {
    let requests: [FriendRequestItem]
    let count: Int?
}

struct FriendRequestItem: Codable, Identifiable, Hashable {
    let flag: String
    let userId: Int64
    let nickname: String?
    let avatar: String?
    let message: String?
    let time: Int?
    let source: String?

    enum CodingKeys: String, CodingKey {
        case flag, userId, nickname, avatar, message, time, source
    }

    init(flag: String, userId: Int64, nickname: String?, avatar: String?,
         message: String?, time: Int? = nil, source: String? = nil) {
        self.flag = flag
        self.userId = userId
        self.nickname = nickname
        self.avatar = avatar
        self.message = message
        self.time = time
        self.source = source
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.flag = (try? c.decode(String.self, forKey: .flag)) ?? ""
        self.userId = flexInt64(c, .userId) ?? 0
        self.nickname = try? c.decodeIfPresent(String.self, forKey: .nickname)
        self.avatar = try? c.decodeIfPresent(String.self, forKey: .avatar)
        self.message = try? c.decodeIfPresent(String.self, forKey: .message)
        self.time = flexInt(c, .time)
        self.source = try? c.decodeIfPresent(String.self, forKey: .source)
    }

    var id: String { flag }
    var displayName: String {
        let n = (nickname ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return n.isEmpty ? "QQ \(userId)" : n
    }
    var applicationText: String {
        let m = (message ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return m.isEmpty ? "请求添加你为好友" : m
    }

    static let demo: [FriendRequestItem] = [
        FriendRequestItem(flag: "demo-friend-1", userId: 2745018396, nickname: "青柠",
                          avatar: "https://q1.qlogo.cn/g?b=qq&nk=2745018396&s=100",
                          message: "我是群里的青柠，想加你好友一起玩生存。", time: 1797742800, source: "doubt"),
        FriendRequestItem(flag: "demo-friend-2", userId: 3569028262, nickname: "阿屿",
                          avatar: "https://q1.qlogo.cn/g?b=qq&nk=3569028262&s=100",
                          message: "在红石交流群看到你，想请教一下刷铁机的问题。", time: 1797741900, source: "doubt"),
        FriendRequestItem(flag: "demo-friend-3", userId: 193415929, nickname: "小满",
                          avatar: "https://q1.qlogo.cn/g?b=qq&nk=193415929&s=100",
                          message: "", time: 1797741000, source: "event")
    ]
}

struct FriendDecisionResult: Decodable {
    let flag: String?
    let approved: Bool?
}

// MARK: - 会话与路由模型

enum ConversationKey: Hashable {
    case group(Int64)
    case friend(Int64)

    var isGroup: Bool {
        if case .group = self { return true }
        return false
    }
    var peerId: Int64 {
        switch self {
        case .group(let id): return id
        case .friend(let id): return id
        }
    }
}

struct ChatTarget: Hashable {
    let key: ConversationKey
    let title: String
    let avatar: String?
    let isGroup: Bool
}

struct Conversation: Identifiable, Hashable {
    let key: ConversationKey
    let title: String
    let avatar: String?
    let preview: String
    let time: Int?
    let isGroup: Bool

    var id: String {
        switch key {
        case .group(let id): return "g-\(id)"
        case .friend(let id): return "f-\(id)"
        }
    }
}
