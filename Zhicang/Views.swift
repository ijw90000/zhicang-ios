import SwiftUI

// 安卓版配色（现行 11.93）：主色 #2563eb / 背景 #f6f7f9 / 文字 #1f2937 / 红 #dc2626 / 绿 #16a34a
extension Color {
  static let dmBlue = Color(red: 37/255, green: 99/255, blue: 235/255)
  static let dmBg = Color(red: 246/255, green: 247/255, blue: 249/255)
  static let dmText = Color(red: 31/255, green: 41/255, blue: 55/255)
  static let dmRed = Color(red: 220/255, green: 38/255, blue: 38/255)
  static let dmGreen = Color(red: 22/255, green: 163/255, blue: 74/255)
}

struct RootView: View {
  @EnvironmentObject var s: Store
  var body: some View {
    if s.token.isEmpty { LoginView() }
    else {
      TabView {
        MaterialsView().tabItem { Label("物资档案", systemImage: "shippingbox") }
        BizView().tabItem { Label("出入库", systemImage: "arrow.left.arrow.right") }
        LedgerView().tabItem { Label("台账", systemImage: "list.bullet.rectangle") }
        MoreView().tabItem { Label("更多", systemImage: "ellipsis.circle") }
        SyncView().tabItem { Label("同步", systemImage: "arrow.triangle.2.circlepath") }
      }.tint(Color.dmBlue)
    }
  }
}

struct LoginView: View {
  @EnvironmentObject var s: Store
  @State var u = ""
  @State var p = ""
  var body: some View {
    VStack(spacing: 16) {
      Spacer()
      if let icon = UIImage(named: "AppIcon") {
        Image(uiImage: icon).resizable().scaledToFit()
          .frame(width: 96, height: 96).cornerRadius(20)
      } else {
        Image(systemName: "shippingbox.fill").font(.system(size: 56)).foregroundColor(Color.dmBlue)
      }
      Text("大明智仓管家").font(.title.bold()).foregroundColor(Color.dmText)
      Text("云端账号登录 · v11.93").foregroundColor(.secondary)
      TextField("用户名", text: $u).textFieldStyle(.roundedBorder).autocapitalization(.none)
      SecureField("密码", text: $p).textFieldStyle(.roundedBorder)
      Button(s.busy ? "登录中…" : "登录") { Task { await s.login(u, p) } }
        .buttonStyle(.borderedProminent).tint(Color.dmBlue).disabled(s.busy || u.isEmpty || p.isEmpty)
      if !s.msg.isEmpty { Text(s.msg).foregroundColor(Color.dmRed).font(.footnote) }
      Spacer()
    }.padding(28).frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.dmBg)
  }
}

struct MaterialsView: View {
  @EnvironmentObject var s: Store
  @State var q = ""
  @State var onlyStock = false
  @State var showAdd = false
  var body: some View {
    let cells = s.stockCells()
    let list = s.materials.filter { m in
      if onlyStock && s.totalStock(m["uuid"]?.s ?? "", cells: cells) <= 0 { return false }
      if q.isEmpty { return true }
      let hay = [m["name"]?.s ?? "", m["spec"]?.s ?? "", m["code"]?.s ?? "", m["nameEn"]?.s ?? "", m["category"]?.s ?? ""].joined(separator: " ")
      return q.split(separator: " ").allSatisfy { hay.localizedCaseInsensitiveContains(String($0)) }
    }.sorted { ($0["name"]?.s ?? "") < ($1["name"]?.s ?? "") }
    let totals = s.materials.map { s.totalStock($0["uuid"]?.s ?? "", cells: cells) }
    let lowCount = zip(s.materials, totals).filter { $0.1 <= ($0.0["warnQty"]?.n ?? 0) }.count
    let zeroCount = totals.filter { $0 <= 0 }.count
    NavigationView {
      List {
        Section {
          HStack {
            statCell("物资总数", "\(s.materials.count)", Color.dmText)
            statCell("台账", "\(s.records.count)", Color.dmText)
            statCell("低库存", "\(lowCount)", Color.dmRed)
            statCell("零库存", "\(zeroCount)", Color.dmRed)
          }
          NavigationLink("📊 仪表盘 / 库存健康") { DashboardView() }
          NavigationLink("🏭 仓库档案") { WarehouseListView() }
        }
        Toggle("只看有库存", isOn: $onlyStock)
        ForEach(Array(list.enumerated()), id: \.offset) { _, m in
          let total = s.totalStock(m["uuid"]?.s ?? "", cells: cells)
          let warn = m["warnQty"]?.n ?? 0
          let low = total <= warn
          NavigationLink(destination: MaterialDetail(mat: m, cells: cells[m["uuid"]?.s ?? ""] ?? [:])) {
            VStack(alignment: .leading, spacing: 3) {
              HStack {
                Text(m["name"]?.s ?? "").font(.headline)
                  .foregroundColor(low ? Color.dmRed : Color.dmText)
                Spacer()
                Text(fmtQ(total) + (m["unit"]?.s ?? ""))
                  .font(.headline)
                  .foregroundColor(low ? Color.dmRed : Color.dmGreen)
              }
              Text([m["spec"]?.s ?? "", m["category"]?.s ?? "",
                    s.whName(m["defaultWarehouseUuid"]?.s ?? ""),
                    (m["location"]?.s ?? "").isEmpty ? "" : "📍" + (m["location"]?.s ?? ""),
                    low ? "⚠ 低库存（预警 \(fmtQ(warn))）" : ""]
                .filter { !$0.isEmpty }.joined(separator: " · "))
                .font(.caption).foregroundColor(low ? Color.dmRed : .secondary)
            }
          }
          .listRowBackground(low ? Color.dmRed.opacity(0.12) : Color(.systemBackground))
        }
      }
      .navigationTitle("📦 物资档案 (\(list.count))")
      .searchable(text: $q, prompt: "名称/规格/编码")
      .refreshable { await s.syncMerge() }
      .toolbar {
        ToolbarItem(placement: .navigationBarTrailing) {
          Button("➕ 新增") { showAdd = true }
        }
      }
      .sheet(isPresented: $showAdd) { NavigationView { MaterialEditView(mat: nil) } }
    }
  }
}

extension MaterialsView {
  func statCell(_ label: String, _ value: String, _ color: Color) -> some View {
    VStack(spacing: 2) {
      Text(value).font(.headline).foregroundColor(color)
      Text(label).font(.caption).foregroundColor(.secondary)
    }.frame(maxWidth: .infinity)
  }
}

