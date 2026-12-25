# 五月花查询台 · iOS 版（可生成 IPA）

依据 `../智慧五月花-漏洞详细报告与软件化开发规格.md`（v1.0）与 `../B方案-UUIDv1预测审批绕过-详细文档.md`（2026-12-22 更新）实现的 iOS 原生应用（SwiftUI），提供 **Xcode 工程 + 一键生成 IPA 脚本 + GitHub Actions 云构建**。

> 2026-12-25 更新：数据页精简为「打卡识别记录 / 巡课记录 / 检查报告 / 别人操行分」四项，冗余的流程定义、公司配置、订阅模板、班级清单、通知招聘、月度分布等页面已删除；新增管理后台（39 个只读数据集 + 别人操行分）与海康门禁人员类型工具（查询 / 修改 userType / 事件核对，改前自动备份）；学生页当天汇总为空时自动用实时打卡按人聚合回填；清理界面上的接口名与长段灰字说明。详见 4.8–4.11。

| 项 | 值 |
|---|---|
| 应用名 | 五月花查询 |
| Bundle ID | `com.may.studentquery` |
| Scheme / Target | `MayQuery` |
| 最低系统 | iOS 16.0 |
| 开发语言 | Swift 5（SwiftUI，无第三方依赖） |
| 后端 API | `https://baian-api.910ge.com` |
| 认证头 | `token-MAY_ATTENDANCE` |
| 租户 | `wyh_jsxy` |
| 版本 | 1.0.0 (1) |

---

## 1. 快速生成 IPA

### 1.1 在有 Mac + Xcode 的环境（已签名 IPA）

```bash
cd 五月花查询-iOS

# 查看 Team ID：Xcode → Settings → Accounts → 选中 Apple ID，右侧 Team 列表
TEAM_ID=XXXXXXXXXX sh scripts/build_ipa.sh

# 常用参数
TEAM_ID=XXXXXXXXXX METHOD=ad-hoc      sh scripts/build_ipa.sh   # 默认，UDID 在描述文件内的设备可装
TEAM_ID=XXXXXXXXXX METHOD=development sh scripts/build_ipa.sh   # 开发设备
TEAM_ID=XXXXXXXXXX METHOD=app-store   sh scripts/build_ipa.sh   # 上传 App Store Connect / TestFlight
TEAM_ID=XXXXXXXXXX METHOD=enterprise  sh scripts/build_ipa.sh   # 企业分发

# 构建期内置 token（写入 Info.plist 的 MAYDefaultToken）
TEAM_ID=XXXXXXXXXX DEFAULT_TOKEN=xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx sh scripts/build_ipa.sh
```

产物：`dist/五月花查询-1.0.0(1)-ad-hoc.ipa`（同时打印 SHA-256）。

脚本流程：
1. `xcodebuild archive`（Release，`generic/platform=iOS`，自动签名，`-allowProvisioningUpdates`）
2. 生成 `ExportOptions.plist` 并 `xcodebuild -exportArchive`
3. 复制 `.ipa` 到 `dist/`，输出版本号与 SHA-256

> Xcode 16+ 会自动把导出方式映射为新名称（`ad-hoc → release-testing`、`development → debugging`、`app-store → app-store-connect`），Xcode 15 及以下沿用旧名称。

### 1.2 没有 Mac：GitHub Actions 云构建未签名 IPA

仓库已带 `.github/workflows/unsigned-ipa.yml`：

1. 把 `五月花查询-iOS/` 推送到 GitHub 仓库（main/master 分支，或手动触发 Actions）。
2. Actions 在 `macos-26-intel` 运行器（Xcode 26.6 + iOS 26.5 SDK）运行 `bash scripts/make_unsigned_ipa.sh`，上传产物 `mayquery-unsigned-ipa`（`dist/五月花查询-1.0.0(1)-unsigned.ipa`）。以 iOS 26+ SDK 构建后，系统 `TabView` 在 iOS 26/27 上自动呈现官方 Liquid Glass 悬浮底栏；旧系统回退为经典底栏。仓库改为公开后曾试用 `xcode-27` 运行器，但该标签排队 6 分钟仍未分配 runner，已取消并回退 `macos-26-intel`。
3. 在 Windows / macOS / Linux 上用 **Sideloadly**、**AltStore**、**爱思助手** 等工具打开该 IPA，登录自己的 Apple ID 完成签名安装。
   - 免费 Apple ID：7 天有效期，最多 3 个 App，需在设备上信任开发者证书（设置 → 通用 → VPN 与设备管理）。
   - 付费开发者账号：1 年有效期；若设备 UDID 未加入描述文件，仍可用 Sideloadly 的“签名 + 安装”流程。
4. 可选：在仓库 Secrets 配置 `MAY_DEFAULT_TOKEN`，构建时自动注入内置 token。

