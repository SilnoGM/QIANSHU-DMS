import type { Prisma } from '../../generated/prisma/client'
import type { DictionaryLookupService } from '../dictionaries/dictionary-lookup.service'
import type { SystemNotificationService } from '../notifications/system-notification.service'
import type { ShipmentOwnershipService } from '../shipment-ownership/shipment-ownership.service'
import type { ShipmentStorageCostService } from './shipment-storage-cost.service'
import type { ShipmentStorageClaimContainerChangeDto } from './shipment-storage.dto'
import { ShipmentStorageService } from './shipment-storage.service'

const ACTOR_ID = '00000000-0000-4000-8000-000000000701'
const RECORD_ID = '00000000-0000-4000-8000-000000000702'
const REQUEST_ID = '00000000-0000-4000-8000-000000000703'
const REQUEST_KEY = '00000000-0000-4000-8000-000000000704'
const SHIPMENT_ID = '00000000-0000-4000-8000-000000000705'
const ORIGIN_ORDER_ID = '00000000-0000-4000-8000-000000000706'
const TARGET_ORDER_ID = '00000000-0000-4000-8000-000000000707'
const PURCHASE_LINE_ID = '00000000-0000-4000-8000-000000000708'
const SALES_LINE_ID = '00000000-0000-4000-8000-000000000709'
const context = { actorUserId: ACTOR_ID, requestId: 'request-notification' }

const CONTAINER_CHANGE_SNAPSHOT: ShipmentStorageClaimContainerChangeDto = {
  loadingItemId: '00000000-0000-4000-8000-000000000710',
  containerBatchId: '00000000-0000-4000-8000-000000000711',
  containerBatchName: '0814柜',
  lineNumber: 1,
  oceanShippingMarkText: 'H-081426',
  expectedVersion: 1,
  beforeRecipientName: '原收件人',
  beforeRecipientPhone: '0911000000',
  beforeRecipientAddress: '中国台湾台湾花蓮縣舊地址',
  beforeCodAmountTwd: '135000.00',
  afterRecipientName: '曾旭昇',
  afterRecipientPhone: '(03)8706227(住家) 0932031154(行動)',
  afterRecipientAddress: '中国台湾台湾花蓮縣光復鄉東富村東富路18巷20號',
  afterCodAmountTwd: '120000.00',
  recipientChanged: true,
  codChanged: true,
}

const EXPECTED_CONTAINER_CHANGES_TEXT = [
  '‼️【收件人信息修改】',
  '柜次：0814柜',
  '唛头：H-081426',
  '',
  '客户姓名改为：曾旭昇',
  '客户电话改为：(03)8706227(住家) 0932031154(行動)',
  '收件地址改为：台湾花蓮縣光復鄉東富村東富路18巷20號',
  '',
  '‼️【代收款修改】',
  '柜次：0814柜',
  '唛头：H-081426',
  '',
  '原代收：NT$ 135000',
  '新代收改为：NT$ 120000',
].join('\n')

function spyPrivate(instance: ShipmentStorageService, name: string): jest.Mock {
  return jest.spyOn(
    instance as unknown as Record<string, () => Promise<unknown>>,
    name,
  ) as unknown as jest.Mock
}

function createService(prisma: unknown, notifications: { publish: jest.Mock }): ShipmentStorageService {
  return new ShipmentStorageService(
    prisma as never,
    { record: jest.fn().mockResolvedValue({}) },
    {} as DictionaryLookupService,
    {} as ShipmentOwnershipService,
    {} as ShipmentStorageCostService,
    notifications as unknown as SystemNotificationService,
  )
}

