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

// 6. UUIDv1 候选算法（规格书附录 B 实测向量）
const EPOCH = 0x01b21dd213814000n;
function parseUuidV1(uuid) {
  const h = uuid.toLowerCase().replace(/-/g, '');
  const timeLow = BigInt('0x' + h.slice(0, 8));
  const timeMid = BigInt('0x' + h.slice(8, 12));
  const timeHi = BigInt('0x' + h.slice(12, 16)) & 0x0fffn;
  return { ts: (timeHi << 48n) | (timeMid << 32n) | timeLow, node: h.slice(20), clockSeq: h.slice(16, 20), version: h[12] };
}
function hex(v, w) { return v.toString(16).padStart(w, '0'); }
function formatUuidV1(ts, node, clockSeq) {
  const low = ts & 0xffffffffn;
  const mid = (ts >> 32n) & 0xffffn;
  const hi = (ts >> 48n) & 0x0fffn;
  return `${hex(low, 8)}-${hex(mid, 4)}-1${hex(hi, 3)}-${clockSeq}-${node}`;
}
function candidateIter(pid, maxMs) {
  const { ts, node, clockSeq, version } = parseUuidV1(pid);
  if (version !== '1') return null;
  const delta = ts - EPOCH;
  const sub = Number(delta % 10000n);
  const ms0 = delta / 10000n;
  const same = 10000 - sub;
  const total = same + maxMs * 256;
  return {
    total,
    at(index) {
      if (index < same) return formatUuidV1(ts + BigInt(index), node, clockSeq);
      const rest = index - same;
      const dm = Math.floor(rest / 256) + 1;
      const k = rest % 256;
      if (dm > maxMs) return null;
      const base = (ms0 + BigInt(dm)) * 10000n + EPOCH;
      return formatUuidV1(base + BigInt(k), node, clockSeq);
    },
  };
}
const pid = 'ab3c020b-fd55-11f1-985f-0242e8360eea';
const knownHit = 'ab483739-fd55-11f1-985f-0242e8360eea';
const gen = candidateIter(pid, 300);
let hitIndex = -1;
for (let i = 0; i < gen.total; i++) {
  if (gen.at(i) === knownHit) { hitIndex = i; break; }
}
check('UUIDv1 候选可复现规格书命中 taskId（300ms 窗口）', hitIndex >= 0, `hitIndex=${hitIndex}`);
check('UUIDv1 候选总数在 8 万量级', gen.total > 70000 && gen.total < 90000, `total=${gen.total}`);
check('拒绝 UUIDv4', candidateIter('550e8400-e29b-41d4-a716-446655440000', 300) === null);

// 7. 字节/列数检查
const exportSrc = fs.readFileSync(path.join(ROOT, 'MayQuery/Services/ExportService.swift'), 'utf8');
check('导出代码使用 UTF-8 BOM', exportSrc.includes('\\u{FEFF}'));
check('学生导出 29 列声明', exportSrc.includes('"导出时间"') && exportSrc.includes('"序号", "姓名", "身份证号", "studentId", "行政班ID", "行政班", "教学班ID", "教学班"'));
check('教职工导出文件名', exportSrc.includes('教职工信息.txt'));
check('学生导出文件名', exportSrc.includes('学生考勤归寝-'));

// 8. 登录 / 账号 / 原生简洁 UI（对照 MayQueryPreview）
const apiSrc = fs.readFileSync(path.join(ROOT, 'MayQuery/Services/MayAPI.swift'), 'utf8');
const sm2Src = fs.readFileSync(path.join(ROOT, 'MayQuery/Services/SM2Crypto.swift'), 'utf8');
const storeSrc = fs.readFileSync(path.join(ROOT, 'MayQuery/Services/TokenStore.swift'), 'utf8');
check('登录接口路径正确', apiSrc.includes('"/auth/may/attendance/login"'));
check('SM2 公钥与规格一致', sm2Src.includes('04298364ec840088475eae92a591e01284d1abefcda348b47eb324bb521bb03b0b2a5bc393f6b71dabb8f15c99a0050818b56b23f31743b93df9cf8948f15ddb54'));
check('账号管理已实现', storeSrc.includes('func saveLogin') && storeSrc.includes('func switchTo') && storeSrc.includes('func remove'));
check('登录页与账号管理页存在', fs.existsSync(path.join(ROOT, 'MayQuery/Views/LoginView.swift')) && fs.existsSync(path.join(ROOT, 'MayQuery/Views/TokenSheet.swift')));

// 8b. 预览稿风格：insetGrouped List、原生控件、共享组件、外观偏好
const componentsSrc = fs.readFileSync(path.join(ROOT, 'MayQuery/Views/Components.swift'), 'utf8');
const rootSrc = fs.readFileSync(path.join(ROOT, 'MayQuery/Views/RootView.swift'), 'utf8');
const settingsSrc = fs.readFileSync(path.join(ROOT, 'MayQuery/Services/AppSettings.swift'), 'utf8');
const appSrc = fs.readFileSync(path.join(ROOT, 'MayQuery/MayQueryApp.swift'), 'utf8');
const studentSrc = fs.readFileSync(path.join(ROOT, 'MayQuery/Views/StudentQueryView.swift'), 'utf8');
const employeeSrc = fs.readFileSync(path.join(ROOT, 'MayQuery/Views/EmployeeView.swift'), 'utf8');
const leaveSrc = fs.readFileSync(path.join(ROOT, 'MayQuery/Views/LeaveConsoleView.swift'), 'utf8');
const settingsViewSrc = fs.readFileSync(path.join(ROOT, 'MayQuery/Views/LogsSettingsView.swift'), 'utf8');
check('四 Tab：学生 / 教职工 / 请假 / 设置', ['"学生"', '"教职工"', '"请假"', '"设置"'].every((s) => rootSrc.includes(s)));
check('预览通用组件齐全', ['struct PreviewRow', 'struct StatusText', 'struct PlaceholderRow', 'struct MetricCell', 'struct PaginationRow'].every((s) => componentsSrc.includes(s)));
check('主页面均为 insetGrouped 列表', [studentSrc, employeeSrc, leaveSrc].every((s) => s.includes('.listStyle(.insetGrouped)')));
check('设置页为 Form + 外观选择', settingsViewSrc.includes('Form {') && settingsViewSrc.includes('$settings.appearance'));
check('外观偏好接入根视图', settingsSrc.includes('enum AppAppearance') && appSrc.includes('.preferredColorScheme(settings.appearance.colorScheme)'));
check('Tab 主色为 indigo', rootSrc.includes('.tint(.indigo)') && appSrc.includes('.tint(.indigo)'));
check('学生页含日期/班级/状态筛选与考勤概览', studentSrc.includes('DatePicker(selection: $vm.selectedDate') && studentSrc.includes('Picker(selection: $vm.classId)') && studentSrc.includes('Picker(selection: $vm.statusFilter)') && studentSrc.includes('考勤概览'));
check('登录页与账号管理采用原生 Form/List', fs.readFileSync(path.join(ROOT, 'MayQuery/Views/LoginView.swift'), 'utf8').includes('Form {') && fs.readFileSync(path.join(ROOT, 'MayQuery/Views/TokenSheet.swift'), 'utf8').includes('.listStyle(.insetGrouped)'));
check('旧液态玻璃文件已移除', !fs.existsSync(path.join(ROOT, 'MayQuery/Views/LiquidGlass.swift')));

console.log('');
if (failures === 0) {
  console.log('✅ 全部工程自检通过');
  process.exit(0);
} else {
  console.log(`❌ ${failures} 项自检失败`);
  process.exit(1);
}
