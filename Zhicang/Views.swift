import SwiftUI
import UniformTypeIdentifiers

// 安卓版 11.94 配色：主色 #2563eb / 背景 #f6f7f9 / 文字 #1f2937 / 红 #dc2626 / 绿 #16a34a / 橙 #f59e0b
extension Color {
  static let dmBlue = Color(red: 37/255, green: 99/255, blue: 235/255)
  static let dmBg = Color(red: 246/255, green: 247/255, blue: 249/255)
  static let dmText = Color(red: 31/255, green: 41/255, blue: 55/255)
  static let dmRed = Color(red: 220/255, green: 38/255, blue: 38/255)
  static let dmGreen = Color(red: 22/255, green: 163/255, blue: 74/255)
  static let dmOrange = Color(red: 245/255, green: 158/255, blue: 11/255)
  static let dmLight = Color(red: 238/255, green: 244/255, blue: 255/255)
  static let dmGrayBtn = Color(red: 229/255, green: 231/255, blue: 235/255)
}
func themeColor() -> Color {
  switch UserDefaults.standard.string(forKey: "dmTheme") ?? "现版蓝" {
  case "工地橙": return Color(red: 234/255, green: 88/255, blue: 12/255)
  case "深海军": return Color(red: 30/255, green: 58/255, blue: 138/255)
  default: return Color.dmBlue
  }
}
extension View {
  func dmCard() -> some View {
    self.padding(14).frame(maxWidth: .infinity, alignment: .leading)
      .background(Color.white).cornerRadius(14)
  }
}
func blueBtn(_ t: String) -> some View {
  Text(t).font(.headline).foregroundColor(.white)
    .frame(maxWidth: .infinity).padding(.vertical, 14)
    .background(Color.dmBlue).cornerRadius(10)
}
func grayBtn(_ t: String) -> some View {
  Text(t).foregroundColor(Color.dmText)
    .frame(maxWidth: .infinity).padding(.vertical, 13)
    .background(Color.dmGrayBtn).cornerRadius(6)
}
func outlineBtn(_ t: String) -> some View {
  Text(t).foregroundColor(Color.dmBlue)
    .frame(maxWidth: .infinity).padding(.vertical, 12)
    .background(Color.dmLight).cornerRadius(10)
    .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.dmBlue.opacity(0.6)))
}

// 顶栏：蓝底「页面名 v11.94 账号（管理员） 退出 ⚙」
struct PasswordGateView: View {
  var title: String
  var onPass: () -> Void
  @State var pwd = ""
  @State var err = ""
  @Environment(\.dismiss) var dismiss
  var body: some View {
    Form {
      Text("\(title)需验证操作密码（520），防止误触。").font(.footnote).foregroundColor(.secondary)
      SecureField("操作密码", text: $pwd).keyboardType(.numberPad)
      Button("验证") {
        if pwd == "520" { dismiss(); onPass() } else { err = "密码不对" }
      }
      if !err.isEmpty { Text(err).font(.footnote).foregroundColor(Color.dmRed) }
    }.navigationTitle("操作密码")
  }
}
struct TopBar: View {
  @EnvironmentObject var s: Store
  var title: String
  var body: some View {
    HStack(spacing: 8) {
      Text(title).font(.system(size: 19, weight: .bold)).foregroundColor(.white).lineLimit(1)
      Spacer(minLength: 2)
      Text("v11.96").font(.system(size: 12)).foregroundColor(.white.opacity(0.75))
      Text(s.user + (s.role == "admin" ? "（管理员）" : "")).font(.system(size: 12)).foregroundColor(.white).lineLimit(1)
      Button("退出") { s.logout() }.font(.system(size: 14)).foregroundColor(.white)
      NavigationLink(destination: SettingsView()) { Text("⚙️").font(.system(size: 17)) }
    }
    .padding(.horizontal, 14).padding(.vertical, 12)
    .background(themeColor())
  }
}
struct SubBar: View {
  var title: String
  @Environment(\.dismiss) var dismiss
  var body: some View {
    HStack(spacing: 14) {
      Button("← 返回") { dismiss() }.foregroundColor(.white).font(.system(size: 15))
      Text(title).font(.system(size: 18, weight: .bold)).foregroundColor(.white)
      Spacer()
    }.padding(.horizontal, 14).padding(.vertical, 12).background(themeColor())
  }
}
struct Page<Content: View>: View {
  var title: String
  @ViewBuilder var content: Content
  var body: some View {
    NavigationView {
      VStack(spacing: 0) {
        TopBar(title: title)
        content
      }.background(Color.dmBg).navigationBarHidden(true)
    }.navigationViewStyle(.stack)
  }
}

struct RootView: View {
  @EnvironmentObject var s: Store
  @Environment(\.scenePhase) var scenePhase
  @State var tab = 0
  @State var unlocked = false
  @State var didAutoSync = false
  @State var lastAutoTry: Double = 0
  var body: some View {
    if s.token.isEmpty { LoginView() }
    else if UserDefaults.standard.bool(forKey: "dmPrivacyLock") && !unlocked {
      PrivacyUnlockView(unlocked: $unlocked)
    } else {
      VStack(spacing: 0) {
        ZStack {
          HomeView(tab: $tab).opacity(tab == 0 ? 1 : 0).allowsHitTesting(tab == 0)
          BizMenuView(tab: $tab).opacity(tab == 1 ? 1 : 0).allowsHitTesting(tab == 1)
          StocktakeView().opacity(tab == 2 ? 1 : 0).allowsHitTesting(tab == 2)
          LedgerView().opacity(tab == 3 ? 1 : 0).allowsHitTesting(tab == 3)
          MaterialsView().opacity(tab == 4 ? 1 : 0).allowsHitTesting(tab == 4)
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
        HStack(spacing: 0) {
          tabBtn(0, "🏠", "首页"); tabBtn(1, "📦", "业务"); tabBtn(2, "🔍", "盘点")
          tabBtn(3, "📒", "台账"); tabBtn(4, "🗂️", "物资")
        }.padding(.top, 6).padding(.bottom, 4).background(Color.white)
          .overlay(Divider(), alignment: .top)
      }.tint(Color.dmBlue)
      .task {
        // 启动自动同步一次（对齐安卓启动+3秒自动同步；失败静默，不弹窗）
        guard !didAutoSync else { return }
        didAutoSync = true
        try? await Task.sleep(nanoseconds: 3_000_000_000)
        lastAutoTry = Date().timeIntervalSince1970
        await s.syncMerge()
      }
      .onChange(of: scenePhase) { phase in
        // 回到前台且距上次尝试超过 2 分钟再同步（对齐安卓网络恢复自动同步）
        guard phase == .active, didAutoSync else { return }
        let now = Date().timeIntervalSince1970
        guard now - lastAutoTry > 120 else { return }
        lastAutoTry = now
        Task { await s.syncMerge() }
      }
    }
  }
  func tabBtn(_ i: Int, _ icon: String, _ name: String) -> some View {
    Button { tab = i } label: {
      VStack(spacing: 1) {
        Text(icon).font(.system(size: 21))
        Text(name).font(.system(size: 12)).foregroundColor(tab == i ? Color.dmBlue : .secondary)
      }.frame(maxWidth: .infinity)
    }
  }
}

struct PrivacyUnlockView: View {
  @Binding var unlocked: Bool
  @State var pin = ""
  @State var msg = ""
  var body: some View {
    VStack(spacing: 16) {
      Spacer()
      Text("🔒").font(.system(size: 48))
      Text("隐私锁").font(.title2.bold())
      SecureField("数字密码", text: $pin).keyboardType(.numberPad)
        .textFieldStyle(.roundedBorder).frame(maxWidth: 240)
      Button("解锁") {
        if pin == (UserDefaults.standard.string(forKey: "dmPrivacyPin") ?? "") { unlocked = true }
        else { msg = "密码不对" }
      }.buttonStyle(.borderedProminent).tint(Color.dmBlue)
      if !msg.isEmpty { Text(msg).foregroundColor(Color.dmRed).font(.footnote) }
      Spacer()
    }.padding(28).frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.dmBg)
  }
}

// ---------- 登录（照安卓截图，密码不预填） ----------
struct LoginView: View {
  @EnvironmentObject var s: Store
  @State var u = ""
  @State var p = ""
  @State var connected: Bool? = nil
  var body: some View {
    NavigationView {
      ScrollView {
        VStack(spacing: 0) {
          Spacer().frame(height: 36)
          if let icon = UIImage(named: "AppIcon") {
            Image(uiImage: icon).resizable().scaledToFit().frame(width: 92, height: 92).cornerRadius(18)
          } else {
            Text("📦").font(.system(size: 64))
          }
          Text("大明智仓管家").font(.system(size: 27, weight: .bold)).foregroundColor(Color.dmText).padding(.top, 14)
          Text("账号登录（全系统统一账号）").foregroundColor(.secondary).padding(.top, 6)
          VStack(spacing: 22) {
            VStack(spacing: 4) {
              TextField("账号", text: $u).autocapitalization(.none).disableAutocorrection(true)
              Divider().background(Color.dmBlue)
            }
            VStack(spacing: 4) {
              SecureField("密码", text: $p)
              Divider()
            }
          }.padding(.top, 26)
          Button { Task { await s.login(u, p) } } label: {
            Text(s.busy ? "登 录 中…" : "登 录").font(.headline).foregroundColor(.white)
              .frame(maxWidth: .infinity).padding(.vertical, 15)
              .background(Color.dmBlue).cornerRadius(6)
          }.padding(.top, 30).disabled(s.busy || u.isEmpty || p.isEmpty)
          if !s.msg.isEmpty && s.msg != "登录成功" {
            Text(s.msg).foregroundColor(Color.dmRed).font(.footnote).padding(.top, 10)
          }
          NavigationLink(destination: RegisterView()) {
            Text("📝 注册新账号").foregroundColor(Color.dmBlue)
              .frame(maxWidth: .infinity).padding(.vertical, 14)
              .background(Color.white).cornerRadius(6)
              .shadow(color: .black.opacity(0.08), radius: 3, y: 1)
          }.padding(.top, 22)
          Text(connected == true ? "✅ 账号服务已连接" : connected == false ? "⚠️ 账号服务未连接（检查网络）" : "账号服务连接中…")
            .foregroundColor(.secondary).font(.system(size: 14)).padding(.top, 20)
          VStack(spacing: 6) {
            Text("账号统一管理：新注册的账号需授权后才能登录；没有账号请联系下方联系人")
              .font(.system(size: 14)).foregroundColor(.secondary).multilineTextAlignment(.center)
            Text("📞 18571090000　微信：nftscj").font(.system(size: 16)).foregroundColor(Color.dmText)
          }.padding(16).frame(maxWidth: .infinity)
            .background(Color(red: 247/255, green: 248/255, blue: 252/255)).padding(.top, 18)
          Text("版本 11.96").foregroundColor(.secondary).font(.system(size: 14)).padding(.top, 26)
          Spacer().frame(height: 30)
        }.padding(.horizontal, 30)
      }.background(Color.white).navigationBarHidden(true)
      .task {
        var req = URLRequest(url: URL(string: "https://auth.vi.gs")!)
        req.httpMethod = "HEAD"; req.timeoutInterval = 8
        connected = (try? await URLSession.shared.data(for: req)) != nil
      }
    }.navigationViewStyle(.stack)
  }
}

struct RegisterView: View {
  @EnvironmentObject var s: Store
  @State var u = ""
  @State var p = ""
  @State var p2 = ""
  @State var msg = ""
  @State var busy = false
  var body: some View {
    Form {
      Section("注册新账号") {
        TextField("账号", text: $u).autocapitalization(.none)
        SecureField("密码（至少4位）", text: $p)
        SecureField("再输一次密码", text: $p2)
      }
      Button(busy ? "注册中…" : "注册") { Task { await register() } }.disabled(busy)
      Text("新注册的账号需管理员授权后才能登录；没有账号请联系 18571090000（微信 nftscj）。")
        .font(.footnote).foregroundColor(.secondary)
      if !msg.isEmpty { Text(msg).font(.footnote).foregroundColor(Color.dmRed) }
    }.navigationTitle("注册新账号")
  }
  func register() async {
    let name = u.trimmingCharacters(in: .whitespaces)
    guard !name.isEmpty, p.count >= 4 else { msg = "账号不能为空，密码至少4位"; return }
    guard p == p2 else { msg = "两次密码不一致"; return }
    busy = true; defer { busy = false }
    let (ok, m) = await s.cloudPost2("/api/register", .obj(["u": .str(name), "p": .str(s.hashPw(name, p))]))
    msg = ok ? "注册成功，请联系管理员授权后登录" : "注册失败：" + (m.isEmpty ? "请联系管理员开通账号" : m)
  }
}

// ---------- 首页 ----------
struct HomeView: View {
  @EnvironmentObject var s: Store
  @Binding var tab: Int
  @AppStorage("dmProject") var project = "Wwk Boram Airport"
  @AppStorage("dmPerson") var person = "徐维明"
  var body: some View {
    let cells = s.stockCells()
    let total = s.materials.reduce(0.0) { $0 + s.totalStock($1["uuid"]?.s ?? "", cells: cells) }
    let cal = Calendar.current
    let today0 = cal.startOfDay(for: Date()).timeIntervalSince1970 * 1000
    let todayIn = s.records.filter { ($0["type"]?.s ?? "") == "IN" && ($0["ts"]?.n ?? 0) >= today0 }.reduce(0.0) { $0 + ($1["qty"]?.n ?? 0) }
    let todayOut = s.records.filter { ($0["type"]?.s ?? "") == "OUT" && ($0["ts"]?.n ?? 0) >= today0 }.reduce(0.0) { $0 + ($1["qty"]?.n ?? 0) }
    Page(title: "大明智仓管家") {
      ScrollView {
        VStack(spacing: 12) {
          HStack(spacing: 12) {
            if let icon = UIImage(named: "AppIcon") {
              Image(uiImage: icon).resizable().scaledToFit().frame(width: 46, height: 46).cornerRadius(10)
            } else { Text("📦").font(.system(size: 34)) }
            VStack(alignment: .leading, spacing: 3) {
              Text("\(project) · \(person)").font(.system(size: 16, weight: .semibold)).foregroundColor(Color.dmText)
              Text("全部仓库").font(.system(size: 13)).foregroundColor(.secondary)
            }
            Spacer()
          }.dmCard()
          VStack(alignment: .leading, spacing: 6) {
            Text(fmtQ(total)).font(.system(size: 40, weight: .bold)).foregroundColor(.white)
            Text("当前库存总量（按件/单位汇总）").font(.system(size: 13)).foregroundColor(.white.opacity(0.9))
          }.padding(18).frame(maxWidth: .infinity, alignment: .leading)
            .background(LinearGradient(colors: [Color(red: 59/255, green: 130/255, blue: 246/255), Color.dmBlue],
                                       startPoint: .topLeading, endPoint: .bottomTrailing))
            .cornerRadius(14)
          HStack(spacing: 12) {
            statCard("\(s.materials.count)", "物资种类")
            statCard(fmtQ(todayIn), "今日入库")
            statCard(fmtQ(todayOut), "今日出库")
          }
          VStack(alignment: .leading, spacing: 10) {
            HStack {
              Text("近7日出入库趋势").font(.headline).foregroundColor(Color.dmText)
              Spacer()
              NavigationLink(destination: DashboardView()) {
                Text("完整趋势 ›").font(.system(size: 13)).foregroundColor(Color.dmBlue)
              }
            }
            TrendChart()
            HStack(spacing: 22) {
              Spacer()
              HStack(spacing: 5) { Rectangle().fill(Color.dmGreen).frame(width: 12, height: 12); Text("入库").font(.caption).foregroundColor(.secondary) }
              HStack(spacing: 5) { Rectangle().fill(Color.dmRed).frame(width: 12, height: 12); Text("出库").font(.caption).foregroundColor(.secondary) }
              Spacer()
            }
          }.dmCard()
          VStack(alignment: .leading, spacing: 6) {
            Text("📊 数据自检").font(.headline).foregroundColor(Color.dmText)
            Text("物资 \(s.materials.count) 种 · 仓库 \(s.warehouses.count) 个 · 台账 \(s.records.count) 条")
              .font(.system(size: 14)).foregroundColor(.secondary)
            Text("若台账为 0：请先「新增物资」→「新增仓库」→「入库点验」，数据才会进入台账。")
              .font(.system(size: 13)).foregroundColor(.secondary)
            if !s.msg.isEmpty { Text(s.msg).font(.caption).foregroundColor(Color.dmBlue) }
          }.dmCard()
          NavigationLink(destination: MemoListView()) { blueBtn("📝 备忘录（新建 / 编辑 / 删除）") }
          VStack(alignment: .leading, spacing: 14) {
            Text("⚡ 快捷办理").font(.headline).foregroundColor(Color.dmText)
            HStack(spacing: 0) {
              quickLink("⬇️", "入库点验", BizFormView("IN"))
              quickLink("⬆️", "出库点验", BizFormView("OUT"))
              quickLink("🔄", "物资调拨", BizFormView("TRANSFER"))
            }
            HStack(spacing: 0) {
              quickLink("♻️", "废旧处理", BizFormView("SCRAP"))
              Button { tab = 2 } label: { quickCell("🔍", "库存盘点") }
              Button { tab = 3 } label: { quickCell("📒", "台账查询") }
            }
            Divider()
            NavigationLink(destination: DashboardView()) {
              menuRow("📊", "仪表盘", "库存总值 · 低库存提醒 · 本月出入库")
            }
            NavigationLink(destination: LifeBoardView()) {
              menuRow("🧻", "生活用品看板", "领用频率 · 到期提醒 · 标准周期")
            }
          }.dmCard()
        }.padding(12)
      }.refreshable { await s.syncMerge() }
    }
  }
  func statCard(_ v: String, _ label: String) -> some View {
    VStack(spacing: 4) {
      Text(v).font(.system(size: 24, weight: .semibold)).foregroundColor(Color.dmBlue)
      Text(label).font(.system(size: 13)).foregroundColor(.secondary)
    }.padding(.vertical, 14).frame(maxWidth: .infinity).background(Color.white).cornerRadius(14)
  }
  func quickCell(_ icon: String, _ name: String) -> some View {
    VStack(spacing: 6) {
      Text(icon).font(.system(size: 30))
      Text(name).font(.system(size: 14)).foregroundColor(Color.dmText)
    }.frame(maxWidth: .infinity).padding(.vertical, 8)
  }
  func quickLink<D: View>(_ icon: String, _ name: String, _ dest: D) -> some View {
    NavigationLink(destination: dest) { quickCell(icon, name) }
  }
}
func menuRow(_ icon: String, _ title: String, _ sub: String) -> some View {
  HStack(spacing: 12) {
    Text(icon).font(.system(size: 22))
      .frame(width: 46, height: 46).background(Color.dmLight).clipShape(Circle())
    VStack(alignment: .leading, spacing: 3) {
      Text(title).font(.system(size: 16, weight: .semibold)).foregroundColor(Color.dmText)
      Text(sub).font(.system(size: 13)).foregroundColor(.secondary)
    }
    Spacer()
    Text("›").foregroundColor(.secondary)
  }.padding(.vertical, 4)
}

func lowSpecTitle(_ item: LowSpecItem) -> String {
  let specName: String = item.spec?["spec"]?.s ?? ""
  let matName: String = item.mat["name"]?.s ?? ""
  if specName.isEmpty { return matName }
  return matName + "（" + specName + "）"
}
func lowSpecUnit(_ item: LowSpecItem) -> String {
  let u: String = item.spec?["unit"]?.s ?? ""
  if !u.isEmpty { return u }
  return item.mat["unit"]?.s ?? ""
}
func lowSpecLoc(_ item: LowSpecItem) -> String {
  let loc: String = item.spec?["location"]?.s ?? ""
  if !loc.isEmpty { return loc }
  return item.mat["location"]?.s ?? ""
}
struct TrendChart: View {
  @EnvironmentObject var s: Store
  var body: some View {
    let cal = Calendar.current
    let days: [(String, Double, Double)] = (0..<7).reversed().map { back in
      let day = cal.date(byAdding: .day, value: -back, to: cal.startOfDay(for: Date()))!
      let t0 = day.timeIntervalSince1970 * 1000, t1 = t0 + 86400000
      let inn = s.records.filter { ($0["type"]?.s ?? "") == "IN" && ($0["ts"]?.n ?? 0) >= t0 && ($0["ts"]?.n ?? 0) < t1 }.reduce(0.0) { $0 + ($1["qty"]?.n ?? 0) }
      let out = s.records.filter { ($0["type"]?.s ?? "") == "OUT" && ($0["ts"]?.n ?? 0) >= t0 && ($0["ts"]?.n ?? 0) < t1 }.reduce(0.0) { $0 + ($1["qty"]?.n ?? 0) }
      let f = DateFormatter(); f.dateFormat = "MM-dd"
      return (f.string(from: day), inn, out)
    }
    let maxV = max(1, days.map { max($0.1, $0.2) }.max() ?? 1)
    HStack(alignment: .bottom, spacing: 6) {
      ForEach(Array(days.enumerated()), id: \.offset) { _, d in
        VStack(spacing: 4) {
          HStack(alignment: .bottom, spacing: 2) {
            Rectangle().fill(Color.dmGreen).frame(width: 9, height: max(1, 110 * d.1 / maxV))
            Rectangle().fill(Color.dmRed).frame(width: 9, height: max(1, 110 * d.2 / maxV))
          }.frame(height: 112, alignment: .bottom)
          Text(d.0).font(.system(size: 10)).foregroundColor(.secondary)
        }.frame(maxWidth: .infinity)
      }
    }
  }
}

struct LifeBoardView: View {
  @EnvironmentObject var s: Store
  var body: some View {
    let cells = s.stockCells()
    let since = Date().timeIntervalSince1970 * 1000 - 30 * 86400000
    let list = s.materials.filter {
      ($0["category"]?.s ?? "").contains("生活") || ($0["name"]?.s ?? "").contains("生活")
    }.sorted { ($0["name"]?.s ?? "") < ($1["name"]?.s ?? "") }
    List {
      Section("🧻 生活用品看板（领用频率 · 到期提醒 · 标准周期）") {
        ForEach(Array(list.enumerated()), id: \.offset) { _, m in
          let uuid = m["uuid"]?.s ?? ""
          let outs = s.records.filter { $0["materialUuid"]?.s == uuid && ($0["type"]?.s ?? "") == "OUT" }
          let recent = outs.filter { ($0["ts"]?.n ?? 0) >= since }
          let last = outs.map { $0["ts"]?.n ?? 0 }.max() ?? 0
          let stock = s.totalStock(uuid, cells: cells)
          let warn = m["warnQty"]?.n ?? 0
          NavigationLink(destination: MaterialDetail(mat: m, cells: cells[uuid] ?? [:])) {
            VStack(alignment: .leading, spacing: 3) {
              HStack {
                Text(m["name"]?.s ?? "").font(.headline)
                Spacer()
                Text(fmtQ(stock) + (m["unit"]?.s ?? ""))
                  .foregroundColor(warn > 0 && stock <= warn ? Color.dmRed : Color.dmGreen)
              }
              Text("近30日领用 \(recent.count) 笔 · 共 \(fmtQ(recent.reduce(0.0) { $0 + ($1["qty"]?.n ?? 0) }))\(m["unit"]?.s ?? "") · 上次领用 \(last > 0 ? fmtDate(last) : "无")\(warn > 0 && stock <= warn ? " · ⚠ 到期/低库存提醒" : "")")
                .font(.caption).foregroundColor(.secondary)
            }
          }
        }
        if list.isEmpty { Text("暂无生活类物资（分类含「生活」）").foregroundColor(.secondary) }
      }
    }.navigationTitle("生活用品看板")
  }
}


