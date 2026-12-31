#!/usr/bin/env node
/**
 * 校验 iOS 发布 Tag、版本号与发布文案，供 `ios-release.yml` 在上传 TestFlight 前使用。
 *
 * 只读校验，不修改工作区。支持在本地用 `--root` 指向临时夹具验证；
 * CI 传入 `--require-main` 时额外校验 annotated Tag 且提交可从 origin/main 到达。
 */
import { execFileSync } from 'node:child_process'
import { readFile } from 'node:fs/promises'
import path from 'node:path'
import process from 'node:process'
import { fileURLToPath } from 'node:url'

const scriptsDirectory = path.dirname(fileURLToPath(import.meta.url))
const defaultRoot = path.resolve(scriptsDirectory, '..', '..')
// Tag 允许 `-Beta` 内测后缀；正式版不带后缀。大小写敏感，避免 Beta/beta 产生两条发布轨道。
const tagPattern = /^ios-v(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)(-Beta)?$/u
const versionPattern = /^(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)$/u
const buildPattern = /^[1-9]\d*(?:\.\d+)*$/u
const testFlightSection = '## 测试说明（TestFlight）'
const appStoreSection = '## App Store 更新说明'

function fail(message) {
  console.error(`release-check: ${message}`)
  process.exit(1)
}

function parseArgs(argv) {
  let tag
  let root = defaultRoot
  let requireMain = false

  for (let index = 0; index < argv.length; index += 1) {
    const arg = argv[index]
    if (arg === '--tag') {
      tag = argv[index + 1]
      index += 1
    }
    else if (arg === '--root') {
      root = path.resolve(argv[index + 1] ?? '')
      index += 1
    }
    else if (arg === '--require-main') {
      requireMain = true
    }
    else {
      fail(`unknown argument: ${String(arg)}`)
    }
  }

  if (typeof tag !== 'string' || !tagPattern.test(tag)) {
    fail('usage: node ios/Scripts/release-check.mjs --tag ios-vX.Y.Z[-Beta] [--root DIR] [--require-main]')
  }
  return { tag, root, requireMain }
}

/**
 * 从 xcconfig 读取单个配置值；同名键只允许出现一次，避免误用被覆盖的值。
 */
function readXcconfigValue(source, key) {
  const matches = [...source.matchAll(new RegExp(`^\\s*${key}\\s*=\\s*(.*?)\\s*$`, 'gmu'))]
    .map(match => match[1])
    .filter(Boolean)
  if (matches.length !== 1) {
    fail(`${key} must appear exactly once in ios/Config/Shared.xcconfig`)
  }
  return matches[0]
}

function readSectionBody(markdown, heading) {
  const lines = markdown.split(/\r?\n/u)
  const start = lines.findIndex(line => line.trim() === heading)
  if (start < 0) {
    return null
  }
  const body = []
  for (let index = start + 1; index < lines.length; index += 1) {
    if (/^##\s+/u.test(lines[index])) {
      break
    }
    body.push(lines[index])
  }
  return body.join('\n').trim()
}

function git(root, args) {
  return execFileSync('git', args, { cwd: root, encoding: 'utf8' }).trim()
}

function assertTagOnMain(root, tag) {
  let objectType
  try {
    objectType = git(root, ['cat-file', '-t', `refs/tags/${tag}`])
  }
  catch {
    fail(`tag ${tag} not found; push an annotated Tag first`)
  }
  if (objectType !== 'tag') {
    fail(`tag ${tag} must be annotated, got ${objectType}`)
  }

  const commit = git(root, ['rev-parse', `refs/tags/${tag}^{commit}`])
  let mainRef
  for (const candidate of ['origin/main', 'main']) {
    try {
      git(root, ['rev-parse', '--verify', candidate])
      mainRef = candidate
      break
    }
    catch {
      // 继续尝试下一个本地引用名。
    }
  }
  if (mainRef === undefined) {
    fail('origin/main or main ref is unavailable; fetch main before release verification')
  }
  try {
    git(root, ['merge-base', '--is-ancestor', commit, mainRef])
  }
  catch {
    fail(`tag ${tag} commit ${commit} is not reachable from ${mainRef}`)
  }
  return commit
}

