import { ApiException } from '../../infrastructure/http/api.exception'
import { PrismaService } from '../../infrastructure/database/prisma.service'

import {
  MANAGEMENT_PERMISSION_CODES,
  SYSTEM_ADMIN_ROLE_CODE,
} from './permission.constants'
import { AccessControlService } from './access-control.service'

type PermissionQueryResult = Array<{
  role: {
    permissions: Array<{
      permission: {
        code: string
      }
    }>
  }
}>

function createPrismaService(
  findMany: jest.Mock<Promise<PermissionQueryResult>, [unknown]>,
): PrismaService {
  return {
    userRole: {
      findMany,
    },
  } as unknown as PrismaService
}

describe('permission constants', () => {
  it('matches the built-in system administrator role and its seeded catalog', () => {
    expect(SYSTEM_ADMIN_ROLE_CODE).toBe('system_admin')
    expect(MANAGEMENT_PERMISSION_CODES).toEqual([
      'users:read',
      'users:create',
      'users:update',
      'users:enable',
      'users:disable',
      'users:assign-roles',
      'users:reset-password',
      'roles:read',
      'roles:create',
      'roles:update',
      'roles:assign-permissions',
      'audit:read',
      'regions:read',
      'regions:create',
      'regions:update',
      'regions:enable',
      'regions:disable',
      'currencies:read',
      'currencies:create',
      'currencies:update',
      'currencies:enable',
      'currencies:disable',
      'exchange-rates:read',
      'exchange-rates:create',
      'exchange-rates:update',
      'numbering-rules:read',
      'numbering-rules:create',
      'numbering-rules:update',
      'numbering-rules:publish',
      'numbering-rules:enable',
      'numbering-rules:disable',
      'numbering-rules:read-issuances',
      'dictionaries:read',
      'dictionaries:create',
      'dictionaries:update',
      'dictionaries:enable',
      'dictionaries:disable',
      'product-media:read',
      'products:read',
      'products:create',
      'products:update',
      'product-aliases:manage',
      'product-categories:read',
      'product-categories:create',
      'product-categories:update',
      'product-categories:delete',
      'fund-accounts:read',
      'fund-accounts:create',
      'fund-accounts:update-share-rate',
      'fund-accounts:manual-adjust',
      'fund-transactions:reverse',
      'fund-posting-types:manage',
      'fund-business-sources:manage',
      'fund-accounts:read-self',
      'fund-withdrawals:create',
      'fund-withdrawals:review',
      'sales-orders:read',
      'sales-orders:create',
      'sales-orders:update',
      'sales-orders:payment',
      'sales-orders:document',
      'sales-orders:reverse-termination',
      'sales-receipts:read',
      'sales-receipts:review',
      'sales-receipts:void',
      'shipment-storage:read',
      'shipment-storage:release',
      'shipment-storage:relocate',
      'shipment-storage:claim',
      'shipment-storage:claim-request',
      'purchase-orders:read',
      'purchase-orders:create',
      'purchase-orders:create-stock',
      'purchase-orders:review',
      'purchase-orders:auto-review',
      'purchase-orders:price-revision',
      'purchase-orders:update',
      'purchase-orders:warehouse-move',
      'purchase-orders:payment',
      'purchase-orders:document',
      'purchase-orders:correction',
      'purchase-shipping-marks:read',
      'purchase-shipping-marks:update',
      'packaging-costs:create',
      'packaging-costs:read',
      'packaging-costs:pay',
      'supplier-payment-profiles:read',
      'supplier-payment-profiles:update',
      'container-batches:read',
      'container-batches:create',
      'container-batches:update',
      'slh-bills:create',
      'slh-bills:read',
      'slh-bills:reconcile',
      'invoice-requests:auto-review',
      'invoice-requests:cancel',
      'invoice-requests:create',
      'invoice-requests:document',
      'invoice-requests:import',
      'invoice-requests:read',
      'invoice-requests:read-all',
      'invoice-requests:return',
      'invoice-requests:review',
      'invoice-requests:settle',
      'workbench:admin',
      'workbench:finance',
      'workbench:operations',
      'workbench:operations-report',
      'workbench:purchase-transport',
      'data-scope:self',
      'data-scope:all',
      'proxy-nodes:read',
      'proxy-nodes:manage',
      'ad-accounts:read',
      'ad-accounts:manage',
      'advertising-recharges:read-self',
      'advertising-recharges:create',
      'advertising-recharges:read',
      'advertising-recharges:pay',
      'proxy-node-renewals:read-self',
      'proxy-node-renewals:create',
      'proxy-node-renewals:read',
      'proxy-node-renewals:pay',
      'operating-misc-expenses:read',
      'operating-misc-expenses:read-self',
      'operating-misc-expenses:create',
      'operating-misc-expenses:void',
      'machine-viewings:read',
      'machine-viewings:create',
      'machine-viewings:update',
      'notification-policy:read',
      'notification-policy:update',
      'notification-record:read',
      'notification-record:manage',
      'wecom-channel:read',
      'wecom-channel:update',
      'wecom-app:read',
      'wecom-app:manage',
      'wecom-app-secret:update',
      'wecom-membership:read',
      'wecom-membership:manage',
      'wecom-target:read',
      'wecom-target:manage',
      'wecom-delivery:resend',
      'network-nodes:read',
      'system-status:read',
      'sales-performance:read',
      'sales-performance:manage',
      'sales-performance:read-team',
      'announcements:manage',
      'community:manage',
      'external-links:manage',
      'technicians:manage-own',
      'technicians:manage-all',
      'sea-express:read',
      'sea-express:dispatch',
      'sea-express:void',
      'sea-express:reconcile',
      'sea-express:settle',
      'sea-express:settle-reverse',
      'slh-reconciliation:fix-loading-item',
      'slh-reconciliation:adjust-sales-amount',
    ])
    expect(new Set(MANAGEMENT_PERMISSION_CODES)).toHaveProperty('size', 162)
  })
})