// ---------- 业务 ----------
struct BizMenuView: View {
  @Binding var tab: Int
  var body: some View {
    Page(title: "业务办理") {
      ScrollView {
        VStack(spacing: 12) {
          Text("选择业务类型进行办理。所有单据自动登记入账，可在「台账」中查询追溯。工具借还只登记借还台账，不占用库存。")
            .font(.system(size: 14)).foregroundColor(.secondary).dmCard()
          navCard("⬇️", "入库点验", "到货签收 · 数量核验", BizFormView("IN"))
          navCard("⬆️", "出库点验", "发货核验 · 库存扣减", BizFormView("OUT"))
          navCard("🔄", "物资调拨", "库间调拨转移", BizFormView("TRANSFER"))
          navCard("♻️", "废旧物资处理", "报废审批 · 处置", BizFormView("SCRAP"))
          navCard("🔧", "工具借还", "借用登记 · 归还销账（不占用库存）", ToolHomeView())
          navCard("💊", "药品领用", "领用登记 · 归还销账（领用扣库存）", MedicineView())
          navCard("📊", "仪表盘", "库存总值 · 预警 · 本月出入库", DashboardView())
          navCard("🧻", "生活用品看板", "领用频率 · 到期提醒 · 标准周期", LifeBoardView())
          navCard("🤖", "AI库存预测", "还能用多久 · 补货清单 · 异常/呆滞预警", PredictHomeView())
          HStack { Text("🔍 查询与统计").font(.headline).foregroundColor(Color.dmText); Spacer() }
            .padding(.top, 6)
          navCard("📦", "物资查询", "按名称/编码/规格", QueryView(mode: "material"))
          navCard("📊", "库存查询", "按物资/仓库/规格", QueryView(mode: "stock"))
          navCard("🙋", "领用人查询", "按领用人姓名", QueryView(mode: "recipient"))
          navCard("🏢", "领用单位查询", "按领用单位", QueryView(mode: "unit"))
          Button { tab = 3 } label: { menuRow("📒", "台账查询", "出入库/调拨/盘点全记录").dmCard() }
          navCard("⚠️", "库存预警物资查询", "实时库存≤预警值的物资高亮汇总", QueryView(mode: "warn"))
          navCard("📈", "领用统计", "按领用人汇总领用数量与笔数", QueryView(mode: "stats"))
        }.padding(12)
      }
    }
  }
  func navCard<D: View>(_ icon: String, _ t: String, _ sub: String, _ dest: D) -> some View {
    NavigationLink(destination: dest) { menuRow(icon, t, sub).dmCard() }
  }
}
struct ToolHomeView: View {
  var body: some View {
    List {
      NavigationLink("🔧 工具借出登记") { BizFormView("TOOL_OUT") }
      NavigationLink("↩️ 工具归还 / 未还清单") { ToolLoansView() }
    }.navigationTitle("工具借还")
  }
}

struct QueryView: View {
  @EnvironmentObject var s: Store
  var mode: String
  @State var q = ""
  var title: String {
    ["material":"物资查询","stock":"库存查询","recipient":"领用人查询",
     "unit":"领用单位查询","warn":"库存预警物资查询","stats":"领用统计"][mode] ?? "查询"
  }
  var body: some View {
    let cells = s.stockCells()
    let sc = s.specCells()
    let grouped = predGroupedRecords(s)
    List {
      if mode == "warn" {
        // 分规格预警（安卓 v11.76）：每行一个低于预警值的规格
        let lows: [LowSpecItem] = s.lowStockSpecs(sc).filter { item in
          if q.isEmpty { return true }
          let hay: String = lowSpecTitle(item) + " " + (item.mat["code"]?.s ?? "")
            + " " + lowSpecLoc(item)
          return hay.localizedCaseInsensitiveContains(q)
        }
        ForEach(Array(lows.enumerated()), id: \.offset) { _, item in
          NavigationLink(destination: MaterialDetail(mat: item.mat,
                                                     cells: cells[item.mat["uuid"]?.s ?? ""] ?? [:])) {
            VStack(alignment: .leading, spacing: 3) {
              HStack {
                Text(lowSpecTitle(item)).font(.headline).foregroundColor(Color.dmRed)
                Spacer()
                Text(fmtQ(item.stock) + lowSpecUnit(item)).foregroundColor(Color.dmRed)
              }
              Text("预警值 \(fmtQ(item.warn)) · 缺口 \(fmtQ(max(0, item.warn - item.stock)))"
                   + (lowSpecLoc(item).isEmpty ? "" : " · 📍" + lowSpecLoc(item)))
                .font(.caption).foregroundColor(.secondary)
            }
          }.listRowBackground(Color.dmRed.opacity(0.10))
        }
        if lows.isEmpty { Text("暂无低库存规格").foregroundColor(Color.dmGreen) }
      } else if mode == "recipient" || mode == "unit" || mode == "stats" {
        let key = mode == "unit" ? "recipientUnit" : "recipient"
        let groups = groupOut(key: key)
        ForEach(Array(groups.enumerated()), id: \.offset) { _, g in
          VStack(alignment: .leading, spacing: 3) {
            HStack {
              Text(g.0.isEmpty ? "（未填）" : g.0).font(.headline)
              Spacer()
              Text("\(g.2) 笔 · 共 \(fmtQ(g.1))").foregroundColor(Color.dmBlue)
            }
            ForEach(Array(g.3.prefix(5).enumerated()), id: \.offset) { _, r in
              Text("\(fmtDate(r["ts"]?.n ?? 0)) · \(r["materialName"]?.s ?? "") \(fmtQ(r["qty"]?.n ?? 0))\(r["materialUnit"]?.s ?? "")")
                .font(.caption).foregroundColor(.secondary)
            }
          }
        }
        if groups.isEmpty { Text("暂无领用记录").foregroundColor(.secondary) }
      } else {
        let list = s.materials.filter { m in
          if q.isEmpty { return true }
          let specText = s.specRows(m["uuid"]?.s ?? "")
            .map { ($0["spec"]?.s ?? "") + " " + ($0["location"]?.s ?? "") }.joined(separator: " ")
          let hay = [m["name"]?.s ?? "", m["spec"]?.s ?? "", specText, m["code"]?.s ?? "",
                     m["category"]?.s ?? "", m["location"]?.s ?? "", m["nameEn"]?.s ?? "",
                     s.whName(m["defaultWarehouseUuid"]?.s ?? "")].joined(separator: " ")
          return hay.localizedCaseInsensitiveContains(q)
        }.sorted { ($0["name"]?.s ?? "") < ($1["name"]?.s ?? "") }
        ForEach(Array(list.prefix(200).enumerated()), id: \.offset) { _, m in
          let stock = s.totalStock(m["uuid"]?.s ?? "", cells: cells)
          let warn = m["warnQty"]?.n ?? 0
          NavigationLink(destination: MaterialDetail(mat: m, cells: cells[m["uuid"]?.s ?? ""] ?? [:])) {
            VStack(alignment: .leading, spacing: 3) {
              HStack {
                Text(m["name"]?.s ?? "").font(.headline)
                  .foregroundColor(mode == "warn" ? Color.dmRed : Color.dmText)
                Spacer()
                Text(fmtQ(stock) + (m["unit"]?.s ?? ""))
                  .foregroundColor(stock <= warn ? Color.dmRed : Color.dmGreen)
              }
              Text([m["spec"]?.s ?? "", m["code"]?.s ?? "", s.whName(m["defaultWarehouseUuid"]?.s ?? ""),
                    mode == "warn" ? "预警值 \(fmtQ(warn))" : ""]
                .filter { !$0.isEmpty }.joined(separator: " · "))
                .font(.caption).foregroundColor(.secondary)
              PredictSummaryLine(mat: m, grouped: grouped, cells: cells, link: false)
            }
          }.listRowBackground(mode == "warn" ? Color.dmRed.opacity(0.10) : Color(.systemBackground))
        }
        if list.count > 200 { Text("仅显示前 200 项，共 \(list.count) 项，请搜索缩小范围").font(.caption).foregroundColor(.secondary) }
        if list.isEmpty { Text("暂无符合条件的物资").foregroundColor(.secondary) }
      }
    }.navigationTitle(title)
    .searchable(text: $q, prompt: mode == "stock" ? "物资/仓库/规格" : "名称/编码/规格")
  }
  func groupOut(key: String) -> [(String, Double, Int, [Row])] {
    var map: [String:[Row]] = [:]
    for r in s.records where (r["type"]?.s ?? "") == "OUT" {
      let k = (r[key]?.s ?? "").trimmingCharacters(in: .whitespaces)
      if !q.isEmpty && !k.localizedCaseInsensitiveContains(q) { continue }
      map[k, default: []].append(r)
    }
    return map.map { k, v in
      (k, v.reduce(0.0) { $0 + ($1["qty"]?.n ?? 0) }, v.count,
       v.sorted { ($0["ts"]?.n ?? 0) > ($1["ts"]?.n ?? 0) })
    }.sorted { $0.1 > $1.1 }
  }
}

// ---------- 盘点 ----------
struct StocktakeView: View {
  @EnvironmentObject var s: Store
  var body: some View {
    let history = s.records.filter { ["STOCKTAKE", "TAKE"].contains($0["type"]?.s ?? "") }
      .sorted { ($0["ts"]?.n ?? 0) > ($1["ts"]?.n ?? 0) }
    Page(title: "库存盘点") {
      ScrollView {
        VStack(spacing: 12) {
          Text("盘点结果以「实点数 - 系统数」计算差异，保存后自动生成盘盈/盘亏调整单入账。")
            .font(.system(size: 14)).foregroundColor(.secondary).dmCard()
          NavigationLink(destination: BizFormView("STOCKTAKE")) { blueBtn("+ 新建盘点单") }
          HStack { Text("历史盘点记录").font(.headline).foregroundColor(Color.dmText); Spacer() }
            .padding(.top, 4)
          if history.isEmpty {
            VStack(spacing: 6) {
              Text("暂无盘点记录").foregroundColor(.secondary)
              Text("点击上方按钮新建盘点单").foregroundColor(.secondary).font(.system(size: 14))
            }.padding(.top, 30)
          } else {
            ForEach(Array(history.prefix(100).enumerated()), id: \.offset) { _, r in
              VStack(alignment: .leading, spacing: 4) {
                HStack {
                  Text(r["materialName"]?.s ?? "").font(.headline).foregroundColor(Color.dmText)
                  Spacer()
                  Text("实点 \(fmtQ(r["qty"]?.n ?? 0))\(r["materialUnit"]?.s ?? "")").foregroundColor(Color.dmBlue)
                }
                Text("\(fmtDate(r["ts"]?.n ?? 0)) · \(s.whName(r["whFromUuid"]?.s ?? "")) · \(r["operator"]?.s ?? "") · \(r["reason"]?.s ?? "")")
                  .font(.caption).foregroundColor(.secondary)
              }.dmCard()
            }
          }
        }.padding(12)
      }.refreshable { await s.syncMerge() }
    }
  }
}

// ---------- 台账 ----------
struct LedgerView: View {
  @EnvironmentObject var s: Store
  @State var q = ""
  @State var filter = "全部"
  @State var shareURL: URL? = nil
  @State var showImport = false
  @State var msg = ""
  @State var gateTitle = ""
  @State var gateAction: (() -> Void)? = nil
  func gated(_ title: String, _ act: @escaping () -> Void) {
    gateTitle = title; gateAction = act
  }
  var body: some View {
    let recs = filtered()
    let sc = s.specCells()
    Page(title: "台账查询") {
      ScrollView {
        VStack(spacing: 12) {
          HStack(spacing: 4) {
            ForEach(["全部", "入库", "出库", "报废", "工具", "药品"], id: \.self) { f in
              Button(f) { filter = f }
                .font(.system(size: 15))
                .foregroundColor(filter == f ? Color.dmBlue : .secondary)
                .padding(.horizontal, 12).padding(.vertical, 8)
                .background(filter == f ? Color.dmLight : Color.clear).cornerRadius(16)
            }
            Spacer()
          }.padding(8).background(Color.white).cornerRadius(14)
          HStack(spacing: 8) {
            Text("🔍")
            TextField("搜索物资/领用人/单位/事由/工具借还", text: $q)
          }.padding(13).background(Color.white).cornerRadius(14)
          HStack(spacing: 10) {
            smallBtn("导出\nCSV") { gated("导出台账 CSV") { shareURL = exportLedgerFile(recs, ext: "csv", sep: ",") } }
            smallBtn("导出\nExcel") { gated("导出台账 Excel") { shareURL = exportLedgerFile(recs, ext: "xls", sep: "\t") } }
            smallBtn("备份数\n据") { gated("备份数据") { shareURL = s.writeTemp("zhicang-backup.json", s.exportJSON()) } }
            smallBtn("还原数\n据") { gated("还原数据") { showImport = true } }
          }
          HStack(spacing: 10) {
            NavigationLink(destination: AdjustHistoryView()) {
              Text("调整历史").foregroundColor(Color.dmBlue)
                .frame(maxWidth: .infinity).padding(.vertical, 12)
                .background(Color.dmLight).cornerRadius(10)
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.dmBlue.opacity(0.6)))
            }
            Button { gated("导入数据") { showImport = true } } label: {
              Text("导入数据").foregroundColor(Color.dmBlue)
                .frame(maxWidth: .infinity).padding(.vertical, 12)
                .background(Color.dmLight).cornerRadius(10)
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.dmBlue.opacity(0.6)))
            }
          }
          Button { gated("导出物资档案") { shareURL = exportArchiveFile() } } label: {
            Text("📦 导出物资档案（含实时库存与预警）").font(.headline).foregroundColor(.white)
              .frame(maxWidth: .infinity).padding(.vertical, 14)
              .background(Color.dmOrange).cornerRadius(10)
          }
          if !msg.isEmpty { Text(msg).font(.footnote).foregroundColor(Color.dmBlue) }
          Text("共 \(recs.count) 条\(recs.count > 200 ? "（显示最新 200 条）" : "")")
            .font(.caption).foregroundColor(.secondary).frame(maxWidth: .infinity, alignment: .leading)
          ForEach(Array(recs.prefix(200).enumerated()), id: \.offset) { _, r in
            ledgerCard(r, sc: sc)
          }
          if recs.isEmpty { Text("暂无台账记录").foregroundColor(.secondary).padding(.top, 20) }
        }.padding(12)
      }.refreshable { await s.syncMerge() }
    }
    .sheet(item: $shareURL) { url in ShareSheet(url: url) }
    .sheet(isPresented: Binding(get: { gateAction != nil },
                                set: { if !$0 { gateAction = nil } })) {
      NavigationView {
        PasswordGateView(title: gateTitle) { gateAction?(); gateAction = nil }
      }
    }
    .fileImporter(isPresented: $showImport, allowedContentTypes: [.json, .data]) { result in
      if case .success(let url) = result {
        msg = s.importJSONFile(url) ?? "导入成功，正在同步…"
      }
    }
  }
  func smallBtn(_ t: String, _ act: @escaping () -> Void) -> some View {
    Button(action: act) {
      Text(t).font(.system(size: 15)).foregroundColor(Color.dmBlue)
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity).padding(.vertical, 10)
        .background(Color.dmLight).cornerRadius(10)
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.dmBlue.opacity(0.6)))
    }
  }
  func filtered() -> [Row] {
    s.records.filter { r in
      let t = r["type"]?.s ?? ""
      switch filter {
      case "入库": if t != "IN" { return false }
      case "出库": if t != "OUT" { return false }
      case "报废": if t != "SCRAP" { return false }
      case "工具": if t != "TOOL_OUT" && t != "TOOL_IN" { return false }
      case "药品":
        let m = s.materials.first { ($0["uuid"]?.s ?? "") == (r["materialUuid"]?.s ?? "") }
        if !((t == "IN" || t == "OUT") && s.isMedMaterial(m)) && !s.isMedRecord(r) { return false }
        if s.isHiddenMedZero(r) { return false }
      default: break
      }
      if q.isEmpty { return true }
      let hay = [r["materialName"]?.s ?? "", r["materialSpec"]?.s ?? "", r["recipient"]?.s ?? "",
                 r["recipientUnit"]?.s ?? "", r["reason"]?.s ?? "", r["note"]?.s ?? "",
                 r["operator"]?.s ?? "", s.recordLocation(r),
                 s.whName(r["whFromUuid"]?.s ?? ""), s.whName(r["whToUuid"]?.s ?? "")]
        .joined(separator: " ")
      return hay.localizedCaseInsensitiveContains(q)
    }.sorted { ($0["ts"]?.n ?? 0) > ($1["ts"]?.n ?? 0) }
  }
  func ledgerCard(_ r: Row, sc: [String:[String:[String:Double]]]) -> some View {
    // 对齐安卓 LedgerFragment：出库行「剩余」=本行规格在来源仓；工具借还「剩余可借」=max(0,本行规格总)；
    // 其余「规格库存」=本行规格全仓。信息行：类型 · 仓库 · 货位 · 经手人（工具/药品行显示借用人/领用人）。
    let t = r["type"]?.s ?? ""
    let matUuid = r["materialUuid"]?.s ?? ""
    let specKey = s.resolveSpecKey(r)
    let unit = r["materialUnit"]?.s ?? ""
    let qtyText: String
    let qtyColor: Color
    switch t {
    case "TRANSFER": qtyText = "调拨 " + fmtQ(r["qty"]?.n ?? 0) + unit; qtyColor = Color.dmBlue
    case "STOCKTAKE", "TAKE": qtyText = "盘点 " + fmtQ(r["qty"]?.n ?? 0) + unit; qtyColor = Color.dmOrange
    case "TOOL_OUT": qtyText = "借出 " + fmtQ(r["qty"]?.n ?? 0) + unit; qtyColor = Color.dmOrange
    case "TOOL_IN": qtyText = "归还 " + fmtQ(r["qty"]?.n ?? 0) + unit; qtyColor = Color.dmGreen
    case "IN", "OPENING": qtyText = "+" + fmtQ(r["qty"]?.n ?? 0) + unit; qtyColor = Color.dmGreen
    default: qtyText = "-" + fmtQ(r["qty"]?.n ?? 0) + unit; qtyColor = Color.dmRed
    }
    let remainText: String
    if t == "OUT" {
      remainText = "剩余 " + fmtQ(s.specAt(matUuid, specKey, r["whFromUuid"]?.s ?? "", sc)) + unit
    } else if t == "TOOL_OUT" || t == "TOOL_IN" {
      remainText = "剩余可借 " + fmtQ(s.specAvailBorrow(matUuid, specKey, sc)) + unit
    } else {
      remainText = "规格库存 " + fmtQ(s.specTotal(matUuid, specKey, sc)) + unit
    }
    let mat = s.materials.first { ($0["uuid"]?.s ?? "") == matUuid }
    let defWhName = s.whName(mat?["defaultWarehouseUuid"]?.s ?? "")
    let wh: String
    if t == "TRANSFER" {
      wh = s.whName(r["whFromUuid"]?.s ?? "") + " → " + s.whName(r["whToUuid"]?.s ?? "")
    } else if t == "IN" || t == "OPENING" {
      let n = s.whName(r["whToUuid"]?.s ?? ""); wh = n.isEmpty ? defWhName : n
    } else {
      let n = s.whName(r["whFromUuid"]?.s ?? ""); wh = n.isEmpty ? defWhName : n
    }
    let op = r["operator"]?.s ?? ""
    let loc = s.recordLocation(r)
    let infoLine: String
    if t == "TOOL_OUT" || t == "TOOL_IN" {
      let borrower = (r["recipient"]?.s ?? "").isEmpty ? "-" : (r["recipient"]?.s ?? "")
      infoLine = "\(typeName(t)) · \(wh.isEmpty ? "-" : wh) · 借用人 \(borrower) · \(op.isEmpty ? "-" : op)"
    } else if s.isMedRecord(r) {
      let borrower = (r["recipient"]?.s ?? "").isEmpty ? "-" : (r["recipient"]?.s ?? "")
      infoLine = "\(typeName(t)) · \(wh.isEmpty ? "-" : wh) · 领用人 \(borrower) · \(op.isEmpty ? "-" : op)"
    } else {
      infoLine = "\(typeName(t)) · \(wh.isEmpty ? "-" : wh) · \(loc.isEmpty ? "-" : loc) · \(op.isEmpty ? "-" : op)"
    }
    let bottom = [r["recipient"]?.s ?? "", r["recipientUnit"]?.s ?? "",
                  ["库存盘点", "物资调拨", "工具借出", "工具归还"].contains(r["reason"]?.s ?? "")
                    ? "" : (r["reason"]?.s ?? ""),
                  r["note"]?.s ?? ""]
      .filter { !$0.isEmpty }.joined(separator: " · ")
    return VStack(alignment: .leading, spacing: 7) {
      HStack(alignment: .top) {
        Text("\(r["materialName"]?.s ?? "")\((r["materialSpec"]?.s ?? "").isEmpty ? "" : "（\(r["materialSpec"]?.s ?? "")）")")
          .font(.system(size: 16, weight: .semibold)).foregroundColor(Color.dmText)
        Spacer()
        Text(qtyText)
          .font(.system(size: 15, weight: .semibold))
          .foregroundColor(qtyColor)
          .padding(.horizontal, 12).padding(.vertical, 5)
          .background(qtyColor.opacity(0.12)).cornerRadius(16)
      }
      Text(remainText)
        .font(.system(size: 13)).foregroundColor(.secondary)
        .frame(maxWidth: .infinity, alignment: .trailing)
      Text(infoLine)
        .font(.system(size: 14)).foregroundColor(.secondary)
      HStack(spacing: 8) {
        Text(fmtDate(r["ts"]?.n ?? 0)).font(.system(size: 13)).foregroundColor(Color.dmBlue)
          .padding(.horizontal, 10).padding(.vertical, 4)
          .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.dmBlue.opacity(0.5)))
        Text(bottom.isEmpty ? "-" : bottom)
          .font(.system(size: 13)).foregroundColor(.secondary).lineLimit(1)
      }
    }.dmCard()
  }
  func exportLedgerFile(_ recs: [Row], ext: String, sep: String) -> URL {
    let sc = s.specCells()
    let alive = Set(s.materials.map { $0["uuid"]?.s ?? "" })
    var lines = [["类型", "物资", "规格", "单位", "仓库", "位置", "数量", "当前库存",
                  "经手人", "领用人", "领用单位", "时间", "备注"].joined(separator: sep)]
    for r in recs {
      // 安卓口径：已删档案的台账不导出；药品消耗/还0记录不导出
      if !alive.contains(r["materialUuid"]?.s ?? "") { continue }
      if s.isHiddenMedZero(r) { continue }
      let t = r["type"]?.s ?? ""
      let matUuid = r["materialUuid"]?.s ?? ""
      let specKey = s.resolveSpecKey(r)
      let mat = s.materials.first { ($0["uuid"]?.s ?? "") == matUuid }
      var wh: String
      if t == "TRANSFER" {
        wh = s.whName(r["whFromUuid"]?.s ?? "") + " → " + s.whName(r["whToUuid"]?.s ?? "")
      } else if t == "IN" || t == "OPENING" {
        wh = s.whName(r["whToUuid"]?.s ?? "")
      } else {
        wh = s.whName(r["whFromUuid"]?.s ?? "")
      }
      if wh.isEmpty { wh = s.whName(mat?["defaultWarehouseUuid"]?.s ?? "") }
      let remain = t == "OUT"
        ? s.specAt(matUuid, specKey, r["whFromUuid"]?.s ?? "", sc)
        : s.specTotal(matUuid, specKey, sc)
      lines.append([typeName(t), r["materialName"]?.s ?? "", r["materialSpec"]?.s ?? "",
                    r["materialUnit"]?.s ?? "", wh, s.recordLocation(r),
                    fmtQ(r["qty"]?.n ?? 0), fmtQ(remain),
                    r["operator"]?.s ?? "", r["recipient"]?.s ?? "",
                    r["recipientUnit"]?.s ?? "", fmtDate(r["ts"]?.n ?? 0), r["note"]?.s ?? ""]
        .map { $0.replacingOccurrences(of: sep, with: " ") }.joined(separator: sep))
    }
    return s.writeTemp("ledger.\(ext)", lines.joined(separator: "\r\n"))
  }
  func exportArchiveFile() -> URL {
    let sc = s.specCells()
    let cellsAll = s.stockCells()
    var lines = [["物资", "规格", "单位", "编码", "分类", "默认仓", "位置", "实时库存", "预警值", "预警状态", "单价"].joined(separator: "\t")]
    for m in s.materials.sorted(by: { ($0["name"]?.s ?? "") < ($1["name"]?.s ?? "") }) {
      let uuid = m["uuid"]?.s ?? ""
      let rows = s.specRows(uuid)
      if rows.isEmpty {
        let stock = s.totalStock(uuid, cells: cellsAll)
        let warn = m["warnQty"]?.n ?? 0
        lines.append([m["name"]?.s ?? "", m["spec"]?.s ?? "", m["unit"]?.s ?? "", m["code"]?.s ?? "",
                      m["category"]?.s ?? "", s.whName(m["defaultWarehouseUuid"]?.s ?? ""),
                      m["location"]?.s ?? "", fmtQ(stock), fmtQ(warn),
                      warn > 0 && stock <= warn ? "⚠ 库存预警" : "正常",
                      fmtQ(m["price"]?.n ?? m["unitPrice"]?.n ?? 0)]
          .map { $0.replacingOccurrences(of: "\t", with: " ") }.joined(separator: "\t"))
      } else {
        for sp in rows {
          let key = sp["uuid"]?.s ?? ""
          let stock = s.specTotal(uuid, key, sc)
          let warn = sp["warnQty"]?.n ?? sp["warn"]?.n ?? 0
          let whUuid = (sp["warehouseUuid"]?.s ?? "").isEmpty
            ? (m["defaultWarehouseUuid"]?.s ?? "") : (sp["warehouseUuid"]?.s ?? "")
          lines.append([m["name"]?.s ?? "", sp["spec"]?.s ?? sp["name"]?.s ?? "",
                        (sp["unit"]?.s ?? "").isEmpty ? (m["unit"]?.s ?? "") : (sp["unit"]?.s ?? ""),
                        sp["code"]?.s ?? "", m["category"]?.s ?? "", s.whName(whUuid),
                        sp["location"]?.s ?? "", fmtQ(stock), fmtQ(warn),
                        warn > 0 && stock <= warn ? "⚠ 库存预警" : "正常",
                        fmtQ(sp["price"]?.n ?? sp["unitPrice"]?.n ?? 0)]
            .map { $0.replacingOccurrences(of: "\t", with: " ") }.joined(separator: "\t"))
        }
      }
    }
    return s.writeTemp("物资档案含库存预警.xls", lines.joined(separator: "\r\n"))
  }
}
struct AdjustHistoryView: View {
  @EnvironmentObject var s: Store
  var body: some View {
    let list = (s.collections["adjusts"] ?? []).sorted { ($0["ts"]?.n ?? $0["updatedAt"]?.n ?? 0) > ($1["ts"]?.n ?? $1["updatedAt"]?.n ?? 0) }
    List {
      ForEach(Array(list.prefix(200).enumerated()), id: \.offset) { _, r in
        VStack(alignment: .leading, spacing: 2) {
          Text([r["materialName"]?.s ?? "", r["type"]?.s ?? "", fmtQ(r["qty"]?.n ?? 0)]
            .filter { !$0.isEmpty }.joined(separator: " · ")).font(.headline)
          Text([fmtDate(r["ts"]?.n ?? r["updatedAt"]?.n ?? 0), r["reason"]?.s ?? "", r["note"]?.s ?? "", r["operator"]?.s ?? ""]
            .filter { !$0.isEmpty }.joined(separator: " · "))
            .font(.caption).foregroundColor(.secondary)
        }
      }
      if list.isEmpty { Text("暂无调整历史").foregroundColor(.secondary) }
    }.navigationTitle("调整历史 (\(list.count))")
  }
}