struct MaterialDetail: View {
  @EnvironmentObject var s: Store
  var mat: Row
  var cells: [String:Double]
  @State var confirmDelete = false
  @Environment(\.dismiss) var dismiss
  var m: Row { s.materials.first { $0["uuid"]?.s == mat["uuid"]?.s } ?? mat }
  var body: some View {
    let recs = s.records.filter { $0["materialUuid"]?.s == mat["uuid"]?.s }
      .sorted { ($0["ts"]?.n ?? 0) > ($1["ts"]?.n ?? 0) }
    List {
      Section("档案") {
        row("名称", m["name"]?.s ?? "")
        row("规格", m["spec"]?.s ?? "")
        row("编码", m["code"]?.s ?? "")
        row("单位", m["unit"]?.s ?? "")
        row("分类", m["category"]?.s ?? "")
        row("英文名", m["nameEn"]?.s ?? "")
        row("默认仓", s.whName(m["defaultWarehouseUuid"]?.s ?? ""))
        row("位置", m["location"]?.s ?? "")
        row("预警值", fmtQ(m["warnQty"]?.n ?? 0))
        row("总库存", fmtQ(cells.values.reduce(0, +)) + (m["unit"]?.s ?? ""))
      }
      Section("分仓库存") {
        ForEach(cells.filter { $0.value != 0 }.sorted { s.whName($0.key) < s.whName($1.key) }, id: \.key) { k, v in
          row(s.whName(k).isEmpty ? "未分仓" : s.whName(k), fmtQ(v) + (m["unit"]?.s ?? ""))
        }
      }
      Section("台账 (\(recs.count))") {
        ForEach(Array(recs.prefix(100).enumerated()), id: \.offset) { _, r in
          VStack(alignment: .leading, spacing: 2) {
            Text("\(typeName(r["type"]?.s ?? "")) \(fmtQ(r["qty"]?.n ?? 0))\(r["materialUnit"]?.s ?? "") · \(fmtDate(r["ts"]?.n ?? 0))")
            Text([r["recipient"]?.s ?? "", r["reason"]?.s ?? "", r["note"]?.s ?? ""].filter { !$0.isEmpty }.joined(separator: " · "))
              .font(.caption).foregroundColor(.secondary)
          }
        }
      }
      Section("档案维护") {
        NavigationLink("✏️ 编辑物资") { MaterialEditView(mat: m) }
        Button("🗑 删除物资", role: .destructive) { confirmDelete = true }
      }
    }.navigationTitle(m["name"]?.s ?? "物资")
    .confirmationDialog("删除物资「\(m["name"]?.s ?? "")」？删除会同步到云端，台账记录保留。",
                        isPresented: $confirmDelete, titleVisibility: .visible) {
      Button("删除", role: .destructive) { s.deleteMaterial(uuid: m["uuid"]?.s ?? ""); dismiss() }
      Button("取消", role: .cancel) {}
    }
  }
  func row(_ k: String, _ v: String) -> some View {
    HStack { Text(k).foregroundColor(.secondary); Spacer(); Text(v) }
  }
}

func typeName(_ t: String) -> String {
  ["IN":"入库","OUT":"出库","TRANSFER":"调拨","SCRAP":"报废","STOCKTAKE":"盘点","TOOL_OUT":"工具借出","TOOL_IN":"工具归还","OPENING":"期初"][t] ?? t
}

struct BizView: View {
  @EnvironmentObject var s: Store
  @State var type = "IN"
  @State var q = ""
  @State var mat: Row? = nil
  @State var wh = ""
  @State var qty = ""
  @State var recipient = ""
  @State var reason = ""
  @State var note = ""
  @State var done = ""
  @State var whTo = ""
  @State var autoReason = ""
  var body: some View {
    let cells = s.stockCells()
    NavigationView {
      Form {
        Picker("类型", selection: $type) {
          Text("入库").tag("IN"); Text("出库").tag("OUT"); Text("调拨").tag("TRANSFER")
          Text("报废").tag("SCRAP"); Text("盘点").tag("STOCKTAKE")
          Text("工具借出").tag("TOOL_OUT"); Text("工具归还").tag("TOOL_IN")
        }.onChange(of: type) { _ in applyDefaultReason() }
        Section("选物资") {
          TextField("搜索名称/规格", text: $q)
          if let m = mat {
            HStack { Text("已选：\(m["name"]?.s ?? "") \(m["spec"]?.s ?? "")").bold()
              Spacer(); Button("重选") { mat = nil } }
          } else if !q.isEmpty {
            ForEach(Array(s.materials.filter { m in
              let hit = (m["name"]?.s ?? "").localizedCaseInsensitiveContains(q)
                || (m["spec"]?.s ?? "").localizedCaseInsensitiveContains(q)
                || (m["code"]?.s ?? "").localizedCaseInsensitiveContains(q)
                || (m["nameEn"]?.s ?? "").localizedCaseInsensitiveContains(q)
              if !hit { return false }
              // 出库/借出/调拨/报废不显示零库存物资（对齐安卓出库模式）
              if ["OUT", "TOOL_OUT", "TRANSFER", "SCRAP"].contains(type)
                 && s.totalStock(m["uuid"]?.s ?? "", cells: cells) <= 0 { return false }
              return true
            }.prefix(20).enumerated()), id: \.offset) { _, m in
              Button {
                mat = m
                wh = defaultWarehouse(for: m, cells: cells)
                applyDefaultReason()
              } label: {
                VStack(alignment: .leading, spacing: 2) {
                  Text("\(m["name"]?.s ?? "") \(m["spec"]?.s ?? "")").foregroundColor(Color.dmText)
                  Text("库存 \(fmtQ(s.totalStock(m["uuid"]?.s ?? "", cells: cells)))\(m["unit"]?.s ?? "") · \(s.whName(m["defaultWarehouseUuid"]?.s ?? "")) · 📍\((m["location"]?.s ?? "").isEmpty ? "未填" : (m["location"]?.s ?? ""))")
                    .font(.caption).foregroundColor(.secondary)
                }
              }
            }
          }
        }
        Section("办理") {
          Picker("仓库", selection: $wh) {
            Text("请选择").tag("")
            ForEach(Array(s.warehouses.sorted { ($0["name"]?.s ?? "") < ($1["name"]?.s ?? "") }.enumerated()), id: \.offset) { _, w in
              Text(whLabel(w, cells: cells)).tag(w["uuid"]?.s ?? "")
            }
          }
          if type == "TRANSFER" {
            Picker("调入仓库", selection: $whTo) {
              Text("请选择").tag("")
              ForEach(Array(s.warehouses.enumerated()), id: \.offset) { _, w in
                Text(w["name"]?.s ?? "").tag(w["uuid"]?.s ?? "")
              }
            }
          }
          TextField(type == "STOCKTAKE" ? "实盘数量" : "数量", text: $qty).keyboardType(.decimalPad)
          if type == "OUT" || type == "TOOL_OUT" {
            TextField("领用人/借用人", text: $recipient)
            RecipientHistory(text: $recipient)
          }
          TextField("事由", text: $reason)
          TextField("备注", text: $note)
          Button("提交\(typeName(type))") {
            guard let m = mat, let n = Double(qty), n >= 0, !wh.isEmpty, type == "STOCKTAKE" || n > 0 else { done = "请选物资、仓库并填数量"; return }
            if type == "TRANSFER" && (whTo.isEmpty || whTo == wh) { done = "请选择不同的调入仓库"; return }
            if ["OUT","TRANSFER","SCRAP","TOOL_OUT"].contains(type) {
              let cells = s.stockCells()
              let cur = cells[m["uuid"]?.s ?? ""]?[wh] ?? 0
              if n > cur { done = "库存不足：该仓现有 \(fmtQ(cur))\(m["unit"]?.s ?? "")"; return }
            }
            s.addRecord(type: type, mat: m, whUuid: wh, qty: n, recipient: recipient,
                        reason: reason.isEmpty ? defaultReason() : reason, note: note, whToUuid: whTo)
            done = "已提交，正在同步…"
            qty = ""; recipient = ""; note = ""
          }.disabled(mat == nil)
          if !done.isEmpty { Text(done).font(.footnote).foregroundColor(.secondary) }
          if !s.msg.isEmpty { Text(s.msg).font(.footnote).foregroundColor(.secondary) }
        }
      }.navigationTitle("出入库")
      .onAppear { applyDefaultReason() }
    }
  }
  // 事由默认值（对齐安卓）：入库→入库记录；出库分类含「生活」→生活自用，否则工作自用。
  // 仅当事由为空或仍是上次自动填的值时回填，手填内容不覆盖。
  func defaultReason() -> String {
    switch type {
    case "IN": return "入库记录"
    case "OUT": return (mat?["category"]?.s ?? "").contains("生活") ? "生活自用" : "工作自用"
    default: return typeName(type)
    }
  }
  func applyDefaultReason() {
    let d = defaultReason()
    if reason.isEmpty || reason == autoReason { reason = d }
    autoReason = d
  }
  // 选物资后默认仓库：出库类自动选第一个有库存的仓，入库用档案默认仓（对齐安卓）
  func defaultWarehouse(for m: Row, cells: [String:[String:Double]]) -> String {
    if type != "IN" {
      let sorted = s.warehouses.sorted { ($0["name"]?.s ?? "") < ($1["name"]?.s ?? "") }
      if let w = sorted.first(where: { (cells[m["uuid"]?.s ?? ""]?[$0["uuid"]?.s ?? ""] ?? 0) > 0 }) {
        return w["uuid"]?.s ?? ""
      }
    }
    return m["defaultWarehouseUuid"]?.s ?? ""
  }
  func whLabel(_ w: Row, cells: [String:[String:Double]]) -> String {
    guard let m = mat else { return w["name"]?.s ?? "" }
    let cur = cells[m["uuid"]?.s ?? ""]?[w["uuid"]?.s ?? ""] ?? 0
    return "\(w["name"]?.s ?? "")（库存 \(fmtQ(cur))\(m["unit"]?.s ?? "")）"
  }
}

