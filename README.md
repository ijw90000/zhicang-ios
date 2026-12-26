# 智仓管家 iOS 原生版（核心版）

原生 SwiftUI，不套壳。复用现行云端接口（线上 11.93 核对，2026-12-26）：
- 账号中心 https://kg.vi.gs/auth（备用 auth.vi.gs / daming-auth.pages.dev），POST /api/login {u,p=sha256("damingwms::用户名::密码"),d}，x-token 头
- 同步 https://daming-wms-sync.ijw90000.workers.dev，GET /pull、POST /sync，collections=warehouses/materials/records/adjusts/memos/clearedCells/specs
- 库存按台账重演（钳0/调拨封顶/盘点定格/清除标记/工具借出瀑布扣减）

功能：云账号登录、双向合并同步/云端覆盖本地、物资库存查询、入库/出库/调拨/报废/盘点（实盘定格）/工具借出归还、工具未还清单一键归还、药品领用/归还（分类含药品/医药，备注带药品标记）、云端待入库核对确认入库/忽略回执、库存与台账 CSV 导出（操作密码 520，分享面板）、台账查询。
含用户管理（仅管理员：新增/编辑权限7项+可改时间/授权/封禁启用/重置密码/删除520/改管理员密码，走云端 /api/users*）与备忘录（新增/编辑/删除520，memos 同步集合，删除走墓碑 deleted 数组，内嵌图片保留）。与安卓 11.93 功能一致。

## 构建（无 Mac）
GitHub Actions macos-14 云端构建未签名 IPA：.github/workflows/build-ipa.yml，产物 Zhicang-unsigned.ipa。

## SideStore 自签安装（7 天续签）
1. iPhone 装 SideStore（需电脑首次配对一次，或用已装好的 AltStore/SideStore）。
2. 把 Zhicang-unsigned.ipa 传到 iPhone（文件 App）。
3. SideStore 里点 + 选 IPA，用自己的 Apple ID 签名安装（免费账号 7 天有效）。
4. 设置→通用→VPN与设备管理 信任开发者。
5. 续签：7 天内打开 SideStore 点 Refresh（需与配对电脑同一 Wi-Fi 或开 WireGuard VPN），过期重装即可，数据在 App 内保留（勿删 App）。
