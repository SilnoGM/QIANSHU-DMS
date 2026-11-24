import { readFile, stat } from 'node:fs/promises'
import path from 'node:path'
import { fileURLToPath } from 'node:url'

const projectRoot = path.resolve(
  path.dirname(fileURLToPath(import.meta.url)),
  '..',
)
const sourceRoot = path.join(projectRoot, 'src')
const REQUIRED_PAGE_EXTENSIONS = ['.json', '.wxml', '.wxss', '.ts']

let failed = false

function fail(message) {
  failed = true
  console.error(`[mp-check] ${message}`)
}

async function requireFile(filePath, label) {
  try {
    const info = await stat(filePath)
    if (!info.isFile()) {
      fail(`${label} 不是文件`)
    }
  }
  catch {
    fail(`缺少 ${label}`)
  }
}

const appJson = JSON.parse(
  await readFile(path.join(sourceRoot, 'app.json'), 'utf8'),
)
const pages = appJson.pages

if (!Array.isArray(pages) || pages.length === 0) {
  fail('app.json pages 必须是非空数组')
}
else {
  const seen = new Set()
  for (const page of pages) {
    if (typeof page !== 'string' || page.length === 0) {
      fail('pages 中的页面必须是非空字符串')
      continue
    }
    if (page.includes('..') || path.isAbsolute(page)) {
      fail(`页面路径不安全: ${page}`)
      continue
    }
    if (seen.has(page)) {
      fail(`页面重复: ${page}`)
      continue
    }
    seen.add(page)

    for (const extension of REQUIRED_PAGE_EXTENSIONS) {
      await requireFile(
        path.join(sourceRoot, `${page}${extension}`),
        `${page}${extension}`,
      )
    }
  }

  if (!failed) {
    console.log(`[mp-check] ${pages.length} 个页面结构完整`)
  }
}

if (failed) {
  process.exitCode = 1
}
