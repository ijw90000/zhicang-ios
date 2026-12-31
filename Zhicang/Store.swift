import Foundation
import CryptoKit

@MainActor final class Store: ObservableObject {
  @Published var user: String = ""
  @Published var role: String = ""
  @Published var token: String = ""
  @Published var busy = false
  @Published var msg = ""
  @Published var collections: [String:[Row]] = [:]
  @Published var lastSync: Double = 0
  var genId = ""
  var serverSeq: Double = 0
  var baseline: [String:String] = [:]
  var firstSyncDone = false
  var tombstones: [String:[String:Double]] = [:]
  let authBases = ["https://kg.vi.gs/auth", "https://auth.vi.gs", "https://daming-auth.pages.dev"]
  let syncBase = "https://daming-wms-sync.ijw90000.workers.dev"
  let colls = ["warehouses","materials","records","adjusts","memos","clearedCells","specs"]

  var fileURL: URL {
    FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("zhicang.json")
  }
  init() { load() }

  func load() {
    guard let d = try? Data(contentsOf: fileURL),
          let j = try? JSONDecoder().decode(JSONValue.self, from: d) else { return }
    let o = j.o
    user = o["user"]?.s ?? ""; role = o["role"]?.s ?? ""; token = o["token"]?.s ?? ""
    genId = o["genId"]?.s ?? ""; serverSeq = o["serverSeq"]?.n ?? 0
    lastSync = o["lastSync"]?.n ?? 0
    firstSyncDone = o["firstSyncDone"] == .bool(true)
    if let b = o["baseline"]?.o { baseline = b.mapValues { $0.s } }
    if let t = o["tombstones"]?.o { for (k,v) in t { tombstones[k] = v.o.mapValues { $0.n } } }
    if let c = o["collections"]?.o {
      for k in colls { collections[k] = (c[k]?.a ?? []).map { $0.o } }
    }
  }
  func save() {
    var c: [String:JSONValue] = [:]
    for k in colls { c[k] = .arr((collections[k] ?? []).map { .obj($0) }) }
    let j: JSONValue = .obj([
      "user": .str(user), "role": .str(role), "token": .str(token),
      "genId": .str(genId), "serverSeq": .num(serverSeq), "lastSync": .num(lastSync),
      "firstSyncDone": .bool(firstSyncDone),
      "baseline": .obj(baseline.mapValues { .str($0) }),
      "tombstones": .obj(tombstones.mapValues { .obj($0.mapValues { .num($0) }) }),
      "collections": .obj(c)])
    if let d = try? JSONEncoder().encode(j) { try? d.write(to: fileURL) }
  }

  var warehouses: [Row] { collections["warehouses"] ?? [] }
  var materials: [Row] { collections["materials"] ?? [] }
  var records: [Row] { collections["records"] ?? [] }
  func whName(_ uuid: String) -> String {
    warehouses.first { $0["uuid"]?.s == uuid }?["name"]?.s ?? ""
  }
  // 库存重演：与网页 replayCells 同口径简化版（钳0、调拨封顶、盘点定格、清除标记归零）
  func stockCells() -> [String:[String:Double]] {
    var cells: [String:[String:Double]] = [:]
    func add2(_ mat: String, _ wh: String, _ d: Double) {
      var m = cells[mat] ?? [:]
      let v = (m[wh] ?? 0) + d
      m[wh] = max(0, (v * 1000).rounded() / 1000)
      cells[mat] = m
    }
    let clears = (collections["clearedCells"] ?? []).sorted { ($0["ts"]?.n ?? 0) < ($1["ts"]?.n ?? 0) }
    var ci = 0
    let recs = records.sorted {
      let a = $0["ts"]?.n ?? 0, b = $1["ts"]?.n ?? 0
      if a != b { return a < b }
      return ($0["updatedAt"]?.n ?? 0) < ($1["updatedAt"]?.n ?? 0)
    }
    for r in recs {
      let t = r["ts"]?.n ?? 0
      while ci < clears.count && (clears[ci]["ts"]?.n ?? 0) < t {
        let c = clears[ci]; ci += 1
        if var m = cells[c["materialUuid"]?.s ?? ""] { m[c["warehouseUuid"]?.s ?? ""] = 0; cells[c["materialUuid"]?.s ?? ""] = m }
      }
      let mat = r["materialUuid"]?.s ?? ""
      guard !mat.isEmpty else { continue }
      let qty = r["qty"]?.n ?? 0
      let from = r["whFromUuid"]?.s ?? "", to = r["whToUuid"]?.s ?? ""
      switch r["type"]?.s ?? "" {
      case "IN", "OPENING": add2(mat, to, qty)
      case "OUT", "SCRAP": add2(mat, from, -qty)
      case "TRANSFER":
        let cur = cells[mat]?[from] ?? 0
        let moved = min(qty, max(0, cur))
        if moved > 0 { add2(mat, from, -moved); add2(mat, to, moved) }
      case "STOCKTAKE", "TAKE":
        var m = cells[mat] ?? [:]; m[from] = max(0, qty); cells[mat] = m
      case "TOOL_OUT":
        var remain = qty
        let order = [from] + warehouses.map { $0["uuid"]?.s ?? "" }.filter { $0 != from }.sorted { whName($0) < whName($1) }
        for w in order {
          if remain <= 0 { break }
          let cur = cells[mat]?[w] ?? 0
          let moved = min(remain, max(0, cur))
          if moved > 0 { add2(mat, w, -moved); remain -= moved }
        }
      case "TOOL_IN": add2(mat, from, qty)
      default: break
      }
    }
    return cells
  }
  func totalStock(_ matUuid: String, cells: [String:[String:Double]]) -> Double {
    (cells[matUuid] ?? [:]).values.reduce(0, +)
  }

