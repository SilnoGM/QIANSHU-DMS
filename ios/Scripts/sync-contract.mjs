#!/usr/bin/env node
/**
 * 将指定 server Tag 的 OpenAPI 契约固定到 `ios/Contract/`，并派生 Networking 生成子集。
 *
 * 只读取 Git 历史中的 `server/openapi/openapi.json`，不修改 server/web 快照；
 * 快照与版本文件必须与其中一个 iOS PR 一起提交，不能由 CI 自动改写工作区。
 */
import { execFileSync } from 'node:child_process'
import { createHash } from 'node:crypto'
import { mkdir, readFile, writeFile } from 'node:fs/promises'
import path from 'node:path'
import process from 'node:process'
import { fileURLToPath } from 'node:url'

import { serializeNetworkingContract } from './networking-contract.mjs'

const scriptsDirectory = path.dirname(fileURLToPath(import.meta.url))
const repositoryRoot = path.resolve(scriptsDirectory, '..', '..')
const contractDirectory = path.join(repositoryRoot, 'ios', 'Contract')
const snapshotPath = path.join(contractDirectory, 'openapi.json')
const versionPath = path.join(contractDirectory, 'version.txt')
const networkingSnapshotPath = path.join(
  repositoryRoot,
  'ios',
  'Packages',
  'Networking',
  'Sources',
  'Networking',
  'openapi.json',
)
const sharedConfigurationPath = path.join(repositoryRoot, 'ios', 'Config', 'Shared.xcconfig')
const tagPattern = /^v\d+\.\d+\.\d+$/u

function fail(message) {
  console.error(message)
  process.exit(1)
}

function parseTag(argv) {
  if (argv.length !== 2 || argv[0] !== '--from-tag' || !tagPattern.test(argv[1])) {
    fail('Usage: node ios/Scripts/sync-contract.mjs --from-tag vX.Y.Z')
  }
  return argv[1]
}

function readTaggedContract(tag) {
  try {
    return execFileSync(
      'git',
      ['show', `${tag}:server/openapi/openapi.json`],
      { cwd: repositoryRoot, encoding: 'utf8', maxBuffer: 64 * 1024 * 1024 },
    )
  }
  catch (error) {
    const detail = error instanceof Error ? error.message : String(error)
    fail(`无法读取 ${tag} 的 server/openapi/openapi.json：${detail}`)
  }
}

function sha256(value) {
  return createHash('sha256').update(value, 'utf8').digest('hex')
}

const tag = parseTag(process.argv.slice(2))
const contents = readTaggedContract(tag)

let document
try {
  document = JSON.parse(contents)
}
catch (error) {
  const detail = error instanceof Error ? error.message : String(error)
  fail(`${tag} 的 OpenAPI 快照不是合法 JSON：${detail}`)
}

const infoVersion = document?.info?.version
if (infoVersion !== tag.slice(1)) {
  fail(`OpenAPI info.version (${String(infoVersion)}) 与 Tag (${tag}) 不一致`)
}

await mkdir(contractDirectory, { recursive: true })
await writeFile(snapshotPath, contents, 'utf8')
await writeFile(
  versionPath,
  `serverTag=${tag}\nsha256=${sha256(contents)}\n`,
  'utf8',
)
await mkdir(path.dirname(networkingSnapshotPath), { recursive: true })
await writeFile(
  networkingSnapshotPath,
  serializeNetworkingContract(document),
  'utf8',
)
const sharedConfiguration = await readFile(sharedConfigurationPath, 'utf8')
const contractVersionLine = `CONTRACT_VERSION = ${tag.slice(1)}`
const nextSharedConfiguration = /^CONTRACT_VERSION = .*$/mu.test(sharedConfiguration)
  ? sharedConfiguration.replace(/^CONTRACT_VERSION = .*$/mu, contractVersionLine)
  : `${sharedConfiguration.trimEnd()}\n${contractVersionLine}\n`
await writeFile(sharedConfigurationPath, nextSharedConfiguration, 'utf8')

console.log(`iOS 契约已固定到 ${tag}：${path.relative(repositoryRoot, snapshotPath)}`)
console.log(`Networking 生成契约已派生：${path.relative(repositoryRoot, networkingSnapshotPath)}`)
