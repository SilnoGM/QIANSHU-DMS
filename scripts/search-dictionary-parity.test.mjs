/**
 * 简繁搜索词典跨端一致性校验。
 *
 * server 与 web 各有一份生成数据；两份必须来自同一次 OpenCC 提取，
 * 否则同一关键词在服务端与客户端会得到不同变体。
 */
import assert from 'node:assert/strict'
import { createHash } from 'node:crypto'
import { readFileSync } from 'node:fs'
import { dirname, join } from 'node:path'
// eslint-disable-next-line test/no-import-node-test -- 根目录治理脚本使用 Node.js 内置 runner。
import test from 'node:test'
import { fileURLToPath } from 'node:url'

const rootDir = join(dirname(fileURLToPath(import.meta.url)), '..')
const serverDataDir = join(rootDir, 'server/src/infrastructure/search/data')
const webDataPath = join(rootDir, 'web/apps/qsmds-arco/src/utils/search-dictionary.generated.ts')

function readGeneratedString(filePath, constantName) {
  const source = readFileSync(filePath, 'utf8')
  const pattern = new RegExp(`export const ${constantName} = (".*")\\n?$`, 'mu')
  const match = pattern.exec(source)
  assert.ok(match, `${filePath} 缺少 ${constantName}`)
  return JSON.parse(match[1])
}

function readWebString(source, constantName) {
  const pattern = new RegExp(`export const ${constantName} = (".*")\\n?$`, 'mu')
  const match = pattern.exec(source)
  assert.ok(match, `web 生成文件缺少 ${constantName}`)
  return JSON.parse(match[1])
}

test('server 与 web 使用同一份 OpenCC 词典', () => {
  const serverTsCharacters = readGeneratedString(
    join(serverDataDir, 'opencc-ts-characters.generated.ts'),
    'TS_CHARACTERS',
  )
  const serverStCharacters = readGeneratedString(
    join(serverDataDir, 'opencc-st-characters.generated.ts'),
    'ST_CHARACTERS',
  )
  const serverTsPhrases = readGeneratedString(
    join(serverDataDir, 'opencc-ts-phrases.generated.ts'),
    'TS_PHRASES',
  )

  const webSource = readFileSync(webDataPath, 'utf8')
  const webTsCharacters = readWebString(webSource, 'TS_CHARACTERS')
  const webStCharacters = readWebString(webSource, 'ST_CHARACTERS')
  const webTsPhrases = readWebString(webSource, 'TS_PHRASES')

  assert.equal(webTsCharacters, serverTsCharacters)
  assert.equal(webStCharacters, serverStCharacters)
  assert.equal(webTsPhrases, serverTsPhrases)

  const expectedSha256 = createHash('sha256')
    .update(serverTsCharacters)
    .update('\u0000')
    .update(serverStCharacters)
    .update('\u0000')
    .update(serverTsPhrases)
    .digest('hex')
  const declaredSha256 = /export const OPENCC_DATA_SHA256 = '([0-9a-f]{64})'/u.exec(webSource)?.[1]
  assert.equal(declaredSha256, expectedSha256)

  assert.equal(serverTsCharacters.split('|').length, 3512)
  assert.equal(serverStCharacters.split('|').length, 3881)
  assert.equal(serverTsPhrases.split('|').length, 477)
})