// ---------- 物资主数据（物资档案 / 仓库档案） ----------
struct MaterialsView: View {
  @EnvironmentObject var s: Store
  @State var mode = "material"
  @State var q = ""
  @State var showAdd = false
  @State var showAddWh = false
  @State var editMat: Row? = nil
  @State var editWh: Row? = nil
  @State var deleteMat: Row? = nil
  @State var deleteWh: Row? = nil
  @State var confirmClear = false
  @State var limit = 100
  @State var msg = ""
  @AppStorage("dmShowSearch") var showSearch = false
  var body: some View {
    let cells = s.stockCells()
    let grouped = predGroupedRecords(s)
    let list = s.materials.filter { m in
      if q.isEmpty { return true }
      let hay = [m["name"]?.s ?? "", m["spec"]?.s ?? "", m["code"]?.s ?? "", m["nameEn"]?.s ?? ""].joined(separator: " ")
      return hay.localizedCaseInsensitiveContains(q)
    }.sorted { ($0["name"]?.s ?? "") < ($1["name"]?.s ?? "") }
    Page(title: "物资主数据") {
      ScrollView {
        VStack(spacing: 12) {
          HStack(spacing: 12) {
            Button { mode = "material" } label: {
              Text("📦 物资档案").font(.headline)
                .foregroundColor(mode == "material" ? .white : Color.dmBlue)
                .frame(maxWidth: .infinity).padding(.vertical, 14)
                .background(mode == "material" ? Color.dmBlue : Color.dmLight).cornerRadius(12)
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.dmBlue.opacity(mode == "material" ? 0 : 0.6)))
            }
            Button { mode = "warehouse" } label: {
              Text("🏭 仓库档案").font(.headline)
                .foregroundColor(mode == "warehouse" ? .white : Color.dmBlue)
                .frame(maxWidth: .infinity).padding(.vertical, 14)
                .background(mode == "warehouse" ? Color.dmBlue : Color.dmLight).cornerRadius(12)
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.dmBlue.opacity(mode == "warehouse" ? 0 : 0.6)))
            }
          }
          if !msg.isEmpty { Text(msg).font(.footnote).foregroundColor(Color.dmBlue) }
          if mode == "material" {
            NavigationLink(destination: MergeView(auto: true)) { grayBtn("🧬 重复档案归并（同名档案合并）") }
            NavigationLink(destination: MergeView(auto: false)) { grayBtn("🔀 手动档案合并（自选档案合并）") }
            Button { confirmClear = true } label: { grayBtn("🧹 清理送货单编码（清供应商货号）") }
            if showSearch {
              HStack(spacing: 8) { Text("🔍"); TextField("搜索名称/规格/编码", text: $q) }
                .padding(13).background(Color.white).cornerRadius(14)
            }
            VStack(alignment: .leading, spacing: 12) {
              Text("📦 物资档案（\(list.count)）").font(.headline).foregroundColor(Color.dmText)
              Button { showAdd = true } label: {
                Text("+ 新增物资").font(.headline).foregroundColor(.white)
                  .padding(.horizontal, 22).padding(.vertical, 12)
                  .background(Color.dmBlue).cornerRadius(10)
              }
            }.dmCard()
            ForEach(Array(list.prefix(limit).enumerated()), id: \.offset) { _, m in
              materialCard(m, cells: cells, grouped: grouped)
            }
            if list.count > limit {
              Button("显示更多（已显示 \(limit) / \(list.count)）") { limit += 100 }
                .foregroundColor(Color.dmBlue).padding(.vertical, 8)
            }
          } else {
            VStack(alignment: .leading, spacing: 12) {
              Text("🏭 仓库档案（\(s.warehouses.count)）").font(.headline).foregroundColor(Color.dmText)
              Button { showAddWh = true } label: {
                Text("+ 新增仓库").font(.headline).foregroundColor(.white)
                  .padding(.horizontal, 22).padding(.vertical, 12)
                  .background(Color.dmBlue).cornerRadius(10)
              }
            }.dmCard()
            ForEach(Array(s.warehouses.sorted { ($0["name"]?.s ?? "") < ($1["name"]?.s ?? "") }.enumerated()), id: \.offset) { _, w in
              VStack(alignment: .leading, spacing: 6) {
                NavigationLink(destination: WarehouseDetail(wh: w)) {
                  VStack(alignment: .leading, spacing: 4) {
                    Text(w["name"]?.s ?? "").font(.system(size: 17, weight: .semibold)).foregroundColor(Color.dmText)
                    Text(whNote(w)).font(.system(size: 14)).foregroundColor(.secondary)
                  }.frame(maxWidth: .infinity, alignment: .leading)
                }
                HStack(spacing: 12) {
                  Button("编辑") { editWh = w }.buttonStyle(.plain).foregroundColor(Color.dmBlue)
                    .padding(.horizontal, 22).padding(.vertical, 9)
                    .background(Color.dmLight).cornerRadius(8)
                  Button("删除") { deleteWh = w }.buttonStyle(.plain).foregroundColor(Color.dmRed)
                    .padding(.horizontal, 22).padding(.vertical, 9)
                    .background(Color.dmRed.opacity(0.12)).cornerRadius(8)
                }
              }.dmCard()
            }
          }
        }.padding(12)
      }.refreshable { await s.syncMerge() }
    }
    .sheet(isPresented: $showAdd) { NavigationView { MaterialEditView(mat: nil) } }
    .sheet(isPresented: Binding(get: { editMat != nil }, set: { if !$0 { editMat = nil } })) { if let m = editMat { NavigationView { MaterialEditView(mat: m) } } }
    .sheet(isPresented: $showAddWh) { NavigationView { WarehouseEditView(wh: nil) } }
    .sheet(isPresented: Binding(get: { editWh != nil }, set: { if !$0 { editWh = nil } })) { if let w = editWh { NavigationView { WarehouseEditView(wh: w) } } }
    .confirmationDialog("删除物资「\(deleteMat?["name"]?.s ?? "")」？删除会同步到云端，台账记录保留。",
                        isPresented: Binding(get: { deleteMat != nil }, set: { if !$0 { deleteMat = nil } }),
                        titleVisibility: .visible) {
      Button("删除", role: .destructive) {
        if let m = deleteMat { s.deleteMaterial(uuid: m["uuid"]?.s ?? ""); msg = "已删除，正在同步…" }
        deleteMat = nil
      }
      Button("取消", role: .cancel) { deleteMat = nil }
    }
    .confirmationDialog("删除仓库「\(deleteWh?["name"]?.s ?? "")」？删除会同步到云端。",
                        isPresented: Binding(get: { deleteWh != nil }, set: { if !$0 { deleteWh = nil } }),
                        titleVisibility: .visible) {
      Button("删除", role: .destructive) {
        if let w = deleteWh { s.deleteWarehouse(uuid: w["uuid"]?.s ?? ""); msg = "已删除，正在同步…" }
        deleteWh = nil
      }
      Button("取消", role: .cancel) { deleteWh = nil }
    }
    .confirmationDialog("清理全部物资档案的编码（供应商货号）？清理后同步到云端。",
                        isPresented: $confirmClear, titleVisibility: .visible) {
      Button("清理编码", role: .destructive) { msg = "已清理 \(s.clearCodes()) 条编码，正在同步…" }
      Button("取消", role: .cancel) {}
    }
  }
  func specSummaryText(_ m: Row) -> String {
    let rows = s.specRows(m["uuid"]?.s ?? "")
    guard rows.count > 1 else { return "" }
    let sc = s.specCells()
    return rows.map { sp in
      let unit = (sp["unit"]?.s ?? "").isEmpty ? (m["unit"]?.s ?? "") : (sp["unit"]?.s ?? "")
      return "\(sp["spec"]?.s ?? "未填") \(fmtQ(s.specTotal(m["uuid"]?.s ?? "", sp["uuid"]?.s ?? "", sc)))\(unit)"
    }.joined(separator: " · ")
  }
  func whNote(_ w: Row) -> String {
    let n = w["note"]?.s ?? ""
    if !n.isEmpty { return n }
    let r = w["remark"]?.s ?? ""
    return r.isEmpty ? (w["description"]?.s ?? "") : r
  }
  func materialCard(_ m: Row, cells: [String:[String:Double]], grouped: [String:[Row]]) -> some View {
    let total = s.totalStock(m["uuid"]?.s ?? "", cells: cells)
    let price = m["price"]?.n ?? m["unitPrice"]?.n ?? 0
    return VStack(alignment: .leading, spacing: 6) {
      HStack(alignment: .top) {
        NavigationLink(destination: MaterialDetail(mat: m, cells: cells[m["uuid"]?.s ?? ""] ?? [:])) {
          Text(m["name"]?.s ?? "").font(.system(size: 17, weight: .semibold))
            .foregroundColor(Color.dmText).multilineTextAlignment(.leading)
        }
        Spacer()
        VStack(alignment: .trailing, spacing: 1) {
          Text("单价").font(.system(size: 12)).foregroundColor(.secondary)
          Text(String(format: "¥%.2f", price)).font(.system(size: 16, weight: .semibold)).foregroundColor(Color.dmText)
          Text(m["unit"]?.s ?? "").font(.system(size: 12)).foregroundColor(.secondary)
        }
      }
      if !(m["spec"]?.s ?? "").isEmpty {
        Text(m["spec"]?.s ?? "").font(.system(size: 14)).foregroundColor(.secondary)
      }
      Text("默认仓：\(s.whName(m["defaultWarehouseUuid"]?.s ?? "")) · 总库存：\(fmtQ(total))\(m["unit"]?.s ?? "")")
        .font(.system(size: 14)).foregroundColor(.secondary)
      let specSummary = specSummaryText(m)
      if !specSummary.isEmpty {
        Text(specSummary).font(.system(size: 13)).foregroundColor(Color.dmBlue)
      }
      if !(m["location"]?.s ?? "").isEmpty {
        Text("位置：\(m["location"]?.s ?? "")").font(.system(size: 14)).foregroundColor(.secondary)
      }
      PredictSummaryLine(mat: m, grouped: grouped, cells: cells)
      HStack(spacing: 12) {
        NavigationLink(destination: BizFormView("OUT", presetMat: m)) {
          Text("办理").foregroundColor(Color.dmBlue)
            .padding(.horizontal, 22).padding(.vertical, 9)
            .background(Color.dmLight).cornerRadius(8)
        }
        Button("编辑") { editMat = m }.buttonStyle(.plain).foregroundColor(Color.dmBlue)
          .padding(.horizontal, 22).padding(.vertical, 9)
          .background(Color.dmLight).cornerRadius(8)
        Button("删除") { deleteMat = m }.buttonStyle(.plain).foregroundColor(Color.dmRed)
          .padding(.horizontal, 22).padding(.vertical, 9)
          .background(Color.dmRed.opacity(0.12)).cornerRadius(8)
      }.padding(.top, 2)
    }.dmCard()
  }
}

struct WarehouseEditView: View {
  @EnvironmentObject var s: Store
  var wh: Row?
  @Environment(\.dismiss) var dismiss
  @State var name = ""
  @State var note = ""
  @State var msg = ""
  var body: some View {
    Form {
      TextField("仓库名称（必填）", text: $name)
      TextField("备注", text: $note)
      Button(wh == nil ? "新增仓库" : "保存修改") {
        if let e = s.saveWarehouse(uuid: wh?["uuid"]?.s, name: name, note: note) { msg = e }
        else { dismiss() }
      }.foregroundColor(Color.dmBlue)
      if !msg.isEmpty { Text(msg).font(.footnote).foregroundColor(Color.dmRed) }
    }.navigationTitle(wh == nil ? "新增仓库" : "编辑仓库")
    .toolbar { ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } } }
    .onAppear {
      if name.isEmpty, let w = wh {
        name = w["name"]?.s ?? ""
        note = w["note"]?.s ?? w["remark"]?.s ?? ""
      }
    }
  }
}

struct MergeView: View {
  @EnvironmentObject var s: Store
  var auto: Bool
  @State var sourceQ = ""
  @State var targetQ = ""
  @State var source: Row? = nil
  @State var target: Row? = nil
  @State var msg = ""
  var body: some View {
    List {
      if auto {
        let groups = dupGroups()
        Section("同名档案（\(groups.count) 组）") {
          ForEach(Array(groups.enumerated()), id: \.offset) { _, g in
            VStack(alignment: .leading, spacing: 4) {
              Text(g.0).font(.headline)
              ForEach(Array(g.1.enumerated()), id: \.offset) { _, m in
                Text("· 规格 \(m["spec"]?.s ?? "未填") · 编码 \(m["code"]?.s ?? "")")
                  .font(.caption).foregroundColor(.secondary)
              }
              Button("归并到第一条（台账一并转移）") {
                var n = 0
                for m in g.1.dropFirst() { s.mergeMaterial(from: m, into: g.1[0]); n += 1 }
                msg = "已归并 \(n) 条档案，正在同步…"
              }.font(.footnote).foregroundColor(Color.dmBlue)
            }
          }
          if groups.isEmpty { Text("暂无同名重复档案").foregroundColor(.secondary) }
        }
      } else {
        Section("源档案（将被合并删除）") { picker(q: $sourceQ, sel: $source) }
        Section("目标档案（保留）") { picker(q: $targetQ, sel: $target) }
        Button("执行合并（台账一并转移）") {
          guard let a = source, let b = target, (a["uuid"]?.s ?? "") != (b["uuid"]?.s ?? "") else {
            msg = "请选两个不同的档案"; return
          }
          s.mergeMaterial(from: a, into: b)
          msg = "已合并，正在同步…"; source = nil
        }.foregroundColor(Color.dmBlue)
      }
      if !msg.isEmpty { Text(msg).font(.footnote).foregroundColor(Color.dmBlue) }
    }.navigationTitle(auto ? "重复档案归并" : "手动档案合并")
  }
  func dupGroups() -> [(String, [Row])] {
    var map: [String:[Row]] = [:]
    for m in s.materials { map[(m["name"]?.s ?? "").trimmingCharacters(in: .whitespaces), default: []].append(m) }
    return map.filter { $0.value.count > 1 }.map { ($0.key, $0.value) }.sorted { $0.0 < $1.0 }
  }
  func picker(q: Binding<String>, sel: Binding<Row?>) -> some View {
    VStack(alignment: .leading, spacing: 6) {
      TextField("搜索名称/规格", text: q)
      if let m = sel.wrappedValue {
        HStack {
          Text("已选：\(m["name"]?.s ?? "")（\(m["spec"]?.s ?? "")）").bold()
          Spacer(); Button("重选") { sel.wrappedValue = nil }
        }
      } else if !q.wrappedValue.isEmpty {
        ForEach(Array(s.materials.filter {
          ($0["name"]?.s ?? "").localizedCaseInsensitiveContains(q.wrappedValue)
            || ($0["spec"]?.s ?? "").localizedCaseInsensitiveContains(q.wrappedValue)
        }.prefix(15).enumerated()), id: \.offset) { _, m in
          Button("\(m["name"]?.s ?? "")（\(m["spec"]?.s ?? "")）") { sel.wrappedValue = m }
        }
      }
    }
  }
}

// ---------- 编辑物资（多规格行，照安卓弹窗） ----------
struct SpecRow: Identifiable {
  var id = UUID()
  var uuid = ""
  var spec = ""
  var unit = ""
  var code = ""
  var price = ""
  var location = ""
  var isDefault = false
  var warn = ""
  var wh = ""
}
struct MaterialEditView: View {
  @EnvironmentObject var s: Store
  var mat: Row?
  @Environment(\.dismiss) var dismiss
  @State var name = ""
  @State var category = ""
  @State var nameEn = ""
  @State var rows: [SpecRow] = []
  @State var msg = ""
  @State var loaded = false
  var body: some View {
    let sc = s.specCells()
    Form {
      Section("物资档案") {
        TextField("名称（必填）", text: $name)
        TextField("分类", text: $category)
        TextField("英文名", text: $nameEn).autocapitalization(.none)
      }
      ForEach($rows) { $row in
        Section {
          HStack {
            VStack(alignment: .leading, spacing: 2) {
              Text("规格").font(.caption).foregroundColor(.secondary)
              TextField("规格", text: $row.spec)
            }
            VStack(alignment: .leading, spacing: 2) {
              Text("单位").font(.caption).foregroundColor(.secondary)
              TextField("单位", text: $row.unit)
            }.frame(width: 90)
            Button { if rows.count > 1 { rows.removeAll { $0.id == row.id } } } label: {
              Text("✕").font(.title3).foregroundColor(Color.dmRed)
            }.buttonStyle(.plain)
          }
          HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
              Text("编码").font(.caption).foregroundColor(.secondary)
              TextField("可空", text: $row.code).autocapitalization(.none)
            }
            VStack(alignment: .leading, spacing: 2) {
              Text("单价").font(.caption).foregroundColor(.secondary)
              TextField("0.0", text: $row.price).keyboardType(.decimalPad)
            }
            VStack(alignment: .leading, spacing: 2) {
              Text("位置").font(.caption).foregroundColor(.secondary)
              TextField("位置", text: $row.location)
            }
          }
          HStack(spacing: 10) {
            Button {
              for i in rows.indices { rows[i].isDefault = (rows[i].id == row.id) }
            } label: {
              HStack(spacing: 4) {
                Text(row.isDefault ? "◉" : "○").foregroundColor(row.isDefault ? Color.dmBlue : .secondary)
                Text("★默认").foregroundColor(Color.dmText)
              }
            }.buttonStyle(.plain)
            Text("规格库存 \(fmtQ(mat.map { s.specTotal($0["uuid"]?.s ?? "", row.uuid, sc) } ?? 0)) \(row.unit)")
              .font(.caption).foregroundColor(.secondary)
            Text("预警值").font(.caption).foregroundColor(.secondary)
            TextField("0=不预警", text: $row.warn).keyboardType(.decimalPad).frame(width: 90)
          }
          Picker("仓库", selection: $row.wh) {
            Text("未设置（随档案默认仓）").tag("")
            ForEach(Array(s.warehouses.sorted { ($0["name"]?.s ?? "") < ($1["name"]?.s ?? "") }.enumerated()), id: \.offset) { _, w in
              Text(w["name"]?.s ?? "").tag(w["uuid"]?.s ?? "")
            }
          }
        }
      }
      Button("+ 新增规格行") {
        rows.append(SpecRow(unit: rows.first?.unit ?? "", wh: rows.first?.wh ?? ""))
      }.foregroundColor(Color.dmBlue)
      if !msg.isEmpty { Text(msg).font(.footnote).foregroundColor(Color.dmRed) }
    }
    .navigationTitle(mat == nil ? "新增物资" : "编辑物资")
    .toolbar {
      ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
      ToolbarItem(placement: .confirmationAction) { Button("保存") { save() } }
    }
    .onAppear { load() }
  }
  func load() {
    guard !loaded else { return }
    loaded = true
    guard let m = mat else { rows = [SpecRow(isDefault: true)]; return }
    name = m["name"]?.s ?? ""; category = m["category"]?.s ?? ""; nameEn = m["nameEn"]?.s ?? ""
    let specs = (s.collections["specs"] ?? []).filter { $0["materialUuid"]?.s == m["uuid"]?.s }
    if specs.isEmpty {
      rows = [SpecRow(spec: m["spec"]?.s ?? "", unit: m["unit"]?.s ?? "", code: m["code"]?.s ?? "",
                      price: fmtQ(m["price"]?.n ?? m["unitPrice"]?.n ?? 0),
                      location: m["location"]?.s ?? "", isDefault: true,
                      warn: fmtQ(m["warnQty"]?.n ?? 0), wh: m["defaultWarehouseUuid"]?.s ?? "")]
    } else {
      rows = specs.map { sp in
        SpecRow(uuid: sp["uuid"]?.s ?? "", spec: sp["spec"]?.s ?? sp["name"]?.s ?? "",
                unit: sp["unit"]?.s ?? m["unit"]?.s ?? "", code: sp["code"]?.s ?? "",
                price: fmtQ(sp["price"]?.n ?? sp["unitPrice"]?.n ?? 0),
                location: sp["location"]?.s ?? "",
                isDefault: sp["isDefault"] == .bool(true) || sp["default"] == .bool(true),
                warn: fmtQ(sp["warnQty"]?.n ?? sp["warn"]?.n ?? 0),
                wh: sp["warehouseUuid"]?.s ?? sp["defaultWarehouseUuid"]?.s ?? "")
      }
      if !rows.contains(where: { $0.isDefault }) { rows[0].isDefault = true }
    }
  }
  func save() {
    if let e = s.saveMaterialFull(uuid: mat?["uuid"]?.s, name: name, category: category,
                                  nameEn: nameEn, rows: rows) {
      msg = e
    } else { dismiss() }
  }
}


