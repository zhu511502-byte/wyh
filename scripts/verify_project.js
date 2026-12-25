#!/usr/bin/env node
// 工程自检：不需要 Xcode，可在任意系统运行。
// 用法：node scripts/verify_project.js
'use strict';

const fs = require('fs');
const path = require('path');

const ROOT = path.resolve(__dirname, '..');
let failures = 0;

function check(name, cond, detail) {
  if (cond) {
    console.log(`PASS  ${name}`);
  } else {
    failures++;
    console.log(`FAIL  ${name}${detail ? ' — ' + detail : ''}`);
  }
}

function walk(dir, out = []) {
  for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
    if (entry.name.startsWith('.')) continue;
    const full = path.join(dir, entry.name);
    if (entry.isDirectory()) {
      if (entry.name.endsWith('.xcassets')) out.push(full);
      else walk(full, out);
    } else {
      out.push(full);
    }
  }
  return out;
}

// 1. 工程文件存在且引用全部源码
const pbx = fs.readFileSync(path.join(ROOT, 'MayQuery.xcodeproj/project.pbxproj'), 'utf8');
const swiftFiles = walk(path.join(ROOT, 'MayQuery')).filter((f) => f.endsWith('.swift'));
const cFiles = walk(path.join(ROOT, 'MayQuery')).filter((f) => f.endsWith('.c'));
check('Swift 源文件数量 > 20', swiftFiles.length >= 20, `实际 ${swiftFiles.length}`);
check('C 源文件存在（SM2/SM3）', cFiles.length >= 2, `实际 ${cFiles.length}`);
let missing = [];
for (const file of [...swiftFiles, ...cFiles]) {
  if (!pbx.includes(`/* ${path.basename(file)} in Sources */`)) missing.push(file);
}
check('所有 Swift/C 文件都在 pbxproj 的 Sources 中', missing.length === 0, missing.join(', '));
check('pbxproj 指定 bridging header', pbx.includes('SWIFT_OBJC_BRIDGING_HEADER = "MayQuery/MayQuery-Bridging-Header.h";'));
check('pbxproj 引用 Assets.xcassets', pbx.includes('Assets.xcassets in Resources'));
check('pbxproj 指定 Info.plist', pbx.includes('INFOPLIST_FILE = Config/Info.plist;'));
check('pbxproj 指定 Bundle ID', pbx.includes('PRODUCT_BUNDLE_IDENTIFIER = com.may.studentquery;'));