struct LedgerView: View {
  @EnvironmentObject var s: Store
  @State var q = ""
  @State var filter = "全部"
  var body: some View {
    let recs = s.records.filter { r in
      if filter != "全部" && typeName(r["type"]?.s ?? "") != filter { return false }
      if q.isEmpty { return true }
      let hay = [r["materialName"]?.s ?? "", r["recipient"]?.s ?? "", r["reason"]?.s ?? "", r["note"]?.s ?? ""].joined(separator: " ")
      return hay.localizedCaseInsensitiveContains(q)
    }.sorted { ($0["ts"]?.n ?? 0) > ($1["ts"]?.n ?? 0) }
    NavigationView {
      List {
        Picker("类型", selection: $filter) {
          ForEach(["全部","入库","出库","调拨","报废","盘点","工具借出","工具归还"], id: \.self) { Text($0).tag($0) }
        }.pickerStyle(.segmented)
        ForEach(Array(recs.prefix(300).enumerated()), id: \.offset) { _, r in
          VStack(alignment: .leading, spacing: 2) {
            HStack {
              Text("\(typeName(r["type"]?.s ?? "")) · \(r["materialName"]?.s ?? "")").font(.headline)
              Spacer()
              Text(fmtQ(r["qty"]?.n ?? 0) + (r["materialUnit"]?.s ?? ""))
            }
            Text([fmtDate(r["ts"]?.n ?? 0), r["recipient"]?.s ?? "", r["operator"]?.s ?? "", r["reason"]?.s ?? ""]
              .filter { !$0.isEmpty }.joined(separator: " · "))
              .font(.caption).foregroundColor(.secondary)
          }
        }
      }
      .navigationTitle("台账 (\(recs.count))")
      .searchable(text: $q, prompt: "物资/领用人/事由")
      .refreshable { await s.syncMerge() }
    }
  }
}

struct SyncView: View {
  @EnvironmentObject var s: Store
  @State var confirmDown = false
  var body: some View {
    NavigationView {
      List {
        Section("账号") {
          HStack { Text("用户"); Spacer(); Text(s.user) }
          HStack { Text("角色"); Spacer(); Text(s.role == "admin" ? "管理员" : s.role) }
          Button("退出登录", role: .destructive) { s.logout() }
        }
        Section("数据") {
          HStack { Text("物资"); Spacer(); Text("\(s.materials.count)") }
          HStack { Text("台账"); Spacer(); Text("\(s.records.count)") }
          HStack { Text("仓库"); Spacer(); Text("\(s.warehouses.count)") }
          HStack { Text("上次同步"); Spacer(); Text(s.lastSync > 0 ? fmtDate(s.lastSync) : "未同步") }
        }
        Section("同步") {
          Button(s.busy ? "同步中…" : "双向合并同步") { Task { await s.syncMerge() } }.disabled(s.busy)
          Button("云端覆盖本地", role: .destructive) { confirmDown = true }.disabled(s.busy)
          if !s.msg.isEmpty { Text(s.msg).font(.footnote).foregroundColor(.secondary) }
        }
        Section("说明") {
          Text("大明智仓管家 v11.93（对齐安卓版）：云账号登录、多端同步、物资档案、仓库档案、仪表盘、出入库、台账。数据与安卓/网页版同一云端，离线可查，联网同步。")
            .font(.footnote).foregroundColor(.secondary)
        }
      }
      .navigationTitle("同步")
      .confirmationDialog("用云端数据覆盖本机？本机未同步改动会丢失。", isPresented: $confirmDown) {
        Button("覆盖", role: .destructive) { Task { await s.pullDown() } }
        Button("取消", role: .cancel) {}
      }
    }
  }
}

struct MoreView: View {
  var body: some View {
    NavigationView {
      List {
        NavigationLink("📊 仪表盘 / 库存健康") { DashboardView() }
        NavigationLink("🏭 仓库档案") { WarehouseListView() }
        NavigationLink("🔧 工具借还（未还清单）") { ToolLoansView() }
        NavigationLink("💊 药品领用/归还") { MedicineView() }
        NavigationLink("☁️ 云端待入库") { IntakeView() }
        NavigationLink("导出 CSV") { ExportView() }
        NavigationLink("📝 备忘录") { MemoListView() }
        NavigationLink("👥 用户管理") { UserAdminView() }
      }.navigationTitle("更多")
    }
  }
}

