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
    username: 'sales_order_closeout_api_e2e',
    displayName: '结单核算 API E2E',
    mustChangePassword: false,
    createdAt: new Date('2026-09-02T00:00:00.000Z'),
    lastActivityAt: new Date('2026-09-02T00:00:00.000Z'),
    idleExpiresAt: new Date('2026-09-03T00:00:00.000Z'),
    absoluteExpiresAt: new Date('2026-10-02T00:00:00.000Z'),
  })
  next()
}

describe('Sales order closeout HTTP permission boundary', () => {
  let application: INestApplication | undefined
  let grantedPermissions: string[]
  const closeout = {
    get: jest.fn().mockResolvedValue({
      order: { id: SALES_ORDER_ID, orderNo: 'SO-20261201-0001' },
      sales: { agreedTotalAmount: '165000.00' },
      receipts: { receivedAmount: '165000.00' },
      settlements: { items: [], totals: {}, supersededCount: 0 },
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
        { provide: SalesOrderCloseoutQueryService, useValue: closeout },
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
    class SalesOrderCloseoutApiTestModule {}

    const moduleRef = await Test.createTestingModule({
      imports: [SalesOrderCloseoutApiTestModule],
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
    closeout.get.mockClear()
  })

  function requireApplication(): INestApplication {
    if (!application) throw new Error('Sales order closeout test app is unavailable')
    return application
  }

  it('allows closeout reads with sales read permission', async () => {
    const response = await request(requireApplication().getHttpServer())
      .get(`/api/sales-orders/${SALES_ORDER_ID}/closeout`)
      .expect(200)
    expect(response.body).toMatchObject({ order: { orderNo: 'SO-20261201-0001' } })
    expect(closeout.get).toHaveBeenCalledWith(SALES_ORDER_ID, ACTOR_ID)
  })

  it('rejects closeout reads without sales read permission', async () => {
    grantedPermissions = ['purchase-orders:read']
    await request(requireApplication().getHttpServer())
      .get(`/api/sales-orders/${SALES_ORDER_ID}/closeout`)
      .expect(403)
    expect(closeout.get).not.toHaveBeenCalled()
  })
})