  func hashPw(_ u: String, _ p: String) -> String {
    let d = SHA256.hash(data: Data("damingwms::\(u)::\(p)".utf8))
    return d.map { String(format: "%02x", $0) }.joined()
  }
  func deviceId() -> String {
    if let v = UserDefaults.standard.string(forKey: "deviceId") { return v }
    let v = "ios-" + UUID().uuidString.prefix(8).lowercased()
    UserDefaults.standard.set(v, forKey: "deviceId")
    return v
  }
  func request(_ url: String, method: String, body: JSONValue?, tok: String?) async throws -> JSONValue {
    var req = URLRequest(url: URL(string: url)!)
    req.httpMethod = method
    req.setValue("application/json", forHTTPHeaderField: "content-type")
    if let tok, !tok.isEmpty { req.setValue(tok, forHTTPHeaderField: "x-token") }
    if let body { req.httpBody = try JSONEncoder().encode(body) }
    req.timeoutInterval = 30
    let (d, _) = try await URLSession.shared.data(for: req)
    return try JSONDecoder().decode(JSONValue.self, from: d)
  }
  func login(_ u: String, _ p: String) async {
    busy = true; defer { busy = false }
    let name = u.trimmingCharacters(in: .whitespaces)
    let body: JSONValue = .obj(["u": .str(name), "p": .str(hashPw(name, p)), "d": .str(deviceId())])
    for base in authBases {
      do {
        let j = try await request(base + "/api/login", method: "POST", body: body, tok: nil)
        if j.o["ok"] == .bool(true) {
          token = j.o["data"]?.o["token"]?.s ?? ""
          let payload = tokenPayload(token)
          user = payload["u"]?.s ?? name
          role = payload["r"]?.s ?? ""
          msg = "登录成功"
          save()
          await syncMerge()
          return
        } else {
          msg = j.o["msg"]?.s ?? "登录失败"
          return
        }
      } catch { continue }
    }
    msg = "无法连接账号服务器"
  }
  func tokenPayload(_ t: String) -> [String:JSONValue] {
    let part = t.split(separator: ".").first.map(String.init) ?? ""
    var s = part.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
    while s.count % 4 != 0 { s += "=" }
    guard let d = Data(base64Encoded: s),
          let j = try? JSONDecoder().decode(JSONValue.self, from: d) else { return [:] }
    return j.o
  }
  func logout() { user = ""; role = ""; token = ""; save() }