struct ToolLoansView: View {
  @EnvironmentObject var s: Store
  @State var msg = ""
  var loans: [(key: String, name: String, unit: String, borrower: String, remain: Double, mat: Row?, wh: String)] {
    var map: [String:(name:String,unit:String,borrower:String,remain:Double,matUuid:String,wh:String)] = [:]
    for r in s.records.sorted(by: { ($0["ts"]?.n ?? 0) < ($1["ts"]?.n ?? 0) }) {
      let t = r["type"]?.s ?? ""
      guard t == "TOOL_OUT" || t == "TOOL_IN" else { continue }
      let k = (r["batchUuid"]?.s ?? "") + "|" + (r["materialUuid"]?.s ?? "")
      var v = map[k] ?? (r["materialName"]?.s ?? "", r["materialUnit"]?.s ?? "", r["recipient"]?.s ?? "", 0, r["materialUuid"]?.s ?? "", r["whFromUuid"]?.s ?? "")
      v.remain += t == "TOOL_OUT" ? (r["qty"]?.n ?? 0) : -(r["qty"]?.n ?? 0)
      if v.borrower.isEmpty { v.borrower = r["recipient"]?.s ?? "" }
      map[k] = v
    }
    return map.filter { $0.value.remain > 0.0005 }.map { k, v in
      (k, v.name, v.unit, v.borrower, v.remain, s.materials.first { $0["uuid"]?.s == v.matUuid }, v.wh)
    }.sorted { $0.name < $1.name }
  }
  var body: some View {
    List {
      if !msg.isEmpty { Text(msg).font(.footnote).foregroundColor(.secondary) }
      ForEach(loans, id: \.key) { l in
        HStack {
          VStack(alignment: .leading) {
            Text(l.name).font(.headline)
            Text("借用人 \(l.borrower) · \(s.whName(l.wh))").font(.caption).foregroundColor(.secondary)
          }
          Spacer()
          Text("未还 \(fmtQ(l.remain))\(l.unit)")
          Button("归还") {
            guard let m = l.mat else { msg = "物资档案不存在"; return }
            let batch = String(l.key.split(separator: "|").first ?? "")
            s.addRecord(type: "TOOL_IN", mat: m, whUuid: l.wh.isEmpty ? (m["defaultWarehouseUuid"]?.s ?? "") : l.wh,
                        qty: l.remain, recipient: l.borrower, reason: "工具归还", note: "", batch: batch)
            msg = "已归还，正在同步…"
          }.buttonStyle(.bordered)
        }
      }
      if loans.isEmpty { Text("暂无未还工具").foregroundColor(.secondary) }
    }.navigationTitle("工具未还 (\(loans.count))")
  }
}

struct MedicineView: View {
  @EnvironmentObject var s: Store
  @State var q = ""
  @State var msg = ""
  var meds: [Row] {
    s.materials.filter { m in
      let c = m["category"]?.s ?? ""
      guard c.contains("药品") || c.contains("医药") else { return false }
      return q.isEmpty || (m["name"]?.s ?? "").localizedCaseInsensitiveContains(q)
    }.sorted { ($0["name"]?.s ?? "") < ($1["name"]?.s ?? "") }
  }
  var body: some View {
    let cells = s.stockCells()
    List {
      if !msg.isEmpty { Text(msg).font(.footnote).foregroundColor(.secondary) }
      ForEach(Array(meds.enumerated()), id: \.offset) { _, m in
        NavigationLink(destination: MedActionView(mat: m)) {
          HStack {
            VStack(alignment: .leading) {
              Text(m["name"]?.s ?? "").font(.headline)
              Text(m["spec"]?.s ?? "").font(.caption).foregroundColor(.secondary)
            }
            Spacer()
            Text(fmtQ(s.totalStock(m["uuid"]?.s ?? "", cells: cells)) + (m["unit"]?.s ?? ""))
          }
        }
      }
      if meds.isEmpty { Text("暂无药品类物资（分类含药品/医药）").foregroundColor(.secondary) }
    }.navigationTitle("药品 (\(meds.count))").searchable(text: $q, prompt: "药品名称")
  }
}

struct MedActionView: View {
  @EnvironmentObject var s: Store
  var mat: Row
  @State var mode = "OUT"
  @State var qty = ""
  @State var who = ""
  @State var wh = ""
  @State var msg = ""
  var body: some View {
    Form {
      Picker("类型", selection: $mode) { Text("领用").tag("OUT"); Text("归还").tag("IN") }.pickerStyle(.segmented)
      Picker("仓库", selection: $wh) {
        Text("请选择").tag("")
        ForEach(Array(s.warehouses.enumerated()), id: \.offset) { _, w in Text(w["name"]?.s ?? "").tag(w["uuid"]?.s ?? "") }
      }
      TextField("数量", text: $qty).keyboardType(.decimalPad)
      TextField("领用人", text: $who)
      RecipientHistory(text: $who)
      Button("提交") {
        guard let n = Double(qty), n > 0, !wh.isEmpty else { msg = "请选仓库并填数量"; return }
        let batch = UUID().uuidString.lowercased()
        let tag = mode == "OUT" ? "【药品领用#\(batch)】" : "【药品归还#\(batch)】"
        s.addRecord(type: mode, mat: mat, whUuid: wh, qty: n, recipient: who,
                    reason: mode == "OUT" ? "药品领用" : "药品归还", note: tag, batch: batch)
        msg = "已提交，正在同步…"; qty = ""
      }
      if !msg.isEmpty { Text(msg).font(.footnote).foregroundColor(.secondary) }
    }.navigationTitle(mat["name"]?.s ?? "药品")
    .onAppear { if wh.isEmpty { wh = mat["defaultWarehouseUuid"]?.s ?? "" } }
  }
}

struct IntakeView: View {
  @EnvironmentObject var s: Store
  @State var list: [Row] = []
  @State var msg = "点刷新拉取云端待入库单"
  @State var busy = false
  var body: some View {
    List {
      Button(busy ? "拉取中…" : "刷新待入库") { Task { await refresh() } }.disabled(busy)
      Text(msg).font(.footnote).foregroundColor(.secondary)
      ForEach(Array(list.enumerated()), id: \.offset) { _, d in
        NavigationLink(destination: IntakeDetailView(doc: d)) {
          VStack(alignment: .leading) {
            Text("\(d["supplier"]?.s ?? "未填供应商") · \(d["billNo"]?.s ?? "")").font(.headline)
            Text("\((d["items"]?.a ?? []).count) 项 · \(fmtDate(d["ts"]?.n ?? 0))").font(.caption).foregroundColor(.secondary)
          }
        }
      }
    }.navigationTitle("云端待入库 (\(list.count))")
    .task { await refresh() }
  }
  func refresh() async {
    busy = true; defer { busy = false }
    if let j = await s.cloudGet("/api/intake?status=pending&limit=50") {
      list = (j.o["data"]?.o["list"]?.a ?? []).map { $0.o }
      msg = list.isEmpty ? "暂无待入库单" : "点单据核对后确认入库"
    } else { msg = "拉取失败，请检查登录/网络" }
  }
}

