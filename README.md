# 智仓管家 iOS 原生版

原生 SwiftUI，不套壳。复用现行云端接口（与安卓 v11.95 同云端数据）：
- 账号中心 https://kg.vi.gs/auth（备用 auth.vi.gs / daming-auth.pages.dev），POST /api/login {u,p=sha256("damingwms::用户名::密码"),d,dn,dp}，x-token 头
- 同步 https://daming-wms-sync.ijw90000.workers.dev，GET /pull、POST /sync、POST /push-overwrite，collections=warehouses/materials/records/adjusts/memos/clearedCells/specs
- 库存按台账分规格重演（物资×规格×仓库：钳0/调拨封顶/盘点定格/清除标记/工具借出瀑布扣减/超借记负），与安卓 stock 表、网页 replaySpecCells 同口径

功能：云账号登录（多设备同时在线/登录设备管理/配对码批准）、启动自动同步、双向合并同步/云端覆盖本地/本地覆盖云端、
物资库存查询（分规格库存与低库存预警）、入库/出库/调拨/报废/盘点（选规格+货位）/工具借还（未还清单部分归还）/
药品领用归还与消耗完结账、云端待入库核对确认入库/忽略回执、台账查询（规格库存/剩余/剩余可借/货位）、
导出 CSV/Excel/物资档案（520 操作密码，分享面板）、用户管理、备忘录、云端任务密钥管理、AI 库存预测。
与安卓功能对照见《功能对照清单.md》。

## 版本
- v11.96（build 1196，2027-01-01）：规格库存对齐安卓 v11.95，详见功能对照清单。

## 构建（无 Mac）
GitHub Actions macos 云端构建未签名 IPA：.github/workflows/build-ipa.yml，产物 Zhicang-unsigned.ipa（artifact）。

## SideStore 自签安装（7 天续签）
1. iPhone 装 SideStore（需电脑首次配对一次，或用已装好的 AltStore/SideStore）。
2. 把 Zhicang-unsigned.ipa 传到 iPhone（文件 App）。
3. SideStore 里点 + 选 IPA，用自己的 Apple ID 签名安装（免费账号 7 天有效）。
4. 设置→通用→VPN与设备管理 信任开发者。
5. 续签：7 天内打开 SideStore 点 Refresh（需与配对电脑同一 Wi-Fi 或开 WireGuard VPN），过期重装即可，数据在 App 内保留（勿删 App）。
