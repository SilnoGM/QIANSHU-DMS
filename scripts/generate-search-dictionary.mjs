#!/usr/bin/env node
/**
 * 生成简繁搜索词典（server 与 web 各一份）。
 *
 * 数据来源固定为 opencc-js 发布包内的 OpenCC 词典：
 *   dist/esm-lib/dict/TSCharacters.js  繁 -> 简字符
 *   dist/esm-lib/dict/STCharacters.js  简 -> 繁默认字符
 *   dist/esm-lib/dict/TSPhrases.js     繁 -> 简短语例外
 *
 * 使用方法：
 *   npm pack opencc-js@1.4.2 --pack-destination /tmp
 *   tar -xzf /tmp/opencc-js-1.4.2.tgz -C /tmp
 *   node scripts/generate-search-dictionary.mjs --source /tmp/package
 *
 * 生成物已提交到仓库，运行时零依赖；只有升级 OpenCC 数据时才需要重新执行。
 */
import { createHash } from 'node:crypto'
import { mkdir, readFile, writeFile } from 'node:fs/promises'
import { dirname, join, resolve } from 'node:path'
import { fileURLToPath, pathToFileURL } from 'node:url'

const OPENCC_VERSION = '1.4.2'
const EXPECTED_COUNTS = {
  tsCharacters: 3512,
  stCharacters: 3881,
  tsPhrases: 477,
}

const rootDir = resolve(dirname(fileURLToPath(import.meta.url)), '..')
const sourceDir = resolve(readSourceArgument(process.argv.slice(2)))
const dictionaryDir = join(sourceDir, 'dist/esm-lib/dict')
const serverDataDir = join(rootDir, 'server/src/infrastructure/search/data')
const webDataPath = join(
  rootDir,
  'web/apps/qsmds-arco/src/utils/search-dictionary.generated.ts',
)

const tsCharacters = await readDictionary('TSCharacters.js')
const stCharacters = await readDictionary('STCharacters.js')
const tsPhrases = await readDictionary('TSPhrases.js')

assertDictionary(tsCharacters, 'tsCharacters', true)
assertDictionary(stCharacters, 'stCharacters', true)
assertDictionary(tsPhrases, 'tsPhrases', false)

const sha256 = createHash('sha256')
  .update(tsCharacters)
  .update('\u0000')
  .update(stCharacters)
  .update('\u0000')
  .update(tsPhrases)
  .digest('hex')

await mkdir(serverDataDir, { recursive: true })

await writeFile(
  join(serverDataDir, 'opencc-ts-characters.generated.ts'),
  buildServerFile('TS_CHARACTERS', 'TSCharacters.js', tsCharacters),
)
await writeFile(
  join(serverDataDir, 'opencc-st-characters.generated.ts'),
  buildServerFile('ST_CHARACTERS', 'STCharacters.js', stCharacters),
)
await writeFile(
  join(serverDataDir, 'opencc-ts-phrases.generated.ts'),
  buildServerFile('TS_PHRASES', 'TSPhrases.js', tsPhrases),
)

await writeFile(webDataPath, buildWebFile())

process.stdout.write(
  [
    `opencc-js ${OPENCC_VERSION} 词典已生成`,
    `TSCharacters=${countEntries(tsCharacters)}`,
    `STCharacters=${countEntries(stCharacters)}`,
    `TSPhrases=${countEntries(tsPhrases)}`,
    `sha256=${sha256}`,
    '',
  ].join('\n'),
)

function readSourceArgument(args) {
  const index = args.indexOf('--source')
  if (index === -1 || args[index + 1] === undefined) {
    throw new Error('必须通过 --source 指定已解压的 opencc-js 包目录')
  }
  return args[index + 1]
}

async function readDictionary(fileName) {
  const module = await import(pathToFileURL(join(dictionaryDir, fileName)).href)
  if (typeof module.default !== 'string') {
    throw new TypeError(`${fileName} 没有字符串 default 导出`)
  }
  return module.default
}

function assertDictionary(data, name, requireSingleCharacter) {
  const entries = data.split('|')
  if (entries.length !== EXPECTED_COUNTS[name]) {
    throw new Error(`${name} 条数不符：期望 ${EXPECTED_COUNTS[name]}，实际 ${entries.length}`)
  }
  const keys = new Set()
  for (const entry of entries) {
    const separator = entry.indexOf(' ')
    if (separator <= 0) {
      throw new Error(`${name} 存在非法条目：${entry}`)
    }
    const key = entry.slice(0, separator)
    const value = entry.slice(separator + 1)
    if (keys.has(key)) {
      throw new Error(`${name} 存在重复键：${key}`)
    }
    keys.add(key)
    if (requireSingleCharacter) {
      if (Array.from(key).length !== 1 || Array.from(value).length !== 1) {
        throw new Error(`${name} 必须是单字符映射：${entry}`)
      }
    }
    if (/[\u0000-\u001F\u007F]/u.test(key) || /[\u0000-\u001F\u007F]/u.test(value)) {
      throw new Error(`${name} 含控制字符：${JSON.stringify(entry)}`)
    }
  }
}

function countEntries(data) {
  return data.split('|').length
}

function buildHeader(fileName) {
  return `/**
 * 自动生成，请勿手改。
 * 来源：opencc-js@${OPENCC_VERSION} 的 dist/esm-lib/dict/${fileName}（OpenCC 词典，Apache-2.0）。
 * 再生成：node scripts/generate-search-dictionary.mjs --source <opencc-js 包目录>
 */
`
}

function buildServerFile(constantName, fileName, data) {
  return `${buildHeader(fileName)}
export const ${constantName} = ${JSON.stringify(data)}
`
}

function buildWebFile() {
  return `/**
 * 自动生成，请勿手改。
 * 来源：opencc-js@${OPENCC_VERSION} 的 dist/esm-lib/dict（OpenCC 词典，Apache-2.0）。
 * 再生成：node scripts/generate-search-dictionary.mjs --source <opencc-js 包目录>
 */

export const OPENCC_VERSION = '${OPENCC_VERSION}'
export const OPENCC_DATA_SHA256 = '${sha256}'
export const TS_CHARACTERS = ${JSON.stringify(tsCharacters)}
export const ST_CHARACTERS = ${JSON.stringify(stCharacters)}
export const TS_PHRASES = ${JSON.stringify(tsPhrases)}
`
}