struct IntakeDetailView: View {
  @EnvironmentObject var s: Store
  var doc: Row
  @State var wh = ""
  @State var msg = ""
  @Environment(\.dismiss) var dismiss
  var items: [Row] { (doc["items"]?.a ?? []).map { $0.o } }
  var body: some View {
    Form {
      Section("单据") {
        Text("供应商：\(doc["supplier"]?.s ?? "")")
        Text("单号：\(doc["billNo"]?.s ?? "")  日期：\(doc["billDate"]?.s ?? "")")
      }
      Section("明细 (\(items.count))") {
        ForEach(Array(items.enumerated()), id: \.offset) { _, it in
          HStack {
            VStack(alignment: .leading) {
              Text(it["name"]?.s ?? "").font(.headline)
              Text(it["spec"]?.s ?? "").font(.caption).foregroundColor(.secondary)
            }
            Spacer()
            Text("\(fmtQ(it["qty"]?.n ?? 0))\(it["unit"]?.s ?? "")")
          }
        }
      }
      Section("确认") {
        Picker("入库仓库", selection: $wh) {
          Text("请选择").tag("")
          ForEach(Array(s.warehouses.enumerated()), id: \.offset) { _, w in Text(w["name"]?.s ?? "").tag(w["uuid"]?.s ?? "") }
        }
        Button("确认入库") { Task { await confirm() } }.disabled(wh.isEmpty)
        Button("关掉这张单（忽略）", role: .destructive) { Task { await ack("ignored") } }
        if !msg.isEmpty { Text(msg).font(.footnote).foregroundColor(.secondary) }
      }
    }.navigationTitle("核对入库")
  }
  func confirm() async {
    var done = 0
    for it in items {
      let n = it["qty"]?.n ?? 0
      guard n > 0 else { continue }
      let name = it["name"]?.s ?? "", spec = it["spec"]?.s ?? ""
      let mat = s.materials.first { ($0["name"]?.s ?? "") == name && ($0["spec"]?.s ?? "") == spec }
        ?? s.createMaterial(name: name, spec: spec, unit: it["unit"]?.s ?? "", whUuid: wh)
      s.addRecord(type: "IN", mat: mat, whUuid: wh, qty: n, recipient: "",
                  reason: "云端待入库", note: "送货单 \(doc["billNo"]?.s ?? "") \(doc["supplier"]?.s ?? "")")
      done += 1
    }
    msg = "已入库 \(done) 项，正在同步…"
    await ack("done")
  }
  func ack(_ status: String) async {
    let id = doc["id"]?.s ?? ""
    if !id.isEmpty {
      let ok = await s.cloudPost("/api/intake/\(id)/ack", .obj(["status": .str(status)]))
      msg += ok ? " 回执成功" : " 回执失败（不影响本机数据）"
    }
    dismiss()
  }
}

struct ExportView: View {
  @EnvironmentObject var s: Store
  @State var pwd = ""
  @State var unlocked = false
  @State var shareURL: URL? = nil
  @State var msg = ""
  var body: some View {
    Form {
      if !unlocked {
        SecureField("操作密码", text: $pwd).keyboardType(.numberPad)
        Button("验证") { unlocked = (pwd == "520"); msg = unlocked ? "" : "密码不对" }
      } else {
        Button("导出库存 CSV") { exportStock() }
        Button("导出台账 CSV") { exportLedger() }
      }
      if !msg.isEmpty { Text(msg).font(.footnote).foregroundColor(.secondary) }
    }.navigationTitle("导出 CSV")
    .sheet(item: $shareURL) { url in ShareSheet(url: url) }
  }
  func csv(_ rows: [[String]]) -> String {
    rows.map { $0.map { v in
      var t = v
      if let f = t.first, "=+-@".contains(f) { t = "'" + t }
      return (t.contains(",") || t.contains("\"") || t.contains("\n")) ? "\"" + t.replacingOccurrences(of: "\"", with: "\"\"") + "\"" : t
    }.joined(separator: ",") }.joined(separator: "\r\n")
  }
  func write(_ name: String, _ text: String) {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
    try? ("\u{FEFF}" + text).write(to: url, atomically: true, encoding: .utf8)
    shareURL = url
  }
  func exportStock() {
    let cells = s.stockCells()
    var rows = [["物资","规格","单位","分类","仓库","位置","库存","预警值"]]
    for m in s.materials.sorted(by: { ($0["name"]?.s ?? "") < ($1["name"]?.s ?? "") }) {
      rows.append([m["name"]?.s ?? "", m["spec"]?.s ?? "", m["unit"]?.s ?? "", m["category"]?.s ?? "",
                   s.whName(m["defaultWarehouseUuid"]?.s ?? ""), m["location"]?.s ?? "",
                   fmtQ(s.totalStock(m["uuid"]?.s ?? "", cells: cells)), fmtQ(m["warnQty"]?.n ?? 0)])
    }
    write("stock.csv", csv(rows)); msg = "已生成库存 CSV"
  }
  func exportLedger() {
    var rows = [["类型","物资","规格","单位","数量","领用人","经手人","事由","备注","时间"]]
    for r in s.records.sorted(by: { ($0["ts"]?.n ?? 0) > ($1["ts"]?.n ?? 0) }) {
      rows.append([typeName(r["type"]?.s ?? ""), r["materialName"]?.s ?? "", r["materialSpec"]?.s ?? "",
                   r["materialUnit"]?.s ?? "", fmtQ(r["qty"]?.n ?? 0), r["recipient"]?.s ?? "",
                   r["operator"]?.s ?? "", r["reason"]?.s ?? "", r["note"]?.s ?? "", fmtDate(r["ts"]?.n ?? 0)])
    }
    write("ledger.csv", csv(rows)); msg = "已生成台账 CSV"
  }
}

extension URL: Identifiable { public var id: String { absoluteString } }
struct ShareSheet: UIViewControllerRepresentable {
  var url: URL
  func makeUIViewController(context: Context) -> UIActivityViewController {
    UIActivityViewController(activityItems: [url], applicationActivities: nil)
  }
  func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}

// ---------- 备忘录（与安卓/网页 memos 同步集合一致，删除走墓碑） ----------
func memoPlain(_ html: String) -> String {
  var t = html.replacingOccurrences(of: "(?i)<br[^>]*>", with: "\n", options: .regularExpression)
  t = t.replacingOccurrences(of: "(?i)</(p|div|li|h[1-6])>", with: "\n", options: .regularExpression)
  t = t.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
  for (a,b) in [("&nbsp;"," "),("&lt;","<"),("&gt;",">"),("&quot;","\""),("&#39;","'"),("&amp;","&")] {
    t = t.replacingOccurrences(of: a, with: b)
  }
  return t.trimmingCharacters(in: .whitespacesAndNewlines)
}
func memoHtml(_ plain: String, keepImgsFrom old: String) -> String {
  var esc = plain.replacingOccurrences(of: "&", with: "&amp;")
    .replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;")
  esc = esc.replacingOccurrences(of: "\n", with: "<br>")
  // 原备忘里的内嵌图片原样保留（仅 data:image，与网页净化口径一致）
  if let re = try? NSRegularExpression(pattern: "<img[^>]+src=\"(data:image/[^\"]+)\"[^>]*>", options: .caseInsensitive) {
    let ns = old as NSString
    for m in re.matches(in: old, range: NSRange(location: 0, length: ns.length)) {
      esc += "<img src=\"" + ns.substring(with: m.range(at: 1)) + "\" style=\"max-width:100%;border-radius:8px;display:block;margin:6px 0\">"
    }
  }
  return esc
}

