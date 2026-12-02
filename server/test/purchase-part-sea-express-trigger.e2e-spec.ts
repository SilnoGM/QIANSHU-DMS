import { createPackagingCostHarness, type PackagingCostHarness } from './packaging-cost.fixture'

/**
 * 发海快/作废写入的是货件事实列，必须穿过不可变触发器白名单。
 * 这里直接以真实 PostgreSQL 验证三个分支，防止后续触发器重定义再次漏掉 sea_express_*。
 */
describe('purchase part sea express fact trigger over isolated PostgreSQL', () => {
  jest.setTimeout(120_000)
  let h: PackagingCostHarness

  beforeAll(async () => {
    h = await createPackagingCostHarness()
  })
  afterAll(async () => {
    await h?.dispose()
  })

  const facts = () => ({
    seaExpressDispatchedAt: new Date(),
    seaExpressDispatchedById: h.fixture.actor.id,
    seaExpressDispatchedRecordedAt: new Date(),
    seaExpressVendor: 'SLH' as const,
  })

  it('accepts one write, rejects rewrite and accepts clearing before delivery', async () => {
    const { part } = await h.shipment({ received: true })

    // 写入分支：四列一次写入且其余列不变时放行；事务回滚保证夹具不被污染。
    await expect(h.prisma.$transaction(async (tx) => {
      const written = await tx.purchaseOrderPart.updateMany({ where: { id: part.id }, data: facts() })
      expect(written.count).toBe(1)
      throw new Error('__rollback_write__')
    })).rejects.toThrow('__rollback_write__')

    // 出货事实写入后不可改写，必须落到既有的不可变异常。
    await expect(h.prisma.$transaction(async (tx) => {
      await tx.purchaseOrderPart.updateMany({ where: { id: part.id }, data: facts() })
      await tx.purchaseOrderPart.updateMany({ where: { id: part.id }, data: { seaExpressVendor: 'YOUJI' } })
    })).rejects.toThrow('Purchase part configuration is immutable')

    // 作废分支：未签收时允许一次清空四列。
    await h.prisma.$transaction(async (tx) => {
      await tx.purchaseOrderPart.updateMany({ where: { id: part.id }, data: facts() })
      const cleared = await tx.purchaseOrderPart.updateMany({
        where: { id: part.id },
        data: {
          seaExpressDispatchedAt: null,
          seaExpressDispatchedById: null,
          seaExpressDispatchedRecordedAt: null,
          seaExpressVendor: null,
        },
      })
      expect(cleared.count).toBe(1)
      throw new Error('__rollback_clear__')
    }).catch((error: unknown) => {
      if (!(error instanceof Error) || error.message !== '__rollback_clear__') throw error
    })

    const untouched = await h.prisma.purchaseOrderPart.findUniqueOrThrow({
      where: { id: part.id },
      select: { seaExpressDispatchedAt: true, seaExpressVendor: true },
    })
    expect(untouched).toEqual({ seaExpressDispatchedAt: null, seaExpressVendor: null })
  })
})