// ---------- 设置（照安卓截图顺序文案） ----------
struct SettingsView: View {
  @EnvironmentObject var s: Store
  @AppStorage("dmProject") var project = "Wwk Boram Airport"
  @AppStorage("dmPerson") var person = "徐维明"
  @AppStorage("dmShowSearch") var showSearch = false
  @AppStorage("dmTheme") var theme = "现版蓝"
  @AppStorage("dmPushApp") var pushApp = true
  @AppStorage("dmPushMail") var pushMail = true
  @State var note = ""
  @State var saved = ""
  let langs = ["繁體中文", "English", "日本語", "한국어", "Tiếng Việt", "ไทย", "Français", "Deutsch", "Русский"]
  var body: some View {
    VStack(spacing: 0) {
      SubBar(title: "设置")
      ScrollView {
        VStack(spacing: 12) {
          VStack(alignment: .leading, spacing: 10) {
            Text("🌐 语言 / Language").font(.headline).foregroundColor(Color.dmText)
            Text("切换语言后即时生效；非内置语言包将从服务器在线下载并缓存到本机。")
              .font(.system(size: 13)).foregroundColor(.secondary)
            Text("简体中文（内置）").foregroundColor(.white)
              .frame(maxWidth: .infinity).padding(.vertical, 12)
              .background(Color.dmBlue).cornerRadius(10)
            ForEach(langs, id: \.self) { l in
              Button { note = "「\(l)」语言包 iOS 版暂未接入，当前为简体中文（内置）" } label: {
                outlineBtn("\(l)（在线下载）")
              }
            }
          }.dmCard()
          VStack(alignment: .leading, spacing: 10) {
            Text("🎨 外观").font(.headline).foregroundColor(Color.dmText)
            NavigationLink(destination: ThemeView(theme: $theme)) {
              outlineBtn("🎨 界面主题（当前：\(theme)）›")
            }
            Text("四套内置主题（现版蓝 / 工地橙 / 深海军 / 阳光大字）随时切换；还可下载更多主题包（樱花粉 / 森林绿 / 夜班深色 / 卡其沙漠），只存本机。")
              .font(.system(size: 13)).foregroundColor(.secondary)
          }.dmCard()
          VStack(alignment: .leading, spacing: 10) {
            Text("🔒 隐私与安全").font(.headline).foregroundColor(Color.dmText)
            NavigationLink(destination: PrivacyLockView()) {
              outlineBtn("🔒 隐私锁（数字密码 / 手势 / 人脸）›")
            }
          }.dmCard()
          VStack(alignment: .leading, spacing: 10) {
            Text("☁️ 数据安全").font(.headline).foregroundColor(Color.dmText)
            NavigationLink(destination: DataMgmtView()) {
              outlineBtn("🗂️ 数据管理（导出 / 导入 / 备份还原）›")
            }
            Button { note = "当前版本 11.96（规格库存对齐安卓 v11.95）；iOS 新包由管理员发布后安装" } label: {
              outlineBtn("🔄 检查新版本")
            }
            NavigationLink(destination: DevicesView()) { outlineBtn("📱 登录设备（多设备同时在线）›") }
            NavigationLink(destination: MailBackupView()) { outlineBtn("✉️ 邮件备份设置") }
            NavigationLink(destination: RecipientUnitView()) { outlineBtn("👤 领用人单位对照") }
          }.dmCard()
          VStack(alignment: .leading, spacing: 10) {
            Text("☁️ 云端任务密钥（API Key）").font(.headline).foregroundColor(Color.dmText)
            Text("给云端任务发一把独立密钥：它把送货单识别好后投递到云端，你在「入库 → 云端待入库」里过一眼确认再入库。密钥与登录状态互不干扰，可随时停用；明文只在生成时显示一次。")
              .font(.system(size: 13)).foregroundColor(.secondary)
            NavigationLink(destination: IntakeKeyView()) {
              outlineBtn("🔑 管理密钥（给送货单自动入库用）›")
            }
            NavigationLink(destination: IntakeGuideView()) {
              outlineBtn("📖 第三方接入教程（可复制发给对方）›")
            }
            NavigationLink(destination: IntakeView()) {
              outlineBtn("☁️ 云端待入库")
            }
          }.dmCard()
          VStack(alignment: .leading, spacing: 10) {
            Text("🔔 库存预警推送").font(.headline).foregroundColor(Color.dmText)
            Text("每日体检重扫发现低库存/缺货时推送（不再经助手对话提醒）。两通道各自按天去重，无预警不推；开关只存本机。")
              .font(.system(size: 13)).foregroundColor(.secondary)
            Toggle("App 通知推送", isOn: $pushApp)
            Toggle("邮件推送（发到邮件备份的收件邮箱，默认 x@vi.gs）", isOn: $pushMail)
            Text("iOS 版推送通道暂未接入，开关只存本机；低库存可在仪表盘/库存预警物资查询中查看。")
              .font(.system(size: 12)).foregroundColor(.secondary)
          }.dmCard()
          VStack(alignment: .leading, spacing: 10) {
            Text("ℹ️ 关于我们").font(.headline).foregroundColor(Color.dmText)
            NavigationLink(destination: AboutView()) {
              outlineBtn("产品介绍 / 大明产品 / 微信 ›")
            }
          }.dmCard()
          VStack(alignment: .leading, spacing: 12) {
            Text("⚙️ 基础设置").font(.headline).foregroundColor(Color.dmText)
            TextField("项目", text: $project).textFieldStyle(.roundedBorder)
            TextField("姓名", text: $person).textFieldStyle(.roundedBorder)
            Toggle("物资档案显示搜索/扫码框", isOn: $showSearch)
            HStack {
              Button("保存") { saved = "已保存（只存本机）" }
                .foregroundColor(.white).padding(.horizontal, 26).padding(.vertical, 10)
                .background(Color.dmBlue).cornerRadius(8)
              if !saved.isEmpty { Text(saved).font(.footnote).foregroundColor(Color.dmGreen) }
            }
          }.dmCard()
          if !note.isEmpty {
            Text(note).font(.footnote).foregroundColor(Color.dmBlue).dmCard()
          }
        }.padding(12)
      }.background(Color.dmBg)
    }.navigationBarHidden(true)
  }
}
struct ThemeView: View {
  @Binding var theme: String
  var body: some View {
    List {
      ForEach(["现版蓝", "工地橙", "深海军", "阳光大字"], id: \.self) { t in
        Button { theme = t } label: {
          HStack {
            Text(t).foregroundColor(Color.dmText)
            Spacer()
            if theme == t { Text("✓ 当前").foregroundColor(Color.dmBlue) }
          }
        }
      }
      Section {
        Text("更多主题包（樱花粉 / 森林绿 / 夜班深色 / 卡其沙漠）iOS 版暂未接入下载；已选主题只存本机，顶栏配色即时生效。")
          .font(.footnote).foregroundColor(.secondary)
      }
    }.navigationTitle("界面主题")
  }
}
struct PrivacyLockView: View {
  @AppStorage("dmPrivacyLock") var enabled = false
  @State var pin = ""
  @State var msg = ""
  var body: some View {
    Form {
      Toggle("启用隐私锁（数字密码）", isOn: $enabled)
      SecureField("设置数字密码", text: $pin).keyboardType(.numberPad)
      Button("保存密码") {
        guard pin.count >= 4 else { msg = "密码至少4位"; return }
        UserDefaults.standard.set(pin, forKey: "dmPrivacyPin")
        msg = "已保存，下次打开 App 需输入密码解锁"
      }
      Text("手势 / 人脸 iOS 版暂未接入；数字密码可用，只存本机。忘记密码需联系管理员处理。")
        .font(.footnote).foregroundColor(.secondary)
      if !msg.isEmpty { Text(msg).font(.footnote).foregroundColor(Color.dmBlue) }
    }.navigationTitle("隐私锁")
  }
}
struct MailBackupView: View {
  @AppStorage("dmMailBackup") var mail = "x@vi.gs"
  @State var saved = ""
  var body: some View {
    Form {
      TextField("收件邮箱", text: $mail).autocapitalization(.none).keyboardType(.emailAddress)
      Button("保存") { saved = "已保存（只存本机）" }
      Text("iOS 版邮件发信通道暂未接入；备份文件请在数据管理中导出后用系统分享发送。")
        .font(.footnote).foregroundColor(.secondary)
      if !saved.isEmpty { Text(saved).font(.footnote).foregroundColor(Color.dmGreen) }
    }.navigationTitle("邮件备份设置")
  }
}
struct DevicesView: View {
  @EnvironmentObject var s: Store
  @State var devices: [Row] = []
  @State var msg = "正在读取登录设备…"
  @State var pairCode = ""
  var body: some View {
    List {
      Section("登录设备 · 多设备同时在线") {
        ForEach(Array(devices.enumerated()), id: \.offset) { _, d in
          VStack(alignment: .leading, spacing: 3) {
            Text(deviceTitle(d)).font(.headline)
            Text("最近活跃：" + ((d["last"]?.n ?? 0) > 0 ? fmtDate(d["last"]?.n ?? 0) : "未知"))
              .font(.caption).foregroundColor(.secondary)
            if d["current"] != .bool(true) {
              Button("下线这台") { Task { await revoke(dev: d["dev"]?.s ?? "") } }
                .font(.footnote).foregroundColor(Color.dmRed)
            }
          }
        }
        if devices.isEmpty { Text(msg).font(.footnote).foregroundColor(.secondary) }
        Text("同一账号可在多台设备同时登录，互不踢下线。最多 10 台，超限自动下线最久未活跃的。")
          .font(.footnote).foregroundColor(.secondary)
        Button("刷新") { Task { await load() } }
        Button("下线其他所有设备", role: .destructive) { Task { await revokeOthers() } }
      }
      Section("批准新设备配对") {
        TextField("新设备上的 6 位配对码", text: $pairCode).keyboardType(.numberPad)
        Button("批准配对") { Task { await approve() } }
      }
      if !msg.isEmpty && !devices.isEmpty {
        Text(msg).font(.footnote).foregroundColor(Color.dmBlue)
      }
    }.navigationTitle("登录设备")
    .task { await load() }
  }
  func deviceTitle(_ d: Row) -> String {
    var t: String = d["name"]?.s ?? ""
    if t.isEmpty { t = d["dev"]?.s ?? "未知设备" }
    let plat: String = d["plat"]?.s ?? ""
    if !plat.isEmpty { t += " · " + plat }
    if d["current"] == .bool(true) { t += "（本机）" }
    return t
  }
  func load() async {
    if let j = await s.cloudGet("/api/devices") {
      devices = (j.o["data"]?.o["devices"]?.a ?? []).map { $0.o }
      msg = devices.isEmpty ? "暂无设备记录" : ""
    } else { msg = "读取失败，请检查登录/网络" }
  }
  func revoke(dev: String) async {
    guard !dev.isEmpty else { return }
    if let j = await s.cloudPostJSON("/api/devices/revoke", .obj(["dev": .str(dev)])),
       j.o["ok"] == .bool(true) {
      msg = "已下线 \(Int(j.o["data"]?.o["removed"]?.n ?? 0)) 台设备"
      await load()
    } else { msg = "下线失败" }
  }
  func revokeOthers() async {
    if let j = await s.cloudPostJSON("/api/devices/revoke", .obj(["others": .bool(true)])),
       j.o["ok"] == .bool(true) {
      msg = "已下线 \(Int(j.o["data"]?.o["removed"]?.n ?? 0)) 台设备"
      await load()
    } else { msg = "下线失败" }
  }
  func approve() async {
    let code = pairCode.trimmingCharacters(in: .whitespaces)
    guard !code.isEmpty else { msg = "请输入配对码"; return }
    if let j = await s.cloudPostJSON("/api/device-pair/approve", .obj(["code": .str(code)])),
       j.o["ok"] == .bool(true) {
      msg = "已批准，新设备将自动登录"
      pairCode = ""
    } else { msg = "批准失败：配对码不对或已过期" }
  }
}
struct RecipientUnitView: View {
  @EnvironmentObject var s: Store
  @State var saved: [String:String] =
    (UserDefaults.standard.dictionary(forKey: "dmRecipientUnits") as? [String:String]) ?? [:]
  @State var newName = ""
  @State var newUnit = ""
  @State var msg = ""
  var history: [(key: String, value: Set<String>)] {
    var map: [String:Set<String>] = [:]
    for r in s.records {
      let who = (r["recipient"]?.s ?? "").trimmingCharacters(in: .whitespaces)
      let unit = (r["recipientUnit"]?.s ?? "").trimmingCharacters(in: .whitespaces)
      if !who.isEmpty && !unit.isEmpty { map[who, default: []].insert(unit) }
    }
    return map.sorted { $0.key < $1.key }
  }
  var body: some View {
    List {
      Section("新增 / 修改对照") {
        Text("录入「姓名 → 单位」后，出库/借出输入该姓名会自动带出单位（只存本机）。")
          .font(.footnote).foregroundColor(.secondary)
        TextField("领用人姓名（如：陈龙）", text: $newName)
        TextField("对应单位（如：木工）", text: $newUnit)
        Button("保存（同姓名则覆盖）") {
          let n = newName.trimmingCharacters(in: .whitespaces)
          let u = newUnit.trimmingCharacters(in: .whitespaces)
          guard !n.isEmpty, !u.isEmpty else { msg = "请填写姓名和单位"; return }
          saved[n] = u
          UserDefaults.standard.set(saved, forKey: "dmRecipientUnits")
          newName = ""; newUnit = ""; msg = "已保存"
        }
        if !msg.isEmpty { Text(msg).font(.footnote).foregroundColor(Color.dmBlue) }
      }
      Section("已录入对照 (\(saved.count))") {
        ForEach(saved.sorted { $0.key < $1.key }, id: \.key) { name, unit in
          HStack {
            Text(name).font(.headline)
            Spacer()
            Text(unit).foregroundColor(.secondary)
            Button("删除") {
              saved.removeValue(forKey: name)
              UserDefaults.standard.set(saved, forKey: "dmRecipientUnits")
            }.font(.footnote).foregroundColor(Color.dmRed)
          }
        }
        if saved.isEmpty { Text("还没有录入对照").foregroundColor(.secondary) }
      }
      Section("台账历史（自动汇总）") {
        ForEach(Array(history.enumerated()), id: \.offset) { _, pair in
          HStack {
            Text(pair.key).font(.headline)
            Spacer()
            Text(pair.value.sorted().joined(separator: "、")).foregroundColor(.secondary)
          }
        }
        if history.isEmpty { Text("暂无领用人记录").foregroundColor(.secondary) }
      }
    }.navigationTitle("领用人单位对照")
  }
}
struct IntakeKeyView: View {
  @EnvironmentObject var s: Store
  @State var keys: [Row] = []
  @State var msg = "正在从云端读取密钥…"
  @State var newKey = ""
  @State var busy = false
  var body: some View {
    List {
      Section {
        Text("给云端任务发一把独立密钥：它把送货单识别好后投递到云端，你在「入库 → 云端待入库」里过一眼确认再入库。密钥与登录状态互不干扰，可随时停用；明文只在生成时显示一次。")
          .font(.footnote).foregroundColor(.secondary)
        Button(busy ? "生成中…" : "＋ 生成新密钥") { Task { await generate() } }.disabled(busy)
        if !newKey.isEmpty {
          Text("⚠️ 密钥明文只显示这一次，请立即复制保存。库里只存哈希，丢失只能重新生成。")
            .font(.footnote).foregroundColor(Color.dmOrange)
          Text(newKey).font(.system(size: 13, design: .monospaced)).textSelection(.enabled)
          Button("复制密钥") { UIPasteboard.general.string = newKey; msg = "已复制" }
        }
      }
      Section("现有密钥（停用后即时失效）") {
        ForEach(Array(keys.enumerated()), id: \.offset) { _, k in
          VStack(alignment: .leading, spacing: 3) {
            Text("\(k["name"]?.s ?? "")（\(k["kid"]?.s ?? "")）").font(.headline)
            Text(((k["active"]?.n ?? 1) == 1 ? "启用中" : "已停用")
                 + ((k["lastUsed"]?.n ?? 0) > 0 ? " · 最近使用 " + fmtDate(k["lastUsed"]?.n ?? 0) : ""))
              .font(.caption).foregroundColor(.secondary)
            if (k["active"]?.n ?? 1) == 1 {
              Button("停用") { Task { await revoke(kid: k["kid"]?.s ?? "") } }
                .font(.footnote).foregroundColor(Color.dmRed)
            }
          }
        }
        if keys.isEmpty { Text(msg).font(.footnote).foregroundColor(.secondary) }
      }
      Section {
        NavigationLink("☁️ 云端待入库") { IntakeView() }
        if !msg.isEmpty && !keys.isEmpty {
          Text(msg).font(.footnote).foregroundColor(Color.dmBlue)
        }
      }
    }.navigationTitle("管理密钥")
    .task { await load() }
  }
  func load() async {
    if let j = await s.cloudGet("/api/apikey") {
      keys = (j.o["data"]?.o["keys"]?.a ?? []).map { $0.o }
        .filter { ($0["active"]?.n ?? 1) == 1 }
      msg = keys.isEmpty ? "当前没有启用中的密钥。" : ""
    } else { msg = "云端密钥读取失败（接口未开放或网络异常）" }
  }
  func generate() async {
    busy = true; defer { busy = false }
    if let j = await s.cloudPostJSON("/api/apikey", .obj(["name": .str("WorkBuddy 云端任务")])),
       j.o["ok"] == .bool(true) {
      newKey = j.o["data"]?.o["key"]?.s ?? ""
      msg = newKey.isEmpty ? "生成失败" : "已生成，请立即复制保存"
      await load()
    } else { msg = "生成失败，请检查登录/网络" }
  }
  func revoke(kid: String) async {
    guard !kid.isEmpty else { return }
    if let j = await s.cloudPostJSON("/api/apikey/revoke", .obj(["kid": .str(kid)])),
       j.o["ok"] == .bool(true) {
      msg = "已停用"
      await load()
    } else { msg = "停用失败" }
  }
}
struct IntakeGuideView: View {
  @State var copied = false
  let text = """
  大明智仓管家 · 第三方接入教程
  1. 管理员在「设置 → 云端任务密钥」生成一把密钥（明文只显示一次）。
  2. 第三方把送货单识别结果按约定格式投递到云端待入库接口，并带上该密钥。
  3. 管理员在 App「入库 → 云端待入库」核对单据，确认后再入库。
  密钥与登录状态互不干扰，可随时停用；请勿把密钥发到公开渠道。
  """
  var body: some View {
    Form {
      Text(text).font(.system(size: 14))
      Button(copied ? "已复制" : "复制教程（发给对方）") {
        UIPasteboard.general.string = text
        copied = true
      }
    }.navigationTitle("第三方接入教程")
  }
}
struct AboutView: View {
  var body: some View {
    List {
      Section("大明智仓管家 v11.96") {
        Text("物资档案、仓库档案、出入库点验、调拨、废旧处理、工具借还、药品领用、库存盘点、台账查询与多端云同步，与安卓版同一云端数据。")
          .font(.system(size: 14))
      }
      Section("更新日志") {
        Text("v11.96：规格库存对齐安卓（台账剩余/规格库存/剩余可借按本行规格、货位显示、启动自动同步、业务选规格、低库存分规格预警、登录设备与配对批准、云端任务密钥管理）。")
          .font(.system(size: 14))
        Text("v11.94：AI 库存预测。v11.93：与安卓同云端数据、用户管理与备忘录。")
          .font(.system(size: 14)).foregroundColor(.secondary)
      }
      Section("联系我们") {
        Text("📞 18571090000")
        Text("微信：nftscj")
      }
    }.navigationTitle("关于我们")
  }
}