struct MemoListView: View {
  @EnvironmentObject var s: Store
  var body: some View {
    List {
      NavigationLink("➕ 新增备忘") { MemoEditView(memo: nil) }
      ForEach(Array(s.memos.enumerated()), id: \.offset) { _, m in
        NavigationLink(destination: MemoEditView(memo: m)) {
          VStack(alignment: .leading, spacing: 2) {
            Text((m["content"]?.s ?? "").localizedCaseInsensitiveContains("<img") ? "📷 " + memoPlain(m["content"]?.s ?? "") : memoPlain(m["content"]?.s ?? ""))
              .lineLimit(2)
            Text("更新于 " + fmtDate(m["updatedAt"]?.n ?? m["updated"]?.n ?? 0))
              .font(.caption).foregroundColor(.secondary)
          }
        }
      }
      if s.memos.isEmpty { Text("还没有备忘").foregroundColor(.secondary) }
    }.navigationTitle("备忘录 (\(s.memos.count))")
    .refreshable { await s.syncMerge() }
  }
}

struct MemoEditView: View {
  @EnvironmentObject var s: Store
  var memo: Row?
  @State var text = ""
  @State var pwd = ""
  @State var msg = ""
  @Environment(\.dismiss) var dismiss
  var body: some View {
    Form {
      Section("内容") {
        TextEditor(text: $text).frame(minHeight: 200)
        if (memo?["content"]?.s ?? "").localizedCaseInsensitiveContains("<img") {
          Text("含图片，保存时图片原样保留").font(.caption).foregroundColor(.secondary)
        }
      }
      Button("保存") {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { msg = "内容不能为空"; return }
        s.saveMemo(uuid: memo?["uuid"]?.s, content: memoHtml(text, keepImgsFrom: memo?["content"]?.s ?? ""))
        dismiss()
      }
      if memo != nil {
        Section("删除（需操作密码）") {
          SecureField("操作密码", text: $pwd).keyboardType(.numberPad)
          Button("删除备忘", role: .destructive) {
            guard pwd == "520" else { msg = "密码不对"; return }
            s.deleteMemo(uuid: memo?["uuid"]?.s ?? "")
            dismiss()
          }
        }
      }
      if !msg.isEmpty { Text(msg).font(.footnote).foregroundColor(.red) }
    }.navigationTitle(memo == nil ? "新增备忘" : "编辑备忘")
    .onAppear { if text.isEmpty { text = memoPlain(memo?["content"]?.s ?? "") } }
  }
}

// ---------- 用户管理（仅管理员，云端账号 /api/users*，与安卓一致） ----------
let PERMS: [(String,String)] = [("biz","业务办理"),("take","库存盘点"),("tool","工具借还"),
  ("ledger","台账查询"),("material","物资主数据"),("data","数据管理"),("catalog","同步物资档案到搜索站")]

struct UserAdminView: View {
  @EnvironmentObject var s: Store
  @State var users: [Row] = []
  @State var msg = "正在从云端读取账号…"
  @State var pwd = ""
  var body: some View {
    List {
      if s.role != "admin" {
        Text("仅管理员可管理用户").foregroundColor(.secondary)
      } else {
        NavigationLink("➕ 新增用户") { UserEditView(user: nil, reload: { Task { await load() } }) }
        Button("🔄 刷新账号列表") { Task { await load() } }
        if !msg.isEmpty { Text(msg).font(.footnote).foregroundColor(.secondary) }
        ForEach(Array(users.enumerated()), id: \.offset) { _, u in
          VStack(alignment: .leading, spacing: 4) {
            Text((u["role"]?.s == "admin" ? "👑 " : u["pending"] == .bool(true) ? "⏳ " : u["active"] == .bool(false) ? "🚫 " : "👤 ")
                 + (u["username"]?.s ?? "")
                 + (u["role"]?.s == "admin" ? "（管理员·唯一）" : u["pending"] == .bool(true) ? " · 待授权" : u["active"] == .bool(false) ? " · 已停用" : "")
                 + (u["canEditTime"] == .bool(true) && u["role"]?.s != "admin" ? " · 可改时间" : "")).font(.headline)
            Text(u["role"]?.s == "admin" ? "全部权限" :
                 PERMS.filter { p in (u["perms"]?.a ?? []).contains { $0.s == p.0 } }.map { $0.1 }.joined(separator: "、"))
              .font(.caption).foregroundColor(.secondary)
            if u["role"]?.s != "admin" {
              HStack(spacing: 10) {
                if u["pending"] == .bool(true) {
                  Button("✅ 授权") { Task { await act("/api/users/update", .obj(["u": .str(u["username"]?.s ?? ""), "active": .bool(true), "pending": .bool(false)])) } }
                }
                NavigationLink("✏️ 编辑") { UserEditView(user: u, reload: { Task { await load() } }) }
                if u["pending"] != .bool(true) {
                  Button(u["active"] == .bool(false) ? "✅ 启用" : "🚫 封禁") {
                    Task { await act("/api/users/update", .obj(["u": .str(u["username"]?.s ?? ""), "active": .bool(u["active"] == .bool(false))])) }
                  }
                }
                NavigationLink("🗑 删除") { UserDeleteView(name: u["username"]?.s ?? "", reload: { Task { await load() } }) }
              }.font(.footnote)
            } else {
              NavigationLink("🗝 改管理员密码") { ResetPwView(name: "admin") }
            }
          }
        }
      }
    }.navigationTitle("用户管理")
    .task { await load() }
  }
  func load() async {
    guard s.role == "admin" else { return }
    if let j = await s.cloudGet("/api/users") {
      users = (j.o["data"]?.o["users"]?.a ?? []).map { $0.o }
      msg = users.isEmpty ? "云端暂无账号" : ""
    } else { msg = "账号列表加载失败" }
  }
  func act(_ path: String, _ body: JSONValue) async {
    let (ok, m) = await s.cloudPost2(path, body)
    msg = ok ? "已保存到云端" : "失败：" + m
    await load()
  }
}

