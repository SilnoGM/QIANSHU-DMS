import 'dotenv/config'

import type { InvoiceAutoReviewScanSummary } from '../modules/invoice-requests/auto-review/invoice-auto-review-scan.service'

export interface InvoiceAutoReviewScanCliOptions {
  readonly dryRun: boolean
  readonly limit: number | undefined
}

export interface InvoiceAutoReviewScanOutput {
  log(message: string): void
  error(message: string): void
}

const LIMIT_PREFIX = '--limit='

/** 参数白名单保持极小；未知参数直接拒绝，避免把连接串等敏感值经 argv 带入。 */
export function parseInvoiceAutoReviewScanArguments(
  argv: readonly string[],
): InvoiceAutoReviewScanCliOptions {
  let dryRun = false
  let limit: number | undefined
  for (const argument of argv) {
    if (argument === '--dry-run') {
      dryRun = true
      continue
    }
    if (argument.startsWith(LIMIT_PREFIX)) {
      const raw = argument.slice(LIMIT_PREFIX.length)
      if (!/^[1-9][0-9]?$/u.test(raw)) {
        throw new Error('Invalid limit')
      }
      limit = Number(raw)
      continue
    }
    throw new Error('Invalid arguments')
  }
  return { dryRun, limit }
}

async function runDefault(
  options: InvoiceAutoReviewScanCliOptions,
): Promise<InvoiceAutoReviewScanSummary> {
  const [
    { NestFactory },
    { AppModule },
    { InvoiceAutoReviewScanService },
  ] = await Promise.all([
    import('@nestjs/core'),
    import('../app.module'),
    import('../modules/invoice-requests/auto-review/invoice-auto-review-scan.service'),
  ])
  const application = await NestFactory.createApplicationContext(AppModule, {
    abortOnError: false,
    logger: false,
  })
  try {
    return await application.get(InvoiceAutoReviewScanService).run(options)
  }
  finally {
    await application.close()
  }
}

/** 开票审核自动托管扫描入口：失败任务已转人工不算命令执行失败，仅异常返回 1。 */
export async function runInvoiceAutoReviewScanCli(
  argv: readonly string[],
  dependencies: {
    readonly run: (options: InvoiceAutoReviewScanCliOptions) => Promise<InvoiceAutoReviewScanSummary>
    readonly output?: InvoiceAutoReviewScanOutput
  } = { run: runDefault },
): Promise<number> {
  const output = dependencies.output ?? console
  try {
    const options = parseInvoiceAutoReviewScanArguments(argv)
    const result = await dependencies.run(options)
    output.log(JSON.stringify({ kind: 'invoice_auto_review_scan', ...result }))
    return 0
  }
  catch {
    // 只输出固定文案：连接串、SQL 参数与上游响应体不进入终端历史。
    output.error('Invoice auto review scan failed')
    return 1
  }
}

if (require.main === module) {
  void runInvoiceAutoReviewScanCli(process.argv.slice(2)).then((code) => {
    process.exitCode = code
  })
}
