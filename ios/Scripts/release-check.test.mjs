/**
 * release-check 发版校验脚本测试：覆盖 Beta/正式/0.x 渠道选择、版本号与文案小节约束。
 *
 * 使用临时夹具目录隔离工作区；不创建或移动真实 Git Tag。
 */
import assert from 'node:assert/strict'
import { spawnSync } from 'node:child_process'
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import path from 'node:path'
import test from 'node:test'
import { fileURLToPath } from 'node:url'

const scriptPath = path.resolve(path.dirname(fileURLToPath(import.meta.url)), 'release-check.mjs')

/**
 * 在临时目录写入 Shared.xcconfig 与对应发布文案，并执行校验脚本。
 */
function runCheck(tag, {
  marketingVersion = '1.0.0',
  buildNumber = '5',
  notes = defaultNotes(tag, buildNumber),
} = {}) {
  const root = mkdtempSync(path.join(tmpdir(), 'release-check-'))
  try {
    mkdirSync(path.join(root, 'ios', 'Config'), { recursive: true })
    mkdirSync(path.join(root, 'ios', 'release-notes'), { recursive: true })
    writeFileSync(
      path.join(root, 'ios', 'Config', 'Shared.xcconfig'),
      `MARKETING_VERSION = ${marketingVersion}\nCURRENT_PROJECT_VERSION = ${buildNumber}\n`,
      'utf8',
    )
    writeFileSync(
      path.join(root, 'ios', 'release-notes', `${tag}.md`),
      notes,
      'utf8',
    )
    const result = spawnSync(process.execPath, [scriptPath, '--tag', tag, '--root', root], {
      encoding: 'utf8',
    })
    return { status: result.status, stdout: result.stdout, stderr: result.stderr }
  }
  finally {
    rmSync(root, { recursive: true, force: true })
  }
}

function defaultNotes(tag, buildNumber, { includeAppStore = false } = {}) {
  const sections = [
    `# ${tag}`,
    '',
    `- 构建号：${buildNumber}`,
    '',
    '## 测试说明（TestFlight）',
    '',
    '内测测试说明。',
  ]
  if (includeAppStore) {
    sections.push('', '## App Store 更新说明', '', '正式版更新说明。')
  }
  return `${sections.join('\n')}\n`
}

test('Beta Tag 使用 Staging 且只要求 TestFlight 小节', () => {
  const result = runCheck('ios-v1.0.0-Beta', {
    marketingVersion: '1.0.0',
    buildNumber: '5',
  })
  assert.equal(result.status, 0, result.stderr)
  assert.match(result.stdout, /configuration=Staging/u)
  assert.match(result.stdout, /marketing_version=1\.0\.0/u)
})

test('Beta 修正版 MARKETING_VERSION 跟随 Tag 基础版本', () => {
  const result = runCheck('ios-v1.0.1-Beta', {
    marketingVersion: '1.0.1',
    buildNumber: '6',
  })
  assert.equal(result.status, 0, result.stderr)
  assert.match(result.stdout, /configuration=Staging/u)
  assert.match(result.stdout, /marketing_version=1\.0\.1/u)
})

test('正式 ios-v1.0.0 使用 Release 并要求 App Store 小节', () => {
  const result = runCheck('ios-v1.0.0', {
    marketingVersion: '1.0.0',
    buildNumber: '7',
    notes: defaultNotes('ios-v1.0.0', '7', { includeAppStore: true }),
  })
  assert.equal(result.status, 0, result.stderr)
  assert.match(result.stdout, /configuration=Release/u)
})

test('正式 1.x 缺少 App Store 小节失败', () => {
  const result = runCheck('ios-v1.0.0', {
    marketingVersion: '1.0.0',
    buildNumber: '7',
  })
  assert.notEqual(result.status, 0)
  assert.match(result.stderr, /App Store 更新说明/u)
})

test('Beta 缺少 TestFlight 小节失败', () => {
  const notes = '# ios-v1.0.0-Beta\n\n- 构建号：5\n'
  const result = runCheck('ios-v1.0.0-Beta', { notes })
  assert.notEqual(result.status, 0)
  assert.match(result.stderr, /测试说明（TestFlight）/u)
})

test('Beta 版本号不一致或构建号不一致失败', () => {
  const wrongVersion = runCheck('ios-v1.0.1-Beta', {
    marketingVersion: '1.0.0',
    buildNumber: '6',
  })
  assert.notEqual(wrongVersion.status, 0)
  assert.match(wrongVersion.stderr, /does not match tag/u)

  const wrongBuild = runCheck('ios-v1.0.0-Beta', {
    marketingVersion: '1.0.0',
    buildNumber: '5',
    notes: defaultNotes('ios-v1.0.0-Beta', '4'),
  })
  assert.notEqual(wrongBuild.status, 0)
  assert.match(wrongBuild.stderr, /build number/u)
})

test('0.x 继续使用 Staging 且非法后缀被拒绝', () => {
  const stableZero = runCheck('ios-v0.3.0', {
    marketingVersion: '0.3.0',
    buildNumber: '5',
  })
  assert.equal(stableZero.status, 0, stableZero.stderr)
  assert.match(stableZero.stdout, /configuration=Staging/u)

  for (const tag of ['ios-v1.0.0-beta', 'ios-v1.0.0-Beta.2', 'ios-v1.0.0-beta1']) {
    const invalid = runCheck(tag)
    assert.notEqual(invalid.status, 0, `${tag} should be rejected`)
  }
})
