import { readdir, readFile } from 'node:fs/promises'
import path from 'node:path'
import process from 'node:process'
import { fileURLToPath } from 'node:url'

const projectRoot = path.resolve(
  path.dirname(fileURLToPath(import.meta.url)),
  '..',
)
const sourceRoot = path.join(projectRoot, 'src')
const IGNORED_DIRECTORIES = new Set(['node_modules', 'miniprogram_npm'])
const SCANNED_EXTENSIONS = new Set(['.wxss', '.wxml'])
// tokens.wxss 是数值真相源；custom-tab-bar 挂在页面之外，无法继承 page 变量，
// 其字面值必须与 tokens.wxss 同步，因此单独放行。
const STYLE_LITERAL_ALLOWED_FILES = new Set([
  'styles/tokens.wxss',
  'custom-tab-bar/index.wxss',
])

const COLOR_PATTERN = /#(?:[0-9a-fA-F]{3,8})\b|\brgba?\s*\(/u
const FONT_SIZE_PATTERN = /font-size\s*:\s*[^;{}]*?\d+rpx/u

const violations = []

async function collectFiles(directory) {
  const entries = await readdir(directory, { withFileTypes: true })
  const files = []
  for (const entry of entries) {
    if (entry.isDirectory()) {
      if (!IGNORED_DIRECTORIES.has(entry.name)) {
        files.push(...await collectFiles(path.join(directory, entry.name)))
      }
      continue
    }
    if (entry.isFile() && SCANNED_EXTENSIONS.has(path.extname(entry.name))) {
      files.push(path.join(directory, entry.name))
    }
  }
  return files
}

function relativePath(filePath) {
  return path.relative(sourceRoot, filePath).split(path.sep).join('/')
}

async function inspect(filePath) {
  const relative = relativePath(filePath)
  const content = await readFile(filePath, 'utf8')
  const lines = content.split('\n')

  for (let index = 0; index < lines.length; index += 1) {
    const line = lines[index] ?? ''
    const allowsLiterals = STYLE_LITERAL_ALLOWED_FILES.has(relative)
    if (!allowsLiterals && COLOR_PATTERN.test(line)) {
      violations.push(`${relative}:${index + 1}: 禁止硬编码颜色，请改用 var(--color-*)`)
    }
    if (!allowsLiterals && FONT_SIZE_PATTERN.test(line)) {
      violations.push(`${relative}:${index + 1}: 禁止直接写 font-size <n>rpx，请改用 var(--font-size-*)`)
    }
  }
}

async function main() {
  const files = await collectFiles(sourceRoot)
  for (const file of files) {
    await inspect(file)
  }

  if (violations.length > 0) {
    for (const violation of violations) {
      console.error(`[mp-styles] ${violation}`)
    }
    process.exitCode = 1
    return
  }

  console.log(`[mp-styles] ${files.length} 个 WXSS/WXML 文件样式合规`)
}

main().catch((error) => {
  console.error('[mp-styles] 样式检查失败')
  console.error(error)
  process.exitCode = 1
})