struct UserEditView: View {
  @EnvironmentObject var s: Store
  var user: Row?
  var reload: () -> Void
  @State var name = ""
  @State var pw = ""
  @State var perms: Set<String> = []
  @State var canEditTime = false
  @State var msg = ""
  @Environment(\.dismiss) var dismiss
  var editing: Bool { user != nil }
  var body: some View {
    Form {
      if editing { HStack { Text("用户名"); Spacer(); Text(name) } }
      else { TextField("用户名", text: $name).autocapitalization(.none) }
      SecureField(editing ? "新密码（留空不改）" : "初始密码（至少4位）", text: $pw)
      Section("权限") {
        ForEach(PERMS, id: \.0) { p in
          Toggle(p.1, isOn: Binding(get: { perms.contains(p.0) },
            set: { if $0 { perms.insert(p.0) } else { perms.remove(p.0) } }))
        }
        Toggle("允许修改台账记录上的时间", isOn: $canEditTime)
      }
      if editing {
        NavigationLink("🗝 重置密码") { ResetPwView(name: name) }
      }
      Button("保存到云端") { Task { await save() } }
      if !msg.isEmpty { Text(msg).font(.footnote).foregroundColor(.red) }
    }.navigationTitle(editing ? "编辑用户" : "新增用户")
    .onAppear {
      if name.isEmpty, let u = user {
        name = u["username"]?.s ?? ""
        perms = Set((u["perms"]?.a ?? []).map { $0.s })
        canEditTime = u["canEditTime"] == .bool(true)
      }
    }
  }
  func save() async {
    let n = name.trimmingCharacters(in: .whitespaces)
    guard !n.isEmpty else { msg = "请输入用户名"; return }
    if !editing && pw.count < 4 { msg = "密码至少 4 位"; return }
    let permArr = JSONValue.arr(PERMS.filter { perms.contains($0.0) }.map { .str($0.0) })
    let (ok, m): (Bool, String)
    if editing {
      (ok, m) = await s.cloudPost2("/api/users/update", .obj([
        "u": .str(n), "perms": permArr, "canEditTime": .bool(canEditTime),
        "newPass": .str(pw.isEmpty ? "" : s.hashPw(n, pw))]))
    } else {
      (ok, m) = await s.cloudPost2("/api/users/create", .obj([
        "u": .str(n), "p": .str(s.hashPw(n, pw)), "perms": permArr, "canEditTime": .bool(canEditTime)]))
    }
    if ok { reload(); dismiss() } else { msg = "失败：" + m }
  }
}

struct ResetPwView: View {
  @EnvironmentObject var s: Store
  var name: String
  @State var pw = ""
  @State var msg = ""
  @Environment(\.dismiss) var dismiss
  var body: some View {
    Form {
      SecureField("新密码（至少4位）", text: $pw)
      Button("确认重置") {
        guard pw.count >= 4 else { msg = "密码至少 4 位"; return }
        Task {
          let (ok, m) = await s.cloudPost2("/api/users/update",
            .obj(["u": .str(name), "newPass": .str(s.hashPw(name, pw))]))
          if ok { dismiss() } else { msg = "失败：" + m }
        }
      }
      if !msg.isEmpty { Text(msg).font(.footnote).foregroundColor(.red) }
    }.navigationTitle("重置密码 · " + name)
  }
}

struct UserDeleteView: View {
  @EnvironmentObject var s: Store
  var name: String
  var reload: () -> Void
  @State var pwd = ""
  @State var msg = ""
  @Environment(\.dismiss) var dismiss
  var body: some View {
    Form {
      Text("删除后该账号在任何设备都无法登录（云端账号，全局生效）。业务数据不受影响。")
        .font(.footnote).foregroundColor(.secondary)
      SecureField("操作密码", text: $pwd).keyboardType(.numberPad)
      Button("删除账号「\(name)」", role: .destructive) {
        guard pwd == "520" else { msg = "密码不对"; return }
        Task {
          let (ok, m) = await s.cloudPost2("/api/users/delete", .obj(["u": .str(name)]))
          if ok { reload(); dismiss() } else { msg = "失败：" + m }
        }
      }
      if !msg.isEmpty { Text(msg).font(.footnote).foregroundColor(.red) }
    }.navigationTitle("删除用户")
  }
}

// ---------- 领用人历史补全（台账 recipient 去重，点选填入） ----------
struct RecipientHistory: View {
  @EnvironmentObject var s: Store
  @Binding var text: String
  var body: some View {
    let list = Array(s.recipientHistory
      .filter { text.isEmpty || $0.localizedCaseInsensitiveContains(text) }
      .filter { $0 != text }.prefix(8))
    if !list.isEmpty {
      VStack(alignment: .leading, spacing: 4) {
        Text("历史领用人（点选）").font(.caption).foregroundColor(.secondary)
        ForEach(list, id: \.self) { name in
          Button(name) { text = name }.font(.footnote).foregroundColor(Color.dmBlue)
        }
      }
    }
  }
}

// ---------- 物资新增 / 编辑（对齐安卓档案字段与查重） ----------
struct MaterialEditView: View {
  @EnvironmentObject var s: Store
  var mat: Row?
  @Environment(\.dismiss) var dismiss
  @State var code = ""
  @State var name = ""
  @State var spec = ""
  @State var unit = ""
  @State var category = ""
  @State var nameEn = ""
  @State var wh = ""
  @State var location = ""
  @State var warn = ""
  @State var msg = ""
  @State var loaded = false
  var sameName: [Row] {
    let n = name.trimmingCharacters(in: .whitespaces)
    guard mat == nil, !n.isEmpty else { return [] }
    return Array(s.materials.filter { ($0["name"]?.s ?? "").localizedCaseInsensitiveContains(n) }.prefix(8))
  }
  var body: some View {
    Form {
      Section("物资档案") {
        TextField("编码", text: $code).autocapitalization(.none)
        TextField("名称（必填）", text: $name)
        ForEach(Array(sameName.enumerated()), id: \.offset) { _, m in
          Button {
            name = m["name"]?.s ?? ""; spec = m["spec"]?.s ?? ""; unit = m["unit"]?.s ?? ""
          } label: {
            Text("已有同名：\(m["name"]?.s ?? "")（规格 \(m["spec"]?.s ?? "") · 编码 \(m["code"]?.s ?? "")）点选回填")
              .font(.caption).foregroundColor(Color.dmBlue)
          }
        }
        TextField("规格", text: $spec)
        TextField("单位", text: $unit)
        TextField("分类", text: $category)
        TextField("英文名", text: $nameEn).autocapitalization(.none)
        Picker("默认仓库", selection: $wh) {
          Text("请选择").tag("")
          ForEach(Array(s.warehouses.sorted { ($0["name"]?.s ?? "") < ($1["name"]?.s ?? "") }.enumerated()), id: \.offset) { _, w in
            Text(w["name"]?.s ?? "").tag(w["uuid"]?.s ?? "")
          }
        }
        TextField("位置", text: $location)
        TextField("预警值（默认 0）", text: $warn).keyboardType(.decimalPad)
      }
      Button(mat == nil ? "新增物资" : "保存修改") { save() }
        .foregroundColor(Color.dmBlue)
      if !msg.isEmpty { Text(msg).font(.footnote).foregroundColor(Color.dmRed) }
    }
    .navigationTitle(mat == nil ? "新增物资" : "编辑物资")
    .toolbar {
      ToolbarItem(placement: .cancellationAction) {
        Button("取消") { dismiss() }
      }
    }
    .onAppear {
      if !loaded {
        loaded = true
        if let m = mat {
          code = m["code"]?.s ?? ""; name = m["name"]?.s ?? ""; spec = m["spec"]?.s ?? ""
          unit = m["unit"]?.s ?? ""; category = m["category"]?.s ?? ""; nameEn = m["nameEn"]?.s ?? ""
          wh = m["defaultWarehouseUuid"]?.s ?? ""; location = m["location"]?.s ?? ""
          warn = fmtQ(m["warnQty"]?.n ?? 0)
        }
      }
    }
  }
  func save() {
    let w = warn.trimmingCharacters(in: .whitespaces)
    guard w.isEmpty || Double(w) != nil else { msg = "预警值请填数字"; return }
    if let e = s.saveMaterial(uuid: mat?["uuid"]?.s, code: code, name: name, spec: spec,
                              unit: unit, category: category, nameEn: nameEn, whUuid: wh,
                              location: location, warnQty: Double(w) ?? 0) {
      msg = e
    } else {
      dismiss()
    }
  }
}

