import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const harmony = path.join(root, 'harmonyos');
const etsRoot = path.join(harmony, 'entry/src/main/ets');
let errors = 0;

function fail(msg) {
  console.error('[check_arkts] ERROR:', msg);
  errors++;
}

function stripJson5(text) {
  return text
    .replace(/\/\*[\s\S]*?\*\//g, '')
    .replace(/^\s*\/\/.*$/gm, '')
    .replace(/,\s*([}\]])/g, '$1')
    .replace(/'([^'\\]*)'/g, '"$1"')
    .replace(/([{,]\s*)([A-Za-z_$][\w$]*)\s*:/g, '$1"$2":');
}

function walk(dir, ext, out = []) {
  for (const name of fs.readdirSync(dir)) {
    const full = path.join(dir, name);
    const st = fs.statSync(full);
    if (st.isDirectory()) walk(full, ext, out);
    else if (name.endsWith(ext)) out.push(full);
  }
  return out;
}

function stripComments(code) {
  return code
    .replace(/\/\*[\s\S]*?\*\//g, '')
    .replace(/\/\/.*$/gm, '');
}

// 1. 校验所有 JSON5 配置可被解析
const json5Files = walk(harmony, '.json5');
for (const file of json5Files) {
  try {
    JSON.parse(stripJson5(fs.readFileSync(file, 'utf8')));
  } catch (e) {
    fail(`${path.relative(root, file)}: ${e.message}`);
  }
}

// 2. 校验 ArkTS 源文件：括号配平、显式类型、禁止 any/var、相对导入、路由一致
const etsFiles = walk(etsRoot, '.ets');
const declaredPages = new Set();
const routerTargets = new Set();
for (const file of etsFiles) {
  const raw = fs.readFileSync(file, 'utf8');
  const code = stripComments(raw);
  const rel = path.relative(root, file);
  const stack = [];
  const pairs = { '}': '{', ')': '(', ']': '[' };
  let inString = false;
  let quote = '';
  let escaped = false;
  for (let i = 0; i < raw.length; i++) {
    const ch = raw[i];
    if (inString) {
      if (escaped) { escaped = false; continue; }
      if (ch === '\\') { escaped = true; continue; }
      if (ch === quote) inString = false;
      continue;
    }
    if (ch === '"' || ch === "'" || ch === '`') { inString = true; quote = ch; continue; }
    if (ch === '/' && raw[i + 1] === '/') { while (i < raw.length && raw[i] !== '\n') i++; continue; }
    if (ch === '/' && raw[i + 1] === '*') { i += 2; while (i < raw.length && !(raw[i] === '*' && raw[i + 1] === '/')) i++; i++; continue; }
    if (ch === '{' || ch === '(' || ch === '[') stack.push(ch);
    else if (pairs[ch]) {
      if (stack.pop() !== pairs[ch]) fail(`${rel}: unbalanced ${ch} at offset ${i}`);
    }
  }
  if (stack.length > 0) fail(`${rel}: ${stack.length} unclosed brackets`);

  if (/\bany\b/.test(code)) fail(`${rel}: forbidden 'any' type`);
  if (/\bvar\s+/.test(code)) fail(`${rel}: forbidden 'var' declaration (use const/let)`);
  for (const m of code.matchAll(/^\s*(?:const|let)\s+([A-Za-z_$][\w$]*)\s*=/gm)) {
    fail(`${rel}: implicit type on '${m[1]}' (ArkTS requires explicit type annotation)`);
  }

  const importRe = /from\s+['"](\.[^'"]+)['"]/g;
  for (const m of code.matchAll(importRe)) {
    const target = path.resolve(path.dirname(file), m[1] + '.ets');
    if (!fs.existsSync(target)) fail(`${rel}: relative import not found: ${m[1]}`);
  }

  const routeRe = /router\.pushUrl\(\{\s*url:\s*['"]([^'"]+)['"]/g;
  for (const m of code.matchAll(routeRe)) routerTargets.add(m[1]);

  if (code.includes('@Entry')) declaredPages.add('pages/' + path.basename(file, '.ets'));
}

const mainPagesPath = path.join(harmony, 'entry/src/main/resources/base/profile/main_pages.json');
const mainPages = new Set(JSON.parse(fs.readFileSync(mainPagesPath, 'utf8')).src);
for (const p of declaredPages) {
  if (!mainPages.has(p)) fail(`main_pages.json missing @Entry page: ${p}`);
}
for (const p of mainPages) {
  if (!fs.existsSync(path.join(etsRoot, p + '.ets'))) {
    fail(`main_pages.json declares missing file: ${p}.ets`);
  }
}
for (const p of routerTargets) {
  if (!fs.existsSync(path.join(etsRoot, p + '.ets'))) {
    fail(`router.pushUrl targets missing page: ${p}`);
  }
}

// 3. 三仓意图集合一致性（Go server / Dart iot-dart / ArkTS）
// 单仓检出时允许通过 KEEPHEALTH_SERVER_DIR 指定服务端源码目录；两者都缺失则跳过跨仓比对。
const siblingModel = path.join(root, '../keepHealth-server/internal/model/model.go');
const envModel = process.env.KEEPHEALTH_SERVER_DIR
  ? path.join(path.resolve(process.env.KEEPHEALTH_SERVER_DIR), 'internal/model/model.go')
  : '';
const serverModel = fs.existsSync(siblingModel) ? siblingModel
  : (envModel && fs.existsSync(envModel) ? envModel : '');
const dartModel = path.join(root, 'iot-dart/lib/models/iot.dart');
const constants = path.join(etsRoot, 'common/Constants.ets');
if (serverModel && fs.existsSync(constants)) {
  const go = fs.readFileSync(serverModel, 'utf8');
  const ets = fs.readFileSync(constants, 'utf8');
  const goIntents = [...go.matchAll(/Intent\w+\s*=\s*"([^"]+)"/g)].map(m => m[1]);
  for (const key of goIntents) {
    if (!ets.includes(`'${key}'`)) fail(`intent '${key}' present in keepHealth-server but missing in ArkTS Constants`);
  }
  if (fs.existsSync(dartModel)) {
    const dart = fs.readFileSync(dartModel, 'utf8');
    for (const key of goIntents) {
      if (!dart.includes(`'${key}'`)) fail(`intent '${key}' present in keepHealth-server but missing in iot-dart`);
    }
  }
} else {
  console.log('[check_arkts] SKIP cross-repo intent check: keepHealth-server source not found');
}

// 4. 协议字段、认证头与关键服务存在性校验
const protocol = fs.readFileSync(path.join(etsRoot, 'model/Protocol.ets'), 'utf8');
const client = fs.readFileSync(path.join(etsRoot, 'service/IotClientService.ets'), 'utf8');
for (const field of ['idempotencyKey', 'severity']) {
  if (!protocol.includes(field)) fail(`Protocol.ets missing '${field}'`);
  if (serverModel && !fs.readFileSync(serverModel, 'utf8').includes(field)) {
    fail(`keepHealth-server model missing '${field}'`);
  }
}
for (const header of ['X-API-Token', 'X-Device-Token', 'Idempotency-Key']) {
  if (!client.includes(header)) fail(`IotClientService missing '${header}' header`);
}
for (const svc of ['OfflineQueue', 'HealthCollectorService', 'FallDetectorService',
  'VoiceInputService', 'TtsService', 'IotCommandParser', 'IotController']) {
  if (!fs.existsSync(path.join(etsRoot, 'service', svc + '.ets'))) {
    fail(`missing required service: ${svc}.ets`);
  }
}

// 5. 适老化与无障碍静态校验（大字体 / 高对比度 / 最小触控高度）
const accessibilityPath = path.join(etsRoot, 'common/Accessibility.ets');
const preferencesPath = path.join(etsRoot, 'common/Preferences.ets');
if (!fs.existsSync(accessibilityPath)) {
  fail('missing common/Accessibility.ets');
} else {
  const acc = fs.readFileSync(accessibilityPath, 'utf8');
  const minHeight = /MIN_TOUCH_HEIGHT\s*:\s*number\s*=\s*(\d+)/.exec(acc);
  if (!minHeight || Number(minHeight[1]) < 48) {
    fail('Accessibility.MIN_TOUCH_HEIGHT must be >= 48vp');
  }
  for (const key of ['largeText', 'highContrast']) {
    if (!acc.includes(key)) fail(`Accessibility.ets missing '${key}' support`);
  }
}
if (!fs.existsSync(preferencesPath)) {
  fail('missing common/Preferences.ets');
} else {
  const prefs = fs.readFileSync(preferencesPath, 'utf8');
  for (const key of ['largeText', 'highContrast']) {
    if (!prefs.includes(key)) fail(`Preferences.ets missing '${key}' setting`);
  }
}
for (const file of etsFiles) {
  const raw = fs.readFileSync(file, 'utf8');
  if (!raw.includes('@Entry')) continue;
  if (!raw.includes("import { Accessibility }")) {
    fail(`${path.relative(root, file)}: @Entry page must use Accessibility for elderly-friendly UI`);
  }
}
const settingsPage = path.join(etsRoot, 'pages/SettingsPage.ets');
if (fs.existsSync(settingsPage)) {
  const settings = fs.readFileSync(settingsPage, 'utf8');
  for (const key of ['largeText', 'highContrast']) {
    if (!settings.includes(key)) fail(`SettingsPage.ets missing '${key}' toggle`);
  }
}

console.log(`[check_arkts] checked ${etsFiles.length} ArkTS files and ${json5Files.length} JSON5 configs`);
if (errors > 0) {
  console.error(`[check_arkts] ${errors} error(s)`);
  process.exit(1);
}
console.log('[check_arkts] OK');
