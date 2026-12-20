import 'dotenv/config'
import 'reflect-metadata'

import { ApiException } from '../infrastructure/http/api.exception'
import type {
  SalesOrderCompletionRepairOptions,
  SalesOrderCompletionRepairResult,
} from '../modules/sales-orders/sales-order-completion-repair.service'

const UUID_PATTERN = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/u

interface Dependencies {
  run(options: SalesOrderCompletionRepairOptions): Promise<SalesOrderCompletionRepairResult>
  output: { log(value: string): void, error(value: string): void }
  processRef: { exitCode?: number | string | null }
}

function parseArguments(argv: readonly string[]): SalesOrderCompletionRepairOptions {
  let apply = false
  let limit = 1000
  let actorUserId = ''
  let modeSeen = false
  const seen = new Set<string>()
  for (let index = 0; index < argv.length; index += 1) {
    const key = argv[index]
    if (seen.has(key)) throw new Error('Invalid repair arguments')
    seen.add(key)
    if (key === '--apply' || key === '--dry-run') {
      if (modeSeen) throw new Error('Conflicting repair mode')
      modeSeen = true
      apply = key === '--apply'
    }
    else if (key === '--limit') {
      const value = argv[++index] ?? ''
      if (!/^[1-9]\d{0,4}$/u.test(value)) throw new Error('Invalid repair limit')
      limit = Number(value)
    }
    else if (key === '--actor') {
      const value = argv[++index] ?? ''
      if (!UUID_PATTERN.test(value)) throw new Error('Invalid repair actor')
      actorUserId = value
    }
    else {
      throw new Error('Unknown repair argument')
    }
  }
  if (actorUserId === '') throw new Error('Missing repair actor')
  if (limit > 10_000) throw new Error('Invalid repair limit')
  return { apply, limit, actorUserId }
}

async function runDefault(options: SalesOrderCompletionRepairOptions): Promise<SalesOrderCompletionRepairResult> {
  const [{ NestFactory }, { AppModule }, { SalesOrderCompletionRepairService }] = await Promise.all([
    import('@nestjs/core'), import('../app.module'), import('../modules/sales-orders/sales-order-completion-repair.service'),
  ])
  const application = await NestFactory.createApplicationContext(AppModule, { abortOnError: false, logger: false })
  try {
    return await application.get(SalesOrderCompletionRepairService).run(options)
  }
  finally {
    await application.close()
  }
}

/**
 * 零结算已完成订单回退待对账的命令行入口。
 * 默认 dry-run 只输出候选逐单结果；`--apply` 才在同一等价的逐单事务里写状态历史与审计。
 */
export async function runSalesOrderCompletionRepairCli(
  argv: readonly string[],
  dependencies: Dependencies = { output: console, processRef: process, run: runDefault },
): Promise<void> {
  try {
    const options = parseArguments(argv)
    const result = await dependencies.run(options)
    dependencies.output.log(JSON.stringify({ kind: 'sales_order_completion_repair', ...result }))
  }
  catch (error) {
    dependencies.output.error(JSON.stringify({
      code: error instanceof ApiException ? error.code : 'SALES_ORDER_COMPLETION_REPAIR_FAILED',
      kind: 'sales_order_completion_repair',
      status: 'failed',
    }))
    dependencies.processRef.exitCode = 1
  }
}

// 被测试或其他工具导入时不得执行；仅直接运行编译产物才启动修复。
if (require.main === module) void runSalesOrderCompletionRepairCli(process.argv.slice(2))
