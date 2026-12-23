#!/usr/bin/env node
/**
 * 生成 Xcode 工程，并把仓库跟踪的 `ios/Package.resolved` 放回生成工程中。
 *
 * `.xcodeproj` 不入库，但 SwiftPM 依赖解析结果必须固定；`Package.resolved`
 * 放在 `ios/` 根并由本脚本复制到生成工程的 workspace 目录，避免每次解析漂移。
 */
import { execFileSync } from 'node:child_process'
import { copyFileSync, existsSync, mkdirSync } from 'node:fs'
import path from 'node:path'
import process from 'node:process'
import { fileURLToPath } from 'node:url'

const scriptsDirectory = path.dirname(fileURLToPath(import.meta.url))
const iosRoot = path.resolve(scriptsDirectory, '..')
const generatedWorkspaceDirectory = path.join(
  iosRoot,
  'QianshuDMS.xcodeproj',
  'project.xcworkspace',
  'xcshareddata',
  'swiftpm',
)
const sourceResolved = path.join(iosRoot, 'Package.resolved')
const destinationResolved = path.join(generatedWorkspaceDirectory, 'Package.resolved')

try {
  execFileSync('xcodegen', ['generate'], { cwd: iosRoot, stdio: 'inherit' })
  if (existsSync(sourceResolved)) {
    mkdirSync(generatedWorkspaceDirectory, { recursive: true })
    copyFileSync(sourceResolved, destinationResolved)
  }
}
catch (error) {
  console.error(error instanceof Error ? error.message : 'prepare-project failed')
  process.exit(1)
}
