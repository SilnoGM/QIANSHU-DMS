import { readFile, stat } from 'node:fs/promises'
import path from 'node:path'
import { fileURLToPath } from 'node:url'

const projectRoot = path.resolve(
  path.dirname(fileURLToPath(import.meta.url)),
  '..',
)
const sourceRoot = path.join(projectRoot, 'src')
const REQUIRED_PAGE_EXTENSIONS = ['.json', '.wxml', '.wxss', '.ts']
const LOGIN_PAGE = 'pages/login/index'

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

  // 登录页是启动入口，不能放进 tabBar；tabBar 页面必须已在 pages 中声明。
  const tabBar = appJson.tabBar
  if (tabBar !== undefined) {
    const tabBarList = tabBar !== null && Array.isArray(tabBar.list)
      ? tabBar.list
      : null
    if (tabBarList === null || tabBarList.length < 2 || tabBarList.length > 5) {
      fail('app.json tabBar.list 必须是 2-5 项的数组')
    }
    else {
      const tabBarPages = new Set()
      for (const item of tabBarList) {
        const pagePath = item !== null && typeof item === 'object'
          ? item.pagePath
          : undefined
        const text = item !== null && typeof item === 'object'
          ? item.text
          : undefined

        if (typeof pagePath !== 'string' || pagePath.length === 0) {
          fail('tabBar 页面必须声明非空 pagePath')
          continue
        }
        if (tabBarPages.has(pagePath)) {
          fail(`tabBar 页面重复: ${pagePath}`)
          continue
        }
        tabBarPages.add(pagePath)

        if (!seen.has(pagePath)) {
          fail(`tabBar 页面未在 pages 声明: ${pagePath}`)
        }
        if (typeof text !== 'string' || text.length === 0) {
          fail(`tabBar 页面缺少 text: ${pagePath}`)
        }
      }

      if (tabBarPages.has(LOGIN_PAGE)) {
        fail('登录页不能作为 tabBar 页面')
      }
    }

    if (tabBar !== null && tabBar.custom === true) {
      for (const extension of REQUIRED_PAGE_EXTENSIONS) {
        await requireFile(
          path.join(sourceRoot, `custom-tab-bar/index${extension}`),
          `custom-tab-bar/index${extension}`,
        )
      }
    }
  }

  if (!failed) {
    console.log(`[mp-check] ${pages.length} 个页面结构完整`)
  }
}

if (failed) {
  process.exitCode = 1
}