// ---------- 仓库档案（对齐安卓 🏭 仓库档案） ----------
struct WarehouseListView: View {
  @EnvironmentObject var s: Store
  var body: some View {
    let cells = s.stockCells()
    let sorted = s.warehouses.sorted { ($0["name"]?.s ?? "") < ($1["name"]?.s ?? "") }
    List {
      ForEach(Array(sorted.enumerated()), id: \.offset) { _, w in
        let wid = w["uuid"]?.s ?? ""
        let inWh = cells.values.compactMap { $0[wid] }.filter { $0 > 0 }
        NavigationLink(destination: WarehouseDetail(wh: w)) {
          HStack {
            Text("🏭 " + (w["name"]?.s ?? "")).font(.headline).foregroundColor(Color.dmText)
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
              Text("\(inWh.count) 种物资").foregroundColor(Color.dmBlue)
              Text("库存合计 \(fmtQ(inWh.reduce(0, +)))").font(.caption).foregroundColor(.secondary)
            }
          }
        }
      }
      if sorted.isEmpty { Text("暂无仓库档案").foregroundColor(.secondary) }
    }.navigationTitle("🏭 仓库档案 (\(sorted.count))")
    .refreshable { await s.syncMerge() }
  }
}

struct WarehouseDetail: View {
  @EnvironmentObject var s: Store
  var wh: Row
  var body: some View {
    let cells = s.stockCells()
    let wid = wh["uuid"]?.s ?? ""
    let list = s.materials
      .filter { (cells[$0["uuid"]?.s ?? ""]?[wid] ?? 0) > 0 }
      .sorted { ($0["name"]?.s ?? "") < ($1["name"]?.s ?? "") }
    List {
      ForEach(Array(list.enumerated()), id: \.offset) { _, m in
        let qty = cells[m["uuid"]?.s ?? ""]?[wid] ?? 0
        let low = s.totalStock(m["uuid"]?.s ?? "", cells: cells) <= (m["warnQty"]?.n ?? 0)
        NavigationLink(destination: MaterialDetail(mat: m, cells: cells[m["uuid"]?.s ?? ""] ?? [:])) {
          HStack {
            VStack(alignment: .leading, spacing: 2) {
              Text(m["name"]?.s ?? "").font(.headline)
                .foregroundColor(low ? Color.dmRed : Color.dmText)
              Text([m["spec"]?.s ?? "",
                    (m["location"]?.s ?? "").isEmpty ? "" : "📍" + (m["location"]?.s ?? "")]
                .filter { !$0.isEmpty }.joined(separator: " · "))
                .font(.caption).foregroundColor(.secondary)
            }
            Spacer()
            Text(fmtQ(qty) + (m["unit"]?.s ?? ""))
              .foregroundColor(low ? Color.dmRed : Color.dmGreen)
          }
        }
        .listRowBackground(low ? Color.dmRed.opacity(0.12) : Color(.systemBackground))
      }
      if list.isEmpty { Text("该仓暂无有库存物资").foregroundColor(.secondary) }
    }.navigationTitle("🏭 " + (wh["name"]?.s ?? "仓库") + " (\(list.count))")
  }
}

// ---------- 仪表盘 / 库存健康（对齐安卓 📊 仪表盘） ----------
struct DashboardView: View {
  @EnvironmentObject var s: Store
  func price(_ m: Row) -> Double {
    let p = m["price"]?.n ?? 0
    return p != 0 ? p : (m["unitPrice"]?.n ?? 0)
  }
  func statRow(_ k: String, _ v: String, _ color: Color = Color.dmText) -> some View {
    HStack { Text(k).foregroundColor(.secondary); Spacer(); Text(v).bold().foregroundColor(color) }
  }
  var body: some View {
    let cells = s.stockCells()
    let totals: [(Row, Double)] = s.materials.map { ($0, s.totalStock($0["uuid"]?.s ?? "", cells: cells)) }
    let low = totals.filter { $0.1 <= ($0.0["warnQty"]?.n ?? 0) }.sorted { $0.1 < $1.1 }
    let zeroCount = totals.filter { $0.1 <= 0 }.count
    let value = totals.reduce(0.0) { $0 + $1.1 * price($1.0) }
    List {
      Section("📊 仪表盘") {
        statRow("物资总数", "\(s.materials.count)")
        statRow("台账总条数", "\(s.records.count)")
        statRow("仓库数", "\(s.warehouses.count)")
        statRow("低库存预警", "\(low.count) 种", low.isEmpty ? Color.dmGreen : Color.dmRed)
        statRow("零库存", "\(zeroCount) 种", zeroCount == 0 ? Color.dmGreen : Color.dmRed)
        statRow("库存总值", value > 0 ? fmtQ((value * 100).rounded() / 100) : "单价未填，暂无法计算")
      }
      Section("库存健康 · 低库存预警 (\(low.count))") {
        ForEach(Array(low.prefix(50).enumerated()), id: \.offset) { _, pair in
          let m = pair.0
          let total = pair.1
          let warn = m["warnQty"]?.n ?? 0
          NavigationLink(destination: MaterialDetail(mat: m, cells: cells[m["uuid"]?.s ?? ""] ?? [:])) {
            HStack {
              VStack(alignment: .leading, spacing: 2) {
                Text(m["name"]?.s ?? "").font(.headline).foregroundColor(Color.dmRed)
                Text([m["spec"]?.s ?? "",
                      (m["location"]?.s ?? "").isEmpty ? "" : "📍" + (m["location"]?.s ?? "")]
                  .filter { !$0.isEmpty }.joined(separator: " · "))
                  .font(.caption).foregroundColor(.secondary)
              }
              Spacer()
              VStack(alignment: .trailing, spacing: 2) {
                Text(fmtQ(total) + (m["unit"]?.s ?? "")).foregroundColor(Color.dmRed)
                Text(warn > total ? "缺口 \(fmtQ(warn - total))" : "预警 \(fmtQ(warn))")
                  .font(.caption).foregroundColor(.secondary)
              }
            }
          }
          .listRowBackground(Color.dmRed.opacity(0.12))
        }
        if low.isEmpty { Text("暂无低库存物资").foregroundColor(Color.dmGreen) }
        if low.count > 50 { Text("仅显示前 50 项，共 \(low.count) 项").font(.caption).foregroundColor(.secondary) }
      }
    }.navigationTitle("📊 仪表盘")
    .refreshable { await s.syncMerge() }
  }
}

