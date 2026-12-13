import 'dotenv/config'

import { spawnSync } from 'node:child_process'
import { dirname, resolve } from 'node:path'
import { fileURLToPath } from 'node:url'

const scriptDirectory = dirname(fileURLToPath(import.meta.url))
const serverRoot = resolve(scriptDirectory, '..')
const SHADOW_DATABASE_NAME_PATTERN =
  /^qianshu_dms_shadow_[a-z0-9][a-z0-9_]{0,43}$/u

/**
 * 已登记的可选搜索索引：deploy/ops/performance-search/10-trgm-indexes.sql。
 * 它们不在 migration 内（CREATE EXTENSION 需要更高权限），因此在漂移检查里按
 * 「表 + 列」作为已知运维差异忽略；其它任何差异仍保持 fail-closed。
 */
const OPTIONAL_OPS_INDEX_COLUMNS = new Map([
  ['purchase_order_parts', new Set(['shipping_mark_text'])],
  ['purchase_orders', new Set(['order_no'])],
  ['sales_orders', new Set(['customer_name', 'customer_phone', 'order_no'])],
])

function parsePostgreSqlTarget(value, label) {
  if (typeof value !== 'string' || value.trim() === '') {
    throw new Error(`${label} is required`)
  }

  let url
  try {
    url = new URL(value)
  }
  catch {
    throw new Error(`${label} must be a valid PostgreSQL URL`)
  }

  if (url.protocol !== 'postgresql:' && url.protocol !== 'postgres:') {
    throw new Error(`${label} must use the PostgreSQL protocol`)
  }

  const databaseName = decodeURIComponent(url.pathname.replace(/^\//u, ''))
  if (databaseName === '' || databaseName.includes('/')) {
    throw new Error(`${label} must identify exactly one database`)
  }

  return {
    databaseName,
    // PostgreSQL 的两个 URL scheme 语义相同，因此比较物理目标时统一归一化。
    identity: [
      url.hostname.toLowerCase(),
      url.port || '5432',
      databaseName,
    ].join(':'),
  }
}

/**
 * Prisma 会重置 shadow database 后重放全部 migration。这里在启动 Prisma 前实施硬边界，
 * 防止配置错误把业务数据库当成 shadow database 清空。错误信息禁止包含连接字符串。
 */
export function validateDriftDatabaseUrls({ databaseUrl, shadowDatabaseUrl }) {
  const target = parsePostgreSqlTarget(databaseUrl, 'DATABASE_URL')
  const shadow = parsePostgreSqlTarget(
    shadowDatabaseUrl,
    'SHADOW_DATABASE_URL',
  )

  if (shadow.identity === target.identity) {
    throw new Error('SHADOW_DATABASE_URL must not identify the target database')
  }
  if (!SHADOW_DATABASE_NAME_PATTERN.test(shadow.databaseName)) {
    throw new Error(
      'SHADOW_DATABASE_URL database name must match qianshu_dms_shadow_[a-z0-9_]+',
    )
  }

  return {
    shadowDatabaseName: shadow.databaseName,
    targetDatabaseName: target.databaseName,
  }
}

export function buildPrismaDiffArguments() {
  return [
    'exec',
    'prisma',
    'migrate',
    'diff',
    '--from-migrations',
    'prisma/migrations',
    '--to-config-datasource',
    '--exit-code',
  ]
}

/**
 * Prisma 的 human-readable diff 只有 `[+] Added index on columns (列)` 这一层，
 * 不带索引名；因此按「当前表 + 单列」匹配已登记的可选索引。只接受 `[+]`（目标库多出），
 * 不接受 `[-]`（迁移有而目标库缺失），且至少要有命中，避免空输出被误当通过。
 */
export function isOnlyOptionalOpsIndexDrift(output) {
  if (typeof output !== 'string' || output.trim() === '') {
    return false
  }

  let currentTable = null
  let sawOptionalIndex = false
  for (const line of output.split(/\r?\n/u)) {
    const changed = /^\s*\[\*\] Changed the `([^`]+)` table\s*$/u.exec(line)
    if (changed !== null) {
      currentTable = changed[1]
      continue
    }

    const trimmed = line.trimStart()
    if (!trimmed.startsWith('[')) {
      continue
    }

    const addedIndex = /^\[\+\] Added index on columns \((.+)\)$/u.exec(trimmed)
    const allowedColumns = currentTable === null
      ? undefined
      : OPTIONAL_OPS_INDEX_COLUMNS.get(currentTable)
    if (addedIndex !== null && allowedColumns !== undefined) {
      const columns = addedIndex[1].split(',').map(column => column.trim())
      if (columns.length === 1 && allowedColumns.has(columns[0])) {
        sawOptionalIndex = true
        continue
      }
    }

    // 其它任何差异（新增列、删除索引、未知表/列）都不在白名单内。
    return false
  }

  return sawOptionalIndex
}

/**
 * 0 表示无 drift，1 表示执行错误，2 表示存在 drift。
 * 目标库多出且仅多出 deploy/ops/performance-search 里登记的 5 个可选索引时，
 * 打印差异与说明后按 0 处理；其余任何差异原样透出并保持非零，绝不改写 Prisma 输出。
 */
export function runPrismaDriftCheck({
  env = process.env,
  spawnSyncImpl = spawnSync,
} = {}) {
  validateDriftDatabaseUrls({
    databaseUrl: env.DATABASE_URL,
    shadowDatabaseUrl: env.SHADOW_DATABASE_URL,
  })

  const result = spawnSyncImpl('pnpm', buildPrismaDiffArguments(), {
    cwd: serverRoot,
    env,
    stdio: ['ignore', 'pipe', 'pipe'],
  })

  if (result.error) {
    throw new Error('Failed to start Prisma drift check')
  }
  if (typeof result.status !== 'number') {
    throw new Error('Prisma drift check ended without an exit status')
  }

  const stdout = typeof result.stdout === 'string'
    ? result.stdout
    : result.stdout?.toString('utf8') ?? ''
  const stderr = typeof result.stderr === 'string'
    ? result.stderr
    : result.stderr?.toString('utf8') ?? ''
  const output = `${stdout}${stderr}`

  if (result.status === 2 && isOnlyOptionalOpsIndexDrift(output)) {
    process.stdout.write(output)
    process.stdout.write(
      '[drift-check] 已登记的可选搜索索引（deploy/ops/performance-search）不计入漂移。\n',
    )
    return 0
  }

  if (output !== '') {
    process.stdout.write(output)
  }
  return result.status
}

const isEntrypoint = process.argv[1]
  && resolve(process.argv[1]) === fileURLToPath(import.meta.url)

if (isEntrypoint) {
  try {
    process.exitCode = runPrismaDriftCheck()
  }
  catch (error) {
    const message = error instanceof Error
      ? error.message
      : 'Prisma drift check failed'
    console.error(message)
    process.exitCode = 1
  }
}
