import { type INestApplication, Module } from '@nestjs/common'
import { APP_GUARD } from '@nestjs/core'
import { Test } from '@nestjs/testing'
import request from 'supertest'

import { configureApplication } from '../src/app.setup'
import { AccessControlService } from '../src/modules/access-control/access-control.service'
import { attachRequestAuthContext } from '../src/modules/auth/auth-context'
import { PermissionGuard } from '../src/modules/auth/guards/permission.guard'
import { SalesReceiptService } from '../src/modules/sales-orders/receipts/sales-receipt.service'
import { SalesOrderCloseoutQueryService } from '../src/modules/sales-orders/sales-order-closeout-query.service'
import { SalesOrderCommandService } from '../src/modules/sales-orders/sales-order-command.service'
import { SalesOrderDocumentService } from '../src/modules/sales-orders/documents/sales-order-document.service'
import { SalesOrderFundChangeQueryService } from '../src/modules/sales-orders/sales-order-fund-change-query.service'
import { SalesOrderMutationService } from '../src/modules/sales-orders/sales-order-mutation.service'
import { SalesOrderProductEditQueryService } from '../src/modules/sales-orders/sales-order-product-edit-query.service'
import { SalesOrderProductEditService } from '../src/modules/sales-orders/sales-order-product-edit.service'
import { SalesOrderProductImageService } from '../src/modules/sales-orders/products/sales-order-product-image.service'
import { SalesOrderQueryService } from '../src/modules/sales-orders/sales-order-query.service'
import { SalesOrdersController } from '../src/modules/sales-orders/sales-orders.controller'

const ACTOR_ID = '11111111-1111-4111-8111-111111111111'
const SALES_ORDER_ID = '22222222-2222-4222-8222-222222222222'

function attachTestAuth(
  requestObject: object,
  _response: object,
  next: () => void,
): void {
  attachRequestAuthContext(requestObject, {
    id: '33333333-3333-4333-8333-333333333333',
    userId: ACTOR_ID,
    username: 'sales_order_fund_change_api_e2e',
    displayName: '资金账户变更 API E2E',
    mustChangePassword: false,
    createdAt: new Date('2026-09-02T00:00:00.000Z'),
    lastActivityAt: new Date('2026-09-02T00:00:00.000Z'),
    idleExpiresAt: new Date('2026-09-03T00:00:00.000Z'),
    absoluteExpiresAt: new Date('2026-10-02T00:00:00.000Z'),
  })
  next()
}

describe('Sales order fund changes HTTP boundary', () => {
  let application: INestApplication | undefined
  let grantedPermissions: string[]
  const fundChanges = {
    get: jest.fn().mockResolvedValue({
      items: [],
      page: 1,
      pageSize: 20,
      total: 0,
      totals: {
        business: { inflowCny: '0.00', outflowCny: '0.00', netCny: '0.00' },
        personal: { inflowCny: '0.00', outflowCny: '0.00', netCny: '0.00', hasEntries: false },
      },
      categoryCounts: {
        RECEIPT: 0,
        PURCHASE: 0,
        PACKAGING: 0,
        STORAGE: 0,
        SLH_SETTLEMENT: 0,
        SEA_EXPRESS: 0,
        OTHER: 0,
      },
      hiddenCategories: [],
      references: { sharedPurchases: [], originTransfers: [] },
    }),
  }

  beforeAll(async () => {
    grantedPermissions = ['sales-orders:read']

    @Module({
      controllers: [SalesOrdersController],
      providers: [
        { provide: SalesOrderQueryService, useValue: {} },
        { provide: SalesReceiptService, useValue: {} },
        { provide: SalesOrderCommandService, useValue: {} },
        { provide: SalesOrderMutationService, useValue: {} },
        { provide: SalesOrderDocumentService, useValue: {} },
        { provide: SalesOrderProductImageService, useValue: {} },
        { provide: SalesOrderProductEditQueryService, useValue: {} },
        { provide: SalesOrderProductEditService, useValue: {} },
        { provide: SalesOrderCloseoutQueryService, useValue: {} },
        { provide: SalesOrderFundChangeQueryService, useValue: fundChanges },
        {
          provide: AccessControlService,
          useValue: {
            getPermissionCodes: () => Promise.resolve([...grantedPermissions]),
            hasAll: (granted: readonly string[], required: readonly string[]) => (
              required.every(code => granted.includes(code))
            ),
            hasAny: (granted: readonly string[], required: readonly string[]) => (
              required.some(code => granted.includes(code))
            ),
          },
        },
        { provide: APP_GUARD, useClass: PermissionGuard },
      ],
    })
    class SalesOrderFundChangeApiTestModule {}

    const moduleRef = await Test.createTestingModule({
      imports: [SalesOrderFundChangeApiTestModule],
    }).compile()
    application = moduleRef.createNestApplication()
    application.use(attachTestAuth)
    configureApplication(application, { nodeEnvironment: 'test' })
    await application.init()
  })

  afterAll(async () => {
    await application?.close()
    application = undefined
  })

  beforeEach(() => {
    grantedPermissions = ['sales-orders:read']
    fundChanges.get.mockClear()
  })

  function requireApplication(): INestApplication {
    if (!application) throw new Error('Sales order fund change test app is unavailable')
    return application
  }

  it('allows fund change reads with sales read permission', async () => {
    const response = await request(requireApplication().getHttpServer())
      .get(`/api/sales-orders/${SALES_ORDER_ID}/fund-changes`)
      .query({ page: 1, pageSize: 20, category: 'SLH_SETTLEMENT', direction: 'OUT' })
      .expect(200)

    expect(response.body).toMatchObject({
      page: 1,
      pageSize: 20,
      total: 0,
      hiddenCategories: [],
    })
    expect(fundChanges.get).toHaveBeenCalledWith(
      SALES_ORDER_ID,
      expect.objectContaining({
        page: 1,
        pageSize: 20,
        category: 'SLH_SETTLEMENT',
        direction: 'OUT',
      }),
      ACTOR_ID,
    )
  })

  it('rejects fund change reads without sales read permission', async () => {
    grantedPermissions = ['purchase-orders:read']
    await request(requireApplication().getHttpServer())
      .get(`/api/sales-orders/${SALES_ORDER_ID}/fund-changes`)
      .expect(403)
    expect(fundChanges.get).not.toHaveBeenCalled()
  })

  it('rejects unknown category and oversized page size', async () => {
    await request(requireApplication().getHttpServer())
      .get(`/api/sales-orders/${SALES_ORDER_ID}/fund-changes`)
      .query({ category: 'UNKNOWN' })
      .expect(422)
    await request(requireApplication().getHttpServer())
      .get(`/api/sales-orders/${SALES_ORDER_ID}/fund-changes`)
      .query({ pageSize: 200 })
      .expect(422)
    expect(fundChanges.get).not.toHaveBeenCalled()
  })
})