**最近一次云构建（2026-12-25）**：commit `001fdc3` → [run 51701192605](https://github.com/zhu511502-byte/wyh/actions/runs/51701192605) 成功；产物 `dist/五月花查询-1.0.0(1)-unsigned.ipa`，1,593,906 字节，SHA-256 `30f4a74d31bcc3d64c2f05bb235773ce1e33ac6d87383e2a0845f33d4e98e2b8`；`DTSDKName=iphoneos26.5`、`DTXcode=2660`、arm64，Info.plist 已含 `NSAllowsArbitraryLoads`（门禁 ISAPI 明文 HTTP）。

### 1.3 本地生成未签名 IPA

```bash
sh scripts/make_unsigned_ipa.sh
# 产物：dist/五月花查询-1.0.0(1)-unsigned.ipa
```

`Payload/MayQuery.app` 结构标准，任何重签名工具均可识别。

---

## 2. 目录结构

```text
五月花查询-iOS/
├─ MayQuery.xcodeproj/
│  ├─ project.pbxproj                     # 生成好的 Xcode 工程（objectVersion 56）
│  └─ xcshareddata/xcschemes/MayQuery.xcscheme
├─ Config/
│  └─ Info.plist                          # 显示名、版本、MAYDefaultToken、文件共享
├─ MayQuery/
│  ├─ MayQueryApp.swift                   # @main 入口，注入 AppSettings / TokenStore
│  ├─ MayQuery-Bridging-Header.h          # Swift 桥接 C 加密库
│  ├─ Crypto/
│  │  ├─ sm3.h / sm3.c                    # SM3 哈希（国密，纯 C）
│  │  └─ sm2.h / sm2.c                    # SM2 加密（C1C3C2，Jacobian 点运算，纯 C）
│  ├─ Models/
│  │  ├─ JSONValue.swift                  # 通用 JSON 值、扁平化、类型兼容
│  │  ├─ Models.swift                     # 学生/课程/归寝/教职工/请假模型
│  │  ├─ LeaveFormModel.swift             # getFormDetail formList 解析（字段/选项/附件/图标）
│  │  ├─ DataCenterModels.swift           # 打卡记录、巡课/检查报告模型与图片 URL 解析
│  │  ├─ AdminModels.swift                # 管理后台数据集注册表（39 个）、筛选/列定义、枚举中文名
│  │  └─ AccountModels.swift              # LoginUser / LoginResult / SavedAccount
│  ├─ Services/
│  │  ├─ MayConfig.swift                  # 基础地址、白名单、PII 脱敏、日期格式
│  │  ├─ MayAPI.swift                     # URLSession actor：登录、分页并发、缓存、重试、图片、探测
│  │  ├─ SM2Crypto.swift                  # Swift 调用 C 的 SM2 加密封装
│  │  ├─ KeychainStore.swift              # 可选记住密码（Keychain 通用密码项）
│  │  ├─ TokenStore.swift                 # 当前 token + 多账号管理（UserDefaults + Keychain）
│  │  ├─ AppSettings.swift                # 显示完整 PII、审批意见 approveDesc、外观偏好
│  │  ├─ MemoryCache.swift                # 进程内 TTL 缓存（按 token 哈希隔离）
│  │  ├─ AuditLog.swift                   # 脱敏操作日志（Documents/audit_log.json）
│  │  ├─ ExportService.swift              # 29 列学生 TSV、7 列教职工 TSV（UTF-8 BOM）
│  │  ├─ SecureImageLoader.swift          # 图片白名单下载 + 缩略图/全屏查看
│  │  ├─ AdminAPI.swift                   # 管理后台只读接口（验证码登录、分页、详情，token 头）
│  │  ├─ AdminSession.swift               # 后台登录态（Keychain token、账号、记住密码）
│  │  ├─ HikVision.swift                  # 海康 ISAPI：Digest 认证、人员查询/修改回读/事件、改前备份
│  │  └─ UUIDv1Candidates.swift           # B 方案 UUIDv1 三层候选（A 191 / B 13,370 / C 61,696）
│  ├─ ViewModels/
│  │  ├─ StudentViewModel.swift           # 学生查询、筛选、统计、详情缓存、导出、今日实时打卡聚合
│  │  ├─ EmployeeViewModel.swift          # 教职工查询、搜索、分页、导出
│  │  ├─ LeaveViewModel.swift             # 流程列表 + 详情 + 并发 16 三层候选探测
│  │  ├─ AdminViewModel.swift             # 后台通用分页模型（筛选参数、防串页）、详情加载
│  │  └─ DataCenterViewModel.swift        # 打卡/巡课/检查分页列表、通用加载模型（防串页）
│  ├─ Views/
│  │  ├─ RootView.swift                   # 五个 Tab（学生/教职工/请假/数据/设置）+ 系统原生 TabView 底栏（iOS 27 Liquid Glass）
│  │  ├─ StudentQueryView.swift           # 学生页（液态玻璃背景 + 白底卡片）：筛选、统计、学生行卡、今日实时打卡
│  │  ├─ StudentDetailView.swift          # 学生详情（白底卡片）：名片区、统计卡、课程考勤、归寝、照片预览
│  │  ├─ LegacyGlassComponents.swift      # 学生页白底卡片组件：whiteCard / CardView / StatCard / FilterChip / PaginationBar
│  │  ├─ LiquidGlass.swift                # Liquid Glass 背景与 glassSurface / 按钮样式（iOS 26+ 走原生 glassEffect）
│  │  ├─ DataCenterView.swift             # 数据中心入口：打卡 / 巡课 / 检查报告 / 别人操行分 / 管理后台
│  │  ├─ CommuteRecordView.swift          # WX-09 打卡识别记录：日期/类型/姓名或证件号筛选、服务端分页、抓拍照片
│  │  ├─ InspectionReportViews.swift      # WX-10 巡课记录 / 检查报告：列表、详情 Sheet、照片全屏预览
│  │  ├─ AdminBrowserView.swift           # 管理后台数据目录、通用数据集列表/详情、操行分明细
│  │  ├─ AdminLoginView.swift             # 后台登录：图形验证码 + SM2 口令，或手动 token
│  │  ├─ HikAccessView.swift              # 门禁人员类型：设备连接、人员查询、类型修改、事件核对
│  │  ├─ DataCenterComponents.swift       # 数据中心通用组件：白卡、ServerPager、DataPhotoRow、MetadataListView
│  │  ├─ EmployeeView.swift               # 教职工名录、详情、复制、分页、导出（原生 List）
│  │  ├─ LeaveConsoleView.swift           # 分段筛选 + 我发起的流程列表
│  │  ├─ LeaveDetailView.swift            # 流程信息、审批节点、请假表单（美化）、B 方案审批验证与进度
│  │  ├─ LeaveFormView.swift              # 请假表单字段行（紧凑 LabeledContent / 长文本块 / 附件链接）
│  │  ├─ LogsSettingsView.swift           # 外观、账号、健康检查、脱敏开关、审批意见与三层策略、日志
│  │  ├─ LoginView.swift                  # 小程序账号登录（SM2 加密密码，原生 Form）
│  │  ├─ TokenSheet.swift                 # 账号管理 + 手动 Token 弹窗（原生 List）
│  │  └─ Components.swift                 # PreviewRow / StatusText / PlaceholderRow / MetricCell / PaginationRow / CopyValueRow / 分享面板
│  └─ Assets.xcassets/                    # AppIcon（18 个尺寸）与 AccentColor
├─ scripts/
│  ├─ build_ipa.sh                        # 已签名 IPA 一键构建
│  ├─ make_unsigned_ipa.sh                # 未签名 IPA 构建
│  ├─ gen_xcodeproj.js                    # 重新生成 pbxproj + shared scheme
│  ├─ verify_project.js                   # 工程自检（B 方案算法、界面、数据中心等，纯 Node）
│  └─ make_icon.js                        # 重新生成 AppIcon PNG（纯 Node）
├─ .github/workflows/unsigned-ipa.yml     # 云构建未签名 IPA
├─ project.yml                            # XcodeGen 可选配置
└─ README.md
```

新增 Swift 文件后重新生成工程：

```bash
node scripts/gen_xcodeproj.js
# 或者安装 XcodeGen 后：xcodegen generate
```

---

## 3. 功能与规格对照

| 规格 | 实现 |
|---|---|
| FR-01 Token 设置与校验 | 右上角钥匙按钮打开 `TokenSheet`（账号与 Token 管理）；手动 token 输入框、保存到 `UserDefaults("mayToken")`、清除、来源显示；`Settings` 页健康检查用 `student/page size=1` 校验 token |
| FR-01a 登录获取 Token | `LoginView`：账号 + 密码，密码在本地用内置 SM2 公钥加密（C1C3C2，与 sm-crypto `sm2.doEncrypt(...,1)` 输出一致），调用 `POST /auth/may/attendance/login`，成功后自动保存 `data.token` 与 `data.user`（姓名/角色/班级/身份证/手机号等） |
| FR-01b 账号管理 | 多账号保存、切换、重新登录、删除；当前账号高亮；可选「记住密码」存入 Keychain，删除账号同步清理；支持手动 Token 模式；删除当前账号自动切到下一个或清空 |
| FR-02 按日期拉取全校考勤 | `MayAPI.fetchStudents`：`student/page`，`size=200`，并发 6，按 `studentId` 去重，缓存 180s，键含 token 哈希与前缀日期 |
| FR-03 筛选与统计 | 关键词（姓名/身份证/studentId/班级）、班级下拉（`classPageSelector` 缓存 600s）、状态下拉（`dayStatus` facets）；统计卡：筛选人数、正常/迟到/请假/缺卡节次、迟到分钟；本地分页 50 条/页 |
| FR-04 学生详情汇总 | 点击学生行进入 `StudentDetailView`：姓名、脱敏身份证（可切换完整）、行政班/教学班、节次、总学时、统计卡 |
| FR-05 课程考勤明细 | `student/list`（`localDate` + `studentId`）展示课程、节次、状态、迟到分钟、教师、教室、打卡时间、打卡照片缩略图 |
| FR-06 归寝记录 | `dormitory/studentDetail` 展示时间、通道、设备、现场抓拍缩略图 |
| FR-07 图片缩略图/全屏 | 58×58 缩略图；点击打开全屏层，点背景/图片/关闭按钮退出；仅允许 `https://jxfwlvroad1.oss-cn-chengdu.aliyuncs.com`、校验 `Content-Type: image/*`、≤12MB、20s 超时 |
| FR-08 教职工列表与搜索 | `employees/getEmployeesPage` 全量分页（并发 4，去重键 `iid || uid || idCard`，缓存 300s）；7 个字段（序号/姓名/身份证号/手机号/uid/iid/parentId）；本地搜索；每页 50 行；显示总数/筛选后人数/数据时间 |
| FR-08a 教职工详情/复制 | 点击行打开详情 Sheet；默认脱敏身份证/手机号，可切换完整；每个字段右侧按钮复制完整值 |
| FR-08b 教职工导出 | 二次确认后导出 `教职工信息.txt`：UTF-8 BOM、7 列 TSV、按当前筛选结果；通过系统分享面板保存/发送 |
| FR-09 导出 | 学生导出 `学生考勤归寝-YYYY-MM-DD.txt`：29 列 TSV、UTF-8 BOM、带二次确认；第 21–28 列来自已打开过的学生详情缓存（未打开留空） |
| FR-10 流程列表 | `queryInitiatedTaskList`（`current/size=100/descs=startTime/tenantId=wyh_jsxy`），显示流程名、状态、`processInstanceId`、提交时间、`reportStatus`、`result` |
| FR-11 节点与表单 | `formatStartNodeShow` 展示节点名称、状态、说明、审批人姓名/状态/时间/operType、审批意见；`getFormDetail` 由 `LeaveFormParser` 解析 `formList`：label/name/title、type、props.value、props.options（键值映射）、附件（UploadImage/UploadFile）、HTML 清理，隐藏字段（perm=H）与只读空字段跳过；`LeaveFormFieldRow` 用原生紧凑 `LabeledContent` / 长文本块 / 附件链接展示 |
| FR-12 审批验证 | 仅 `status=1` 且二次确认后可执行；按 B 方案由 UUIDv1 解析 node/clockSeq/毫秒/subtick，A 层（dm 10–200, N=46, 191 个）→ B 层（dm 10–200, N 20–90 除 46, 13,370 个）→ C 层（dm 10–250, subtick 0–255, 61,696 个）共 75,257 个候选，并发 16 探测 `completeTask(approveResult=true, approveDesc=审批意见)`（默认「完成审批」，设置页可改），命中即停；进度显示当前层级、已尝试/总数、速率、网络错误数；401 立即停止；连续网络错误 ≥10 暂停 5s；成功/失败后写日志；成功后刷新列表、节点并校验 `status=2 && result=1` |
| FR-13 审计日志 | 每次接口请求记录方法、路径、耗时、业务码/HTTP 状态、脱敏消息；审批验证记录命中/未命中/取消；日志页展示并可清空；不记录 token/PII |
| FR-14 缓存与刷新 | TTL：学生 180s、课程/归寝 60s、班级 600s、教职工 300s、流程 30s；下拉刷新与刷新按钮强制更新；设置页清空内存缓存 |
| FR-15 设置 | 版本、Bundle ID、服务地址、Token 来源、接口检查、清缓存、清日志、导出目录说明 |
| FR-16 数据中心 · 打卡识别记录 | 「数据」Tab → 打卡识别记录：`commuteRecord/myRecordPage`，日期 + 7 种打卡类型 + 姓名 / 18 位身份证号筛选；服务端分页每页 100 条；卡片显示姓名、类型徽标、时间、脱敏证件号、设备/通道与抓拍缩略图（点击全屏）；输入教职工姓名或身份证号即可查教师打卡 |
| FR-17 数据中心 · 巡课与检查报告 | 巡课记录 `classInspection/getAllSubmit`（20 条/页）+ `classInspection/detail?id=`；检查报告 `report/getAllCheckReport`（20 条/页）+ `report/getCheckReportById?id=`；列表 → 详情 Sheet → 照片全屏 |
| FR-18 别人操行分 | 「数据」→「别人操行分」：后台操行分总表 `/may/studentbehavior/page`（按姓名 / 班级筛选，服务端分页），点行进入「本人在当前学期的操行分 + 加扣分明细」`/may/studentbehaviordeduct/page?userId=`（原因、分值、类型、来源、时间、照片） |
| FR-19 管理后台数据 | 「数据」→「后台数据查询」：管理员账号（图形验证码 + SM2）登录后按 6 个分组浏览 39 个数据集（详见 4.10），每页 20–50 条服务端分页，详情接口有的拉 `detail?id=`，全部只读 |
| FR-20 门禁人员类型 | 「数据」→「门禁人员类型」：海康 ISAPI（Digest）连接两台出口门禁，读设备信息 / 远程核验配置 / 人员总数，按姓名或工号查人员，修改 `userType`（改前自动备份完整记录、二次确认、提交后回读校验），并按人员查最近刷卡事件（对比是否出现 `remoteCheckResult`） |
| FR-21 今日实时打卡回填 | 学生页当天汇总为空时，用 `commuteRecord/myRecordPage` 并发拉取当日打卡、按人聚合（姓名、次数、类型分布、首末时间、设备、抓拍），显示「今日实时打卡」并可跳转全部记录（详见 4.9） |

视觉：学生页保留液态玻璃光斑背景，卡片（筛选栏、统计卡、学生行卡、分页条、详情卡片）统一改为**白底**（`whiteCard`：白色圆角 + 细描边 + 轻阴影，卡片内容固定浅色语义，深色模式下同样可读），主色 `#1D4ED8`；数据中心使用白底卡片 + 服务端分页；其余页原生简洁风格主色 `.indigo`；底栏为系统原生 TabView（五 Tab：学生 / 教职工 / 请假 / 数据 / 设置；iOS 27 上为官方 Liquid Glass 悬浮底栏），适配 iPhone / iPad 竖横屏。

---

## 4. 关键实现说明

### 4.1 网络与分页

- 所有请求走 `MayAPI`（Swift `actor`），`URLSessionConfiguration.ephemeral`，连接/请求超时 20s，`Accept: application/json`，`Content-Type: application/json`，认证头 `token-MAY-ATTENDANCE`。
- 分页接口先查第 1 页拿到 `pages`，再按批次并发拉取其余页（学生 6、班级/教职工/流程 4），批次内排序后合并；统一解析 `data.page` / `data.records` / `data.list` / 直接数组等变体。
- 网络错误自动重试 2 次（300ms / 900ms 退避）；业务码 `401` 映射为 `APIError.unauthorized`，页面清空并提示重新设置 token；`404/405/415/500` 透传 `msg`。
- 所有请求日志写入 `AuditLog`（脱敏）。

### 4.2 数据脱敏与保护

- 默认脱敏：身份证保留前 4 后 4，手机号前 3 后 4；`显示完整身份证 / 手机号` 开关同时作用于学生列表、学生详情、教职工列表与详情。
- 导出文件按规格输出完整值（导出前有二次确认提示）。
- 缓存键包含 `SHA-256(token)` 前 8 位十六进制，切换 token 后互不命中。
- 操作日志对 18 位身份证、11 位手机号、`token=...` 形式做正则脱敏。
- 图片加载仅允许 HTTPS + `jxfwlvroad1.oss-cn-chengdu.aliyuncs.com` 白名单，校验 `image/*` 与 12MB 上限，不经过第三方代理，避免 SSRF。

### 4.3 审批候选 taskId 推算（B 方案：Flowable UUIDv1 预测）

依据 `../B方案-UUIDv1预测审批绕过-详细文档.md`，`UUIDv1Candidates.swift` 实现三层枚举：

- 解码 `processInstanceId`：`ts = (time_hi << 48) | (time_mid << 32) | time_low`，`unix_ms = (ts - EPOCH) / 10000`，`subtick S = (ts - EPOCH) % 10000`，`node = hex[20..32]`，`clockSeq = hex[16..20]`；校验版本位为 1；
- 候选 subtick = `(S + N) mod 256`，候选时间戳 = `(M + dm) * 10000 + EPOCH + 候选 subtick`，按 `time_low-time_mid-time_hi` 顺序格式化；
- 三层顺序枚举（与 `fast_approve.js` 一致）：

| 层 | 范围 | 候选数 | 说明 |
|---|---|---:|---|
| A | `dm=10..200`，`N=46`（每毫秒 1 个） | 191 | 预测 subtick，命中概率最高 |
| B | `N=20..90`（除 46）× `dm=10..200` | 13,370 | N 受并发 UUID 影响漂移时兜底 |
| C | `dm=10..250` × subtick `0..255` | 61,696 | 最终全扫兜底 |
| 合计 | | 75,257 | 并发 16（≤20），命中即停 |

- `approveDesc` 默认「完成审批」（原 `bypass-test` 已停用），可在设置页「请假审批验证」自定义；
- 进度面板显示当前层级（A 层 / B 层 / C 层）、已尝试 / 总候选数、速率、网络错误数，命中结果附带层级、`dm`、`N`、请求次数。

**算法验证**（`scripts/verify_project.js` 在 Node 中复算第一单实测样例）：

```text
processInstanceId: ab3c020b-fd55-11f1-985f-0242e8360eea
解码:               ms=1797867981208, subtick=139, node=0242e8360eea, clockSeq=985f
A 层命中:           dm=80, N=46, subtick=(139+46)&0xff=185
命中 taskId:        ab483739-fd55-11f1-985f-0242e8360eea（第 71 个候选）
B 层首候选:         dm=10, N=20, subtick=159 → ab3d88bf-fd55-11f1-985f-0242e8360eea
C 层末候选:         dm=250, subtick=255 → ab62281f-fd55-11f1-985f-0242e8360eea
```

### 4.4 导出格式

学生导出（29 列，制表符分隔，UTF-8 带 BOM）：

```text
序号 姓名 身份证号 studentId 行政班ID 行政班 教学班ID 教学班 考勤日期
应到节次 停课节次 正常节次 迟到节次 迟到总分钟 请假节次 缺勤节次 总学时
日状态码 日状态 节次编号 课程记录数 课程明细 归寝记录数 归寝时间 归寝通道
归寝设备 归寝照片 考勤照片 导出时间
```

教职工导出（7 列，`教职工信息.txt`）：

```text
序号 姓名 身份证号 手机号 uid iid parentId
```

iOS 没有可直接写入的系统 `Download/` 目录：文件生成在应用沙盒 `Documents/导出文件/`（可通过“文件”App → 我的 iPhone → 五月花查询 查看），并在导出后自动弹出系统分享面板（存储到文件、AirDrop、微信等）。

### 4.5 内置 Token

- 页面 Token 设置优先级高于内置 Token；
- 构建时注入：`DEFAULT_TOKEN=xxxx sh scripts/build_ipa.sh` 或 GitHub Actions Secret `MAY_DEFAULT_TOKEN`；
- 写入 `Info.plist` 的 `MAYDefaultToken` 键，源码中通过 `Bundle.main.object(forInfoDictionaryKey:)` 读取；
- 未注入时为空字符串，需在页面首次设置。

### 4.6 账号登录与 SM2 加密

- **登录接口**：`POST /auth/may/attendance/login`，请求体 `{"account":"<账号>","password":"<SM2 密文>"}`（不带 token 头），响应 `data.token` 与 `data.user`。
- **SM2 实现**：`MayQuery/Crypto/sm2.c` + `sm3.c` 为纯 C 实现（不依赖第三方库），通过 `MayQuery-Bridging-Header.h` 暴露给 Swift；`SM2Crypto.encrypt` 使用内置公钥加密 UTF-8 密码，输出十六进制 `C1(x||y) || C3 || C2`（**不带 04 前缀**，与 `sm-crypto` 的 mode=1 完全一致）。
- **算法验证**（本机 clang 编译 C 测试 + Node BigInt 独立参考实现）：
  - SM3(`abc`) = `66c7f0f4…4ba8e0`，SM3(`abcd`×16) = `debe9ff9…0c5732`，符合国标向量；
  - 固定 k 下 C 输出与 JS BigInt 参考实现逐字节一致；
  - 用自选私钥 d 推导公钥，C 加密后由 JS 解密，7/13/0/100 字节消息全部还原（覆盖多块 KDF）；
  - 单次加密约 20–30ms（含进程启动）。
- **账号存储**：账号列表与 token/用户资料保存于 `UserDefaults("mayAccounts" / "mayActiveAccountId" / "mayToken")`；勾选「记住密码」时密码写入 Keychain（service `com.may.studentquery.accounts`，`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`），日志与导出文件不含密码。
- **账号管理入口**：学生页右上角钥匙按钮；设置页「账号管理与登录」。支持切换账号（token 变化后各 Tab 自动重新加载）、重新登录当前账号（预填账号与已保存密码）、删除账号（同步删 Keychain 密码）、手动 Token 模式。

### 4.7 界面：学生液态玻璃背景 + 白底卡片 + 其余原生简洁 + iOS 27 原生液态玻璃底栏

- **学生页（白底卡片版）**：保留 `LiquidGlassBackground` 光斑背景与 `CardView`/`StatCard`/`FilterChip`/`StudentRowCard`/`PaginationBar` 结构；按使用要求，**所有卡片数据区改为白底**——新增 `whiteCard(cornerRadius:shadow:)` 修饰器（`Color.mayCard = Color.white`、`Color.black.opacity(0.06)` 细描边、轻阴影），并强制卡片内容使用浅色语义（`.environment(\.colorScheme, .light)`），保证深色模式外观下白底卡片上的文字依然清晰；筛选栏（日期 + 班级/状态菜单）、6 个统计卡（筛选人数、正常/迟到/请假/缺卡节次、迟到分钟）、学生行卡（序号、姓名、脱敏身份证、班级、节次统计与状态徽标）、分页条及学生详情页的名片区/9 个统计卡/课程考勤卡/归寝卡统一白底。外层的 `LiquidGlassBackground` 光斑背景与 `FilterChip` 仍保持液态玻璃质感。
- **当天列表为空提示**：选中今天且 `rows.isEmpty` 时，页面先显示“今日汇总尚未生成”，随后自动用实时打卡按人聚合填充（4.9）；非今天仍提示点击刷新拉取当日数据。
- **教职工 / 请假 / 设置 / 登录 / 账号管理**：沿用 `MayQueryPreview` 的原生简洁风格——`List` + `.listStyle(.insetGrouped)` / `Form`、大标题、`.searchable`、`.segmented` 筛选、`PreviewRow` + `StatusText`、空态 `PlaceholderRow`、`CopyValueRow`、`.borderedProminent` 主按钮、`.swipeActions` 左滑删除；主色 `.indigo`（AccentColor `#5856D6`），设置页「外观」支持跟随系统 / 浅色 / 深色。
- **请假详情的请假表单（美化）**：`LeaveFormParser` 解析 `getFormDetail.formList`（label/name/title、type、props.value、props.options、附件、HTML 清理、隐藏字段过滤），`LeaveFormFieldRow` 按值长度自动选择：
  - 短值：原生 `LabeledContent` 两列布局（图标 + 字段名 / 右对齐值，可长按选择）；
  - 长文本：字段图标 + 标签 + 多行正文；
  - 附件：`paperclip` 链接（HTTPS 可点击打开）；
  - 无 `formList` 时回退为扁平键值列表；表头显示「共 N 项」。
- **iOS 27 原生官方液态玻璃底栏**：`RootView` 使用系统 `TabView` 标准 tab（五 Tab：`学生 / 教职工 / 请假 / 数据 / 设置`），不绘制自定义底栏背景；GitHub Actions 使用 `macos-26-intel` 运行器（Xcode 26.6 + iOS 26.5 SDK）。以 iOS 26+ SDK 构建后，应用在 iOS 26/27 上由系统自动呈现官方 Liquid Glass 悬浮玻璃底栏，并通过 `tabBarMinimizeBehavior(.onScrollDown)` 支持下滑收起（`#if compiler(>=6.2)` + `if #available(iOS 26.0, *)`，旧系统自动回退经典底栏）。工程部署目标保持 iOS 16.0。仓库改为公开后曾试用 `xcode-27` 标签，但该运行器队列 6 分钟未分配（取消），因此继续使用已验证可用的 `macos-26-intel`；若后续在公开仓库配置了 `xcode-27` larger runner，只需把 `runs-on` 改回 `xcode-27` 即可切换。
- **云构建**：`.github/workflows/unsigned-ipa.yml` 使用 `runs-on: macos-26-intel`（Xcode 26.6 + iOS 26.5 SDK），其余步骤不变。

### 4.8 数据中心（精简为四项）

- **入口**：第五个 Tab「数据」（`DataCenterView`），只保留打卡识别记录、巡课记录、检查报告、别人操行分，另设「管理后台」（4.10）与「门禁人员类型」（4.11）两个工具入口。文档 11.8 / 11.10 的流程定义、公司配置、订阅模板、班级清单、通知招聘、月度分布等页面已删除（`MoreDataView` 不再存在）。
- **打卡识别记录**（`CommuteRecordView`）：`GET /may/attendance/app/commuteRecord/myRecordPage`，`current/size=100/orgCode=WYHJSXY/startTime/endTime`，可选 `type`、`personName` 或 `certNo`；类型映射 `IN` 入校、`OUT` 离校、`ON_CLASS` 上课考勤、`ON_DORMITORY` 寝室考勤、`ON_WORK` 上班考勤、`CANTEEN_DINING` 员工食堂、`STUDENT_CANTEEN_DINING` 学生食堂；服务端分页，抓拍缩略图点击全屏。
- **巡课与检查报告**（`InspectionReportViews`）：巡课 `classInspection/getAllSubmit` + `detail?id=`（课程、班级/节次、教师/巡课人、应到/实到/请假/缺勤/睡觉、出勤率、7 项评分、照片）；检查报告 `report/getAllCheckReport` + `getCheckReportById?id=`（类型、状态、位置、问题、整改意见、责任人、现场与整改照片）。照片支持多 URL（逗号/换行/JSON 数组）解析。
- **别人操行分**：走管理后台接口（4.10），需要管理员登录；入口在数据页，列表按姓名 / 班级筛选，点行看该生学期操行分与加扣分明细。

### 4.9 今日实时打卡回填（解决“上午 0 条、中午才有”）

- **空的原因在服务端生成时机**：学生页请求 `POST /may/attendance/app/student/page`（`startDate=endDate=当天`），返回的是服务端按当天考勤记录生成的「学生当日考勤汇总」；清晨/上午汇总尚未生成时服务端返回 `total=0`。实测（2026-12-22 15:05）：当天 `3593`、前一天 `3610`、未来日期 `0`。
- **客户端回填**：选中今天且汇总为空时，`StudentViewModel.loadTodayPunches` 调用 `MayAPI.fetchCommuteBulk`（`commuteRecord/myRecordPage`，每页 100 条、并发 6、最多 80 页），按 `certNo`（空则姓名）聚合为「今日实时打卡」卡片：姓名、打卡次数、类型分布（Top 3）、首末时间、设备、抓拍缩略图；最多展示最近 30 人，可点「全部记录」进入完整打卡列表。`fetchCommuteBulk` 返回 `truncated` 标记，数据量过大时给出提示。
- 服务端汇总生成后（通常中午前后）下拉刷新，页面自动回到汇总列表；汇总有数据时不再触发回填请求。

### 4.10 管理后台（39 个只读数据集）

- **登录**：`GET /auth/b/getPicCaptcha` 取图形验证码（`validCodeBase64` + `validCodeReqNo`，4 位数字一次有效），密码用 SM2 公钥加密（C1C3C2，复用 `SM2Crypto`），`POST /auth/b/doLogin` 拿 Sa-Token，`GET /auth/b/getLoginUser` 读取姓名/角色。后台 token 存 Keychain（`admin.token`），可选记住密码（`admin.password`），也支持直接粘贴已有 token。请求头是 `token`，与小程序 `token-MAY_ATTENDANCE` 完全分离。
- **数据集注册表**：`AdminRegistry` 用声明式 `AdminDataset`（路径、方法、筛选、列、详情接口）描述 39 个数据集（档案 4 / 门禁与考勤 12 / 学生事务 6 / 教学 2 / 薪资 4 / 基础资料 11），分为档案、门禁与考勤、学生事务、教学、薪资、基础资料 6 组；通用 `AdminDatasetListView` 负责筛选控件（文本 / 下拉 / 日期区间）、服务端分页、行卡片与详情。
- **覆盖范围**：学生档案 4,823（含身份证/家长电话/宿舍/学籍状态）、全校用户 129,022、教职工 455、人脸底库 4,900（含 OSS 证件照）、门禁点位 139 与分组 29、刷脸记录 189 万+、校门进出、宿舍考勤明细/统计、课堂考勤（班级/教师任务）、教师/学生日考勤、通勤班次与日汇总、操行分与扣分明细、成绩、学籍资助、学籍异动、班级巡检、教学日志、教案、技师/公司薪资档案与批次、院系、班主任、组织机构、课程、行政班、教学班、教室、宿舍、校区、数据字典 215 组、系统配置 11 项。
- **只读边界**：只调用 `page / list / detail / group/list / tree / sysBaseList`；不调用 `add / edit / delete / import / enable / disable / resetPwd / export / syncResource / issuePic / salary 计算` 等写接口，也不调用导出接口（需要导出时用本地已分页数据自行处理）。

### 4.11 门禁人员类型工具（海康 ISAPI）

- **协议**：设备使用 HTTP Digest（`WWW-Authenticate: Digest realm/nonce/qop/opaque`），`HikClient` 用 CryptoKit `Insecure.MD5` 计算 `HA1/HA2/response`，401 时取挑战重发一次，nonce 过期再取新挑战；请求/响应走 `?format=json`，`deviceInfo` 仍为 XML（用正则取 model/serial/firmware）。
- **配置**：设备列表存 `UserDefaults("hikDevices")`，默认预置两台出口（大门出口1 9100 / 大门出口2 9101，主机与 `admin` 账号预置），**设备密码只存 Keychain（`hik.<id>`），不写入源码或仓库**；可在「设备参数」里增删改设备。
- **查询**：`POST /ISAPI/AccessControl/UserInfo/Search?format=json`，姓名走 `fuzzySearch`，15 位以上数字/`X` 走 `EmployeeNoList`；展示姓名、工号（身份证号）、`userType`、人脸数、有效期、门权限；`faceURL` 可全屏看人脸照。
- **修改**：`PUT /ISAPI/AccessControl/UserInfo/Modify?format=json`，把搜索到的**完整 UserInfo** 回传（去掉只读 `faceURL`，只改 `userType`），提交前先写备份 `Documents/门禁备份/<设备>_<工号>_<时间戳>.json`（含原记录全量 JSON），提交后按工号精确搜索回读校验类型、人脸数与有效期；界面二次确认「从 A 改为 B」。
- **事件核对**：`POST /ISAPI/AccessControl/AcsEvent?format=json`（`employeeNoString` 过滤、倒序），事件里带 `remoteCheckResult` 说明走了远程核验；改成不在 `remoteCheckUserTypeList` 里的类型后，本地核验事件不再带该字段。
- **注意**：`blackList` 会导致拒绝通行，不要用于本用途；平台重新下发人员信息可能把 `userType` 写回 `normal`，需要时重新修改并回读；只改个人记录、不动 `AcsCfg` 全局配置。
- **ATS**：设备是明文 HTTP，`Config/Info.plist` 开启 `NSAllowsArbitraryLoads`（仅本工具使用），并声明 `NSLocalNetworkUsageDescription`。

---

## 5. 测试清单（对应规格 6.1）

| 用例 | 在 iOS 上如何验证 | 预期 |
|---|---|---|
| TC-01 健康检查 | 设置 → 接口连通性检查 | 显示“接口连通，token 有效” |
| TC-01a 账号登录 | 右上角钥匙 → 登录小程序账号，输入账号密码 | 密码经 SM2 加密后登录成功；显示姓名/角色/班级；token 自动生效，各页自动刷新 |
| TC-01b 账号管理 | 登录第二个账号 → 账号管理里切换、重新登录、删除 | 当前账号高亮；切换后 token 与数据随之变化；删除当前账号自动切到下一个或清空；Keychain 密码同步清除 |
| TC-01c 记住密码 | 勾选记住密码登录 → 退出后重新打开登录页 | 账号与密码自动预填（来自 Keychain）；取消勾选后再次登录会删除已存密码 |
| TC-01d 界面风格 | 浏览学生/教职工/请假/数据/设置/登录/账号管理页，并切换 设置 → 外观 | 学生页为液态玻璃背景 + 白底卡片（筛选栏/统计卡/学生行卡/分页/详情卡），深色外观下卡片仍为白底且文字清晰；其余页为原生 insetGrouped/Form；iOS 27 真机上底栏为系统官方 Liquid Glass 悬浮玻璃底栏且下滑可收起；外观切换立即生效并在重启后保留 |
| TC-02 学生列表 | 学生页选 2026-12-21，刷新 | 共 3,572 条，18 页并发拉取；统计卡：正常/迟到/请假/缺卡节次合计与迟到分钟正确 |
| TC-03 筛选 | 搜索“张”、班级“预科2班”、状态“缺卡” | 列表、人数、统计卡同步变化；翻页重置到第 1 页 |
| TC-04 学生详情 | 点击任一学生 | 名片区、汇总卡、课程考勤、归寝记录加载完成 |
| TC-05 照片查看 | 点击课程/归寝缩略图 | 全屏显示；关闭按钮/点背景关闭；返回后列表位置保持 |
| TC-06 教职工列表 | 切到教职工 Tab | 显示“共 425 名教职工”；本地搜索姓名/身份证/手机号/uid/iid 可命中；每页 50 行 |
| TC-06a 教职工导出 | 导出 → 确认 | 生成 `教职工信息.txt`：UTF-8 BOM、7 列、425 行（导出当前筛选结果），分享面板弹出 |
| TC-06b 刷新与缓存 | 刷新后 5 分钟内重进 | `fetchedAt` 更新；5 分钟内复用缓存，不再发 3 页请求 |
| TC-06c 数据完整性 | 核对列表数量 | 425 行；去重后仍 425；uid 为 19 位数字 |
| TC-07 导出学生 | 筛选后导出并确认 | 29 列 TSV、UTF-8 BOM、行数=筛选人数；已打开详情的行第 21–28 列有值 |
| TC-08 Token 失效 | 填入无效 token | 提示“Token 失效”，列表清空，可重新设置 |
| TC-09 图片白名单 | 修改/构造非白名单图片 URL（可在调试时构造） | 返回“图片地址不在允许的主机列表”，显示加载失败占位 |
| TC-10 请假列表 | 请假 Tab | 显示流程名、状态、时间、processInstanceId |
| TC-11 节点展示 | 选中审批中流程 | 时间线显示节点、审批人姓名/状态、审批意见；请假表单按字段美化展示（短值两列、长文本多行、附件链接），隐藏字段不显示 |
| TC-12 审批验证 | 点击“尝试审批验证”→ 二次确认 | 确认框显示 approveDesc（默认「完成审批」）与三层候选；进度显示当前层级（A/B/C）与 x/75,257；命中 taskId 即停并显示层级/dm/N/请求次数；校验 status=2/result=1；日志新增命中记录；审批意见栏显示「完成审批」 |
| TC-13 审批验证失败态 | 对已结束/已撤回流程，或 processInstanceId 非 UUIDv1 | Button 禁用；代码层同样拦截并提示无需审批验证 / 不是合法 UUIDv1 |
| TC-14 二次确认取消 | 弹窗点取消 | 不发送任何 completeTask 请求 |
| TC-15 缓存刷新 | 刷新按钮 / 下拉刷新 | 重新请求上游，`fetchedAt` 更新 |
| TC-16 今日汇总为空即回填 | 上午打开学生页（当天汇总返回 0 条） | 显示“今日汇总尚未生成”，随后出现“今日实时打卡”按人聚合卡片（次数/类型分布/首末时间/抓拍），可点“全部记录”看完整打卡；中午后下拉刷新回到汇总列表 |
| TC-17 学生页白底卡片 | 学生页与任一学生详情；切换浅色/深色外观 | 筛选栏、统计卡、学生行卡、分页条、详情卡片均为白底；深色模式下卡片保持白底且文字为深色，可读；外层仍见液态玻璃光斑背景 |
| TC-18 WX-09 打卡记录 | 数据 Tab → 打卡识别记录；默认日期查看、切换类型、按姓名/身份证搜索、翻页、点击缩略图 | 总数为当天接口 total（2026-12-22 约 1.3 万+）；每页 100 条，上一页/下一页可用；类型徽标中文正确；输入教师姓名或身份证号可查教师打卡；抓拍缩略图可全屏查看；`url` 为空显示“无抓拍照片” |
| TC-19 WX-10 巡课 / 检查报告 | 数据 Tab → 巡课记录 / 检查报告；翻页、点击查看详情、点击照片 | 巡课列表显示课程/班级/出勤/评分/照片（total≈1764），详情 Sheet 经 `detail?id=` 返回完整字段；检查报告列表显示类型/状态/问题/照片（total≈96），详情 Sheet 经 `getCheckReportById?id=` 返回完整字段；照片全屏可看 |
| TC-20 11.8 补充数据 | 数据 Tab → 流程定义、学期与操行分、操行分规则、报告类型、公司配置、订阅模板、班级清单、通知与招聘、打卡月度分布 | 流程定义 3 分组（学生组 3 流程 + 员工组 9 流程）；操行分规则 52 条；报告类型 4 条；公司配置 61 条；订阅模板 8 条（含剩余次数）；行政班 107 / 教学班 127；班级考勤统计可按名称或教学班查询；通知 2 条（员工通知附件可点）、招聘 1 条；月度分布显示近 5 个月与全时段 total；全部只读，无操行分写入入口 |

非功能：首屏 3,572 条 18 页并发 6（约 10s 内，4G）；缓存命中即时；审批探测 B 方案三层共 75,257 个候选（A 191 / B 13,370 / C 61,696），并发 16，命中即停（A 层命中一般 <1s）；数据中心列表服务端分页（打卡 100/页、巡课与检查报告 20/页），不整表拉取；打卡月度分布仅 6 次 `size=1` 统计请求。

---

## 6. 常见问题

**Q1：`xcodebuild` 报签名/描述文件错误？**
确认 `TEAM_ID` 正确且 Xcode 已登录 Apple ID；Bundle ID `com.may.studentquery` 若已被他人占用，在 `project.pbxproj`/`project.yml`/`scripts/build_ipa.sh` 中改成你自己的唯一 ID（如 `com.yourname.mayquery`），或直接用未签名 IPA + Sideloadly 自签。

**Q2：免费 Apple ID 能装吗？**
能。使用 GitHub Actions / 本地生成的未签名 IPA，用 Sideloadly 登录免费 Apple ID 签名安装，有效期 7 天；设备需在“设置 → 通用 → VPN 与设备管理”信任开发者证书。

**Q3：为什么导出文件没有出现在“下载”里？**
iOS 应用沙盒不允许直接写系统公共目录。文件在“文件”App → 我的 iPhone → 五月花查询 → 导出文件，导出时会自动弹分享面板，可“存储到文件”或 AirDrop。

**Q4：图片不显示？**
仅允许 OSS 白名单 HTTPS 主机；若 OSS 返回非 `image/*` 或 >12MB 会被拒绝。确认 token 有效后重新打开详情；图片缓存可在设置页清空。

**Q5：审批验证一直未命中？**
确认流程 `status=1`；确认 `processInstanceId` 为 UUIDv1（第 13 位为 `1`）；B 方案 A 层覆盖 dm 10–200、N=46，B 层覆盖 N 20–90，C 层全量兜底（共 75,257 个候选）。若仍未命中，说明 N 明显超出 20–90、dm 超过 250，或服务端已改用随机 UUIDv4 / 其它 ID 生成器（属于“已修复”预期）。

**Q6：iOS 版本要求？**
工程部署目标 iOS 16.0；云构建使用 `macos-26-intel` 运行器（Xcode 26.6 + iOS 26.5 SDK）以启用 iOS 26/27 官方 Liquid Glass 底栏与原生 `glassEffect`。仓库已公开，但 `xcode-27` 运行器标签排队 6 分钟未启动（已取消），因此继续用 `macos-26-intel`；若后续该运行器可用，把 `.github/workflows/unsigned-ipa.yml` 的 `runs-on` 改为 `xcode-27` 即可。用旧版 Xcode 打开时，底栏与玻璃效果自动回退为经典样式（代码含 `#if compiler(>=6.2)` 与 `if #available(iOS 26.0, *)` 分支）。

**Q7：Android 上能直接打 IPA 吗？**
IPA 必须由 Xcode 工具链（macOS）编译签名。当前工程已包含 `MayQuery.xcodeproj` 与两套构建脚本、GitHub Actions 工作流；在 Android 上把目录推到 GitHub 触发 Actions 即可拿到未签名 IPA，再用 Sideloadly（Android 无法运行，需 Windows/macOS/Linux）或他人设备签名安装。

---

## 7. 与 Android 版差异

| 项 | Android APK | iOS IPA |
|---|---|---|
| 壳 | WebView + Java JS Bridge | 原生 SwiftUI |
| 导出位置 | `Download/`（MediaStore） | 沙盒 `Documents/导出文件/` + 系统分享面板 |
| 图片代理 | 本地 `/api/image` 或原生 Base64 | 原生白名单下载 + `UIImage` 缓存 |
| Token 存储 | SharedPreferences | UserDefaults |
| 签名 | `may.keystore` | Xcode 自动签名 / Sideloadly 自签 |
| 打包 | aapt + d8 + apksigner | `xcodebuild archive` + `-exportArchive` |

---

**Q8：为什么今天的数据早上一条都没有，中午才有？**
不是 App 本地问题。学生页的 `student/page` 返回的是服务端按当天考勤记录生成的**学生当日考勤汇总**：清晨/上午汇总尚未生成时，服务端对 `startDate=endDate=今天` 返回 `total=0`；中午前后各节次考勤数据生成并汇总后，同一请求即可返回全校数据。App 的日期参数使用本地时区（Asia/Shanghai），缓存 TTL 180 秒且刷新/下拉刷新强制跳过缓存，不会把新数据挡住。客户端已在今日空态自动回填实时打卡（并发拉取当日打卡按人聚合），不再需要等到中午才能看到数据；详见 4.9 节。

**Q9：数据中心的“操行分”能改分吗？**
不能。文档 11.9 / 12 明确操行分修改已搁置，数据中心只接入了 `termScore` / `termDeduct` / `studentBehaviorRule/list` 等只读 GET 接口，没有任何写入入口。

---

*文档依据《智慧五月花-漏洞详细报告与软件化开发规格》v1.0（2026-12-22）与《B方案-UUIDv1预测审批绕过-详细文档》（2026-12-22 更新）实现。*
