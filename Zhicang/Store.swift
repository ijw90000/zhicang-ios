import Foundation
import CryptoKit
#if canImport(UIKit)
import UIKit
#endif

struct LowSpecItem {
  var mat: Row
  var spec: Row?
  var specKey: String
  var stock: Double
  var warn: Double
}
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
  // ---------- 规格级库存重演（v11.96 对齐安卓 stock(material,spec,warehouse) 与网页 replaySpecCells） ----------
  // 格键：物资 uuid -> 规格键 -> 仓库 uuid -> 数量。
  // 规格键 = specs 行 uuid；无规格行时按记录规格文本归一键（trim+小写），空规格用 ""。
  // 口径：入库/期初加、出库/报废减（格钳 0）、调拨按本规格源仓封顶、盘点本规格定格、
  // 工具借出在本规格内瀑布扣减（先记录仓、余量按仓库名升序）、超借余量记负（剩余可借再 max(0,·)）、
  // 工具归还落点：记录仓（现存）→ 同批借出主仓 → 档案默认仓 → 空仓格；清除标记按物资+仓库清全部规格。
  func specKeyOf(_ text: String) -> String {
    text.trimmingCharacters(in: .whitespaces).lowercased()
  }
  func specRows(_ matUuid: String) -> [Row] {
    (collections["specs"] ?? []).filter { ($0["materialUuid"]?.s ?? "") == matUuid }
  }
  func defaultSpecRow(_ matUuid: String) -> Row? {
    let rows = specRows(matUuid)
    return rows.first { $0["isDefault"] == .bool(true) || $0["default"] == .bool(true) } ?? rows.first
  }
  // 记录归属规格键（与网页 resolveSpecId 同口径）：specUuid 命中 → 规格文本匹配 → 默认规格 → 文本键
  func resolveSpecKey(_ r: Row) -> String {
    let matUuid = r["materialUuid"]?.s ?? ""
    let rows = specRows(matUuid)
    if rows.isEmpty { return specKeyOf(r["materialSpec"]?.s ?? r["spec"]?.s ?? "") }
    let su = r["specUuid"]?.s ?? ""
    if !su.isEmpty, rows.contains(where: { ($0["uuid"]?.s ?? "") == su }) { return su }
    let k = specKeyOf(r["materialSpec"]?.s ?? r["spec"]?.s ?? "")
    if !k.isEmpty, let hit = rows.first(where: { specKeyOf($0["spec"]?.s ?? $0["name"]?.s ?? "") == k }) {
      return hit["uuid"]?.s ?? ""
    }
    return defaultSpecRow(matUuid)?["uuid"]?.s ?? ""
  }
  func specRow(forKey key: String, matUuid: String) -> Row? {
    specRows(matUuid).first { ($0["uuid"]?.s ?? "") == key }
  }
  func specCells() -> [String:[String:[String:Double]]] {
    var cells: [String:[String:[String:Double]]] = [:]
    let matByUuid = Dictionary(materials.map { ($0["uuid"]?.s ?? "", $0) }, uniquingKeysWith: { a, _ in a })
    let liveWh = Set(warehouses.map { $0["uuid"]?.s ?? "" }.filter { !$0.isEmpty })
    func round3(_ v: Double) -> Double { (v * 1000).rounded() / 1000 }
    func get(_ mat: String, _ spec: String, _ wh: String) -> Double { cells[mat]?[spec]?[wh] ?? 0 }
    func set(_ mat: String, _ spec: String, _ wh: String, _ v: Double) {
      var bySpec = cells[mat] ?? [:]
      var byWh = bySpec[spec] ?? [:]
      byWh[wh] = round3(v)
      bySpec[spec] = byWh
      cells[mat] = bySpec
    }
    func add(_ mat: String, _ spec: String, _ wh: String, _ d: Double) {
      set(mat, spec, wh, max(0, get(mat, spec, wh) + d))
    }
    func deduct(_ mat: String, _ spec: String, _ wh: String, _ q: Double) -> Double {
      guard q > 0 else { return 0 }
      let moved = min(q, max(0, get(mat, spec, wh)))
      if moved > 0 { add(mat, spec, wh, -moved) }
      return moved
    }
    let recs = records
      .filter { matByUuid[$0["materialUuid"]?.s ?? ""] != nil }
      .sorted {
        let a = $0["ts"]?.n ?? 0, b = $1["ts"]?.n ?? 0
        if a != b { return a < b }
        return ($0["updatedAt"]?.n ?? 0) < ($1["updatedAt"]?.n ?? 0)
      }
    // 已删仓借出守卫预载：该规格在该仓入过库（与网页 inboundWhs 同口径）
    var inbound = Set<String>()
    for r in recs where ["IN", "OPENING"].contains(r["type"]?.s ?? "") {
      let mat = r["materialUuid"]?.s ?? ""
      let w = (r["whToUuid"]?.s ?? "").isEmpty
        ? (matByUuid[mat]?["defaultWarehouseUuid"]?.s ?? "") : (r["whToUuid"]?.s ?? "")
      if !w.isEmpty { inbound.insert(mat + "|" + resolveSpecKey(r) + "|" + w) }
    }
    let clears = (collections["clearedCells"] ?? []).sorted { ($0["ts"]?.n ?? 0) < ($1["ts"]?.n ?? 0) }
    var ci = 0
    func applyClears(_ t: Double, _ includeEqual: Bool) {
      while ci < clears.count && ((clears[ci]["ts"]?.n ?? 0) < t
            || (includeEqual && (clears[ci]["ts"]?.n ?? 0) == t)) {
        let c = clears[ci]; ci += 1
        let mat = c["materialUuid"]?.s ?? "", wh = c["warehouseUuid"]?.s ?? ""
        if var bySpec = cells[mat] {
          for k in Array(bySpec.keys) { bySpec[k]?[wh] = 0 }
          cells[mat] = bySpec
        }
      }
    }
    var toolPrimary: [String:String] = [:]  // batchUuid -> 首个实际扣到量的仓库
    for r in recs {
      let t = r["ts"]?.n ?? 0
      applyClears(t, false)
      let mat = r["materialUuid"]?.s ?? ""
      let spec = resolveSpecKey(r)
      let qty = r["qty"]?.n ?? 0
      let defWh = matByUuid[mat]?["defaultWarehouseUuid"]?.s ?? ""
      let fromRaw = r["whFromUuid"]?.s ?? "", toRaw = r["whToUuid"]?.s ?? ""
      let from = fromRaw.isEmpty ? defWh : fromRaw
      let to = toRaw.isEmpty ? defWh : toRaw
      switch r["type"]?.s ?? "" {
      case "IN", "OPENING":
        add(mat, spec, to, qty)
      case "OUT", "SCRAP":
        add(mat, spec, from, -qty)
      case "TRANSFER":
        if !fromRaw.isEmpty && !toRaw.isEmpty && fromRaw != toRaw {
          let moved = min(qty, max(0, get(mat, spec, fromRaw)))
          if moved > 0 { add(mat, spec, fromRaw, -moved); add(mat, spec, toRaw, moved) }
        }
      case "STOCKTAKE", "TAKE":
        set(mat, spec, from, max(0, qty))
      case "TOOL_OUT":
        let deletedRecordWh = !fromRaw.isEmpty && !liveWh.contains(fromRaw)
        let skip = deletedRecordWh && inbound.contains(mat + "|" + spec + "|" + fromRaw)
        var startWh = from
        if !skip && !startWh.isEmpty && !liveWh.contains(startWh) {
          startWh = liveWh.contains(defWh) ? defWh : ""
        }
        var remain = qty
        var primary = ""
        if !skip {
          let moved0 = deduct(mat, spec, startWh, qty)
          remain -= moved0
          if moved0 > 1e-9 { primary = startWh }
          if remain > 1e-9 {
            let others = (cells[mat]?[spec] ?? [:])
              .filter { $0.key != startWh && $0.value > 1e-9 }
              .map { $0.key }
              .sorted { whName($0) < whName($1) }
            for w in others {
              if remain <= 1e-9 { break }
              let moved = deduct(mat, spec, w, remain)
              remain -= moved
              if primary.isEmpty && moved > 1e-9 { primary = w }
            }
          }
          if remain > 1e-9 {
            // 超借记负：账面无货可扣的余量记到主仓（无主仓记空仓格），归还时正负相抵
            let negWh = startWh.isEmpty ? primary : startWh
            set(mat, spec, negWh, get(mat, spec, negWh) - remain)
            remain = 0
          }
        }
        let batch = r["batchUuid"]?.s ?? ""
        if !batch.isEmpty && !primary.isEmpty { toolPrimary[batch] = primary }
      case "TOOL_IN":
        var landing = (!fromRaw.isEmpty && liveWh.contains(fromRaw)) ? fromRaw : ""
        if landing.isEmpty { landing = toolPrimary[r["batchUuid"]?.s ?? ""] ?? "" }
        if landing.isEmpty && liveWh.contains(defWh) { landing = defWh }
        add(mat, spec, landing, qty)
      default:
        break
      }
      applyClears(t, true)
    }
    while ci < clears.count {
      let c = clears[ci]; ci += 1
      let mat = c["materialUuid"]?.s ?? "", wh = c["warehouseUuid"]?.s ?? ""
      if var bySpec = cells[mat] {
        for k in Array(bySpec.keys) { bySpec[k]?[wh] = 0 }
        cells[mat] = bySpec
      }
    }
    return cells
  }
  // 物资×仓库投影（物资页/盘点/首页总库存口径不变，等于各规格格之和，含工具超借负格）
  func stockCells() -> [String:[String:Double]] {
    var out: [String:[String:Double]] = [:]
    for (mat, bySpec) in specCells() {
      var byWh: [String:Double] = [:]
      for (_, whs) in bySpec {
        for (wh, q) in whs { byWh[wh] = ((byWh[wh] ?? 0) + q) }
      }
      out[mat] = byWh.mapValues { ($0 * 1000).rounded() / 1000 }
    }
    return out
  }
  func totalStock(_ matUuid: String, cells: [String:[String:Double]]) -> Double {
    (cells[matUuid] ?? [:]).values.reduce(0, +)
  }
  // 本行规格全仓库存（安卓 totalSpec）
  func specTotal(_ matUuid: String, _ specKey: String,
                 _ sc: [String:[String:[String:Double]]]) -> Double {
    ((sc[matUuid]?[specKey] ?? [:]).values.reduce(0, +) * 1000).rounded() / 1000
  }
  // 本行规格在某仓剩余（安卓 stockAtSpec）
  func specAt(_ matUuid: String, _ specKey: String, _ wh: String,
              _ sc: [String:[String:[String:Double]]]) -> Double {
    sc[matUuid]?[specKey]?[wh] ?? 0
  }
  // 本行规格剩余可借（安卓 availBorrowSpec：负数归零）
  func specAvailBorrow(_ matUuid: String, _ specKey: String,
                       _ sc: [String:[String:[String:Double]]]) -> Double {
    max(0, specTotal(matUuid, specKey, sc))
  }
  // 台账行货位（安卓 LedgerFragment：调拨优先本笔调入位置，其余规格行位置，再档案位置）
  func recordLocation(_ r: Row) -> String {
    let recLoc = (r["location"]?.s ?? "").trimmingCharacters(in: .whitespaces)
    if (r["type"]?.s ?? "") == "TRANSFER" && !recLoc.isEmpty { return recLoc }
    let matUuid = r["materialUuid"]?.s ?? ""
    if let sp = specRow(forKey: resolveSpecKey(r), matUuid: matUuid) {
      let loc = (sp["location"]?.s ?? "").trimmingCharacters(in: .whitespaces)
      if !loc.isEmpty { return loc }
    }
    if !recLoc.isEmpty { return recLoc }
    let m = materials.first { ($0["uuid"]?.s ?? "") == matUuid }
    return (m?["location"]?.s ?? "").trimmingCharacters(in: .whitespaces)
  }
  // 分规格低库存（安卓 v11.76：规格 warnQty>0 且该规格库存<=预警值；无规格行回落档案预警）
  func lowStockSpecs(_ sc: [String:[String:[String:Double]]]) -> [LowSpecItem] {
    var out: [LowSpecItem] = []
    for m in materials {
      let uuid = m["uuid"]?.s ?? ""
      let rows = specRows(uuid)
      if rows.isEmpty {
        let warn = m["warnQty"]?.n ?? 0
        let stock = specTotal(uuid, specKeyOf(m["spec"]?.s ?? ""), sc)
          + ((sc[uuid] ?? [:]).filter { $0.key != specKeyOf(m["spec"]?.s ?? "") }
              .values.flatMap { $0.values }.reduce(0, +))
        if warn > 0 && stock <= warn { out.append(LowSpecItem(mat: m, spec: nil, specKey: "", stock: stock, warn: warn)) }
      } else {
        for sp in rows {
          let warn = sp["warnQty"]?.n ?? sp["warn"]?.n ?? 0
          guard warn > 0 else { continue }
          let key = sp["uuid"]?.s ?? ""
          let stock = specTotal(uuid, key, sc)
          if stock <= warn { out.append(LowSpecItem(mat: m, spec: sp, specKey: key, stock: stock, warn: warn)) }
        }
      }
    }
    return out.sorted { ($0.warn - $0.stock) > ($1.warn - $1.stock) }
  }
  func isMedMaterial(_ m: Row?) -> Bool {
    guard let m else { return false }
    let c = m["category"]?.s ?? ""
    return c.contains("药品") || c.contains("医药") || (m["name"]?.s ?? "").hasSuffix("【药品】")
  }
  // 药品领用/归还/消耗标记行（安卓 isMedRecord）
  func isMedRecord(_ r: Row) -> Bool {
    let t = r["type"]?.s ?? ""
    guard t == "IN" || t == "OUT" else { return false }
    let note = r["note"]?.s ?? ""
    return note.hasPrefix("【药品领用#") || note.hasPrefix("【药品归还#") || note.hasPrefix("【药品消耗#")
  }
  func isHiddenMedZero(_ r: Row) -> Bool {
    guard (r["type"]?.s ?? "") == "IN" else { return false }
    let note = r["note"]?.s ?? ""
    if note.hasPrefix("【药品消耗#") { return true }
    return (r["qty"]?.n ?? 0) == 0 && note.hasPrefix("【药品归还#")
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
    #if canImport(UIKit)
    let dn = UIDevice.current.model + " " + UIDevice.current.systemName + UIDevice.current.systemVersion
    #else
    let dn = "iOS"
    #endif
    let body: JSONValue = .obj(["u": .str(name), "p": .str(hashPw(name, p)), "d": .str(deviceId()),
                                "dn": .str(dn), "dp": .str("iOS")])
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
  func saveLocalSnapshot() {
    let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
      .appendingPathComponent("snapshots")
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    let f = dir.appendingPathComponent("snap_\(Int(Date().timeIntervalSince1970 * 1000)).json")
    try? exportJSON().write(to: f, atomically: true, encoding: .utf8)
    let all = ((try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? [])
      .filter { $0.lastPathComponent.hasPrefix("snap_") }
      .sorted { $0.lastPathComponent > $1.lastPathComponent }
    for old in all.dropFirst(3) { try? FileManager.default.removeItem(at: old) }
  }
  func pullDown() async {
    if busy { return }
    busy = true; defer { busy = false }
    do {
      let j = try await request(syncBase + "/pull", method: "GET", body: nil, tok: token)
      if let data = j.o["data"]?.o {
        saveLocalSnapshot()
        applyData(data)
        genId = j.o["genId"]?.s ?? genId
        serverSeq = j.o["serverSeq"]?.n ?? serverSeq
        firstSyncDone = true
        lastSync = Date().timeIntervalSince1970 * 1000
        msg = "已用云端数据覆盖本地（覆盖前已存本地快照）"
        save()
      } else { msg = "读取云端失败：" + (j.o["msg"]?.s ?? j.o["error"]?.s ?? "") }
    } catch { msg = "同步失败：网络异常" }
  }
  func syncMerge() async {
    if busy { return }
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
  // 本地覆盖云端（安卓 SyncActivity /push-overwrite；覆盖前云端自动快照）
  func pushOverwrite() async {
    if busy { return }
    if token.isEmpty { msg = "请先登录"; return }
    busy = true; defer { busy = false }
    var c: [String:JSONValue] = [:]
    for k in colls { c[k] = .arr((collections[k] ?? []).map { .obj($0) }) }
    let payload: JSONValue = .obj([
      "format": .str("wms-sync/1"),
      "account": .str(user), "deviceId": .str(deviceId()), "deviceLabel": .str("iOS原生版"),
      "baseSeq": .num(serverSeq),
      "clientTime": .num(Date().timeIntervalSince1970 * 1000),
      "collections": .obj(c),
      "deleted": .arr(tombstones.flatMap { coll, m in m.map { .obj(["collection": .str(coll), "uuid": .str($0.key), "deletedAt": .num($0.value)]) } })])
    do {
      let j = try await request(syncBase + "/push-overwrite", method: "POST", body: payload, tok: token)
      if j.o["data"] != nil || j.o["ok"] == .bool(true) || j.o["genId"] != nil {
        genId = j.o["genId"]?.s ?? genId
        serverSeq = j.o["serverSeq"]?.n ?? serverSeq
        firstSyncDone = true
        lastSync = Date().timeIntervalSince1970 * 1000
        baseline = [:]
        for k in colls where k != "clearedCells" {
          for row in collections[k] ?? [] {
            if let u = row["uuid"]?.s { baseline[u] = JSONValue.obj(row).djb2() }
          }
        }
        msg = "已用本地数据覆盖云端"
        save()
      } else { msg = "覆盖失败：" + (j.o["msg"]?.s ?? j.o["error"]?.s ?? "未知") }
    } catch { msg = "覆盖失败：网络异常（云端未变更）" }
  }
  func addRecord(type: String, mat: Row, whUuid: String, qty: Double, recipient: String, reason: String, note: String, whToUuid: String = "", batch: String = "", recipientUnit: String = "", spec: Row? = nil, location: String = "") {
    let now = Date().timeIntervalSince1970 * 1000
    let specText = spec?["spec"]?.s ?? spec?["name"]?.s ?? mat["spec"]?.s ?? ""
    let unitText = (spec?["unit"]?.s ?? "").isEmpty ? (mat["unit"]?.s ?? "") : (spec?["unit"]?.s ?? "")
    let locText = location.isEmpty ? (spec?["location"]?.s ?? mat["location"]?.s ?? "") : location
    var r: Row = [
      "uuid": .str(UUID().uuidString.lowercased()),
      "materialUuid": .str(mat["uuid"]?.s ?? ""),
      "materialName": .str(mat["name"]?.s ?? ""),
      "materialSpec": .str(specText),
      "materialUnit": .str(unitText),
      "specUuid": .str(spec?["uuid"]?.s ?? ""),
      "location": .str(locText),
      "type": .str(type), "qty": .num(qty),
      "recipient": .str(recipient), "recipientUnit": .str(recipientUnit),
      "operator": .str(user), "reason": .str(reason), "note": .str(note),
      "ts": .num(now), "batchUuid": .str(batch.isEmpty ? UUID().uuidString.lowercased() : batch),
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
  func cloudPostJSON(_ path: String, _ body: JSONValue) async -> JSONValue? {
    for base in authBases {
      if let j = try? await request(base + path, method: "POST", body: body, tok: token) { return j }
    }
    return nil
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