// 2. ID 完整性（所有被引用的 24 位 ID 都有定义）
const ids = [...new Set([...pbx.matchAll(/\b([0-9A-F]{24})\b/g)].map((m) => m[1]))];
const defs = new Set([...pbx.matchAll(/^\t\t([0-9A-F]{24})\b.*= \{/gm)].map((m) => m[1]));
const undefinedIds = ids.filter((id) => !defs.has(id));
check('pbxproj 无悬空对象 ID', undefinedIds.length === 0, undefinedIds.join(', '));
check('pbxproj 括号配平', (pbx.match(/\{/g) || []).length === (pbx.match(/\}/g) || []).length);

// 3. Scheme 与 target ID 对应
const scheme = fs.readFileSync(path.join(ROOT, 'MayQuery.xcodeproj/xcshareddata/xcschemes/MayQuery.xcscheme'), 'utf8');
const targetId = scheme.match(/BlueprintIdentifier = "([0-9A-F]{24})"/);
check('共享 Scheme 指向 target', !!targetId && pbx.includes(`${targetId[1]} /* MayQuery */ = {\n\t\t\tisa = PBXNativeTarget;`));

// 4. 资源
const iconDir = path.join(ROOT, 'MayQuery/Assets.xcassets/AppIcon.appiconset');
const iconContents = JSON.parse(fs.readFileSync(path.join(iconDir, 'Contents.json'), 'utf8'));
const iconMissing = iconContents.images.map((i) => i.filename).filter((f) => !fs.existsSync(path.join(iconDir, f)));
check('AppIcon 全部 PNG 存在', iconMissing.length === 0, iconMissing.join(', '));

// 5. Info.plist 关键键
const plist = fs.readFileSync(path.join(ROOT, 'Config/Info.plist'), 'utf8');
check('Info.plist 显示名', plist.includes('<string>五月花查询</string>'));
check('Info.plist 注入 MAYDefaultToken', plist.includes('<key>MAYDefaultToken</key>') && plist.includes('$(MAY_DEFAULT_TOKEN)'));
check('Info.plist 版本变量', plist.includes('$(MARKETING_VERSION)') && plist.includes('$(CURRENT_PROJECT_VERSION)'));

// 6. B 方案 UUIDv1 候选算法（对照《B方案-UUIDv1预测审批绕过-详细文档.md》）
const EPOCH = 0x01b21dd213814000n;
function parseUuidV1(uuid) {
  const h = uuid.toLowerCase().replace(/-/g, '');
  const timeLow = BigInt('0x' + h.slice(0, 8));
  const timeMid = BigInt('0x' + h.slice(8, 12));
  const timeHi = BigInt('0x' + h.slice(12, 16)) & 0x0fffn;
  return { ts: (timeHi << 48n) | (timeMid << 32n) | timeLow, node: h.slice(20), clockSeq: h.slice(16, 20), version: h[12], hex: h };
}
function hex(v, w) { return v.toString(16).padStart(w, '0'); }
function formatUuidV1(ts, node, clockSeq) {
  const low = ts & 0xffffffffn;
  const mid = (ts >> 32n) & 0xffffn;
  const hi = (ts >> 48n) & 0x0fffn;
  return `${hex(low, 8)}-${hex(mid, 4)}-1${hex(hi, 3)}-${clockSeq}-${node}`;
}
function bPlanGenerator(pid) {
  const { ts, node, clockSeq, version, hex: h } = parseUuidV1(pid);
  if (version !== '1' || h.length !== 32) return null;
  const delta = ts - EPOCH;
  const ms = delta / 10000n;
  const sub = Number(delta % 10000n);
  const tiers = { A: 191, B: 70 * 191, C: 241 * 256 };
  const total = tiers.A + tiers.B + tiers.C;
  return {
    ms, sub, node, clockSeq, tiers, total,
    at(index) {
      if (index < 0 || index >= total) return null;
      if (index < tiers.A) {
        const dm = 10 + index;
        const n = 46;
        const tick = (sub + n) & 0xff;
        return { tier: 'A', dm, n, tick, taskId: formatUuidV1((ms + BigInt(dm)) * 10000n + EPOCH + BigInt(tick), node, clockSeq), sequence: index + 1 };
      }
      if (index < tiers.A + tiers.B) {
        const j = index - tiers.A;
        const raw = Math.floor(j / 191);
        let n = 20 + raw;
        if (n >= 46) n += 1;
        const dm = 10 + (j % 191);
        const tick = (sub + n) & 0xff;
        return { tier: 'B', dm, n, tick, taskId: formatUuidV1((ms + BigInt(dm)) * 10000n + EPOCH + BigInt(tick), node, clockSeq), sequence: index + 1 };
      }
      const k = index - tiers.A - tiers.B;
      const dm = 10 + Math.floor(k / 256);
      const tick = k % 256;
      return { tier: 'C', dm, n: null, tick, taskId: formatUuidV1((ms + BigInt(dm)) * 10000n + EPOCH + BigInt(tick), node, clockSeq), sequence: index + 1 };
    },
  };
}
const pid = 'ab3c020b-fd55-11f1-985f-0242e8360eea';
const knownHit = 'ab483739-fd55-11f1-985f-0242e8360eea';
const gen = bPlanGenerator(pid);
check('B 方案 UUIDv1 解码：PID 毫秒与 subtick', !!gen && gen.ms === 1797867981208n && gen.sub === 139, gen ? `ms=${gen.ms} sub=${gen.sub}` : 'null');
check('B 方案 PID 自检：format(ts) 还原 processInstanceId', !!gen && formatUuidV1(parseUuidV1(pid).ts, gen.node, gen.clockSeq) === pid);
check('B 方案三层候选数量：A 191 / B 13,370 / C 61,696 / 合计 75,257', !!gen && gen.tiers.A === 191 && gen.tiers.B === 13370 && gen.tiers.C === 61696 && gen.total === 75257, gen ? JSON.stringify(gen.tiers) : 'null');
let hit = null;
if (gen) {
  for (let i = 0; i < gen.total; i++) {
    const c = gen.at(i);
    if (c.taskId === knownHit) { hit = c; break; }
  }
}
check('B 方案复现第一单命中：A 层 dm=80 N=46 subtick=185 第 71 个候选', !!hit && hit.tier === 'A' && hit.dm === 80 && hit.n === 46 && hit.tick === 185 && hit.sequence === 71, JSON.stringify(hit));
check('B 方案 A→B→C 顺序首尾候选', !!gen && gen.at(0).taskId === 'ab3d88d9-fd55-11f1-985f-0242e8360eea' && gen.at(191).tier === 'B' && gen.at(191).n === 20 && gen.at(191).dm === 10 && gen.at(191 + 13370).tier === 'C' && gen.at(gen.total - 1).taskId === 'ab62281f-fd55-11f1-985f-0242e8360eea');
check('拒绝 UUIDv4', bPlanGenerator('550e8400-e29b-41d4-a716-446655440000') === null);

// 7. 字节/列数检查
const exportSrc = fs.readFileSync(path.join(ROOT, 'MayQuery/Services/ExportService.swift'), 'utf8');
check('导出代码使用 UTF-8 BOM', exportSrc.includes('\\u{FEFF}'));
check('学生导出 29 列声明', exportSrc.includes('"导出时间"') && exportSrc.includes('"序号", "姓名", "身份证号", "studentId", "行政班ID", "行政班", "教学班ID", "教学班"'));
check('教职工导出文件名', exportSrc.includes('教职工信息.txt'));
check('学生导出文件名', exportSrc.includes('学生考勤归寝-'));

// 8. 登录 / 账号 / B 方案 / 界面
const apiSrc = fs.readFileSync(path.join(ROOT, 'MayQuery/Services/MayAPI.swift'), 'utf8');
const sm2Src = fs.readFileSync(path.join(ROOT, 'MayQuery/Services/SM2Crypto.swift'), 'utf8');
const storeSrc = fs.readFileSync(path.join(ROOT, 'MayQuery/Services/TokenStore.swift'), 'utf8');
const uuidSrc = fs.readFileSync(path.join(ROOT, 'MayQuery/Services/UUIDv1Candidates.swift'), 'utf8');
const leaveVM = fs.readFileSync(path.join(ROOT, 'MayQuery/ViewModels/LeaveViewModel.swift'), 'utf8');
const leaveDetailSrc = fs.readFileSync(path.join(ROOT, 'MayQuery/Views/LeaveDetailView.swift'), 'utf8');
check('登录接口路径正确', apiSrc.includes('"/auth/may/attendance/login"'));
check('SM2 公钥与规格一致', sm2Src.includes('04298364ec840088475eae92a591e01284d1abefcda348b47eb324bb521bb03b0b2a5bc393f6b71dabb8f15c99a0050818b56b23f31743b93df9cf8948f15ddb54'));
check('账号管理已实现', storeSrc.includes('func saveLogin') && storeSrc.includes('func switchTo') && storeSrc.includes('func remove'));
check('登录页与账号管理页存在', fs.existsSync(path.join(ROOT, 'MayQuery/Views/LoginView.swift')) && fs.existsSync(path.join(ROOT, 'MayQuery/Views/TokenSheet.swift')));

// 8a. B 方案：三层候选、approveDesc 默认「完成审批」、并发 16
check('UUIDv1 生成器含三层常量与并发 16', uuidSrc.includes('static let tierAN = 46') && uuidSrc.includes('static let tierBNRange = 20...90') && uuidSrc.includes('static let tierCDm = 10...250') && uuidSrc.includes('static let concurrency = 16') && uuidSrc.includes('tier: "A"') && uuidSrc.includes('tier: "B"') && uuidSrc.includes('tier: "C"'));
check('approveDesc 默认「完成审批」，已移除 bypass-test', apiSrc.includes('approveDesc: String = "完成审批"') && !apiSrc.includes('bypass-test') && !leaveDetailSrc.includes('bypass-test') && !leaveVM.includes('bypass-test'));
check('探测逻辑按 A→B→C 顺序并传入 approveDesc', leaveVM.includes('generator.candidate(at: index)') && leaveVM.includes('approveDesc: finalDesc') && leaveVM.includes('generator.tierTitle(at: activeIndex)') && leaveVM.includes('probeTier'));
check('请假详情显示审批意见与三层候选', leaveDetailSrc.includes('approveDescText') && leaveDetailSrc.includes('generator.tiers') && leaveDetailSrc.includes('approveDesc: approveDescText') && leaveDetailSrc.includes('probeTier'));
check('旧候选窗口设置已替换为审批意见 + 三层说明', (() => {
  const t = fs.readFileSync(path.join(ROOT, 'MayQuery/Views/LogsSettingsView.swift'), 'utf8');
  const a = fs.readFileSync(path.join(ROOT, 'MayQuery/Services/AppSettings.swift'), 'utf8');
  return t.includes('$settings.approveDesc') && t.includes('A 层') && t.includes('B 层') && t.includes('C 层') && !t.includes('candidateWindowMs') && !a.includes('candidateWindowMs') && a.includes('var approveDesc');
})());

// 8b. 界面：学生页回改液态玻璃卡片；请假表单美化；其余页面原生简洁
const componentsSrc = fs.readFileSync(path.join(ROOT, 'MayQuery/Views/Components.swift'), 'utf8');
const rootSrc = fs.readFileSync(path.join(ROOT, 'MayQuery/Views/RootView.swift'), 'utf8');
const settingsSrc = fs.readFileSync(path.join(ROOT, 'MayQuery/Services/AppSettings.swift'), 'utf8');
const appSrc = fs.readFileSync(path.join(ROOT, 'MayQuery/MayQueryApp.swift'), 'utf8');
const studentSrc = fs.readFileSync(path.join(ROOT, 'MayQuery/Views/StudentQueryView.swift'), 'utf8');
const studentDetailSrc = fs.readFileSync(path.join(ROOT, 'MayQuery/Views/StudentDetailView.swift'), 'utf8');
const employeeSrc = fs.readFileSync(path.join(ROOT, 'MayQuery/Views/EmployeeView.swift'), 'utf8');
const leaveSrc = fs.readFileSync(path.join(ROOT, 'MayQuery/Views/LeaveConsoleView.swift'), 'utf8');
const settingsViewSrc = fs.readFileSync(path.join(ROOT, 'MayQuery/Views/LogsSettingsView.swift'), 'utf8');
const workflowSrc = fs.readFileSync(path.join(ROOT, '.github/workflows/unsigned-ipa.yml'), 'utf8');
check('五 Tab：学生 / 教职工 / 请假 / 数据 / 设置', ['"学生"', '"教职工"', '"请假"', '"数据"', '"设置"'].every((s) => rootSrc.includes(s)) && rootSrc.includes('DataCenterView()'));
check('系统原生 TabView 底栏 + iOS 26/27 收起行为', rootSrc.includes('TabView(selection: $selectedTab)') && rootSrc.includes('.tabBarMinimizeBehavior(.onScrollDown)') && (() => { try { return rootSrc.includes('if #available(iOS 26.0, *)'); } catch (e) { return false; } })());
check('云构建使用 macos-26-intel（Xcode 26.6 / iOS 26 SDK，启用原生液态玻璃底栏）', workflowSrc.includes('runs-on: macos-26-intel'));
const glassComponentsSrc = fs.readFileSync(path.join(ROOT, 'MayQuery/Views/LegacyGlassComponents.swift'), 'utf8');
const studentVMSrc = fs.readFileSync(path.join(ROOT, 'MayQuery/ViewModels/StudentViewModel.swift'), 'utf8');
check('学生页回改液态玻璃背景 + 卡片组件', studentSrc.includes('LiquidGlassBackground()') && studentSrc.includes('StatCard(') && studentSrc.includes('FilterChip(') && studentSrc.includes('PaginationBar(') && studentSrc.includes('StudentRowCard') && studentDetailSrc.includes('LiquidGlassBackground()') && fs.existsSync(path.join(ROOT, 'MayQuery/Views/LiquidGlass.swift')) && fs.existsSync(path.join(ROOT, 'MayQuery/Views/LegacyGlassComponents.swift')));
check('学生页卡片数据改为白底（whiteCard + mayCard = Color.white）', componentsSrc.includes('static let mayCard = Color.white') && glassComponentsSrc.includes('func whiteCard') && glassComponentsSrc.includes('.fill(Color.mayCard)') && studentSrc.includes('.whiteCard(cornerRadius: 18, shadow: false)') && studentSrc.includes('.whiteCard(cornerRadius: 14)') && !studentSrc.includes('.glassSurface') && !glassComponentsSrc.includes('.glassSurface') && glassComponentsSrc.includes('CardView') && glassComponentsSrc.includes('StatCard') && glassComponentsSrc.includes('PaginationBar'));
check('今日汇总为空时回填实时打卡', studentVMSrc.includes('var emptyHint') && studentVMSrc.includes('今日汇总尚未生成') && studentSrc.includes('vm.emptyHint'));
check('教职工/请假页保持 insetGrouped 原生列表', [employeeSrc, leaveSrc].every((s) => s.includes('.listStyle(.insetGrouped)')));
check('预览通用组件齐全', ['struct PreviewRow', 'struct StatusText', 'struct PlaceholderRow', 'struct MetricCell', 'struct PaginationRow'].every((s) => componentsSrc.includes(s)));
check('设置页为 Form + 外观选择', settingsViewSrc.includes('Form {') && settingsViewSrc.includes('$settings.appearance'));
check('外观偏好接入根视图', settingsSrc.includes('enum AppAppearance') && appSrc.includes('.preferredColorScheme(settings.appearance.colorScheme)'));
check('Tab 主色为 indigo', rootSrc.includes('.tint(.indigo)') && appSrc.includes('.tint(.indigo)'));
check('登录页与账号管理采用原生 Form/List', fs.readFileSync(path.join(ROOT, 'MayQuery/Views/LoginView.swift'), 'utf8').includes('Form {') && fs.readFileSync(path.join(ROOT, 'MayQuery/Views/TokenSheet.swift'), 'utf8').includes('.listStyle(.insetGrouped)'));
check('请假表单解析器与美化行组件存在', fs.existsSync(path.join(ROOT, 'MayQuery/Models/LeaveFormModel.swift')) && fs.existsSync(path.join(ROOT, 'MayQuery/Views/LeaveFormView.swift')) && leaveDetailSrc.includes('LeaveFormFieldRow(field: field)') && leaveDetailSrc.includes('LeaveFormParser.fields(from: detail)'));

// 8c. 数据页精简 + 管理后台数据 + 门禁人员类型工具 + 今日实时打卡回填
const modelsPath = path.join(ROOT, 'MayQuery/Models/DataCenterModels.swift');
const adminModelsPath = path.join(ROOT, 'MayQuery/Models/AdminModels.swift');
const adminAPIPath = path.join(ROOT, 'MayQuery/Services/AdminAPI.swift');
const adminVmPath = path.join(ROOT, 'MayQuery/ViewModels/AdminViewModel.swift');
const dataCenterSrc = fs.readFileSync(path.join(ROOT, 'MayQuery/Views/DataCenterView.swift'), 'utf8');
const commuteSrc = fs.readFileSync(path.join(ROOT, 'MayQuery/Views/CommuteRecordView.swift'), 'utf8');
const inspectionSrc = fs.readFileSync(path.join(ROOT, 'MayQuery/Views/InspectionReportViews.swift'), 'utf8');
const dataComponentsSrc = fs.readFileSync(path.join(ROOT, 'MayQuery/Views/DataCenterComponents.swift'), 'utf8');
const adminSrc = fs.readFileSync(adminAPIPath, 'utf8');
const adminModels = fs.readFileSync(adminModelsPath, 'utf8');
const adminVm = fs.readFileSync(adminVmPath, 'utf8');
const adminViewSrc = fs.readFileSync(path.join(ROOT, 'MayQuery/Views/AdminBrowserView.swift'), 'utf8');
const adminLoginSrc = fs.readFileSync(path.join(ROOT, 'MayQuery/Views/AdminLoginView.swift'), 'utf8');
const hikSrc = fs.readFileSync(path.join(ROOT, 'MayQuery/Services/HikVision.swift'), 'utf8');
const hikViewSrc = fs.readFileSync(path.join(ROOT, 'MayQuery/Views/HikAccessView.swift'), 'utf8');

check('数据页文件齐全（已删除冗余元数据页）',
  fs.existsSync(path.join(ROOT, 'MayQuery/Views/CommuteRecordView.swift'))
  && fs.existsSync(path.join(ROOT, 'MayQuery/Views/InspectionReportViews.swift'))
  && fs.existsSync(path.join(ROOT, 'MayQuery/Views/DataCenterComponents.swift'))
  && !fs.existsSync(path.join(ROOT, 'MayQuery/Views/MoreDataView.swift')));

const requiredAPIs = [
  '/may/attendance/app/commuteRecord/myRecordPage',
  '/may/attendance/app/classInspection/getAllSubmit',
  '/may/attendance/app/classInspection/detail',
  '/may/attendance/app/report/getAllCheckReport',
  '/may/attendance/app/report/getCheckReportById'
];
const missingAPIs = requiredAPIs.filter((p) => !apiSrc.includes('"' + p + '"'));
check('WX-09 / WX-10 接口路径保留', missingAPIs.length === 0, missingAPIs.join(', '));
check('数据页只保留打卡 / 巡课 / 检查报告 / 别人操行分 + 后台入口',
  ['"打卡识别记录"', '"巡课记录"', '"检查报告"', '"别人操行分"'].every((t) => dataCenterSrc.includes(t))
  && dataCenterSrc.includes('AdminBrowserView()')
  && dataCenterSrc.includes('HikAccessView()')
  && !dataCenterSrc.includes('流程定义')
  && !dataCenterSrc.includes('公司 / 客户配置')
  && !dataCenterSrc.includes('订阅消息模板')
  && !dataCenterSrc.includes('月度分布'));

check('管理后台登录接口齐全',
  adminSrc.includes('"/auth/b/getPicCaptcha"')
  && adminSrc.includes('"/auth/b/doLogin"')
  && adminSrc.includes('"/auth/b/getLoginUser"'));
check('后台请求头为 token（与小程序 token-MAY_ATTENDANCE 分离）',
  adminSrc.includes('forHTTPHeaderField: "token"')
  && !adminSrc.includes('token-MAY_ATTENDANCE'));
check('后台数据集注册表覆盖主要数据面',
  ['/may/user/student/page', '/may/employee/page', '/may/facedatabaseimage/page',
   '/may/facedevicerecord/page', '/may/dormitoryattendance/page', '/may/daily/attendance/page',
   '/may/studentbehavior/page', '/may/studentbehaviordeduct/page', '/may/studentscore/page',
   '/may/studentAid/page', '/may/teachingRecord/page', '/may/salaryBatch/page',
   '/may/mayClass/page', '/may/campus/page', '/dev/dict/tree'].every((p) => adminModels.includes('"' + p + '"')));
check('后台数据集分组与通用分页模型',
  adminModels.includes('static let groupOrder')
  && adminModels.includes('static let all: [AdminDataset]')
  && adminModels.includes('struct AdminFilterSpec')
  && adminModels.includes('struct AdminColumnSpec')
  && adminVm.includes('final class AdminPagedViewModel')
  && adminSrc.includes('func page(') && adminSrc.includes('func detail('));
check('别人操行分链路：操行分入口 + 加扣分明细',
  dataCenterSrc.includes('AdminRegistry.behaviorScores')
  && adminViewSrc.includes('AdminBehaviorDetailView')
  && adminViewSrc.includes('AdminRegistry.behaviorDeduct')
  && adminModels.includes('"behaviorScores"')
  && adminModels.includes('"behaviorDeduct"'));
check('管理后台登录页（验证码 + SM2）',
  adminLoginSrc.includes('AdminAPI.shared.captcha()')
  && adminLoginSrc.includes('SM2Crypto.encrypt')
  && adminLoginSrc.includes('session.login(')
  && fs.readFileSync(path.join(ROOT, 'MayQuery/Services/AdminSession.swift'), 'utf8').includes('KeychainStore.setPassword'));

check('门禁 ISAPI：Digest 认证与人员查询/修改/事件',
  hikSrc.includes('Insecure.MD5.hash')
  && hikSrc.includes('/ISAPI/System/deviceInfo')
  && hikSrc.includes('/ISAPI/AccessControl/AcsCfg?format=json')
  && hikSrc.includes('/ISAPI/AccessControl/UserInfo/Search?format=json')
  && hikSrc.includes('/ISAPI/AccessControl/UserInfo/Modify?format=json')
  && hikSrc.includes('/ISAPI/AccessControl/AcsEvent?format=json')
  && hikSrc.includes('UserInfoSearchCond')
  && hikSrc.includes('remoteCheckResult')
  && hikSrc.includes('dict.removeValue(forKey: "faceURL")'));
check('门禁改前备份 + 回读校验 + 二次确认',
  hikSrc.includes('enum HikBackup')
  && hikSrc.includes('"original": user.raw')
  && hikSrc.includes('remoteCheckUserTypeList')
  && hikViewSrc.includes('确认修改')
  && hikViewSrc.includes('HikBackup.save')
  && hikViewSrc.includes('回读'));
check('Info.plist 允许 ISAPI 明文 HTTP（NSAllowsArbitraryLoads）',
  plist.includes('NSAppTransportSecurity') && plist.includes('NSAllowsArbitraryLoads'));

check('今日实时打卡回填（服务端汇总生成前）',
  apiSrc.includes('func fetchCommuteBulk')
  && studentVMSrc.includes('func loadTodayPunches')
  && studentVMSrc.includes('enum TodayPunchAggregator') && studentVMSrc.includes('static func aggregate')
  && studentSrc.includes('TodayPunchCard')
  && studentSrc.includes('今日实时打卡')
  && studentSrc.includes('Daily 今日汇总尚未生成'.replace('Daily ', '')));
check('精简无用灰字提示（接口名/说明段落已移除）',
  !commuteSrc.includes('输入教职工姓名或 18 位身份证号')
  && !commuteSrc.includes('接口 commuteRecord')
  && !inspectionSrc.includes('接口 getAllSubmit')
  && !inspectionSrc.includes('接口 report/getAllCheckReport')
  && !dataCenterSrc.includes('footer:'));

console.log('');
if (failures === 0) {
  console.log('✅ 全部工程自检通过');
  process.exit(0);
} else {
  console.log(`❌ ${failures} 项自检失败`);
  process.exit(1);
}
