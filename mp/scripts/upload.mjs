import { stat } from 'node:fs/promises'
import path from 'node:path'
import { fileURLToPath } from 'node:url'

import ci from 'miniprogram-ci'

const projectRoot = path.resolve(
  path.dirname(fileURLToPath(import.meta.url)),
  '..',
)
const appId = (process.env.MP_APP_ID ?? 'wxc777a586ba953fbb').trim()
const version = (process.env.MP_UPLOAD_VERSION ?? '').trim()
const summary = (process.env.MP_UPLOAD_SUMMARY ?? '').trim()
const descOverride = (process.env.MP_UPLOAD_DESC ?? '').trim()
const privateKeyPath = (process.env.MP_UPLOAD_PRIVATE_KEY_PATH ?? '').trim()
const robot = Number(process.env.MP_ROBOT ?? '1')
const shortSha = (process.env.GITHUB_SHA ?? '').trim().slice(0, 7)

function fail(message) {
  console.error(`[mp-upload] ${message}`)
  process.exit(1)
}

if (!/^\d+\.\d+\.\d+$/u.test(version)) {
  fail('MP_UPLOAD_VERSION 必须是 X.Y.Z')
}
if (privateKeyPath.length === 0) {
  fail('MP_UPLOAD_PRIVATE_KEY_PATH 未设置')
}
if (!Number.isInteger(robot) || robot < 1 || robot > 30) {
  fail('MP_ROBOT 必须是 1 到 30 的整数')
}

await requireRegularFile(
  privateKeyPath,
  '上传密钥文件不存在',
)
await requireRegularFile(
  path.join(projectRoot, 'release-notes', `${version}.md`),
  `缺少 release-notes/${version}.md`,
)

const desc = descOverride.length > 0
  ? descOverride
  : [version, summary, shortSha].filter(Boolean).join(' | ')

const project = new ci.Project({
  appid: appId,
  type: 'miniProgram',
  projectPath: projectRoot,
  privateKeyPath,
  ignores: [
    'node_modules/**/*',
    'scripts/**/*',
    'release-notes/**/*',
    'pnpm-lock.yaml',
    'pnpm-workspace.yaml',
    'README.md',
    'tsconfig.json',
  ],
})

console.log(`[mp-upload] packing npm for ${appId}`)
// 与 project.config.json 的 packNpmRelationList 保持一致：package.json 在项目根，
// 产物必须落在 miniprogramRoot（src/）之下。
const packResult = await ci.packNpmManually({
  packageJsonPath: path.join(projectRoot, 'package.json'),
  miniprogramNpmDistDir: path.join(projectRoot, 'src/'),
  ignores: [],
})
console.log(
  `[mp-upload] npm packed: ${packResult.miniProgramPackNum} miniprogram, ${packResult.otherNpmPackNum} other`,
)
if (Array.isArray(packResult.warnList) && packResult.warnList.length > 0) {
  console.warn(`[mp-upload] npm warnings: ${packResult.warnList.length}`)
}

console.log(`[mp-upload] uploading ${version} | ${desc}`)
await ci.upload({
  project,
  version,
  desc,
  robot,
  setting: {
    es6: true,
    minify: true,
  },
  onProgressUpdate: (task) => {
    if (task && typeof task === 'object' && 'message' in task) {
      const message = String(task.message)
      if (message.length > 0) {
        console.log(`[mp-upload] ${message}`)
      }
    }
  },
})

console.log(`[mp-upload] uploaded ${version}`)

async function requireRegularFile(filePath, label) {
  try {
    const info = await stat(filePath)
    if (!info.isFile()) {
      fail(`${label}（不是文件）`)
    }
  }
  catch {
    fail(label)
  }
}