describe('ShipmentStorageService claim request notifications', () => {
  it('publishes the prepared container change copy when creating a claim request', async () => {
    const create = jest.fn().mockResolvedValue({ id: REQUEST_ID })
    const transaction = {
      $queryRaw: jest.fn().mockResolvedValue([]),
      shipmentStorageRecord: {
        findUnique: jest.fn().mockResolvedValue({
          id: RECORD_ID,
          shipmentId: SHIPMENT_ID,
          status: 'IN_STORAGE',
          originSalesOrderId: ORIGIN_ORDER_ID,
          originAllocations: [],
          originCustomerNameSnapshot: '原客户',
          costSnapshot: { totalCostCny: '100.00' },
          shipmentNoSnapshot: 'PKG/20261028-00001',
          shippingMarkSnapshot: 'OLD-MARK',
          warehouseLabelSnapshot: '林口仓',
        }),
      },
      shipmentOwnershipCurrent: {
        findUnique: jest.fn().mockResolvedValue({ ownerType: 'STORAGE_POOL', state: 'ACTIVE' }),
      },
      shipmentLoadGroupMember: { findFirst: jest.fn().mockResolvedValue(null) },
      slhReconciliationSettlement: { findFirst: jest.fn().mockResolvedValue(null) },
      shipmentStorageClaimRequest: {
        findFirst: jest.fn().mockResolvedValue(null),
        create,
      },
      auditEvent: { create: jest.fn().mockResolvedValue({}) },
    } as unknown as Prisma.TransactionClient
    const prisma = {
      $transaction: jest.fn(async (callback: (tx: Prisma.TransactionClient) => Promise<unknown>) => callback(transaction)),
    }
    const notifications = { publish: jest.fn().mockResolvedValue({}) }
    const instance = createService(prisma, notifications)
    const prepareClaimTarget = spyPrivate(instance, 'prepareClaimTarget')
    prepareClaimTarget.mockResolvedValue({
      order: {
        id: TARGET_ORDER_ID,
        orderNo: 'SO/20261101-00001',
        customerName: '新客户',
        issuerUserId: ACTOR_ID,
      },
      allocations: [],
      claimedQuantity: 1,
    })
    const prepareContainerChanges = spyPrivate(instance, 'prepareContainerChanges')
    prepareContainerChanges.mockResolvedValue([CONTAINER_CHANGE_SNAPSHOT])
    spyPrivate(instance, 'loadClaimRequestDto').mockResolvedValue({})

    await instance.createClaimRequest(context, RECORD_ID, {
      salesOrderId: TARGET_ORDER_ID,
      lines: [{ purchaseOrderLineId: PURCHASE_LINE_ID, quantity: 1, salesOrderLineId: SALES_LINE_ID }],
      containerChanges: [{
        loadingItemId: CONTAINER_CHANGE_SNAPSHOT.loadingItemId,
        expectedVersion: 1,
        recipientName: '曾旭昇',
        recipientPhone: '(03)8706227(住家) 0932031154(行動)',
        recipientAddress: '中国台湾台湾花蓮縣光復鄉東富村東富路18巷20號',
        codTouched: true,
        codAmountTwd: '120000.00',
      }],
      requestKey: REQUEST_KEY,
    })

    expect(create).toHaveBeenCalledWith(expect.objectContaining({
      data: expect.objectContaining({
        containerChanges: [CONTAINER_CHANGE_SNAPSHOT],
      }) as unknown,
    }))
    expect(notifications.publish).toHaveBeenCalledWith(
      expect.objectContaining({
        eventType: 'STORAGE_CLAIM_REQUEST_PENDING',
        variables: expect.objectContaining({
          shipmentNo: 'PKG/20261028-00001',
          salesOrderNo: 'SO/20261101-00001',
          storageRecordId: RECORD_ID,
          containerChanges: EXPECTED_CONTAINER_CHANGES_TEXT,
        }) as unknown,
      }),
      { transaction },
    )
  })

  it('publishes the frozen snapshot copy when approving a claim request', async () => {
    const request = {
      id: REQUEST_ID,
      status: 'PENDING',
      applicantUserId: ACTOR_ID,
      salesOrderId: TARGET_ORDER_ID,
      salesOrderNoSnapshot: 'SO/20261101-00001',
      allocations: [{
        purchaseOrderLineId: PURCHASE_LINE_ID,
        salesOrderLineId: SALES_LINE_ID,
        lineNumber: 1,
        productName: '产品甲',
        quantity: 1,
      }],
      containerChanges: [CONTAINER_CHANGE_SNAPSHOT],
      requestKey: REQUEST_KEY,
    }
    const prisma = {
      shipmentStorageClaimRequest: {
        findFirst: jest.fn().mockResolvedValue(request),
      },
      shipmentStorageRecord: {
        findUnique: jest.fn().mockResolvedValue({
          originCustomerNameSnapshot: '原客户',
          shipmentNoSnapshot: 'PKG/20261028-00001',
          shippingMarkSnapshot: 'OLD-MARK',
          warehouseLabelSnapshot: '林口仓',
        }),
      },
    }
    const notifications = { publish: jest.fn().mockResolvedValue({}) }
    const instance = createService(prisma, notifications)
    const claim = jest.spyOn(instance, 'claim').mockResolvedValue({} as never)

    await instance.approveClaimRequest(context, RECORD_ID, REQUEST_ID)

    expect(claim).toHaveBeenCalledWith(
      context,
      RECORD_ID,
      expect.objectContaining({
        containerChanges: [expect.objectContaining({
          loadingItemId: CONTAINER_CHANGE_SNAPSHOT.loadingItemId,
          recipientName: CONTAINER_CHANGE_SNAPSHOT.afterRecipientName,
          recipientAddress: CONTAINER_CHANGE_SNAPSHOT.afterRecipientAddress,
          codTouched: true,
          codAmountTwd: '120000.00',
        })],
      }),
      REQUEST_ID,
    )
    expect(notifications.publish).toHaveBeenCalledWith({
      eventType: 'STORAGE_CLAIM_REQUEST_APPROVED',
      source: { type: 'SHIPMENT_STORAGE_CLAIM_REQUEST', id: REQUEST_ID },
      target: { kind: 'USERS', userIds: [ACTOR_ID] },
      variables: {
        originCustomerName: '原客户',
        salesOrderNo: 'SO/20261101-00001',
        shipmentNo: 'PKG/20261028-00001',
        shippingMark: 'OLD-MARK',
        storageRecordId: RECORD_ID,
        warehouseLabel: '林口仓',
        containerChanges: EXPECTED_CONTAINER_CHANGES_TEXT,
      },
      dedupeKey: `storage-claim-approved:${REQUEST_ID}`,
      priority: 'NORMAL',
      requestedByUserId: ACTOR_ID,
    })
  })
})
