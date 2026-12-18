import { runSalesOrderCompletionRepairCli } from './sales-order-completion-repair'
import type { SalesOrderCompletionRepairResult } from '../modules/sales-orders/sales-order-completion-repair.service'

function result(
  overrides: Partial<SalesOrderCompletionRepairResult> = {},
): SalesOrderCompletionRepairResult {
  return {
    mode: 'DRY_RUN',
    candidates: 0,
    reopened: 0,
    skipped: 0,
    items: [],
    ...overrides,
  }
}

function fixture(overrides: Partial<SalesOrderCompletionRepairResult> = {}) {
  const output = {
    log: jest.fn<void, [string]>(),
    error: jest.fn<void, [string]>(),
  }
  const processRef: { exitCode?: number | string | null } = {}
  const run = jest.fn().mockResolvedValue(result(overrides))
  return { run, output, processRef }
}

const ACTOR = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'

describe('sales order completion repair CLI', () => {
  it('defaults to dry-run and emits the structured result', async () => {
    const dependencies = fixture({ candidates: 3, reopened: 3 })
    await runSalesOrderCompletionRepairCli(['--actor', ACTOR], dependencies)

    expect(dependencies.run).toHaveBeenCalledWith({
      apply: false,
      limit: 1000,
      actorUserId: ACTOR,
    })
    const logged = dependencies.output.log.mock.calls[0]?.[0]
    expect(JSON.parse(logged ?? '')).toMatchObject({
      kind: 'sales_order_completion_repair',
      mode: 'DRY_RUN',
      candidates: 3,
      reopened: 3,
    })
    expect(dependencies.processRef.exitCode).toBeUndefined()
  })

  it('passes apply and a bounded limit', async () => {
    const dependencies = fixture()
    await runSalesOrderCompletionRepairCli(
      ['--apply', '--limit', '25', '--actor', ACTOR],
      dependencies,
    )

    expect(dependencies.run).toHaveBeenCalledWith({
      apply: true,
      limit: 25,
      actorUserId: ACTOR,
    })
  })

  it('fails closed on invalid arguments without running the service', async () => {
    const dependencies = fixture()
    await runSalesOrderCompletionRepairCli(['--apply', '--dry-run', '--actor', ACTOR], dependencies)

    expect(dependencies.run).not.toHaveBeenCalled()
    expect(dependencies.output.error).toHaveBeenCalledWith(JSON.stringify({
      code: 'SALES_ORDER_COMPLETION_REPAIR_FAILED',
      kind: 'sales_order_completion_repair',
      status: 'failed',
    }))
    expect(dependencies.processRef.exitCode).toBe(1)
  })
})
