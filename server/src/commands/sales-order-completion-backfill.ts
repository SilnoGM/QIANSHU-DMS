import 'dotenv/config'
import 'reflect-metadata'

import { ApiException } from '../infrastructure/http/api.exception'
import type {
  SalesOrderCompletionBackfillOptions,
  SalesOrderCompletionBackfillResult,
} from '../modules/sales-orders/sales-order-completion-backfill.service'

const UUID_PATTERN = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/u

interface Dependencies {
  run(options: SalesOrderCompletionBackfillOptions): Promise<SalesOrderCompletionBackfillResult>
  output: { log(value: string): void, error(value: string): void }
  processRef: { exitCode?: number | string | null }
}

function parseArguments(argv: readonly string[]): SalesOrderCompletionBackfillOptions {
  let apply = false
  let limit = 1000
  let actorUserId = ''
  let notify = false
  let modeSeen = false
  const seen = new Set<string>()
  for (let index = 0; index < argv.length; index += 1) {
    const key = argv[index]
    if (seen.has(key)) throw new Error('Invalid backfill arguments')
    seen.add(key)
    if (key === '--apply' || key === '--dry-run') {
      if (modeSeen) throw new Error('Conflicting backfill mode')
      modeSeen = true
      apply = key === '--apply'
    }
    else if (key === '--limit') {
      const value = argv[++index] ?? ''
      if (!/^[1-9]\d{0,4}$/u.test(value)) throw new Error('Invalid backfill limit')
      limit = Number(value)
    }
    else if (key === '--actor') {
      const value = argv[++index] ?? ''
      if (!UUID_PATTERN.test(value)) throw new Error('Invalid backfill actor')
      actorUserId = value
    }
    else if (key === '--notify') {
      notify = true
    }
    else {
      throw new Error('Unknown backfill argument')
    }
  }
  if (actorUserId === '') throw new Error('Missing backfill actor')
  if (limit > 10_000) throw new Error('Invalid backfill limit')
  return { apply, limit, actorUserId, notify }
}

async function runDefault(options: SalesOrderCompletionBackfillOptions): Promise<SalesOrderCompletionBackfillResult> {
  const [{ NestFactory }, { AppModule }, { SalesOrderCompletionBackfillService }] = await Promise.all([
    import('@nestjs/core'), import('../app.module'), import('../modules/sales-orders/sales-order-completion-backfill.service'),
  ])
  const application = await NestFactory.createApplicationContext(AppModule, { abortOnError: false, logger: false })
  try {
    return await application.get(SalesOrderCompletionBackfillService).run(options)
  }
  finally {
    await application.close()
  }
}

/** 默认预览；输出逐单结果用于核对，不写库。 */
export async function runSalesOrderCompletionBackfillCli(
  argv: readonly string[],
  dependencies: Dependencies = { output: console, processRef: process, run: runDefault },
): Promise<void> {
  try {
    const options = parseArguments(argv)
    const result = await dependencies.run(options)
    dependencies.output.log(JSON.stringify({ kind: 'sales_order_completion_backfill', ...result }))
  }
  catch (error) {
    dependencies.output.error(JSON.stringify({
      code: error instanceof ApiException ? error.code : 'SALES_ORDER_COMPLETION_BACKFILL_FAILED',
      kind: 'sales_order_completion_backfill',
      status: 'failed',
    }))
    dependencies.processRef.exitCode = 1
  }
}

// 被测试或其他工具导入时不得执行；仅直接运行编译产物才启动回填。
if (require.main === module) void runSalesOrderCompletionBackfillCli(process.argv.slice(2))