  func applyData(_ data: [String:JSONValue]) {
    for k in colls { collections[k] = (data[k]?.a ?? []).map { $0.o } }
    baseline = [:]
    for k in colls where k != "clearedCells" {
      for row in collections[k] ?? [] {
        if let u = row["uuid"]?.s { baseline[u] = JSONValue.obj(row).djb2() }
      }
    }
  }
  func pullDown() async {
    busy = true; defer { busy = false }
    do {
      let j = try await request(syncBase + "/pull", method: "GET", body: nil, tok: token)
      if let data = j.o["data"]?.o {
        applyData(data)
        genId = j.o["genId"]?.s ?? genId
        serverSeq = j.o["serverSeq"]?.n ?? serverSeq
        firstSyncDone = true
        lastSync = Date().timeIntervalSince1970 * 1000
        msg = "已用云端数据覆盖本地"
        save()
      } else { msg = "读取云端失败：" + (j.o["msg"]?.s ?? j.o["error"]?.s ?? "") }
    } catch { msg = "同步失败：网络异常" }
  }
  func syncMerge() async {
    if token.isEmpty { msg = "请先登录"; return }
    if !firstSyncDone && materials.isEmpty && records.isEmpty { await pullDown(); return }
    busy = true; defer { busy = false }
    var c: [String:JSONValue] = [:]
    for k in colls { c[k] = .arr((collections[k] ?? []).map { .obj($0) }) }
    let payload: JSONValue = .obj([
      "account": .str(user), "deviceId": .str(deviceId()), "deviceLabel": .str("iOS原生版"),
      "baseSeq": .num(serverSeq), "genId": .str(genId),
      "clientTime": .num(Date().timeIntervalSince1970 * 1000),
      "collections": .obj(c),
      "deleted": .arr(tombstones.flatMap { coll, m in m.map { .obj(["collection": .str(coll), "uuid": .str($0.key), "deletedAt": .num($0.value)]) } }),
      "baseline": .obj(baseline.mapValues { .str($0) })])
    do {
      let j = try await request(syncBase + "/sync", method: "POST", body: payload, tok: token)
      if let data = j.o["data"]?.o {
        applyData(data)
        genId = j.o["genId"]?.s ?? genId
        serverSeq = j.o["serverSeq"]?.n ?? serverSeq
        firstSyncDone = true
        lastSync = Date().timeIntervalSince1970 * 1000
        msg = "同步完成"
        save()
      } else if j.o["code"]?.s == "gen-changed" {
        msg = "云端已被其他设备覆盖，请在同步页选「云端覆盖本地」"
      } else { msg = "同步失败：" + (j.o["msg"]?.s ?? j.o["error"]?.s ?? "未知") }
    } catch { msg = "同步失败：网络异常" }
  }
  func addRecord(type: String, mat: Row, whUuid: String, qty: Double, recipient: String, reason: String, note: String, whToUuid: String = "", batch: String = "", recipientUnit: String = "") {
    let now = Date().timeIntervalSince1970 * 1000
    var r: Row = [
      "uuid": .str(UUID().uuidString.lowercased()),
      "materialUuid": .str(mat["uuid"]?.s ?? ""),
      "materialName": .str(mat["name"]?.s ?? ""),
      "materialSpec": .str(mat["spec"]?.s ?? ""),
      "materialUnit": .str(mat["unit"]?.s ?? ""),
      "type": .str(type), "qty": .num(qty),
      "recipient": .str(recipient), "recipientUnit": .str(recipientUnit),
      "operator": .str(user), "reason": .str(reason), "note": .str(note),
      "ts": .num(now), "batchUuid": .str(UUID().uuidString.lowercased()),
      "updatedAt": .num(now),
      "whFromUuid": .str(type == "IN" ? "" : whUuid),
      "whToUuid": .str(type == "IN" ? whUuid : "")]
    if type == "TRANSFER" { r["whFromUuid"] = .str(whUuid); r["whToUuid"] = .str(whToUuid) }
    if type == "TOOL_IN" || type == "STOCKTAKE" || type == "SCRAP" || type == "TOOL_OUT" { r["whFromUuid"] = .str(whUuid); r["whToUuid"] = .str("") }
    var recs = records; recs.append(r); collections["records"] = recs
    save()
    Task { await syncMerge() }
  }