// ---------- 数据管理（照安卓截图按钮清单） ----------
struct DataMgmtView: View {
  @EnvironmentObject var s: Store
  @State var shareURL: URL? = nil
  @State var showImport = false
  @State var msg = ""
  @State var gateTitle = ""
  @State var gateAction: (() -> Void)? = nil
  @State var confirmPull = false
  @State var confirmPush = false
  func gated(_ title: String, _ act: @escaping () -> Void) {
    gateTitle = title; gateAction = act
  }
  var body: some View {
    VStack(spacing: 0) {
      SubBar(title: "数据管理")
      ScrollView {
        VStack(spacing: 10) {
          Text("数据 · 导出导入 / 备份还原").foregroundColor(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
          btn("导出数据（JSON，可导入IOS）") { gated("导出数据") { shareURL = s.writeTemp("zhicang-data.json", s.exportJSON()) } }
          btn("导出表格（EXCEL · 含库存预警）") { gated("导出表格") { shareURL = stockFile() } }
          btn("导出全部数据（EXCEL · 6 表）") { gated("导出全部数据") { shareURL = allTablesFile() } }
          Text("账号：\(s.user.isEmpty ? "未登录" : s.user) · 本地：仓库 \(s.warehouses.count) · 物资 \(s.materials.count) · 台账 \(s.records.count)"
               + (s.lastSync > 0 ? " · 上次同步 \(fmtDate(s.lastSync))" : " · 未同步"))
            .font(.footnote).foregroundColor(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
          btn("🔄 立即同步（双向合并）") {
            Task { await s.syncMerge(); msg = s.msg }
          }
          btn("☁️ 云端覆盖本地") { gated("云端覆盖本地") { confirmPull = true } }
          btn("⬆️ 本地覆盖云端") { gated("本地覆盖云端") { confirmPush = true } }
          btn("导入数据（JSON，覆盖）") { gated("导入数据") { showImport = true } }
          btn("备份数据库（.DB，仅本机）") { gated("备份数据库") { shareURL = s.writeTemp("zhicang-backup.json", s.exportJSON()) } }
          btn("还原数据库（从备份）") { gated("还原数据库") { showImport = true } }
          btn("生成日报（台账 EXCEL）") { shareURL = reportFile(days: 1, name: "日报") }
          btn("生成周报（台账 EXCEL）") { shareURL = reportFile(days: 7, name: "周报") }
          btn("生成月报（台账 EXCEL）") { shareURL = reportFile(days: 30, name: "月报") }
          btn("导出报废数据（CSV）") { shareURL = scrapFile() }
          btn("📄 导出盘点表（PDF · 可打印）") { shareURL = stocktakePDF() }
          btn("导出可视化报表（HTML 图表）") { shareURL = htmlReport() }
          navBtn("回收站", RecycleView())
          navBtn("操作日志", OpLogView())
          navBtn("📊 库存分析（呆滞物资 / 报废率）", StockAnalysisView())
          btn("🔧 按台账重建库存（校正错位）") {
            let cells = s.stockCells()
            let total = s.materials.reduce(0.0) { $0 + s.totalStock($1["uuid"]?.s ?? "", cells: cells) }
            msg = "已按台账重演库存：物资 \(s.materials.count) 种，库存总量 \(fmtQ(total))（库存本就由台账实时推导）"
          }
          navBtn("🔍 库存对账（台账 ↔ 库存核验）", StockCheckView())
          navBtn("🩺 数据体检（每日9点自动）", DataHealthView())
          navBtn("👤 用户管理（新增 / 授权 / 封禁 / 权限）", UserAdminView())
          btn("📤 同步物资档案到搜索站（SO.VI.GS）") {
            Task {
              let (ok, m) = await s.cloudPost2("/api/catalog/sync", .obj([:]))
              msg = ok ? "已同步到搜索站" : "同步失败：" + (m.isEmpty ? "接口未开放，请在安卓/网页版执行" : m)
            }
          }
          navBtn("🗝 修改我的密码（云端账号）", ResetPwView(name: s.user))
          btn("↩️ 退出登录（当前：\(s.user.uppercased())）") { s.logout() }
          if !msg.isEmpty { Text(msg).font(.footnote).foregroundColor(Color.dmBlue) }
          Text("说明：iOS 版导出/备份文件通过系统分享保存到「文件」App 或发送给电脑/微信；导入请选择此前导出的 JSON/备份文件，导入会覆盖本机数据并同步到云端。")
            .font(.system(size: 13)).foregroundColor(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 6)
        }.padding(12)
      }.background(Color.dmBg)
    }.navigationBarHidden(true)
    .sheet(item: $shareURL) { url in ShareSheet(url: url) }
    .sheet(isPresented: Binding(get: { gateAction != nil },
                                set: { if !$0 { gateAction = nil } })) {
      NavigationView {
        PasswordGateView(title: gateTitle) { gateAction?(); gateAction = nil }
      }
    }
    .confirmationDialog("将以云端数据整体替换本机（替换前自动存本地快照，保留最近 3 份）。确定？",
                        isPresented: $confirmPull, titleVisibility: .visible) {
      Button("云端覆盖本地", role: .destructive) {
        Task { await s.pullDown(); msg = s.msg }
      }
      Button("取消", role: .cancel) {}
    }
    .confirmationDialog("将以本机数据整体覆盖云端（覆盖前云端自动快照）。其他设备下次同步会收到新数据。确定？",
                        isPresented: $confirmPush, titleVisibility: .visible) {
      Button("本地覆盖云端", role: .destructive) {
        Task { await s.pushOverwrite(); msg = s.msg }
      }
      Button("取消", role: .cancel) {}
    }
    .fileImporter(isPresented: $showImport, allowedContentTypes: [.json, .data]) { result in
      if case .success(let url) = result {
        msg = s.importJSONFile(url) ?? "导入成功，正在同步…"
      }
    }
  }
  func btn(_ t: String, _ act: @escaping () -> Void) -> some View {
    Button(action: act) { grayBtn(t) }
  }
  func navBtn<D: View>(_ t: String, _ dest: D) -> some View {
    NavigationLink(destination: dest) { grayBtn(t) }
  }
  func tsv(_ rows: [[String]]) -> String {
    rows.map { $0.map { $0.replacingOccurrences(of: "\t", with: " ") }.joined(separator: "\t") }
      .joined(separator: "\r\n")
  }
  func stockFile() -> URL {
    let sc = s.specCells()
    let cells = s.stockCells()
    var rows = [["物资", "规格", "单位", "编码", "分类", "默认仓", "位置", "实时库存", "预警值", "预警状态", "单价"]]
    for m in s.materials.sorted(by: { ($0["name"]?.s ?? "") < ($1["name"]?.s ?? "") }) {
      let uuid = m["uuid"]?.s ?? ""
      let specRows = s.specRows(uuid)
      if specRows.isEmpty {
        let stock = s.totalStock(uuid, cells: cells)
        let warn = m["warnQty"]?.n ?? 0
        rows.append([m["name"]?.s ?? "", m["spec"]?.s ?? "", m["unit"]?.s ?? "", m["code"]?.s ?? "",
                     m["category"]?.s ?? "", s.whName(m["defaultWarehouseUuid"]?.s ?? ""),
                     m["location"]?.s ?? "", fmtQ(stock), fmtQ(warn),
                     warn > 0 && stock <= warn ? "⚠ 库存预警" : "正常",
                     fmtQ(m["price"]?.n ?? m["unitPrice"]?.n ?? 0)])
      } else {
        for sp in specRows {
          let stock = s.specTotal(uuid, sp["uuid"]?.s ?? "", sc)
          let warn = sp["warnQty"]?.n ?? sp["warn"]?.n ?? 0
          let whUuid = (sp["warehouseUuid"]?.s ?? "").isEmpty
            ? (m["defaultWarehouseUuid"]?.s ?? "") : (sp["warehouseUuid"]?.s ?? "")
          rows.append([m["name"]?.s ?? "", sp["spec"]?.s ?? sp["name"]?.s ?? "",
                       (sp["unit"]?.s ?? "").isEmpty ? (m["unit"]?.s ?? "") : (sp["unit"]?.s ?? ""),
                       sp["code"]?.s ?? "", m["category"]?.s ?? "", s.whName(whUuid),
                       sp["location"]?.s ?? "", fmtQ(stock), fmtQ(warn),
                       warn > 0 && stock <= warn ? "⚠ 库存预警" : "正常",
                       fmtQ(sp["price"]?.n ?? sp["unitPrice"]?.n ?? 0)])
        }
      }
    }
    return s.writeTemp("库存表含预警.xls", tsv(rows))
  }
  func ledgerRows(since: Double) -> [[String]] {
    var rows = [["类型", "物资", "规格", "单位", "数量", "领用人", "领用单位", "经手人", "事由", "备注", "时间"]]
    for r in s.records.filter({ ($0["ts"]?.n ?? 0) >= since }).sorted(by: { ($0["ts"]?.n ?? 0) > ($1["ts"]?.n ?? 0) }) {
      rows.append([typeName(r["type"]?.s ?? ""), r["materialName"]?.s ?? "", r["materialSpec"]?.s ?? "",
                   r["materialUnit"]?.s ?? "", fmtQ(r["qty"]?.n ?? 0), r["recipient"]?.s ?? "",
                   r["recipientUnit"]?.s ?? "", r["operator"]?.s ?? "", r["reason"]?.s ?? "",
                   r["note"]?.s ?? "", fmtDate(r["ts"]?.n ?? 0)])
    }
    return rows
  }
  func reportFile(days: Double, name: String) -> URL {
    s.writeTemp("\(name)台账.xls", tsv(ledgerRows(since: Date().timeIntervalSince1970 * 1000 - days * 86400000)))
  }
  func scrapFile() -> URL {
    var rows = [["物资", "规格", "单位", "报废数量", "经手人", "事由", "时间"]]
    for r in s.records.filter({ ($0["type"]?.s ?? "") == "SCRAP" }).sorted(by: { ($0["ts"]?.n ?? 0) > ($1["ts"]?.n ?? 0) }) {
      rows.append([r["materialName"]?.s ?? "", r["materialSpec"]?.s ?? "", r["materialUnit"]?.s ?? "",
                   fmtQ(r["qty"]?.n ?? 0), r["operator"]?.s ?? "", r["reason"]?.s ?? "", fmtDate(r["ts"]?.n ?? 0)])
    }
    return s.writeTemp("报废数据.csv", rows.map { $0.joined(separator: ",") }.joined(separator: "\r\n"))
  }
  func allTablesFile() -> URL {
    var parts: [String] = []
    parts.append("【物资档案】\r\n" + tsv([["名称", "规格", "单位", "编码", "分类", "位置", "预警值"]] +
      s.materials.map { [$0["name"]?.s ?? "", $0["spec"]?.s ?? "", $0["unit"]?.s ?? "", $0["code"]?.s ?? "",
                         $0["category"]?.s ?? "", $0["location"]?.s ?? "", fmtQ($0["warnQty"]?.n ?? 0)] }))
    parts.append("【仓库档案】\r\n" + tsv([["名称", "备注"]] +
      s.warehouses.map { [$0["name"]?.s ?? "", $0["note"]?.s ?? $0["remark"]?.s ?? ""] }))
    parts.append("【台账】\r\n" + tsv(ledgerRows(since: 0)))
    parts.append("【库存】\r\n" + ((try? String(contentsOf: stockFile(), encoding: .utf8)) ?? ""))
    parts.append("【备忘录】\r\n" + tsv([["内容", "更新时间"]] +
      s.memos.map { [memoPlain($0["content"]?.s ?? ""), fmtDate($0["updatedAt"]?.n ?? 0)] }))
    parts.append("【调整历史】\r\n" + tsv([["物资", "类型", "数量", "事由", "时间"]] +
      (s.collections["adjusts"] ?? []).map { [$0["materialName"]?.s ?? "", $0["type"]?.s ?? "",
        fmtQ($0["qty"]?.n ?? 0), $0["reason"]?.s ?? "", fmtDate($0["ts"]?.n ?? 0)] }))
    return s.writeTemp("全部数据6表.xls", parts.joined(separator: "\r\n\r\n"))
  }
  func stocktakePDF() -> URL {
    let cells = s.stockCells()
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("盘点表.pdf")
    let renderer = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 595, height: 842))
    try? renderer.writePDF(to: url) { ctx in
      var y: CGFloat = 40
      ctx.beginPage()
      let title = "大明智仓管家 · 盘点表（\(fmtDate(Date().timeIntervalSince1970 * 1000))）"
      title.draw(at: CGPoint(x: 40, y: y), withAttributes: [.font: UIFont.boldSystemFont(ofSize: 16)])
      y += 30
      for m in s.materials.sorted(by: { ($0["name"]?.s ?? "") < ($1["name"]?.s ?? "") }).prefix(400) {
        if y > 800 { ctx.beginPage(); y = 40 }
        let line = "\(m["name"]?.s ?? "")  \(m["spec"]?.s ?? "")  系统数 \(fmtQ(s.totalStock(m["uuid"]?.s ?? "", cells: cells)))\(m["unit"]?.s ?? "")  实点数 ______"
        line.draw(at: CGPoint(x: 40, y: y), withAttributes: [.font: UIFont.systemFont(ofSize: 11)])
        y += 18
      }
    }
    return url
  }
  func htmlReport() -> URL {
    let cells = s.stockCells()
    let total = s.materials.reduce(0.0) { $0 + s.totalStock($1["uuid"]?.s ?? "", cells: cells) }
    let low = s.lowStockSpecs(s.specCells()).count
    let html = """
    <!DOCTYPE html><html lang="zh-CN"><head><meta charset="utf-8">
    <title>大明智仓管家可视化报表</title></head>
    <body style="font-family:sans-serif;padding:20px">
    <h2>大明智仓管家 · 可视化报表</h2>
    <p>生成时间：\(fmtDate(Date().timeIntervalSince1970 * 1000))</p>
    <p>物资种类：\(s.materials.count)　仓库：\(s.warehouses.count)　台账：\(s.records.count) 条</p>
    <p>库存总量：\(fmtQ(total))　低库存预警：\(low) 个规格</p>
    </body></html>
    """
    return s.writeTemp("可视化报表.html", html)
  }
}
struct RecycleView: View {
  @EnvironmentObject var s: Store
  var body: some View {
    let items = s.tombstones.flatMap { coll, m in m.map { (coll, $0.key, $0.value) } }
      .sorted { $0.2 > $1.2 }
    List {
      ForEach(Array(items.prefix(200).enumerated()), id: \.offset) { _, it in
        VStack(alignment: .leading, spacing: 2) {
          Text("\(it.0) · \(it.1)").font(.caption)
          Text("删除于 \(fmtDate(it.2))").font(.caption).foregroundColor(.secondary)
        }
      }
      if items.isEmpty { Text("回收站为空").foregroundColor(.secondary) }
      Section {
        Text("删除记录以墓碑形式同步到云端；iOS 版暂不支持恢复，如需恢复请联系管理员。")
          .font(.footnote).foregroundColor(.secondary)
      }
    }.navigationTitle("回收站 (\(items.count))")
  }
}
struct OpLogView: View {
  @EnvironmentObject var s: Store
  var body: some View {
    let list = s.records.sorted { ($0["ts"]?.n ?? 0) > ($1["ts"]?.n ?? 0) }
    List {
      ForEach(Array(list.prefix(200).enumerated()), id: \.offset) { _, r in
        VStack(alignment: .leading, spacing: 2) {
          Text("\(typeName(r["type"]?.s ?? "")) · \(r["materialName"]?.s ?? "") \(fmtQ(r["qty"]?.n ?? 0))\(r["materialUnit"]?.s ?? "")")
            .font(.headline)
          Text("\(fmtDate(r["ts"]?.n ?? 0)) · 经手人 \(r["operator"]?.s ?? "") · \(r["reason"]?.s ?? "")")
            .font(.caption).foregroundColor(.secondary)
        }
      }
      if list.isEmpty { Text("暂无操作日志").foregroundColor(.secondary) }
    }.navigationTitle("操作日志")
  }
}
struct StockAnalysisView: View {
  @EnvironmentObject var s: Store
  var body: some View {
    let cells = s.stockCells()
    let since = Date().timeIntervalSince1970 * 1000 - 90 * 86400000
    let recentIds = Set(s.records.filter { ($0["ts"]?.n ?? 0) >= since }.map { $0["materialUuid"]?.s ?? "" })
    let stale = s.materials.filter { m in
      s.totalStock(m["uuid"]?.s ?? "", cells: cells) > 0 && !recentIds.contains(m["uuid"]?.s ?? "")
    }.sorted { ($0["name"]?.s ?? "") < ($1["name"]?.s ?? "") }
    let scrapQty = s.records.filter { ($0["type"]?.s ?? "") == "SCRAP" }.reduce(0.0) { $0 + ($1["qty"]?.n ?? 0) }
    let inQty = s.records.filter { ($0["type"]?.s ?? "") == "IN" }.reduce(0.0) { $0 + ($1["qty"]?.n ?? 0) }
    List {
      Section("报废率") {
        HStack { Text("报废总量"); Spacer(); Text(fmtQ(scrapQty)) }
        HStack { Text("入库总量"); Spacer(); Text(fmtQ(inQty)) }
        HStack { Text("报废率"); Spacer()
          Text(inQty > 0 ? String(format: "%.2f%%", scrapQty / inQty * 100) : "—") }
      }
      Section("呆滞物资（90天无出入库且有库存，\(stale.count) 种）") {
        ForEach(Array(stale.prefix(100).enumerated()), id: \.offset) { _, m in
          HStack {
            VStack(alignment: .leading, spacing: 2) {
              Text(m["name"]?.s ?? "").font(.headline)
              Text(m["spec"]?.s ?? "").font(.caption).foregroundColor(.secondary)
            }
            Spacer()
            Text(fmtQ(s.totalStock(m["uuid"]?.s ?? "", cells: cells)) + (m["unit"]?.s ?? ""))
          }
        }
        if stale.isEmpty { Text("暂无呆滞物资").foregroundColor(Color.dmGreen) }
      }
    }.navigationTitle("库存分析")
  }
}
struct StockCheckView: View {
  @EnvironmentObject var s: Store
  var body: some View {
    let cells = s.stockCells()
    List {
      Section("库存对账（台账 ↔ 库存核验）") {
        Text("库存由台账实时重演推导（入库加、出库/报废减、调拨转移、盘点定格），下表为重演结果与档案预警对照。")
          .font(.footnote).foregroundColor(.secondary)
        HStack { Text("物资种类"); Spacer(); Text("\(s.materials.count)") }
        HStack { Text("台账条数"); Spacer(); Text("\(s.records.count)") }
        HStack { Text("库存总量"); Spacer()
          Text(fmtQ(s.materials.reduce(0.0) { $0 + s.totalStock($1["uuid"]?.s ?? "", cells: cells) })) }
        HStack { Text("零库存"); Spacer()
          Text("\(s.materials.filter { s.totalStock($0["uuid"]?.s ?? "", cells: cells) <= 0 }.count) 种") }
      }
    }.navigationTitle("库存对账")
  }
}
struct DataHealthView: View {
  @EnvironmentObject var s: Store
  var dupCount: Int {
    var seen: [String:Int] = [:]
    for m in s.materials {
      seen[(m["name"]?.s ?? "") + "|" + (m["spec"]?.s ?? ""), default: 0] += 1
    }
    return seen.filter { $0.value > 1 }.count
  }
  var body: some View {
    let cells = s.stockCells()
    let dup = dupCount
    let noWh = s.materials.filter { ($0["defaultWarehouseUuid"]?.s ?? "").isEmpty }.count
    let low = s.lowStockSpecs(s.specCells()).count
    List {
      Section("🩺 数据体检") {
        row("物资档案", "\(s.materials.count) 种")
        row("仓库档案", "\(s.warehouses.count) 个")
        row("台账记录", "\(s.records.count) 条")
        row("同名同规格重复", "\(dup) 组", dup > 0)
        row("未设默认仓", "\(noWh) 种", noWh > 0)
        row("低库存预警", "\(low) 个规格", low > 0)
        row("上次同步", s.lastSync > 0 ? fmtDate(s.lastSync) : "未同步")
      }
      Section {
        Text("安卓版每日9点自动体检；iOS 版打开本页即时体检，口径一致。")
          .font(.footnote).foregroundColor(.secondary)
      }
    }.navigationTitle("数据体检")
  }
  func row(_ k: String, _ v: String, _ bad: Bool = false) -> some View {
    HStack { Text(k); Spacer(); Text(v).foregroundColor(bad ? Color.dmRed : Color.dmText) }
  }
}

