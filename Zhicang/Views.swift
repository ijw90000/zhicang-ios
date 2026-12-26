import SwiftUI

struct RootView: View {
  @EnvironmentObject var s: Store
  var body: some View {
    if s.token.isEmpty { LoginView() }
    else {
      TabView {
        MaterialsView().tabItem { Label("物资库存", systemImage: "shippingbox") }
        BizView().tabItem { Label("出入库", systemImage: "arrow.left.arrow.right") }
        LedgerView().tabItem { Label("台账", systemImage: "list.bullet.rectangle") }
        SyncView().tabItem { Label("同步", systemImage: "arrow.triangle.2.circlepath") }
      }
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
      Image(systemName: "shippingbox.fill").font(.system(size: 56)).foregroundColor(.blue)
      Text("大明智仓管家").font(.title.bold())
      Text("iOS 原生版 · 云端账号登录").foregroundColor(.secondary)
      TextField("用户名", text: $u).textFieldStyle(.roundedBorder).autocapitalization(.none)
      SecureField("密码", text: $p).textFieldStyle(.roundedBorder)
      Button(s.busy ? "登录中…" : "登录") { Task { await s.login(u, p) } }
        .buttonStyle(.borderedProminent).disabled(s.busy || u.isEmpty || p.isEmpty)
      if !s.msg.isEmpty { Text(s.msg).foregroundColor(.red).font(.footnote) }
      Spacer()
    }.padding(28)
  }
}

struct MaterialsView: View {
  @EnvironmentObject var s: Store
  @State var q = ""
  @State var onlyStock = false
  var body: some View {
    let cells = s.stockCells()
    let list = s.materials.filter { m in
      if onlyStock && s.totalStock(m["uuid"]?.s ?? "", cells: cells) <= 0 { return false }
      if q.isEmpty { return true }
      let hay = [m["name"]?.s ?? "", m["spec"]?.s ?? "", m["code"]?.s ?? "", m["nameEn"]?.s ?? "", m["category"]?.s ?? ""].joined(separator: " ")
      return q.split(separator: " ").allSatisfy { hay.localizedCaseInsensitiveContains(String($0)) }
    }.sorted { ($0["name"]?.s ?? "") < ($1["name"]?.s ?? "") }
    NavigationView {
      List {
        Toggle("只看有库存", isOn: $onlyStock)
        ForEach(Array(list.enumerated()), id: \.offset) { _, m in
          let total = s.totalStock(m["uuid"]?.s ?? "", cells: cells)
          let warn = m["warnQty"]?.n ?? 0
          NavigationLink(destination: MaterialDetail(mat: m, cells: cells[m["uuid"]?.s ?? ""] ?? [:])) {
            VStack(alignment: .leading, spacing: 3) {
              HStack {
                Text(m["name"]?.s ?? "").font(.headline)
                Spacer()
                Text(fmtQ(total) + (m["unit"]?.s ?? ""))
                  .font(.headline)
                  .foregroundColor(warn > 0 && total <= warn ? .red : .primary)
              }
              Text([m["spec"]?.s ?? "", m["category"]?.s ?? "", s.whName(m["defaultWarehouseUuid"]?.s ?? ""), m["location"]?.s ?? ""]
                .filter { !$0.isEmpty }.joined(separator: " · "))
                .font(.caption).foregroundColor(.secondary)
            }
          }
        }
      }
      .navigationTitle("物资库存 (\(list.count))")
      .searchable(text: $q, prompt: "名称/规格/编码")
      .refreshable { await s.syncMerge() }
    }
  }
}

struct MaterialDetail: View {
  @EnvironmentObject var s: Store
  var mat: Row
  var cells: [String:Double]
  var body: some View {
    let recs = s.records.filter { $0["materialUuid"]?.s == mat["uuid"]?.s }
      .sorted { ($0["ts"]?.n ?? 0) > ($1["ts"]?.n ?? 0) }
    List {
      Section("档案") {
        row("名称", mat["name"]?.s ?? "")
        row("规格", mat["spec"]?.s ?? "")
        row("编码", mat["code"]?.s ?? "")
        row("单位", mat["unit"]?.s ?? "")
        row("分类", mat["category"]?.s ?? "")
        row("默认仓", s.whName(mat["defaultWarehouseUuid"]?.s ?? ""))
        row("位置", mat["location"]?.s ?? "")
        row("预警值", fmtQ(mat["warnQty"]?.n ?? 0))
      }
      Section("分仓库存") {
        ForEach(cells.filter { $0.value != 0 }.sorted { s.whName($0.key) < s.whName($1.key) }, id: \.key) { k, v in
          row(s.whName(k).isEmpty ? "未分仓" : s.whName(k), fmtQ(v) + (mat["unit"]?.s ?? ""))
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
    }.navigationTitle(mat["name"]?.s ?? "物资")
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
  var body: some View {
    NavigationView {
      Form {
        Picker("类型", selection: $type) {
          Text("入库").tag("IN"); Text("出库").tag("OUT")
        }.pickerStyle(.segmented)
        Section("选物资") {
          TextField("搜索名称/规格", text: $q)
          if let m = mat {
            HStack { Text("已选：\(m["name"]?.s ?? "") \(m["spec"]?.s ?? "")").bold()
              Spacer(); Button("重选") { mat = nil } }
          } else if !q.isEmpty {
            ForEach(Array(s.materials.filter {
              ($0["name"]?.s ?? "").localizedCaseInsensitiveContains(q) || ($0["spec"]?.s ?? "").localizedCaseInsensitiveContains(q)
            }.prefix(20).enumerated()), id: \.offset) { _, m in
              Button("\(m["name"]?.s ?? "") \(m["spec"]?.s ?? "")") {
                mat = m; wh = m["defaultWarehouseUuid"]?.s ?? ""
              }
            }
          }
        }
        Section("办理") {
          Picker("仓库", selection: $wh) {
            Text("请选择").tag("")
            ForEach(Array(s.warehouses.enumerated()), id: \.offset) { _, w in
              Text(w["name"]?.s ?? "").tag(w["uuid"]?.s ?? "")
            }
          }
          TextField("数量", text: $qty).keyboardType(.decimalPad)
          if type == "OUT" { TextField("领用人", text: $recipient) }
          TextField("事由", text: $reason)
          TextField("备注", text: $note)
          Button("提交\(typeName(type))") {
            guard let m = mat, let n = Double(qty), n > 0, !wh.isEmpty else { done = "请选物资、仓库并填数量"; return }
            if type == "OUT" {
              let cells = s.stockCells()
              let cur = cells[m["uuid"]?.s ?? ""]?[wh] ?? 0
              if n > cur { done = "库存不足：该仓现有 \(fmtQ(cur))\(m["unit"]?.s ?? "")"; return }
            }
            s.addRecord(type: type, mat: m, whUuid: wh, qty: n, recipient: recipient,
                        reason: reason.isEmpty ? (type == "IN" ? "入库记录" : "工作自用") : reason, note: note)
            done = "已提交，正在同步…"
            qty = ""; recipient = ""; note = ""
          }.disabled(mat == nil)
          if !done.isEmpty { Text(done).font(.footnote).foregroundColor(.secondary) }
          if !s.msg.isEmpty { Text(s.msg).font(.footnote).foregroundColor(.secondary) }
        }
      }.navigationTitle("出入库")
    }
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
          Text("原生版核心功能：云账号登录、多端同步、物资库存查询、出入库、台账。数据与安卓/网页版同一云端，离线可查，联网同步。")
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