describe('AccessControlService', () => {
  it('loads current permissions through UserRole, RolePermission and Permission', async () => {
    const findMany = jest.fn<Promise<PermissionQueryResult>, [unknown]>()
      .mockResolvedValue([
        {
          role: {
            permissions: [
              { permission: { code: 'users:update' } },
              { permission: { code: 'users:read' } },
            ],
          },
        },
        {
          role: {
            permissions: [
              { permission: { code: 'users:read' } },
              { permission: { code: 'audit:read' } },
            ],
          },
        },
      ])
    const service = new AccessControlService(createPrismaService(findMany))

    await expect(service.getPermissionCodes('user-123')).resolves.toEqual([
      'audit:read',
      'users:read',
      'users:update',
    ])
    expect(findMany).toHaveBeenCalledWith({
      where: { userId: 'user-123' },
      select: {
        role: {
          select: {
            permissions: {
              select: {
                permission: {
                  select: { code: true },
                },
              },
            },
          },
        },
      },
    })
  })

  it('queries the database on every call instead of caching stale grants', async () => {
    const findMany = jest.fn<Promise<PermissionQueryResult>, [unknown]>()
      .mockResolvedValueOnce([
        {
          role: {
            permissions: [{ permission: { code: 'users:read' } }],
          },
        },
      ])
      .mockResolvedValueOnce([
        {
          role: {
            permissions: [{ permission: { code: 'users:update' } }],
          },
        },
      ])
    const service = new AccessControlService(createPrismaService(findMany))

    await expect(service.getPermissionCodes('user-123')).resolves.toEqual([
      'users:read',
    ])
    await expect(service.getPermissionCodes('user-123')).resolves.toEqual([
      'users:update',
    ])
    expect(findMany).toHaveBeenCalledTimes(2)
  })

  it('can read permissions through the caller transaction for an atomic auth response', async () => {
    const defaultFindMany = jest
      .fn<Promise<PermissionQueryResult>, [unknown]>()
      .mockResolvedValue([])
    const transactionFindMany = jest
      .fn<Promise<PermissionQueryResult>, [unknown]>()
      .mockResolvedValue([
        {
          role: {
            permissions: [{ permission: { code: 'users:read' } }],
          },
        },
      ])
    const service = new AccessControlService(
      createPrismaService(defaultFindMany),
    )
    const transaction = createPrismaService(transactionFindMany)

    await expect(
      service.getPermissionCodesInTransaction(
        transaction as never,
        'user-123',
      ),
    ).resolves.toEqual(['users:read'])
    expect(transactionFindMany).toHaveBeenCalledTimes(1)
    expect(defaultFindMany).not.toHaveBeenCalled()
  })

  it('returns an empty list when the user has no roles or permissions', async () => {
    const findMany = jest.fn<Promise<PermissionQueryResult>, [unknown]>()
      .mockResolvedValue([])
    const service = new AccessControlService(createPrismaService(findMany))

    await expect(service.getPermissionCodes('user-123')).resolves.toEqual([])
  })

  it('maps database failures to one fixed safe API error', async () => {
    const findMany = jest.fn<Promise<PermissionQueryResult>, [unknown]>()
      .mockRejectedValue(
        new Error('password=must-not-leak host=internal-db.example'),
      )
    const service = new AccessControlService(createPrismaService(findMany))

    let thrown: unknown
    try {
      await service.getPermissionCodes('user-123')
    }
    catch (error) {
      thrown = error
    }

    expect(thrown).toBeInstanceOf(ApiException)
    expect((thrown as ApiException).getStatus()).toBe(500)
    expect((thrown as ApiException).code).toBe('INTERNAL_ERROR')
    expect((thrown as ApiException).publicMessage).toBe('服务器内部错误')
    expect((thrown as Error).message).not.toContain('must-not-leak')
    expect((thrown as Error).message).not.toContain('internal-db.example')
  })

  it('checks all required permissions without depending on input order', () => {
    const service = new AccessControlService(
      createPrismaService(jest.fn<Promise<PermissionQueryResult>, [unknown]>()),
    )

    expect(
      service.hasAll(
        ['users:update', 'users:read'],
        ['users:read', 'users:update'],
      ),
    ).toBe(true)
    expect(service.hasAll(['users:read'], ['users:read', 'users:update']))
      .toBe(false)
    expect(service.hasAll([], [])).toBe(true)
  })

  it('checks whether at least one required permission is granted', () => {
    const service = new AccessControlService(
      createPrismaService(jest.fn<Promise<PermissionQueryResult>, [unknown]>()),
    )

    expect(service.hasAny(['users:read'], ['audit:read', 'users:read']))
      .toBe(true)
    expect(service.hasAny(['users:read'], ['audit:read', 'roles:read']))
      .toBe(false)
    expect(service.hasAny(['users:read'], [])).toBe(false)
  })
})