  func createMaterial(name: String, spec: String, unit: String, whUuid: String) -> Row {
    let now = Date().timeIntervalSince1970 * 1000
    let m: Row = ["uuid": .str(UUID().uuidString.lowercased()), "name": .str(name), "spec": .str(spec),
      "unit": .str(unit), "category": .str(""), "code": .str(""), "nameEn": .str(""),
      "defaultWarehouseUuid": .str(whUuid), "location": .str(""), "warnQty": .num(0),
      "createdAt": .num(now), "updatedAt": .num(now)]
    var ms = materials; ms.append(m); collections["materials"] = ms; save()
    return m
  }
  // 物资档案新增/编辑（对齐安卓：同名+同规格查重，禁止重复新增）。返回 nil=成功，否则为提示文案。
  func saveMaterial(uuid: String?, code: String, name: String, spec: String, unit: String,
                    category: String, nameEn: String, whUuid: String, location: String,
                    warnQty: Double) -> String? {
    let n = name.trimmingCharacters(in: .whitespaces)
    let sp = spec.trimmingCharacters(in: .whitespaces)
    guard !n.isEmpty else { return "物资名称不能为空" }
    if materials.contains(where: {
      ($0["uuid"]?.s ?? "") != (uuid ?? "")
        && ($0["name"]?.s ?? "").trimmingCharacters(in: .whitespaces) == n
        && ($0["spec"]?.s ?? "").trimmingCharacters(in: .whitespaces) == sp
    }) {
      return uuid == nil
        ? "重复规格物资，禁止重复新增：\(n)（规格 \(sp.isEmpty ? "未填" : sp)）"
        : "已有同名同规格物资：\(n)（规格 \(sp.isEmpty ? "未填" : sp)），不能改成重复档案"
    }
    let now = Date().timeIntervalSince1970 * 1000
    var ms = materials
    if let uuid, let i = ms.firstIndex(where: { $0["uuid"]?.s == uuid }) {
      ms[i]["code"] = .str(code.trimmingCharacters(in: .whitespaces))
      ms[i]["name"] = .str(n)
      ms[i]["spec"] = .str(sp)
      ms[i]["unit"] = .str(unit.trimmingCharacters(in: .whitespaces))
      ms[i]["category"] = .str(category.trimmingCharacters(in: .whitespaces))
      ms[i]["nameEn"] = .str(nameEn.trimmingCharacters(in: .whitespaces))
      ms[i]["defaultWarehouseUuid"] = .str(whUuid)
      ms[i]["location"] = .str(location.trimmingCharacters(in: .whitespaces))
      ms[i]["warnQty"] = .num(warnQty)
      ms[i]["updatedAt"] = .num(now)
    } else {
      ms.append(["uuid": .str(UUID().uuidString.lowercased()),
                 "code": .str(code.trimmingCharacters(in: .whitespaces)),
                 "name": .str(n), "spec": .str(sp),
                 "unit": .str(unit.trimmingCharacters(in: .whitespaces)),
                 "category": .str(category.trimmingCharacters(in: .whitespaces)),
                 "nameEn": .str(nameEn.trimmingCharacters(in: .whitespaces)),
                 "defaultWarehouseUuid": .str(whUuid),
                 "location": .str(location.trimmingCharacters(in: .whitespaces)),
                 "warnQty": .num(warnQty),
                 "createdAt": .num(now), "updatedAt": .num(now)])
    }
    collections["materials"] = ms
    save()
    Task { await syncMerge() }
    return nil
  }
  // 删除物资：走墓碑 tombstones["materials"] 并同步（台账记录保留，不连带删除）
  func deleteMaterial(uuid: String) {
    guard !uuid.isEmpty else { return }
    let now = Date().timeIntervalSince1970 * 1000
    var m = tombstones["materials"] ?? [:]; m[uuid] = now; tombstones["materials"] = m
    collections["materials"] = materials.filter { $0["uuid"]?.s != uuid }
    save()
    Task { await syncMerge() }
  }
  // 领用人历史补全：从台账 recipient 去重，按出现次数倒序
  var recipientHistory: [String] {
    var counts: [String:Int] = [:]
    for r in records {
      let v = (r["recipient"]?.s ?? "").trimmingCharacters(in: .whitespaces)
      if !v.isEmpty { counts[v, default: 0] += 1 }
    }
    return counts.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }.map { $0.key }
  }
  func cloudGet(_ path: String) async -> JSONValue? {
    for base in authBases {
      if let j = try? await request(base + path, method: "GET", body: nil, tok: token), j.o["ok"] == .bool(true) { return j }
    }
    return nil
  }
  func cloudPost(_ path: String, _ body: JSONValue) async -> Bool {
    for base in authBases {
      if let j = try? await request(base + path, method: "POST", body: body, tok: token) { return j.o["ok"] == .bool(true) }
    }
    return false
  }

  var memos: [Row] { (collections["memos"] ?? []).sorted { ($0["updatedAt"]?.n ?? $0["updated"]?.n ?? 0) > ($1["updatedAt"]?.n ?? $1["updated"]?.n ?? 0) } }
  func saveMemo(uuid: String?, content: String) {
    let now = Date().timeIntervalSince1970 * 1000
    var ms = collections["memos"] ?? []
    if let uuid, let i = ms.firstIndex(where: { $0["uuid"]?.s == uuid }) {
      ms[i]["content"] = .str(content); ms[i]["updatedAt"] = .num(now); ms[i]["updated"] = .num(now)
    } else {
      ms.append(["uuid": .str(UUID().uuidString.lowercased()), "content": .str(content),
                 "updatedAt": .num(now), "updated": .num(now)])
    }
    collections["memos"] = ms; save()
    Task { await syncMerge() }
  }
  func deleteMemo(uuid: String) {
    let now = Date().timeIntervalSince1970 * 1000
    var m = tombstones["memos"] ?? [:]; m[uuid] = now; tombstones["memos"] = m
    collections["memos"] = (collections["memos"] ?? []).filter { $0["uuid"]?.s != uuid }
    save()
    Task { await syncMerge() }
  }
  func cloudPost2(_ path: String, _ body: JSONValue) async -> (Bool, String) {
    for base in authBases {
      if let j = try? await request(base + path, method: "POST", body: body, tok: token) {
        return (j.o["ok"] == .bool(true), j.o["msg"]?.s ?? "")
      }
    }
    return (false, "无法连接账号服务器")
  }
}