// ---------- Store 扩展：仓库/规格/合并/导入导出 ----------
extension Store {
  func saveWarehouse(uuid: String?, name: String, note: String) -> String? {
    let n = name.trimmingCharacters(in: .whitespaces)
    guard !n.isEmpty else { return "仓库名称不能为空" }
    let now = Date().timeIntervalSince1970 * 1000
    var ws = warehouses
    if let uuid, let i = ws.firstIndex(where: { $0["uuid"]?.s == uuid }) {
      ws[i]["name"] = .str(n); ws[i]["note"] = .str(note); ws[i]["remark"] = .str(note)
      ws[i]["updatedAt"] = .num(now)
    } else {
      ws.append(["uuid": .str(UUID().uuidString.lowercased()), "name": .str(n),
                 "note": .str(note), "remark": .str(note),
                 "createdAt": .num(now), "updatedAt": .num(now)])
    }
    collections["warehouses"] = ws
    save()
    Task { await syncMerge() }
    return nil
  }
  func deleteWarehouse(uuid: String) {
    guard !uuid.isEmpty else { return }
    let now = Date().timeIntervalSince1970 * 1000
    var m = tombstones["warehouses"] ?? [:]; m[uuid] = now; tombstones["warehouses"] = m
    collections["warehouses"] = warehouses.filter { $0["uuid"]?.s != uuid }
    save()
    Task { await syncMerge() }
  }
  func clearCodes() -> Int {
    var ms = materials
    var n = 0
    let now = Date().timeIntervalSince1970 * 1000
    for i in ms.indices where !(ms[i]["code"]?.s ?? "").isEmpty {
      ms[i]["code"] = .str(""); ms[i]["updatedAt"] = .num(now); n += 1
    }
    collections["materials"] = ms
    save()
    Task { await syncMerge() }
    return n
  }
  func mergeMaterial(from src: Row, into dst: Row) {
    let srcId = src["uuid"]?.s ?? "", dstId = dst["uuid"]?.s ?? ""
    guard !srcId.isEmpty, !dstId.isEmpty, srcId != dstId else { return }
    let now = Date().timeIntervalSince1970 * 1000
    var recs = records
    for i in recs.indices where recs[i]["materialUuid"]?.s == srcId {
      recs[i]["materialUuid"] = .str(dstId)
      recs[i]["materialName"] = .str(dst["name"]?.s ?? "")
      recs[i]["updatedAt"] = .num(now)
    }
    collections["records"] = recs
    var specs = collections["specs"] ?? []
    for i in specs.indices where specs[i]["materialUuid"]?.s == srcId {
      specs[i]["materialUuid"] = .str(dstId); specs[i]["updatedAt"] = .num(now)
    }
    collections["specs"] = specs
    var m = tombstones["materials"] ?? [:]; m[srcId] = now; tombstones["materials"] = m
    collections["materials"] = materials.filter { $0["uuid"]?.s != srcId }
    save()
    Task { await syncMerge() }
  }
  func saveMaterialFull(uuid: String?, name: String, category: String, nameEn: String,
                        rows: [SpecRow]) -> String? {
    let n = name.trimmingCharacters(in: .whitespaces)
    guard !n.isEmpty else { return "物资名称不能为空" }
    guard !rows.isEmpty else { return "至少保留一行规格" }
    let def = rows.first { $0.isDefault } ?? rows[0]
    let sp = def.spec.trimmingCharacters(in: .whitespaces)
    if materials.contains(where: {
      ($0["uuid"]?.s ?? "") != (uuid ?? "")
        && ($0["name"]?.s ?? "").trimmingCharacters(in: .whitespaces) == n
        && ($0["spec"]?.s ?? "").trimmingCharacters(in: .whitespaces) == sp
    }) {
      return "已有同名同规格物资：\(n)（规格 \(sp.isEmpty ? "未填" : sp)），不能重复建档"
    }
    let now = Date().timeIntervalSince1970 * 1000
    var ms = materials
    let matId: String
    if let uuid, let i = ms.firstIndex(where: { $0["uuid"]?.s == uuid }) {
      matId = uuid
      ms[i]["name"] = .str(n); ms[i]["spec"] = .str(sp)
      ms[i]["unit"] = .str(def.unit.trimmingCharacters(in: .whitespaces))
      ms[i]["code"] = .str(def.code.trimmingCharacters(in: .whitespaces))
      ms[i]["category"] = .str(category.trimmingCharacters(in: .whitespaces))
      ms[i]["nameEn"] = .str(nameEn.trimmingCharacters(in: .whitespaces))
      ms[i]["defaultWarehouseUuid"] = .str(def.wh)
      ms[i]["location"] = .str(def.location.trimmingCharacters(in: .whitespaces))
      ms[i]["warnQty"] = .num(Double(def.warn) ?? 0)
      ms[i]["price"] = .num(Double(def.price) ?? 0)
      ms[i]["unitPrice"] = .num(Double(def.price) ?? 0)
      ms[i]["updatedAt"] = .num(now)
    } else {
      matId = UUID().uuidString.lowercased()
      ms.append(["uuid": .str(matId), "name": .str(n), "spec": .str(sp),
                 "unit": .str(def.unit.trimmingCharacters(in: .whitespaces)),
                 "code": .str(def.code.trimmingCharacters(in: .whitespaces)),
                 "category": .str(category.trimmingCharacters(in: .whitespaces)),
                 "nameEn": .str(nameEn.trimmingCharacters(in: .whitespaces)),
                 "defaultWarehouseUuid": .str(def.wh),
                 "location": .str(def.location.trimmingCharacters(in: .whitespaces)),
                 "warnQty": .num(Double(def.warn) ?? 0),
                 "price": .num(Double(def.price) ?? 0),
                 "unitPrice": .num(Double(def.price) ?? 0),
                 "createdAt": .num(now), "updatedAt": .num(now)])
    }
    collections["materials"] = ms
    // 规格行整组替换（保留原行 uuid，删掉的行走墓碑）
    let oldSpecs = (collections["specs"] ?? []).filter { $0["materialUuid"]?.s == matId }
    let keepIds = Set(rows.map { $0.uuid }.filter { !$0.isEmpty })
    var tomb = tombstones["specs"] ?? [:]
    for o in oldSpecs where !keepIds.contains(o["uuid"]?.s ?? "") {
      tomb[o["uuid"]?.s ?? ""] = now
    }
    tombstones["specs"] = tomb
    var specs = (collections["specs"] ?? []).filter { $0["materialUuid"]?.s != matId }
    for r in rows {
      let base = oldSpecs.first { $0["uuid"]?.s == r.uuid } ?? [:]
      var row = base
      row["uuid"] = .str(r.uuid.isEmpty ? UUID().uuidString.lowercased() : r.uuid)
      row["materialUuid"] = .str(matId)
      row["spec"] = .str(r.spec.trimmingCharacters(in: .whitespaces))
      row["unit"] = .str(r.unit.trimmingCharacters(in: .whitespaces))
      row["code"] = .str(r.code.trimmingCharacters(in: .whitespaces))
      row["price"] = .num(Double(r.price) ?? 0)
      row["unitPrice"] = .num(Double(r.price) ?? 0)
      row["location"] = .str(r.location.trimmingCharacters(in: .whitespaces))
      row["isDefault"] = .bool(r.isDefault)
      row["warnQty"] = .num(Double(r.warn) ?? 0)
      row["warehouseUuid"] = .str(r.wh)
      row["updatedAt"] = .num(now)
      if row["createdAt"] == nil { row["createdAt"] = .num(now) }
      specs.append(row)
    }
    collections["specs"] = specs
    save()
    Task { await syncMerge() }
    return nil
  }
  func exportJSON() -> String {
    var c: [String:JSONValue] = [:]
    for k in colls { c[k] = .arr((collections[k] ?? []).map { .obj($0) }) }
    let j: JSONValue = .obj(["app": .str("大明智仓管家"), "version": .str("11.96"),
                             "exportedAt": .num(Date().timeIntervalSince1970 * 1000),
                             "collections": .obj(c)])
    if let d = try? JSONEncoder().encode(j), let t = String(data: d, encoding: .utf8) { return t }
    return "{}"
  }
  func writeTemp(_ name: String, _ text: String) -> URL {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
    try? ("\u{FEFF}" + text).write(to: url, atomically: true, encoding: .utf8)
    return url
  }
  func importJSONFile(_ url: URL) -> String? {
    let scoped = url.startAccessingSecurityScopedResource()
    defer { if scoped { url.stopAccessingSecurityScopedResource() } }
    guard let d = try? Data(contentsOf: url),
          let j = try? JSONDecoder().decode(JSONValue.self, from: d) else {
      return "导入失败：文件不是有效的 JSON"
    }
    let data = j.o["collections"]?.o ?? j.o["data"]?.o ?? j.o
    guard data["materials"] != nil || data["records"] != nil else {
      return "导入失败：文件里没有物资/台账数据"
    }
    applyData(data)
    firstSyncDone = true
    save()
    Task { await syncMerge() }
    return nil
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
      Section("分规格库存") {
        let sc = s.specCells()
        let rows = s.specRows(mat["uuid"]?.s ?? "")
        if rows.isEmpty {
          row((m["spec"]?.s ?? "").isEmpty ? "默认规格" : (m["spec"]?.s ?? ""),
              fmtQ(cells.values.reduce(0, +)) + (m["unit"]?.s ?? ""))
        } else {
          ForEach(Array(rows.enumerated()), id: \.offset) { _, sp in
            let key = sp["uuid"]?.s ?? ""
            let unit = (sp["unit"]?.s ?? "").isEmpty ? (m["unit"]?.s ?? "") : (sp["unit"]?.s ?? "")
            let warn = sp["warnQty"]?.n ?? sp["warn"]?.n ?? 0
            let stock = s.specTotal(mat["uuid"]?.s ?? "", key, sc)
            VStack(alignment: .leading, spacing: 2) {
              HStack {
                Text((sp["spec"]?.s ?? sp["name"]?.s ?? "").isEmpty
                     ? "未填规格" : (sp["spec"]?.s ?? sp["name"]?.s ?? ""))
                if sp["isDefault"] == .bool(true) {
                  Text("★默认").font(.caption).foregroundColor(Color.dmBlue)
                }
                Spacer()
                Text(fmtQ(stock) + unit)
                  .foregroundColor(warn > 0 && stock <= warn ? Color.dmRed : Color.dmText)
              }
              Text([s.whName(sp["warehouseUuid"]?.s ?? ""),
                    (sp["location"]?.s ?? "").isEmpty ? "" : "📍" + (sp["location"]?.s ?? ""),
                    warn > 0 ? "预警 \(fmtQ(warn))" : ""]
                .filter { !$0.isEmpty }.joined(separator: " · "))
                .font(.caption).foregroundColor(.secondary)
            }
          }
        }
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
      Section("🤖 AI库存预测") {
        PredictSummaryLine(mat: m, grouped: predGroupedRecords(s),
                           cells: [m["uuid"]?.s ?? "": cells])
        NavigationLink("查看预测详情（趋势/保质期/换算）") { PredictDetailView(mat: m) }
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


struct BizFormView: View {
  @EnvironmentObject var s: Store
  @State var type: String
  var presetMat: Row? = nil
  init(_ preset: String = "IN", presetMat: Row? = nil) {
    _type = State(initialValue: preset)
    self.presetMat = presetMat
  }
  @State var q = ""
  @State var mat: Row? = nil
  @State var specUuid = ""
  @State var wh = ""
  @State var qty = ""
  @State var recipient = ""
  @State var recipientUnit = ""
  @State var reason = ""
  @State var note = ""
  @State var location = ""
  @State var done = ""
  @State var whTo = ""
  @State var autoReason = ""
  var specRows: [Row] { mat.map { s.specRows($0["uuid"]?.s ?? "") } ?? [] }
  var selSpec: Row? { specRows.first { ($0["uuid"]?.s ?? "") == specUuid } }
  var selUnit: String {
    let u = selSpec?["unit"]?.s ?? ""
    return u.isEmpty ? (mat?["unit"]?.s ?? "") : u
  }
  var body: some View {
    let cells = s.stockCells()
    let sc = s.specCells()
      Form {
        if type == "IN" {
          NavigationLink("☁️ 云端待入库（送货单确认入库）") { IntakeView() }
        }
        Picker("类型", selection: $type) {
          Text("入库").tag("IN"); Text("出库").tag("OUT"); Text("调拨").tag("TRANSFER")
          Text("报废").tag("SCRAP"); Text("盘点").tag("STOCKTAKE")
          Text("工具借出").tag("TOOL_OUT"); Text("工具归还").tag("TOOL_IN")
        }.onChange(of: type) { _ in applyDefaultReason() }
        Section("选物资") {
          TextField("搜索名称/规格/编码/位置", text: $q)
          if let m = mat {
            HStack { Text("已选：\(m["name"]?.s ?? "")").bold()
              Spacer(); Button("重选") { mat = nil; specUuid = "" } }
            if specRows.count > 1 {
              Picker("规格", selection: $specUuid) {
                ForEach(Array(specRows.enumerated()), id: \.offset) { _, sp in
                  Text(specLabel(sp, mat: m, sc: sc)).tag(sp["uuid"]?.s ?? "")
                }
              }.onChange(of: specUuid) { _ in applySpecDefaults() }
            } else if let sp = selSpec {
              Text("规格：\(specLabel(sp, mat: m, sc: sc))").font(.subheadline).foregroundColor(.secondary)
            } else {
              Text("规格：\((m["spec"]?.s ?? "").isEmpty ? "未填" : (m["spec"]?.s ?? "")) · 总库存 \(fmtQ(s.totalStock(m["uuid"]?.s ?? "", cells: cells)))\(selUnit)")
                .font(.subheadline).foregroundColor(.secondary)
            }
          } else if !q.isEmpty {
            ForEach(Array(s.materials.filter { m in
              let specText = s.specRows(m["uuid"]?.s ?? "")
                .map { $0["spec"]?.s ?? "" }.joined(separator: " ")
              let hit = [m["name"]?.s ?? "", m["spec"]?.s ?? "", specText, m["code"]?.s ?? "",
                         m["nameEn"]?.s ?? "", m["category"]?.s ?? "", m["location"]?.s ?? ""]
                .joined(separator: " ").localizedCaseInsensitiveContains(q)
              if !hit { return false }
              // 出库/借出/调拨/报废不显示零库存物资（对齐安卓出库模式）
              if ["OUT", "TOOL_OUT", "TRANSFER", "SCRAP"].contains(type)
                 && s.totalStock(m["uuid"]?.s ?? "", cells: cells) <= 0 { return false }
              return true
            }.prefix(20).enumerated()), id: \.offset) { _, m in
              Button { selectMat(m, cells: cells) } label: {
                VStack(alignment: .leading, spacing: 2) {
                  Text("\(m["name"]?.s ?? "") \(m["spec"]?.s ?? "")").foregroundColor(Color.dmText)
                  Text("总库存 \(fmtQ(s.totalStock(m["uuid"]?.s ?? "", cells: cells)))\(m["unit"]?.s ?? "") · \(s.whName(m["defaultWarehouseUuid"]?.s ?? "")) · 📍\((m["location"]?.s ?? "").isEmpty ? "未填" : (m["location"]?.s ?? ""))")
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
              Text(whLabel(w, sc: sc)).tag(w["uuid"]?.s ?? "")
            }
          }
          if type == "TRANSFER" {
            Picker("调入仓库", selection: $whTo) {
              Text("请选择").tag("")
              ForEach(Array(s.warehouses.enumerated()), id: \.offset) { _, w in
                Text(w["name"]?.s ?? "").tag(w["uuid"]?.s ?? "")
              }
            }
            TextField("调入位置（货位）", text: $location)
          } else {
            TextField("位置（货位）", text: $location)
          }
          TextField(type == "STOCKTAKE" ? "实盘数量" : "数量", text: $qty).keyboardType(.decimalPad)
          if type == "OUT" || type == "TOOL_OUT" {
            TextField("领用人/借用人", text: $recipient)
              .onChange(of: recipient) { name in
                // 领用人→单位对照自动带出（对齐安卓 BorrowerActivity；只在单位为空时带）
                if recipientUnit.isEmpty, let u = recipientUnitFor(name) { recipientUnit = u }
              }
            TextField("领用单位", text: $recipientUnit)
            RecipientHistory(text: $recipient)
          }
          TextField("事由", text: $reason)
          TextField("备注", text: $note)
          Button("提交\(typeName(type))") { submit() }.disabled(mat == nil)
          if !done.isEmpty { Text(done).font(.footnote).foregroundColor(.secondary) }
          if !s.msg.isEmpty { Text(s.msg).font(.footnote).foregroundColor(.secondary) }
        }
      }.navigationTitle(bizTitle)
      .onAppear {
        applyDefaultReason()
        if mat == nil, let pm = presetMat { selectMat(pm, cells: s.stockCells()) }
      }
  }
  func submit() {
    guard let m = mat, let n = Double(qty), n >= 0, !wh.isEmpty, type == "STOCKTAKE" || n > 0 else {
      done = "请选物资、仓库并填数量"; return
    }
    if type == "TRANSFER" && (whTo.isEmpty || whTo == wh) { done = "请选择不同的调入仓库"; return }
    let sc = s.specCells()
    let key = selSpec?["uuid"]?.s ?? s.specKeyOf(m["spec"]?.s ?? "")
    if ["OUT", "TRANSFER", "SCRAP"].contains(type) {
      let cur = s.specAt(m["uuid"]?.s ?? "", key, wh, sc)
      if n > cur {
        done = "库存不足：该规格该仓现有 \(fmtQ(cur))\(selUnit)"; return
      }
    }
    if type == "TOOL_OUT" {
      // 安卓超借拦截：借出不得超过本规格剩余可借
      let avail = s.specAvailBorrow(m["uuid"]?.s ?? "", key, sc)
      if n > avail {
        done = "超过剩余可借：该规格可借 \(fmtQ(avail))\(selUnit)"; return
      }
    }
    s.addRecord(type: type, mat: m, whUuid: wh, qty: n, recipient: recipient,
                reason: reason.isEmpty ? defaultReason() : reason, note: note,
                whToUuid: whTo, recipientUnit: recipientUnit,
                spec: selSpec, location: location)
    done = "已提交，正在同步…"
    qty = ""; recipient = ""; recipientUnit = ""; note = ""
  }
  func selectMat(_ m: Row, cells: [String:[String:Double]]) {
    mat = m
    specUuid = s.defaultSpecRow(m["uuid"]?.s ?? "")?["uuid"]?.s ?? ""
    wh = defaultWarehouse(for: m, cells: cells)
    applySpecDefaults()
    applyDefaultReason()
  }
  func applySpecDefaults() {
    guard let m = mat else { return }
    let loc = selSpec?["location"]?.s ?? ""
    location = loc.isEmpty ? (m["location"]?.s ?? "") : loc
    let spWh = selSpec?["warehouseUuid"]?.s ?? ""
    if type == "IN" && !spWh.isEmpty { wh = spWh }
  }
  func specLabel(_ sp: Row, mat m: Row, sc: [String:[String:[String:Double]]]) -> String {
    let name = (sp["spec"]?.s ?? sp["name"]?.s ?? "")
    let unit = (sp["unit"]?.s ?? "").isEmpty ? (m["unit"]?.s ?? "") : (sp["unit"]?.s ?? "")
    let stock = s.specTotal(m["uuid"]?.s ?? "", sp["uuid"]?.s ?? "", sc)
    let loc = sp["location"]?.s ?? ""
    return (name.isEmpty ? "未填规格" : name)
      + "（库存 \(fmtQ(stock))\(unit)" + (loc.isEmpty ? "" : " · 📍" + loc) + "）"
  }
  func recipientUnitFor(_ name: String) -> String? {
    let n = name.trimmingCharacters(in: .whitespaces)
    guard !n.isEmpty else { return nil }
    if let saved = UserDefaults.standard.dictionary(forKey: "dmRecipientUnits")?[n] as? String,
       !saved.isEmpty { return saved }
    var counts: [String:Int] = [:]
    for r in s.records where (r["recipient"]?.s ?? "") == n {
      let u = (r["recipientUnit"]?.s ?? "").trimmingCharacters(in: .whitespaces)
      if !u.isEmpty { counts[u, default: 0] += 1 }
    }
    return counts.sorted { $0.value > $1.value }.first?.key
  }
  var bizTitle: String {
    ["IN":"入库点验","OUT":"出库点验","TRANSFER":"物资调拨","SCRAP":"废旧物资处理","STOCKTAKE":"新建盘点单","TOOL_OUT":"工具借出","TOOL_IN":"工具归还"][type] ?? "业务办理"
  }
  // 事由默认值（对齐安卓）：入库→入库记录；出库分类含「生活」→生活自用，否则工作自用。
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
  // 选物资后默认仓库：出库类自动选第一个有库存的仓，入库用规格仓/档案默认仓（对齐安卓）
  func defaultWarehouse(for m: Row, cells: [String:[String:Double]]) -> String {
    if type != "IN" {
      let sorted = s.warehouses.sorted { ($0["name"]?.s ?? "") < ($1["name"]?.s ?? "") }
      if let w = sorted.first(where: { (cells[m["uuid"]?.s ?? ""]?[$0["uuid"]?.s ?? ""] ?? 0) > 0 }) {
        return w["uuid"]?.s ?? ""
      }
    }
    let spWh = s.defaultSpecRow(m["uuid"]?.s ?? "")?["warehouseUuid"]?.s ?? ""
    return spWh.isEmpty ? (m["defaultWarehouseUuid"]?.s ?? "") : spWh
  }
  func whLabel(_ w: Row, sc: [String:[String:[String:Double]]]) -> String {
    guard let m = mat else { return w["name"]?.s ?? "" }
    let key = selSpec?["uuid"]?.s ?? s.specKeyOf(m["spec"]?.s ?? "")
    let cur = s.specAt(m["uuid"]?.s ?? "", key, w["uuid"]?.s ?? "", sc)
    return "\(w["name"]?.s ?? "")（规格库存 \(fmtQ(cur))\(selUnit)）"
  }
}


struct ToolLoansView: View {
  @EnvironmentObject var s: Store
  @State var msg = ""
  struct Loan: Identifiable {
    var id: String; var batch: String; var name: String; var spec: String; var unit: String
    var borrower: String; var remain: Double; var mat: Row?; var specRow: Row?; var wh: String
  }
  var loans: [Loan] {
    var map: [String:Loan] = [:]
    for r in s.records.sorted(by: { ($0["ts"]?.n ?? 0) < ($1["ts"]?.n ?? 0) }) {
      let t = r["type"]?.s ?? ""
      guard t == "TOOL_OUT" || t == "TOOL_IN" else { continue }
      let batch = r["batchUuid"]?.s ?? ""
      let k = batch + "|" + (r["materialUuid"]?.s ?? "") + "|" + s.resolveSpecKey(r)
      var v = map[k] ?? Loan(id: k, batch: batch, name: r["materialName"]?.s ?? "",
                             spec: r["materialSpec"]?.s ?? "", unit: r["materialUnit"]?.s ?? "",
                             borrower: r["recipient"]?.s ?? "", remain: 0,
                             mat: s.materials.first { ($0["uuid"]?.s ?? "") == (r["materialUuid"]?.s ?? "") },
                             specRow: s.specRow(forKey: s.resolveSpecKey(r),
                                                matUuid: r["materialUuid"]?.s ?? ""),
                             wh: r["whFromUuid"]?.s ?? "")
      v.remain += t == "TOOL_OUT" ? (r["qty"]?.n ?? 0) : -(r["qty"]?.n ?? 0)
      if v.borrower.isEmpty { v.borrower = r["recipient"]?.s ?? "" }
      map[k] = v
    }
    return map.values.filter { $0.remain > 0.0005 }.sorted { $0.name < $1.name }
  }
  var body: some View {
    List {
      if !msg.isEmpty { Text(msg).font(.footnote).foregroundColor(.secondary) }
      ForEach(loans) { l in
        VStack(alignment: .leading, spacing: 6) {
          HStack {
            VStack(alignment: .leading, spacing: 2) {
              Text(l.name + (l.spec.isEmpty ? "" : "（" + l.spec + "）")).font(.headline)
              Text("借用人 \(l.borrower.isEmpty ? "-" : l.borrower) · \(s.whName(l.wh))")
                .font(.caption).foregroundColor(.secondary)
            }
            Spacer()
            Text("未还 \(fmtQ(l.remain))\(l.unit)")
          }
          HStack(spacing: 12) {
            Button("归还全部") { returnQty(l, l.remain) }.buttonStyle(.bordered)
            NavigationLink("部分归还") {
              PartialReturnView(title: "工具部分归还", name: l.name, spec: l.spec,
                                unit: l.unit, remain: l.remain) { n in returnQty(l, n) }
            }.font(.footnote)
          }
        }
      }
      if loans.isEmpty { Text("暂无未还工具").foregroundColor(.secondary) }
    }.navigationTitle("工具未还 (\(loans.count))")
  }
  func returnQty(_ l: Loan, _ n: Double) {
    guard let m = l.mat else { msg = "物资档案不存在"; return }
    guard n > 0, n <= l.remain + 0.0005 else { msg = "归还数量不能超过未还量"; return }
    s.addRecord(type: "TOOL_IN", mat: m,
                whUuid: l.wh.isEmpty ? (m["defaultWarehouseUuid"]?.s ?? "") : l.wh,
                qty: n, recipient: l.borrower, reason: "工具归还", note: "",
                batch: l.batch, spec: l.specRow)
    msg = "已归还 \(fmtQ(n))\(l.unit)，正在同步…"
  }
}
struct PartialReturnView: View {
  var title: String; var name: String; var spec: String; var unit: String; var remain: Double
  var onReturn: (Double) -> Void
  @State var qty = ""
  @State var msg = ""
  @Environment(\.dismiss) var dismiss
  var body: some View {
    Form {
      Text("\(name)\(spec.isEmpty ? "" : "（" + spec + "）") · 未还 \(fmtQ(remain))\(unit)")
      TextField("归还数量", text: $qty).keyboardType(.decimalPad)
      Button("确认归还") {
        guard let n = Double(qty), n > 0, n <= remain + 0.0005 else {
          msg = "数量须大于 0 且不超过未还量"; return
        }
        onReturn(n); dismiss()
      }
      if !msg.isEmpty { Text(msg).font(.footnote).foregroundColor(Color.dmRed) }
    }.navigationTitle(title)
  }
}

struct MedicineView: View {
  @EnvironmentObject var s: Store
  @State var q = ""
  @State var msg = ""
  @State var consumeTarget: MedLoan? = nil
  struct MedLoan: Identifiable {
    var id: String; var batch: String; var name: String; var spec: String; var unit: String
    var borrower: String; var remain: Double; var mat: Row?; var specRow: Row?; var wh: String
  }
  var meds: [Row] {
    s.materials.filter { m in
      guard s.isMedMaterial(m) else { return false }
      return q.isEmpty || (m["name"]?.s ?? "").localizedCaseInsensitiveContains(q)
        || (m["spec"]?.s ?? "").localizedCaseInsensitiveContains(q)
    }.sorted { ($0["name"]?.s ?? "") < ($1["name"]?.s ?? "") }
  }
  // 未还药品（对齐安卓 MedLoanActivity：领用-归还，消耗完结账后不再列）
  var openLoans: [MedLoan] {
    var map: [String:MedLoan] = [:]
    var consumed = Set<String>()
    for r in s.records.sorted(by: { ($0["ts"]?.n ?? 0) < ($1["ts"]?.n ?? 0) }) {
      guard s.isMedRecord(r) else { continue }
      let note = r["note"]?.s ?? ""
      var batch = r["batchUuid"]?.s ?? ""
      if batch.isEmpty, let h = note.firstIndex(of: "#"), let e = note.firstIndex(of: "】"), h < e {
        batch = String(note[note.index(after: h)..<e])
      }
      if note.hasPrefix("【药品消耗#") { consumed.insert(batch); continue }
      let k = batch + "|" + (r["materialUuid"]?.s ?? "")
      var v = map[k] ?? MedLoan(id: k, batch: batch, name: r["materialName"]?.s ?? "",
                                spec: r["materialSpec"]?.s ?? "", unit: r["materialUnit"]?.s ?? "",
                                borrower: r["recipient"]?.s ?? "", remain: 0,
                                mat: s.materials.first { ($0["uuid"]?.s ?? "") == (r["materialUuid"]?.s ?? "") },
                                specRow: s.specRow(forKey: s.resolveSpecKey(r),
                                                   matUuid: r["materialUuid"]?.s ?? ""),
                                wh: (r["whFromUuid"]?.s ?? "").isEmpty
                                  ? (r["whToUuid"]?.s ?? "") : (r["whFromUuid"]?.s ?? ""))
      v.remain += (r["type"]?.s ?? "") == "OUT" ? (r["qty"]?.n ?? 0) : -(r["qty"]?.n ?? 0)
      if v.borrower.isEmpty { v.borrower = r["recipient"]?.s ?? "" }
      map[k] = v
    }
    return map.values
      .filter { $0.remain > 0.0005 && !consumed.contains($0.batch) }
      .sorted { $0.name < $1.name }
  }
  var body: some View {
    let cells = s.stockCells()
    let loans = openLoans
    List {
      if !msg.isEmpty { Text(msg).font(.footnote).foregroundColor(.secondary) }
      if !loans.isEmpty {
        Section("未还药品 (\(loans.count))") {
          ForEach(loans) { l in
            VStack(alignment: .leading, spacing: 6) {
              HStack {
                VStack(alignment: .leading, spacing: 2) {
                  Text(l.name + (l.spec.isEmpty ? "" : "（" + l.spec + "）")).font(.headline)
                  Text("领用人 \(l.borrower.isEmpty ? "-" : l.borrower) · \(s.whName(l.wh))")
                    .font(.caption).foregroundColor(.secondary)
                }
                Spacer()
                Text("未还 \(fmtQ(l.remain))\(l.unit)")
              }
              HStack(spacing: 12) {
                Button("归还全部") { returnQty(l, l.remain) }.buttonStyle(.bordered)
                NavigationLink("部分归还") {
                  PartialReturnView(title: "药品部分归还", name: l.name, spec: l.spec,
                                    unit: l.unit, remain: l.remain) { n in returnQty(l, n) }
                }.font(.footnote)
                Button("消耗完") { consumeTarget = l }
                  .font(.footnote).foregroundColor(Color.dmOrange)
              }
            }
          }
        }
      }
      Section("药品物资") {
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
      }
    }.navigationTitle("药品 (\(meds.count))").searchable(text: $q, prompt: "药品名称/规格")
    .confirmationDialog("确认这 \(fmtQ(consumeTarget?.remain ?? 0))\(consumeTarget?.unit ?? "") 已全部用完？归还 0，消耗 = 领用 − 已归还，不加回库存，领用单结账。",
                        isPresented: Binding(get: { consumeTarget != nil },
                                             set: { if !$0 { consumeTarget = nil } }),
                        titleVisibility: .visible) {
      Button("确认消耗完") {
        if let l = consumeTarget { consumeAll(l) }
        consumeTarget = nil
      }
      Button("取消", role: .cancel) { consumeTarget = nil }
    }
  }
  func returnQty(_ l: MedLoan, _ n: Double) {
    guard let m = l.mat else { msg = "物资档案不存在"; return }
    guard n > 0, n <= l.remain + 0.0005 else { msg = "归还数量不能超过未还量"; return }
    s.addRecord(type: "IN", mat: m,
                whUuid: l.wh.isEmpty ? (m["defaultWarehouseUuid"]?.s ?? "") : l.wh,
                qty: n, recipient: l.borrower, reason: "药品归还",
                note: "【药品归还#\(l.batch)】", batch: l.batch, spec: l.specRow)
    msg = "已归还 \(fmtQ(n))\(l.unit)，正在同步…"
  }
  func consumeAll(_ l: MedLoan) {
    guard let m = l.mat else { msg = "物资档案不存在"; return }
    let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"
    let note = "【药品消耗#\(l.batch)】已用完；消耗 \(fmtQ(l.remain))\(l.unit)；开封日期：\(f.string(from: Date()))"
    s.addRecord(type: "IN", mat: m,
                whUuid: l.wh.isEmpty ? (m["defaultWarehouseUuid"]?.s ?? "") : l.wh,
                qty: 0, recipient: l.borrower, reason: "药品消耗",
                note: note, batch: l.batch, spec: l.specRow)
    msg = "已结账：消耗 \(fmtQ(l.remain))\(l.unit)，未加回库存"
  }
}

struct MedActionView: View {
  @EnvironmentObject var s: Store
  var mat: Row
  @State var mode = "OUT"
  @State var qty = ""
  @State var who = ""
  @State var wh = ""
  @State var specUuid = ""
  @State var msg = ""
  var specRows: [Row] { s.specRows(mat["uuid"]?.s ?? "") }
  var selSpec: Row? { specRows.first { ($0["uuid"]?.s ?? "") == specUuid } }
  var body: some View {
    let sc = s.specCells()
    Form {
      Picker("类型", selection: $mode) { Text("领用").tag("OUT"); Text("归还").tag("IN") }.pickerStyle(.segmented)
      if specRows.count > 1 {
        Picker("规格", selection: $specUuid) {
          ForEach(Array(specRows.enumerated()), id: \.offset) { _, sp in
            Text("\(sp["spec"]?.s ?? "未填规格")（库存 \(fmtQ(s.specTotal(mat["uuid"]?.s ?? "", sp["uuid"]?.s ?? "", sc)))\(sp["unit"]?.s ?? mat["unit"]?.s ?? "")）")
              .tag(sp["uuid"]?.s ?? "")
          }
        }
      }
      Picker("仓库", selection: $wh) {
        Text("请选择").tag("")
        ForEach(Array(s.warehouses.enumerated()), id: \.offset) { _, w in Text(w["name"]?.s ?? "").tag(w["uuid"]?.s ?? "") }
      }
      TextField("数量", text: $qty).keyboardType(.decimalPad)
      TextField("领用人", text: $who)
      RecipientHistory(text: $who)
      Button("提交") {
        guard let n = Double(qty), n > 0, !wh.isEmpty else { msg = "请选仓库并填数量"; return }
        if mode == "OUT" {
          let key = selSpec?["uuid"]?.s ?? s.specKeyOf(mat["spec"]?.s ?? "")
          let cur = s.specAt(mat["uuid"]?.s ?? "", key, wh, s.specCells())
          if n > cur { msg = "库存不足：该规格该仓现有 \(fmtQ(cur))"; return }
        }
        let batch = UUID().uuidString.lowercased()
        let tag = mode == "OUT" ? "【药品领用#\(batch)】" : "【药品归还#\(batch)】"
        s.addRecord(type: mode, mat: mat, whUuid: wh, qty: n, recipient: who,
                    reason: mode == "OUT" ? "药品领用" : "药品归还", note: tag,
                    batch: batch, spec: selSpec)
        msg = "已提交，正在同步…"; qty = ""
      }
      if !msg.isEmpty { Text(msg).font(.footnote).foregroundColor(.secondary) }
    }.navigationTitle(mat["name"]?.s ?? "药品")
    .onAppear {
      if wh.isEmpty { wh = mat["defaultWarehouseUuid"]?.s ?? "" }
      if specUuid.isEmpty { specUuid = s.defaultSpecRow(mat["uuid"]?.s ?? "")?["uuid"]?.s ?? "" }
    }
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
    let sc = s.specCells()
    let cells = s.stockCells()
    var rows = [["物资","规格","单位","分类","仓库","位置","库存","预警值","预警状态"]]
    for m in s.materials.sorted(by: { ($0["name"]?.s ?? "") < ($1["name"]?.s ?? "") }) {
      let uuid = m["uuid"]?.s ?? ""
      let specRows = s.specRows(uuid)
      if specRows.isEmpty {
        let stock = s.totalStock(uuid, cells: cells)
        let warn = m["warnQty"]?.n ?? 0
        rows.append([m["name"]?.s ?? "", m["spec"]?.s ?? "", m["unit"]?.s ?? "", m["category"]?.s ?? "",
                     s.whName(m["defaultWarehouseUuid"]?.s ?? ""), m["location"]?.s ?? "",
                     fmtQ(stock), fmtQ(warn), warn > 0 && stock <= warn ? "⚠ 库存预警" : "正常"])
      } else {
        for sp in specRows {
          let stock = s.specTotal(uuid, sp["uuid"]?.s ?? "", sc)
          let warn = sp["warnQty"]?.n ?? sp["warn"]?.n ?? 0
          let whUuid = (sp["warehouseUuid"]?.s ?? "").isEmpty
            ? (m["defaultWarehouseUuid"]?.s ?? "") : (sp["warehouseUuid"]?.s ?? "")
          rows.append([m["name"]?.s ?? "", sp["spec"]?.s ?? "",
                       (sp["unit"]?.s ?? "").isEmpty ? (m["unit"]?.s ?? "") : (sp["unit"]?.s ?? ""),
                       m["category"]?.s ?? "", s.whName(whUuid), sp["location"]?.s ?? "",
                       fmtQ(stock), fmtQ(warn), warn > 0 && stock <= warn ? "⚠ 库存预警" : "正常"])
        }
      }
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
        let low = s.lowStockSpecs(s.specCells()).contains { ($0.mat["uuid"]?.s ?? "") == (m["uuid"]?.s ?? "") }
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
    let low = s.lowStockSpecs(s.specCells())
    let zeroCount = totals.filter { $0.1 <= 0 }.count
    let value = totals.reduce(0.0) { $0 + $1.1 * price($1.0) }
    List {
      Section("📊 仪表盘") {
        statRow("物资总数", "\(s.materials.count)")
        statRow("台账总条数", "\(s.records.count)")
        statRow("仓库数", "\(s.warehouses.count)")
        statRow("低库存预警", "\(low.count) 个规格", low.isEmpty ? Color.dmGreen : Color.dmRed)
        statRow("零库存", "\(zeroCount) 种", zeroCount == 0 ? Color.dmGreen : Color.dmRed)
        statRow("库存总值", value > 0 ? fmtQ((value * 100).rounded() / 100) : "单价未填，暂无法计算")
      }
      Section("库存健康 · 低库存预警 (\(low.count) 个规格)") {
        ForEach(Array(low.prefix(50).enumerated()), id: \.offset) { _, item in
          NavigationLink(destination: MaterialDetail(mat: item.mat,
                                                     cells: cells[item.mat["uuid"]?.s ?? ""] ?? [:])) {
            HStack {
              VStack(alignment: .leading, spacing: 2) {
                Text(lowSpecTitle(item)).font(.headline).foregroundColor(Color.dmRed)
                if !lowSpecLoc(item).isEmpty {
                  Text("📍" + lowSpecLoc(item)).font(.caption).foregroundColor(.secondary)
                }
              }
              Spacer()
              VStack(alignment: .trailing, spacing: 2) {
                Text(fmtQ(item.stock) + lowSpecUnit(item)).foregroundColor(Color.dmRed)
                Text(item.warn > item.stock ? "缺口 \(fmtQ(item.warn - item.stock))"
                                             : "预警 \(fmtQ(item.warn))")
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

// ---------- AI库存预测（确定性计算，与安卓/网页 predict-core 同口径；数字来自台账，模板只解释） ----------
// 口径：只算 type=OUT 普通消耗；调拨/报废/盘点/工具/药品领用单列不混入。
// 规格：台账与库存按物资档案 materialUuid 记（无规格级库存），同名多规格是多条档案，分别列、分别算，不盲目相加；
//       specs 子规格行在详情单列展示，不拆分库存冒充规格级预测。
struct PredWindow {
  var days: Double = 0
  var qty: Double = 0
  var count: Int = 0
  var daily: Double { days > 0 ? qty / days : 0 }
  var weekly: Double { daily * 7 }
}
struct Prediction: Identifiable {
  var id: String { mat["uuid"]?.s ?? "" }
  var mat: Row = [:]
  var stock: Double = 0
  var unit: String = ""
  var leadDays: Double = 7
  var w7 = PredWindow()
  var w30 = PredWindow()
  var w90 = PredWindow()
  var wAll = PredWindow()
  var outCount: Int = 0
  var firstTs: Double = 0
  var lastTs: Double = 0
  var spanDays: Double = 0
  var anomalies: [(Double, Double)] = []
  var sideScrap: Double = 0
  var sideTransfer: Double = 0
  var sideToolOut: Double = 0
  var sideMedicine: Double = 0
  var sideStocktake: Int = 0
  var expiryTs: Double = 0
  var expiryFromLocal: Bool = false
  var stockByWh: [String:Double] = [:]
  var status: String = "no-data"
  var confidence: String = "low"
  var rate: Double = 0
  var daysLeft: Double? = nil
  var runoutTs: Double? = nil
  var reorderTs: Double? = nil
  var reason: String = ""
  var anomalyWarn: Bool = false
  var stale180: Bool = false
  var needReorder: Bool = false
  var expiryDaysLeft: Double? = nil
  var expiryFirst: Bool? = nil
  var summary: String = ""
  var name: String { mat["name"]?.s ?? "" }
  var spec: String { mat["spec"]?.s ?? "" }
  var statusColor: Color {
    switch status {
    case "empty", "critical": return Color.dmRed
    case "warn": return Color.dmOrange
    case "ok": return Color.dmGreen
    default: return .secondary
    }
  }
  var statusText: String {
    switch status {
    case "empty": return "已用完"
    case "critical": return "7天内用完"
    case "warn": return "30天内用完"
    case "ok": return "库存充足"
    case "stale": return "长期呆滞"
    case "insufficient": return "样本太少"
    default: return "无出库记录"
    }
  }
  var confidenceText: String {
    confidence == "high" ? "高" : (confidence == "medium" ? "中" : "低")
  }
}
func predIsMedicine(_ r: Row) -> Bool {
  let t = (r["reason"]?.s ?? "") + " " + (r["note"]?.s ?? "")
  return t.contains("药品领用") || t.contains("药品归还")
}
func predMedian(_ arr: [Double]) -> Double {
  if arr.isEmpty { return 0 }
  let s = arr.sorted()
  let m = s.count / 2
  return s.count % 2 == 1 ? s[m] : (s[m - 1] + s[m]) / 2
}
func predWindow(_ outs: [Row], _ now: Double, _ days: Double) -> PredWindow {
  var w = PredWindow(days: days)
  let from = now - days * 86400000
  for r in outs {
    let ts = r["ts"]?.n ?? 0
    if ts > from && ts <= now { w.qty += r["qty"]?.n ?? 0; w.count += 1 }
  }
  return w
}
func predWeightedRate(_ w7: PredWindow, _ w30: PredWindow, _ w90: PredWindow) -> Double {
  if w30.count >= 3 { return 0.6 * w30.daily + 0.25 * w7.daily + 0.15 * w90.daily }
  if w90.count >= 3 { return 0.7 * w90.daily + 0.3 * w30.daily }
  return w90.daily
}
func predParseExpiry(_ m: Row) -> Double {
  for k in ["expiryDate", "expireDate", "expiry", "validUntil", "expirationDate"] {
    guard let v = m[k] else { continue }
    if case .num(let n) = v, n > 0 { return n < 1e12 ? n * 1000 : n }
    let t = v.s.trimmingCharacters(in: .whitespaces)
    if t.isEmpty { continue }
    for fmt in ["yyyy-MM-dd'T'HH:mm:ss", "yyyy-MM-dd HH:mm:ss", "yyyy-MM-dd HH:mm", "yyyy-MM-dd", "yyyy/MM/dd"] {
      let f = DateFormatter(); f.dateFormat = fmt
      if let d = f.date(from: t) { return d.timeIntervalSince1970 * 1000 }
    }
    if let n = Double(t), n > 0 { return n < 1e12 ? n * 1000 : n }
  }
  return 0
}
func predDateStr(_ ms: Double) -> String {
  guard ms > 0 else { return "" }
  let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"
  return f.string(from: Date(timeIntervalSince1970: ms / 1000))
}
func predFmt(_ v: Double) -> String {
  guard v.isFinite else { return "0" }
  return fmtQ((v * 100).rounded() / 100)
}
// matRecords：该物资的全部台账（调用方按 materialUuid 预分组）；now/leadDays 单位：毫秒/天
func predictMaterial(_ mat: Row, stockTotal: Double, matRecords: [Row],
                     now: Double, leadDays: Double, excludeAnomaly: Bool,
                     stockByWh: [String:Double]) -> Prediction {
  var p = Prediction()
  p.mat = mat
  p.stock = max(0, stockTotal)
  p.unit = mat["unit"]?.s ?? ""
  p.leadDays = max(0, leadDays)
  p.stockByWh = stockByWh
  let outsAll = matRecords.filter {
    ($0["type"]?.s ?? "") == "OUT" && ($0["qty"]?.n ?? 0) > 0 && !predIsMedicine($0)
  }.sorted { ($0["ts"]?.n ?? 0) < ($1["ts"]?.n ?? 0) }
  let outs90 = outsAll.filter {
    let ts = $0["ts"]?.n ?? 0
    return ts > now - 90 * 86400000 && ts <= now
  }
  let med = predMedian(outs90.map { $0["qty"]?.n ?? 0 })
  let total90 = outs90.reduce(0.0) { $0 + ($1["qty"]?.n ?? 0) }
  var anomalyRows: [Row] = []
  if outs90.count >= 5 && med > 0 {
    anomalyRows = outs90.filter {
      let q = $0["qty"]?.n ?? 0
      return q >= 4 * med && q >= 0.3 * total90
    }
  }
  p.anomalies = anomalyRows.map { ($0["ts"]?.n ?? 0, $0["qty"]?.n ?? 0) }
  let anomalyIds = Set(anomalyRows.map { ($0["uuid"]?.s ?? "") + "|" + fmtQ($0["ts"]?.n ?? 0) + "|" + fmtQ($0["qty"]?.n ?? 0) })
  let outs = excludeAnomaly
    ? outsAll.filter { !anomalyIds.contains(($0["uuid"]?.s ?? "") + "|" + fmtQ($0["ts"]?.n ?? 0) + "|" + fmtQ($0["qty"]?.n ?? 0)) }
    : outsAll
  p.w7 = predWindow(outs, now, 7)
  p.w30 = predWindow(outs, now, 30)
  p.w90 = predWindow(outs, now, 90)
  let totalQty = outs.reduce(0.0) { $0 + ($1["qty"]?.n ?? 0) }
  p.outCount = outs.count
  p.firstTs = outs.first?["ts"]?.n ?? 0
  p.lastTs = outs.last?["ts"]?.n ?? 0
  p.spanDays = p.firstTs > 0 ? max(1, (now - p.firstTs) / 86400000) : 0
  p.wAll = PredWindow(days: p.spanDays.rounded(), qty: totalQty, count: outs.count)
  for r in matRecords {
    let q = r["qty"]?.n ?? 0
    switch r["type"]?.s ?? "" {
    case "SCRAP": p.sideScrap += q
    case "TRANSFER": p.sideTransfer += q
    case "TOOL_OUT": p.sideToolOut += q
    case "STOCKTAKE", "TAKE": p.sideStocktake += 1
    case "OUT": if predIsMedicine(r) { p.sideMedicine += q }
    default: break
    }
  }
  p.expiryTs = predParseExpiry(mat)
  if p.expiryTs <= 0 {
    let local = UserDefaults.standard.double(forKey: "predExpiry_" + (mat["uuid"]?.s ?? ""))
    if local > 0 { p.expiryTs = local; p.expiryFromLocal = true }
  }
  if p.stock <= 0 {
    p.status = "empty"; p.daysLeft = 0; p.runoutTs = now; p.reorderTs = now
    p.confidence = "high"; p.rate = predWeightedRate(p.w7, p.w30, p.w90)
    p.reason = "当前库存为0，已用完"
  } else if outs.isEmpty {
    p.status = "no-data"; p.confidence = "low"; p.rate = 0
    p.reason = "无出库/领用记录，无法可靠预测"
  } else if outs.count < 3 {
    p.status = "insufficient"; p.confidence = "low"
    p.rate = predWeightedRate(p.w7, p.w30, p.w90)
    p.reason = "出库记录仅\(outs.count)笔，样本太少，无法可靠预测"
  } else {
    let rate = predWeightedRate(p.w7, p.w30, p.w90)
    if !(rate > 0) {
      p.status = "stale"; p.confidence = "low"; p.rate = 0
      p.reason = "近90天无消耗，上次出库已久，长期呆滞，无法按近期速度预测"
    } else {
      p.rate = rate
      p.daysLeft = p.stock / rate
      p.runoutTs = now + (p.daysLeft ?? 0) * 86400000
      p.reorderTs = (p.runoutTs ?? now) - p.leadDays * 86400000
      p.status = (p.daysLeft ?? 999) <= 7 ? "critical" : ((p.daysLeft ?? 999) <= 30 ? "warn" : "ok")
      let lastAgeDays = (now - p.lastTs) / 86400000
      if p.w30.count >= 8 && p.spanDays >= 21 && lastAgeDays <= 14 { p.confidence = "high" }
      else if p.w90.count >= 4 && lastAgeDays <= 45 { p.confidence = "medium" }
      else { p.confidence = "low" }
    }
  }
  p.anomalyWarn = p.w7.count >= 3 && p.w90.count >= 8 && p.w90.daily > 0 && p.w7.daily >= 2 * p.w90.daily
  p.stale180 = ((p.daysLeft ?? 0) > 180 && p.daysLeft != nil) || p.status == "stale"
    || (p.status == "no-data" && p.stock > 0)
  p.needReorder = (p.daysLeft != nil && (p.daysLeft ?? 999) <= p.leadDays) || p.status == "empty"
  if p.expiryTs > 0 {
    p.expiryDaysLeft = (p.expiryTs - now) / 86400000
    if let run = p.runoutTs { p.expiryFirst = p.expiryTs < run }
  }
  p.summary = predSummary(p, now: now)
  return p
}
func predSummary(_ p: Prediction, now: Double) -> String {
  let name = p.name + (p.spec.isEmpty ? "" : "（" + p.spec + "）")
  if p.status == "empty" { return name + "现存0" + p.unit + "，已用完，请立即补货。" }
  if p.status == "no-data" || p.status == "insufficient" || p.status == "stale" {
    return name + "现存" + predFmt(p.stock) + p.unit + "，" + p.reason + "。"
  }
  var s = name + "现存" + predFmt(p.stock) + p.unit + "，按近期加权日均" + predFmt(p.rate) + p.unit
    + "（近30天日均" + predFmt(p.w30.daily) + p.unit + "），预计坚持到" + predDateStr(p.runoutTs ?? now)
    + "，约\(Int((p.daysLeft ?? 0).rounded(.down)))天；建议" + predDateStr(max(p.reorderTs ?? now, now))
    + "前补货（提前量\(fmtQ(p.leadDays))天），置信度" + p.confidenceText + "。"
  if !p.anomalies.isEmpty {
    s += "含\(p.anomalies.count)笔一次性大额领用，可能拉高消耗速度，可切换不含异常查看。"
  }
  if p.anomalyWarn { s += "近7天消耗明显高于历史日均，请留意浪费、重复领用或工程量变化。" }
  if p.expiryTs > 0 {
    s += (p.expiryFirst == true)
      ? "保质期先到期（" + predDateStr(p.expiryTs) + "），请先用临期批次。"
      : "预计先用完后到期（保质期至" + predDateStr(p.expiryTs) + "）。"
  }
  return s
}
func predSearchMatch(_ m: Row, _ q: String) -> Bool {
  let t = q.trimmingCharacters(in: .whitespaces).lowercased()
  if t.isEmpty { return true }
  for k in ["name", "spec", "category", "code", "nameEn", "brand"] {
    if (m[k]?.s ?? "").lowercased().contains(t) { return true }
  }
  return false
}
@MainActor func predGroupedRecords(_ s: Store) -> [String:[Row]] {
  var map: [String:[Row]] = [:]
  for r in s.records { map[r["materialUuid"]?.s ?? "", default: []].append(r) }
  return map
}
@MainActor func predAll(_ s: Store, leadDays: Double, excludeAnomaly: Bool) -> [Prediction] {
  let cells = s.stockCells()
  let grouped = predGroupedRecords(s)
  let now = Date().timeIntervalSince1970 * 1000
  return s.materials.map { m in
    let uuid = m["uuid"]?.s ?? ""
    return predictMaterial(m, stockTotal: s.totalStock(uuid, cells: cells),
                           matRecords: grouped[uuid] ?? [], now: now,
                           leadDays: leadDays, excludeAnomaly: excludeAnomaly,
                           stockByWh: cells[uuid] ?? [:])
  }
}
func predSortKey(_ p: Prediction) -> (Int, Double) {
  switch p.status {
  case "empty": return (0, 0)
  case "critical": return (1, p.daysLeft ?? 999)
  case "warn": return (2, p.daysLeft ?? 999)
  case "ok": return (3, p.daysLeft ?? 999)
  case "insufficient": return (4, 0)
  case "stale": return (5, 0)
  default: return (6, 0)
  }
}
struct PredReplenishItem: Identifiable {
  var id: String { name + "|" + spec + "|" + unit }
  var name = ""
  var spec = ""
  var unit = ""
  var stock: Double = 0
  var rate: Double = 0
  var daysLeft: Double? = nil
  var runoutTs: Double? = nil
  var suggestQty: Double = 0
  var price: Double = 0
  var budget: Double = 0
}
struct PredReplenishGroup: Identifiable {
  var id: String { supplier }
  var supplier = ""
  var items: [PredReplenishItem] = []
  var budget: Double = 0
}
func predReplenishList(_ preds: [Prediction], coverDays: Double) -> [PredReplenishGroup] {
  var groups: [String:[PredReplenishItem]] = [:]
  for p in preds where p.needReorder && p.rate > 0 {
    let supplier = (p.mat["supplier"]?.s ?? "").isEmpty ? "未填供应商" : (p.mat["supplier"]?.s ?? "")
    let suggest = max(0, (p.rate * coverDays - p.stock).rounded(.up))
    if suggest <= 0 && p.status != "empty" { continue }
    let price = p.mat["price"]?.n ?? p.mat["unitPrice"]?.n ?? 0
    var item = PredReplenishItem()
    item.name = p.name; item.spec = p.spec; item.unit = p.unit
    item.stock = p.stock; item.rate = p.rate; item.daysLeft = p.daysLeft
    item.runoutTs = p.runoutTs; item.suggestQty = suggest
    item.price = price; item.budget = suggest * price
    groups[supplier, default: []].append(item)
  }
  return groups.keys.sorted().map { supplier in
    let items = (groups[supplier] ?? []).sorted { ($0.daysLeft ?? 0) < ($1.daysLeft ?? 0) }
    return PredReplenishGroup(supplier: supplier, items: items,
                              budget: items.reduce(0.0) { $0 + $1.budget })
  }
}
func predTrendPoints(_ p: Prediction, matRecords: [Row], now: Double) -> [(Double, Double, Bool)] {
  var pts: [(Double, Double, Bool)] = []
  var w = 12
  while w >= 0 {
    let t = now - Double(w) * 7 * 86400000
    var netAfter: Double = 0
    for r in matRecords {
      let ts = r["ts"]?.n ?? 0
      if ts <= t || ts > now { continue }
      switch r["type"]?.s ?? "" {
      case "IN", "OPENING", "TOOL_IN": netAfter += r["qty"]?.n ?? 0
      case "OUT", "SCRAP", "TOOL_OUT": netAfter -= r["qty"]?.n ?? 0
      default: break
      }
    }
    pts.append((t, max(0, p.stock - netAfter), false))
    w -= 1
  }
  if let run = p.runoutTs, p.rate > 0, run > now {
    pts.append((run, 0, true))
  }
  return pts
}

// 预测摘要行（搜索结果/物资卡直接带，点进详情）
struct PredictSummaryLine: View {
  @EnvironmentObject var s: Store
  var mat: Row
  var grouped: [String:[Row]]
  var cells: [String:[String:Double]]
  var link: Bool = true
  @AppStorage("predLeadDays") var leadDays = 7
  @AppStorage("predExcludeAnomaly") var excludeAnomaly = false
  var body: some View {
    let uuid = mat["uuid"]?.s ?? ""
    let p = predictMaterial(mat, stockTotal: s.totalStock(uuid, cells: cells),
                            matRecords: grouped[uuid] ?? [],
                            now: Date().timeIntervalSince1970 * 1000,
                            leadDays: Double(leadDays), excludeAnomaly: excludeAnomaly,
                            stockByWh: cells[uuid] ?? [:])
    if link {
      NavigationLink(destination: PredictDetailView(mat: mat)) { line(p) }
    } else {
      line(p)
    }
  }
  func line(_ p: Prediction) -> some View {
    HStack(alignment: .top, spacing: 6) {
      Text("🤖").font(.system(size: 13))
      Text(p.summary).font(.system(size: 13)).foregroundColor(p.statusColor)
        .multilineTextAlignment(.leading)
      Spacer(minLength: 0)
      if link { Text("›").foregroundColor(.secondary) }
    }
  }
}
struct PredictCard: View {
  var p: Prediction
  var body: some View {
    NavigationLink(destination: PredictDetailView(mat: p.mat)) {
      VStack(alignment: .leading, spacing: 5) {
        HStack {
          Text(p.name).font(.headline).foregroundColor(Color.dmText)
          if !p.spec.isEmpty {
            Text(p.spec).font(.caption).foregroundColor(.secondary)
          }
          Spacer()
          Text(p.statusText).font(.system(size: 13, weight: .semibold))
            .foregroundColor(.white).padding(.horizontal, 10).padding(.vertical, 3)
            .background(p.statusColor).cornerRadius(10)
        }
        Text(p.summary).font(.system(size: 14)).foregroundColor(Color.dmText)
          .multilineTextAlignment(.leading)
        HStack(spacing: 12) {
          Text("现存 " + predFmt(p.stock) + p.unit)
          if p.rate > 0 { Text("日均 " + predFmt(p.rate) + p.unit) }
          if let d = p.daysLeft, p.status != "empty" { Text("约\(Int(d.rounded(.down)))天") }
          Text("置信度" + p.confidenceText)
          if p.anomalyWarn { Text("⚠ 异常消耗").foregroundColor(Color.dmRed) }
        }.font(.caption).foregroundColor(.secondary)
      }.frame(maxWidth: .infinity, alignment: .leading)
    }
  }
}
struct PredictTrendChart: View {
  var points: [(Double, Double, Bool)]
  var unit: String
  var body: some View {
    let maxStock = max(1, points.map { $0.1 }.max() ?? 1)
    let minTs = points.first?.0 ?? 0
    let maxTs = max(points.last?.0 ?? 1, minTs + 1)
    VStack(alignment: .leading, spacing: 4) {
      GeometryReader { geo in
        let w = geo.size.width
        let h = geo.size.height
        ZStack {
          Path { path in
            var started = false
            for pt in points where !pt.2 {
              let x = w * CGFloat((pt.0 - minTs) / (maxTs - minTs))
              let y = h - h * CGFloat(pt.1 / maxStock)
              if started { path.addLine(to: CGPoint(x: x, y: y)) }
              else { path.move(to: CGPoint(x: x, y: y)); started = true }
            }
          }.stroke(Color.dmBlue, lineWidth: 2)
          Path { path in
            let hist = points.filter { !$0.2 }
            if let last = hist.last, let fc = points.last, fc.2 {
              path.move(to: CGPoint(x: w * CGFloat((last.0 - minTs) / (maxTs - minTs)),
                                    y: h - h * CGFloat(last.1 / maxStock)))
              path.addLine(to: CGPoint(x: w * CGFloat((fc.0 - minTs) / (maxTs - minTs)),
                                       y: h - h * CGFloat(fc.1 / maxStock)))
            }
          }.stroke(Color.dmOrange, style: StrokeStyle(lineWidth: 2, dash: [5, 4]))
        }
      }.frame(height: 120)
      HStack {
        Text(predDateStr(minTs))
        Spacer()
        Text("最高 " + predFmt(maxStock) + unit)
        Spacer()
        Text(predDateStr(maxTs) + ((points.last?.2 ?? false) ? " 用完" : ""))
      }.font(.caption2).foregroundColor(.secondary)
      Text("蓝线：近90天库存（由当前库存按台账反推）；橙虚线：按加权日均预测延伸到用完点。")
        .font(.caption2).foregroundColor(.secondary)
    }
  }
}
struct PredictDetailView: View {
  @EnvironmentObject var s: Store
  var mat: Row
  @AppStorage("predLeadDays") var leadDays = 7
  @AppStorage("predExcludeAnomaly") var excludeAnomaly = false
  @State var expiryDate = Date()
  @State var convUnit = ""
  @State var convFactor = ""
  @State var localMsg = ""
  var m: Row { s.materials.first { $0["uuid"]?.s == mat["uuid"]?.s } ?? mat }
  var body: some View {
    let cells = s.stockCells()
    let uuid = m["uuid"]?.s ?? ""
    let grouped = predGroupedRecords(s)
    let now = Date().timeIntervalSince1970 * 1000
    let p = predictMaterial(m, stockTotal: s.totalStock(uuid, cells: cells),
                            matRecords: grouped[uuid] ?? [], now: now,
                            leadDays: Double(leadDays), excludeAnomaly: excludeAnomaly,
                            stockByWh: cells[uuid] ?? [:])
    let specs = (s.collections["specs"] ?? []).filter { $0["materialUuid"]?.s == uuid }
    List {
      Section("🤖 AI库存预测") {
        Text(p.summary).font(.system(size: 15)).foregroundColor(p.statusColor)
        row("状态", p.statusText)
        row("现存", predFmt(p.stock) + p.unit)
        if p.rate > 0 { row("加权日均", predFmt(p.rate) + p.unit + "/天") }
        if let d = p.daysLeft, p.status != "empty" {
          row("预计还能用", "约\(Int(d.rounded(.down)))天")
        }
        if let run = p.runoutTs, p.status != "no-data", p.status != "insufficient", p.status != "stale" {
          row("预计用完日期", predDateStr(run))
        }
        if let re = p.reorderTs, p.status != "no-data", p.status != "insufficient", p.status != "stale" {
          row("建议补货日期", predDateStr(max(re, now)) + " 前（提前量\(leadDays)天）")
        }
        row("置信度", predConfidenceLine(p))
        if p.anomalyWarn {
          Text(predAnomalyWarnLine(p)).font(.footnote).foregroundColor(Color.dmRed)
        }
        if !p.anomalies.isEmpty {
          Text(predAnomaliesLine(p, excludeAnomaly)).font(.footnote).foregroundColor(.secondary)
          Toggle("预测时不含异常大额", isOn: $excludeAnomaly)
        }
        Stepper("补货提前量：\(leadDays) 天", value: $leadDays, in: 0...90)
      }
      Section("消耗速度（只算普通出库）") {
        windowRow("近7天", p.w7, p.unit)
        windowRow("近30天", p.w30, p.unit)
        windowRow("近90天", p.w90, p.unit)
        windowRow("全部（\(fmtQ(p.wAll.days))天）", p.wAll, p.unit)
        Text("加权日均口径：近30天笔数≥3 时 0.6×30天日均＋0.25×7天＋0.15×90天；否则近90天笔数≥3 时 0.7×90天＋0.3×30天。")
          .font(.caption2).foregroundColor(.secondary)
      }
      Section("单列（不混入消耗）") {
        row("报废", predFmt(p.sideScrap) + p.unit)
        row("调拨", predFmt(p.sideTransfer) + p.unit)
        row("工具借出", predFmt(p.sideToolOut) + p.unit)
        row("药品领用", predFmt(p.sideMedicine) + p.unit)
        row("盘点", "\(p.sideStocktake) 次")
      }
      Section("分仓库存") {
        let whs = p.stockByWh.filter { $0.value != 0 }
          .sorted { s.whName($0.key) < s.whName($1.key) }
        if whs.isEmpty { Text("各仓均为0").foregroundColor(.secondary) }
        ForEach(whs, id: \.key) { k, v in
          row(s.whName(k).isEmpty ? "未分仓" : s.whName(k), predFmt(v) + p.unit)
        }
      }
      Section("趋势（近90天＋预测）") {
        PredictTrendChart(points: predTrendPoints(p, matRecords: grouped[uuid] ?? [], now: now),
                          unit: p.unit)
      }
      if specs.count > 1 {
        Section("规格子行（\(specs.count)）") {
          ForEach(Array(specs.enumerated()), id: \.offset) { _, sp in
            HStack {
              Text(sp["spec"]?.s ?? sp["name"]?.s ?? "")
              Spacer()
              Text((sp["unit"]?.s ?? "") + " · ¥" + predFmt(sp["price"]?.n ?? sp["unitPrice"]?.n ?? 0))
                .foregroundColor(.secondary)
            }
          }
          Text("台账与库存按物资档案记录、无规格级库存，上方预测按本档案整体计算；同名其他规格档案在搜索里分别列、分别算，不合并相加。")
            .font(.caption2).foregroundColor(.secondary)
        }
      }
      Section("保质期") {
        if p.expiryTs > 0 {
          row("到期日期", predDateStr(p.expiryTs) + (p.expiryFromLocal ? "（本机设置）" : ""))
          if let dl = p.expiryDaysLeft {
            row("距到期", dl < 0 ? "已过期\(Int((-dl).rounded(.down)))天" : "约\(Int(dl.rounded(.down)))天")
          }
          if let first = p.expiryFirst {
            Text(first ? "保质期先到期，请先用临期批次。" : "预计先用完后到期。")
              .foregroundColor(first ? Color.dmRed : Color.dmGreen)
          }
          if p.expiryFromLocal {
            Button("清除本机保质期设置", role: .destructive) {
              UserDefaults.standard.removeObject(forKey: "predExpiry_" + uuid)
              localMsg = "已清除"
            }
          }
        } else {
          Text("档案无保质期字段，可在本机设置（只存本机，不改同步数据）。")
            .font(.footnote).foregroundColor(.secondary)
          DatePicker("到期日期", selection: $expiryDate, displayedComponents: .date)
          Button("保存保质期（本机）") {
            UserDefaults.standard.set(expiryDate.timeIntervalSince1970 * 1000,
                                      forKey: "predExpiry_" + uuid)
            localMsg = "已保存到本机"
          }
        }
        if !localMsg.isEmpty { Text(localMsg).font(.footnote).foregroundColor(Color.dmBlue) }
      }
      Section("单位换算（本机设置）") {
        let savedUnit = UserDefaults.standard.string(forKey: "predConvUnit_" + uuid) ?? ""
        let savedFactor = UserDefaults.standard.double(forKey: "predConvFactor_" + uuid)
        if !savedUnit.isEmpty && savedFactor > 0 {
          row("折算现存", predFmt(p.stock * savedFactor) + savedUnit
            + "（1" + p.unit + "＝" + predFmt(savedFactor) + savedUnit + "）")
          if p.rate > 0 {
            row("折算日均", predFmt(p.rate * savedFactor) + savedUnit + "/天")
          }
          Button("清除换算设置", role: .destructive) {
            UserDefaults.standard.removeObject(forKey: "predConvUnit_" + uuid)
            UserDefaults.standard.removeObject(forKey: "predConvFactor_" + uuid)
            localMsg = "已清除换算"
          }
        }
        HStack {
          TextField("换算单位（如：卷）", text: $convUnit)
          TextField("系数", text: $convFactor).keyboardType(.decimalPad).frame(width: 90)
        }
        Button("保存换算（本机）") {
          let f = Double(convFactor) ?? 0
          let u = convUnit.trimmingCharacters(in: .whitespaces)
          if f > 0 && !u.isEmpty {
            UserDefaults.standard.set(u, forKey: "predConvUnit_" + uuid)
            UserDefaults.standard.set(f, forKey: "predConvFactor_" + uuid)
            localMsg = "已保存换算到本机"
          } else {
            localMsg = "请填换算单位和大于0的系数"
          }
        }
        Text("换算只影响本机显示折算，不改变库存与预测天数。")
          .font(.caption2).foregroundColor(.secondary)
      }
    }.navigationTitle("AI库存预测")
  }
  func row(_ k: String, _ v: String) -> some View {
    HStack(alignment: .top) {
      Text(k).foregroundColor(.secondary)
      Spacer()
      Text(v).multilineTextAlignment(.trailing)
    }
  }
  func windowRow(_ label: String, _ w: PredWindow, _ unit: String) -> some View {
    HStack {
      Text(label).foregroundColor(.secondary)
      Spacer()
      Text("\(w.count)笔 · 共" + predFmt(w.qty) + unit + " · 日均" + predFmt(w.daily)
        + " · 周均" + predFmt(w.weekly)).font(.system(size: 13))
    }
  }
}
struct PredictHomeView: View {
  @EnvironmentObject var s: Store
  @State var q = ""
  @AppStorage("predLeadDays") var leadDays = 7
  @AppStorage("predExcludeAnomaly") var excludeAnomaly = false
  @State var coverDays = 30
  @State var shareURL: URL? = nil
  @State var msg = ""
  var body: some View {
    let preds = predAll(s, leadDays: Double(leadDays), excludeAnomaly: excludeAnomaly)
    let shown = preds.filter { predSearchMatch($0.mat, q) }
      .sorted {
        let a = predSortKey($0), b = predSortKey($1)
        if a.0 != b.0 { return a.0 < b.0 }
        if a.1 != b.1 { return a.1 < b.1 }
        return $0.name < $1.name
      }
    let replenish = predReplenishList(preds, coverDays: Double(coverDays))
    let warnList = preds.filter { $0.anomalyWarn }
      .sorted { $0.w7.daily > $1.w7.daily }
    let staleList = preds.filter { $0.stale180 && $0.stock > 0 }
      .sorted { $0.stock * ($0.mat["price"]?.n ?? $0.mat["unitPrice"]?.n ?? 0)
        > $1.stock * ($1.mat["price"]?.n ?? $1.mat["unitPrice"]?.n ?? 0) }
    List {
      Section("设置") {
        Stepper("补货提前量：\(leadDays) 天（进入提前量自动进补货清单）",
                value: $leadDays, in: 0...90)
        Toggle("预测时不含异常大额", isOn: $excludeAnomaly)
        Picker("补货覆盖天数", selection: $coverDays) {
          Text("覆盖30天").tag(30)
          Text("覆盖60天").tag(60)
        }
        Text("口径：只算普通出库消耗；调拨/报废/盘点/工具/药品领用单列。样本不足如实说无法可靠预测，不编日期。")
          .font(.caption2).foregroundColor(.secondary)
      }
      Section(q.isEmpty ? "全部物资预测（\(shown.count)，紧急在前）" : "搜索结果（\(shown.count)）") {
        if shown.isEmpty {
          Text("暂无符合条件的物资").foregroundColor(.secondary)
        }
        ForEach(Array(shown.prefix(200))) { p in PredictCard(p: p) }
        if shown.count > 200 {
          Text("仅显示前200项，共\(shown.count)项，请搜索缩小范围")
            .font(.caption).foregroundColor(.secondary)
        }
      }
      Section("🧾 一键补货清单（进入提前量 \(leadDays) 天）") {
        if replenish.isEmpty {
          Text("暂无进入提前量的物资").foregroundColor(.secondary)
        }
        ForEach(replenish) { g in
          VStack(alignment: .leading, spacing: 4) {
            HStack {
              Text(g.supplier).font(.headline)
              Spacer()
              Text("预算 ¥" + predFmt(g.budget)).foregroundColor(Color.dmBlue)
            }
            ForEach(g.items) { it in
              Text(predReplenishLine(it)).font(.system(size: 13))
            }
          }
        }
        if !replenish.isEmpty {
          let totalBudget = replenish.reduce(0.0) { $0 + $1.budget }
          HStack {
            Text("合计预算（按历史单价估）")
            Spacer()
            Text("¥" + predFmt(totalBudget)).bold().foregroundColor(Color.dmBlue)
          }
          Button("📤 导出/分享补货清单") {
            shareURL = s.writeTemp("补货清单.csv", replenishCSV(replenish))
            msg = "已生成补货清单"
          }
        }
        if !msg.isEmpty { Text(msg).font(.footnote).foregroundColor(.secondary) }
      }
      Section("⚠ 异常消耗预警（\(warnList.count)）") {
        if warnList.isEmpty {
          Text("暂无异常消耗（近7天日均未达近90天日均2倍）").foregroundColor(.secondary)
        }
        ForEach(Array(warnList.prefix(50))) { p in
          VStack(alignment: .leading, spacing: 3) {
            PredictCard(p: p)
            Text(predWarnCompareLine(p)).font(.caption).foregroundColor(Color.dmRed)
          }
        }
      }
      Section("🐌 呆滞占用（\(staleList.count)，预计超180天用不完/长期未动）") {
        if staleList.isEmpty {
          Text("暂无呆滞物资").foregroundColor(.secondary)
        }
        ForEach(Array(staleList.prefix(50))) { p in
          VStack(alignment: .leading, spacing: 3) {
            PredictCard(p: p)
            let price = p.mat["price"]?.n ?? p.mat["unitPrice"]?.n ?? 0
            Text((p.daysLeft != nil ? "预计约\(Int((p.daysLeft ?? 0).rounded(.down)))天用完" : p.reason)
              + (price > 0 ? " · 占用约 ¥" + predFmt(p.stock * price) : " · 单价未填"))
              .font(.caption).foregroundColor(.secondary)
          }
        }
      }
    }
    .navigationTitle("AI库存预测")
    .searchable(text: $q, prompt: "搜索名称/规格/分类/编码，如：卫生纸")
    .sheet(item: $shareURL) { url in ShareSheet(url: url) }
    .refreshable { await s.syncMerge() }
  }
  func replenishCSV(_ groups: [PredReplenishGroup]) -> String {
    var lines = ["供应商,物资,规格,单位,现存,日均,预计用完,建议补货量,单价,预算"]
    for g in groups {
      for it in g.items {
        let cells = [g.supplier, it.name, it.spec, it.unit, predFmt(it.stock),
                     predFmt(it.rate), predDateStr(it.runoutTs ?? 0),
                     predFmt(it.suggestQty), predFmt(it.price), predFmt(it.budget)]
        lines.append(cells.map { $0.replacingOccurrences(of: ",", with: " ") }
          .joined(separator: ","))
      }
    }
    return lines.joined(separator: "\r\n")
  }
}

func predConfidenceLine(_ p: Prediction) -> String {
  var t = p.confidenceText + "（出库\(p.outCount)笔，近30天\(p.w30.count)笔，近90天\(p.w90.count)笔"
  if p.lastTs > 0 { t += "，上次出库 " + predDateStr(p.lastTs) }
  return t + "）"
}
func predReplenishLine(_ it: PredReplenishItem) -> String {
  var t = it.name
  if !it.spec.isEmpty { t += "（" + it.spec + "）" }
  t += " 现存" + predFmt(it.stock) + it.unit
  t += " · 日均" + predFmt(it.rate)
  t += " · 建议补 " + predFmt(it.suggestQty) + it.unit
  t += it.price > 0 ? " · ¥" + predFmt(it.budget) : " · 单价未填"
  return t
}

func predAnomalyWarnLine(_ p: Prediction) -> String {
  var t = "⚠ 异常消耗预警：近7天日均 " + predFmt(p.w7.daily) + p.unit
  t += "，已达近90天日均 " + predFmt(p.w90.daily) + p.unit
  t += " 的2倍以上，请留意浪费、重复领用或工程量变化。"
  return t
}
func predAnomaliesLine(_ p: Prediction, _ exclude: Bool) -> String {
  var t = "一次性大额领用 \(p.anomalies.count) 笔："
  t += p.anomalies.map { predDateStr($0.0) + " " + predFmt($0.1) + p.unit }.joined(separator: "；")
  t += "。当前" + (exclude ? "已排除" : "已计入") + "消耗速度。"
  return t
}
func predWarnCompareLine(_ p: Prediction) -> String {
  var t = "近7天日均 " + predFmt(p.w7.daily) + p.unit + "（\(p.w7.count)笔）"
  t += " vs 近90天日均 " + predFmt(p.w90.daily) + p.unit + "（\(p.w90.count)笔）"
  return t
}