const { tag, root, requireMain } = parseArgs(process.argv.slice(2))
const tagMatch = tag.match(tagPattern)
const major = Number(tagMatch[1])
const minor = Number(tagMatch[2])
const patch = Number(tagMatch[3])
// Beta 只是发布渠道后缀，MARKETING_VERSION 仍严格跟随 Tag 去掉 -Beta 后的基础版本。
const isBeta = tagMatch[4] !== undefined
const version = `${major}.${minor}.${patch}`

const xcconfigPath = path.join(root, 'ios', 'Config', 'Shared.xcconfig')
let xcconfig
try {
  xcconfig = await readFile(xcconfigPath, 'utf8')
}
catch (error) {
  fail(`cannot read ${path.relative(root, xcconfigPath)}: ${error instanceof Error ? error.message : String(error)}`)
}

const marketingVersion = readXcconfigValue(xcconfig, 'MARKETING_VERSION')
if (!versionPattern.test(marketingVersion)) {
  fail(`MARKETING_VERSION is not stable SemVer: ${marketingVersion}`)
}
if (marketingVersion !== version) {
  fail(`MARKETING_VERSION ${marketingVersion} does not match tag ${tag}`)
}

const buildNumber = readXcconfigValue(xcconfig, 'CURRENT_PROJECT_VERSION')
if (!buildPattern.test(buildNumber)) {
  fail(`CURRENT_PROJECT_VERSION must be a positive build number: ${buildNumber}`)
}

const notesRelative = path.join('ios', 'release-notes', `${tag}.md`)
const notesPath = path.join(root, notesRelative)
let notes
try {
  notes = await readFile(notesPath, 'utf8')
}
catch (error) {
  fail(`release notes missing: ${notesRelative} (${error instanceof Error ? error.message : String(error)})`)
}
if (notes.trim().length === 0) {
  fail(`release notes are empty: ${notesRelative}`)
}
const escapedTag = tag.replace(/[.*+?^${}()|[\]\\]/gu, '\\$&')
if (!new RegExp(`^# ${escapedTag}\\s*$`, 'mu').test(notes)) {
  fail(`release notes must start with heading "# ${tag}": ${notesRelative}`)
}

// 内测 Beta 与 0.x 只要求 TestFlight 测试说明；正式 1.x+ 才要求 App Store 更新说明。
const requiredSections = isBeta || major < 1 ? [testFlightSection] : [testFlightSection, appStoreSection]
for (const heading of requiredSections) {
  const body = readSectionBody(notes, heading)
  if (body === null) {
    fail(`release notes missing section "${heading}": ${notesRelative}`)
  }
  if (body.length === 0) {
    fail(`release notes section "${heading}" is empty: ${notesRelative}`)
  }
}

const buildLine = notes.match(/^-\s*构建号[：:]\s*(.+?)\s*$/mu)
if (buildLine !== null && buildLine[1].trim() !== buildNumber) {
  fail(`release notes build number (${buildLine[1].trim()}) does not match CURRENT_PROJECT_VERSION (${buildNumber})`)
}

if (requireMain) {
  assertTagOnMain(root, tag)
}

// Beta 与 0.x 使用 Staging / .test 内测轨道；无后缀的 1.x+ 正式版使用 Release / .qsdms。
const configuration = isBeta || major === 0 ? 'Staging' : 'Release'
const summary = [
  `tag=${tag}`,
  `marketing_version=${marketingVersion}`,
  `build_number=${buildNumber}`,
  `configuration=${configuration}`,
  `release_notes=${notesRelative}`,
]

for (const line of summary) {
  console.log(line)
}

if (process.env.GITHUB_OUTPUT) {
  const { appendFile } = await import('node:fs/promises')
  await appendFile(process.env.GITHUB_OUTPUT, `${summary.join('\n')}\n`, 'utf8')
}
