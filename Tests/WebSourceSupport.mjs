import { readFile } from 'node:fs/promises';
import assert from 'node:assert/strict';

// Wie die Produktionsbündelung: dieselbe Parserquelle in jedem JS-Kontext.
export async function sidSource(name) {
  const statement = "import { inspectSIDFile } from './sid-format.js';\n";
  const source = await readFile(new URL('../' + name, import.meta.url), 'utf8');
  assert.equal(source.split(statement).length, 2);
  const format = (await readFile(new URL('../sid-format.js', import.meta.url), 'utf8')).replace(
    'export function',
    'function'
  );
  return format + '\n' + source.replace(statement, '');
}

const modules = [
  'accessibility',
  'analysis',
  'analysis-ui',
  'app',
  'collection',
  'collection-audit',
  'collection-audit-ui',
  'collection-ui',
  'history',
  'history-ui',
  'listening',
  'listening-ui',
  'localization',
  'personal-storage',
];
const loader = await readFile(new URL('../src/web-modules.js', import.meta.url), 'utf8');
const sources = await Promise.all(
  modules.map((name) => readFile(new URL(`../src/${name}.js`, import.meta.url), 'utf8'))
);

export function webLoaderScript(expose = {}, live = {}) {
  const factories = modules.map(
    (name, index) =>
      `'./${name}.js': (require, exports) => {
${sources[index]}
Object.assign(exports, { ${(expose[name] || []).join(', ')} });
${(live[name] || [])
  .map(
    (key) => `Object.defineProperty(exports, '${key}', { enumerable: true, get: () => ${key} });`
  )
  .join('\n')}
}`
  );
  return `'use strict';
    ${loader}
    webModuleLoader({ ${factories.join(', ')} }, webDependencies);`;
}

export function webModules(requested, dependencies = {}) {
  const require = new Function(
    'webDependencies',
    `return eval(${JSON.stringify(webLoaderScript())});`
  )(dependencies);
  return Object.assign({}, ...requested.map((name) => require(`./${name}.js`)));
}
