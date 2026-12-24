import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const harmony = path.join(root, 'harmonyos');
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

// 1. 校验所有 JSON5 配置可被解析
for (const file of walk(harmony, '.json5')) {
  try {
    JSON.parse(stripJson5(fs.readFileSync(file, 'utf8')));
  } catch (e) {
    fail(`${path.relative(root, file)}: ${e.message}`);
  }
}

// 2. 校验 ArkTS 源文件：括号配平、禁止 any、相对导入可解析、页面路由一致
const etsFiles = walk(path.join(harmony, 'entry/src/main/ets'), '.ets');
const declaredPages = new Set();
for (const file of etsFiles) {
  const code = fs.readFileSync(file, 'utf8');
  const rel = path.relative(root, file);
  const stack = [];
  const pairs = { '}': '{', ')': '(', ']': '[' };
  let inString = false;
  let quote = '';
  let escaped = false;
  for (let i = 0; i < code.length; i++) {
    const ch = code[i];
    if (inString) {
      if (escaped) { escaped = false; continue; }
      if (ch === '\\') { escaped = true; continue; }
      if (ch === quote) inString = false;
      continue;
    }
    if (ch === '"' || ch === "'" || ch === '`') { inString = true; quote = ch; continue; }
    if (ch === '/' && code[i + 1] === '/') { while (i < code.length && code[i] !== '\n') i++; continue; }
    if (ch === '/' && code[i + 1] === '*') { i += 2; while (i < code.length && !(code[i] === '*' && code[i + 1] === '/')) i++; i++; continue; }
    if (ch === '{' || ch === '(' || ch === '[') stack.push(ch);
    else if (pairs[ch]) {
      if (stack.pop() !== pairs[ch]) fail(`${rel}: unbalanced ${ch} at offset ${i}`);
    }
  }
  if (stack.length > 0) fail(`${rel}: ${stack.length} unclosed brackets`);

  if (/\bany\b/.test(code.replace(/\/\/.*$/gm, ''))) fail(`${rel}: forbidden 'any' type`);

  const importRe = /from\s+['"](\.[^'"]+)['"]/g;
  for (const m of code.matchAll(importRe)) {
    const target = path.resolve(path.dirname(file), m[1] + '.ets');
    if (!fs.existsSync(target)) fail(`${rel}: relative import not found: ${m[1]}`);
  }

  if (code.includes('@Entry')) declaredPages.add('pages/' + path.basename(file, '.ets'));
}

const mainPagesPath = path.join(harmony, 'entry/src/main/resources/base/profile/main_pages.json');
const mainPages = new Set(JSON.parse(fs.readFileSync(mainPagesPath, 'utf8')).src);
for (const p of declaredPages) {
  if (!mainPages.has(p)) fail(`main_pages.json missing @Entry page: ${p}`);
}
for (const p of mainPages) {
  if (!fs.existsSync(path.join(harmony, 'entry/src/main/ets', p + '.ets'))) {
    fail(`main_pages.json declares missing file: ${p}.ets`);
  }
}

// 3. 校验协议意图与 keepHealth-server 对齐
const serverModel = path.join(root, '../keepHealth-server/internal/model/model.go');
const constants = path.join(harmony, 'entry/src/main/ets/common/Constants.ets');
if (fs.existsSync(serverModel) && fs.existsSync(constants)) {
  const go = fs.readFileSync(serverModel, 'utf8');
  const ets = fs.readFileSync(constants, 'utf8');
  const goIntents = [...go.matchAll(/Intent\w+\s*=\s*"([^"]+)"/g)].map(m => m[1]);
  for (const key of goIntents) {
    if (!ets.includes(`'${key}'`)) fail(`intent '${key}' present in keepHealth-server but missing in ArkTS Constants`);
  }
}

console.log(`[check_arkts] checked ${etsFiles.length} ArkTS files and ${walk(harmony, '.json5').length} JSON5 configs`);
if (errors > 0) {
  console.error(`[check_arkts] ${errors} error(s)`);
  process.exit(1);
}
console.log('[check_arkts] OK');
