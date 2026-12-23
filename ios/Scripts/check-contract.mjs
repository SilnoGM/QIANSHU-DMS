#!/usr/bin/env node
/**
 * 校验 `ios/Contract/` 的固定快照及其 Networking 派生子集是否一致。
 *
 * 只读校验，不修改任何文件；快照未固定时明确失败，避免把当前 WIP 契约当成移动端基线。
 */
import { createHash } from 'node:crypto'
import { readFile } from 'node:fs/promises'
import path from 'node:path'
import process from 'node:process'
import { fileURLToPath } from 'node:url'

import { serializeNetworkingContract } from './networking-contract.mjs'

const scriptsDirectory = path.dirname(fileURLToPath(import.meta.url))
const repositoryRoot = path.resolve(scriptsDirectory, '..', '..')
const snapshotPath = path.join(repositoryRoot, 'ios', 'Contract', 'openapi.json')
const versionPath = path.join(repositoryRoot, 'ios', 'Contract', 'version.txt')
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
const shaPattern = /^[0-9a-f]{64}$/u

function fail(message) {
  console.error(message)
  process.exit(1)
}

async function readOptional(filePath, label) {
  try {
    return await readFile(filePath, 'utf8')
  }
  catch (error) {
    if (error?.code === 'ENOENT') {
      fail(`${label} 不存在；移动鉴权评审通过后先运行 sync-contract.mjs 固定契约`)
    }
    throw error
  }
}

const snapshot = await readOptional(snapshotPath, 'ios/Contract/openapi.json')
const versionText = await readOptional(versionPath, 'ios/Contract/version.txt')

const entries = new Map(
  versionText
    .split(/\r?\n/u)
    .map(line => line.trim())
    .filter(Boolean)
    .map((line) => {
      const separator = line.indexOf('=')
      return separator < 0 ? [line, ''] : [line.slice(0, separator), line.slice(separator + 1)]
    }),
)

const serverTag = entries.get('serverTag')
const expectedSha = entries.get('sha256')
if (typeof serverTag !== 'string' || !tagPattern.test(serverTag)) {
  fail('version.txt 的 serverTag 非法，应为 vX.Y.Z')
}
if (typeof expectedSha !== 'string' || !shaPattern.test(expectedSha)) {
  fail('version.txt 的 sha256 非法，应为 64 位小写十六进制')
}

const actualSha = createHash('sha256').update(snapshot, 'utf8').digest('hex')
if (actualSha !== expectedSha) {
  fail(`OpenAPI 快照 sha256 不一致：expected ${expectedSha}, actual ${actualSha}`)
}

let document
try {
  document = JSON.parse(snapshot)
}
catch (error) {
  const detail = error instanceof Error ? error.message : String(error)
  fail(`OpenAPI 快照不是合法 JSON：${detail}`)
}

if (document?.info?.version !== serverTag.slice(1)) {
  fail(`OpenAPI info.version (${String(document?.info?.version)}) 与 serverTag (${serverTag}) 不一致`)
}

let networkingSnapshot
try {
  networkingSnapshot = await readFile(networkingSnapshotPath, 'utf8')
}
catch {
  fail('Networking 生成契约不存在；先运行 sync-contract.mjs')
}
let expectedNetworkingSnapshot
try {
  expectedNetworkingSnapshot = serializeNetworkingContract(document)
}
catch (error) {
  fail(`无法派生 Networking 契约：${error instanceof Error ? error.message : String(error)}`)
}
if (networkingSnapshot !== expectedNetworkingSnapshot) {
  fail('Networking 生成契约与 iOS 固定快照不一致；重新运行 sync-contract.mjs')
}

let sharedConfiguration
try {
  sharedConfiguration = await readFile(sharedConfigurationPath, 'utf8')
}
catch {
  fail('ios/Config/Shared.xcconfig 不存在')
}
const configuredContractVersion = /^CONTRACT_VERSION = (.+)$/mu.exec(sharedConfiguration)?.[1]?.trim()
if (configuredContractVersion !== serverTag.slice(1)) {
  fail(`Shared.xcconfig CONTRACT_VERSION (${String(configuredContractVersion)}) 与 serverTag (${serverTag}) 不一致`)
}

console.log(`iOS 契约校验通过：${serverTag} (${actualSha.slice(0, 12)}…)`)
