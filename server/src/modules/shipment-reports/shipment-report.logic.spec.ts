import {
  buildShipmentReportChannelDistribution,
  buildShipmentReportContainerVolumeSummary,
  buildShipmentReportContainerVolumeTrendPoints,
  buildShipmentReportIssuerRanking,
  buildShipmentReportKpis,
  buildShipmentReportStageDistribution,
  buildShipmentReportStorageOverview,
  buildShipmentReportStorageTrendPoints,
  buildShipmentReportTimelinessTrendPoints,
  buildShipmentReportTrendPoints,
  buildShipmentReportWarehouseRanking,
  enumerateShipmentReportBuckets,
  resolveShipmentDeparture,
  resolveShipmentReportDateRange,
  resolveShipmentReportStage,
  resolveShanghaiReportRangeUtc,
  SHIPMENT_REPORT_CHANNEL_ORDER,
  SHIPMENT_REPORT_EFFECTIVE_STATUSES,
  SHIPMENT_REPORT_STAGE_ORDER,
  ShipmentReportValidationError,
  type ShipmentReportContainerVolumeFact,
  type ShipmentReportStorageFact,
  type ShipmentTimelineFact,
} from './shipment-report.logic'

function timelineFact(overrides: Partial<ShipmentTimelineFact> = {}): ShipmentTimelineFact {
  return {
    id: overrides.id ?? 'shipment-1',
    shippedAt: null,
    warehouseReceivedAt: null,
    loadedAt: null,
    seaExpressDispatchedAt: null,
    deliveredAt: null,
    seaExpressVendor: null,
    destinationWarehouseValue: null,
    ownerType: 'SALES_ORDER',
    issuerUserId: 'issuer-1',
    containerLoadingDate: null,
    quantity: 1,
    ...overrides,
  }
}

function storageFact(overrides: Partial<ShipmentReportStorageFact> = {}): ShipmentReportStorageFact {
  return {
    id: overrides.id ?? 'storage-1',
    status: 'IN_STORAGE',
    locationScope: 'OVERSEAS',
    warehouseValue: 'RF_TZ',
    warehouseLabel: null,
    quantity: 1,
    createdAt: new Date('2026-12-01T02:00:00.000Z'),
    claimedAt: null,
    ...overrides,
  }
}

function containerFact(overrides: Partial<ShipmentReportContainerVolumeFact> = {}): ShipmentReportContainerVolumeFact {
  return {
    containerBatchId: 'batch-1',
    loadingDate: '2026-12-01',
    packageCount: 1,
    grossWeightKg: '10.00',
    volumeCai: '1.00',
    chargeableVolumeCai: '1.00',
    ...overrides,
  }
}

describe('shipment report date range and buckets', () => {
  it('validates calendar dates and rejects inverted ranges', () => {
    expect(resolveShipmentReportDateRange('2026-12-01', '2026-12-01')).toMatchObject({
      dateFrom: '2026-12-01',
      dateTo: '2026-12-01',
      startDate: new Date('2026-12-01T00:00:00.000Z'),
      endDate: new Date('2026-12-01T00:00:00.000Z'),
    })
    expect(() => resolveShipmentReportDateRange('2026-12-02', '2026-12-01'))
      .toThrow(ShipmentReportValidationError)
    expect(() => resolveShipmentReportDateRange('2026-02-30', '2026-03-01'))
      .toThrow(ShipmentReportValidationError)
  })

  it('enumerates clipped buckets and converts Shanghai days to UTC boundaries', () => {
    expect(enumerateShipmentReportBuckets('2026-12-01', '2026-12-03', 'day')).toEqual([
      { key: '2026-12-01', bucketStart: '2026-12-01', bucketEnd: '2026-12-01' },
      { key: '2026-12-02', bucketStart: '2026-12-02', bucketEnd: '2026-12-02' },
      { key: '2026-12-03', bucketStart: '2026-12-03', bucketEnd: '2026-12-03' },
    ])
    expect(enumerateShipmentReportBuckets('2026-11-15', '2026-12-10', 'month')).toEqual([
      { key: '2026-11-01', bucketStart: '2026-11-15', bucketEnd: '2026-11-30' },
      { key: '2026-12-01', bucketStart: '2026-12-01', bucketEnd: '2026-12-10' },
    ])
    const range = resolveShanghaiReportRangeUtc('2026-12-01', '2026-12-01')
    expect(range.start.toISOString()).toBe('2026-11-30T16:00:00.000Z')
    expect(range.endExclusive.toISOString()).toBe('2026-12-01T16:00:00.000Z')
  })

  it('keeps the approved effective statuses and stage/channel order', () => {
    expect(SHIPMENT_REPORT_EFFECTIVE_STATUSES).toEqual(['ACTIVE'])
    expect(SHIPMENT_REPORT_STAGE_ORDER).toEqual([
      'SHIPPED',
      'WAREHOUSE_RECEIVED',
      'CONTAINER_LOADED',
      'SEA_EXPRESS_DISPATCHED',
      'DELIVERED',
      'STORED',
    ])
    expect(SHIPMENT_REPORT_CHANNEL_ORDER).toEqual([
      'CONTAINER',
      'SEA_EXPRESS_SLH',
      'SEA_EXPRESS_YOUJI',
    ])
  })
})

describe('shipment departure and stage derivation', () => {
  it('uses container loading date before loadedAt and keeps loadedAt as fallback', () => {
    expect(resolveShipmentDeparture(timelineFact({
      loadedAt: new Date('2026-12-02T03:00:00.000Z'),
      containerLoadingDate: '2026-11-30',
    }))).toEqual({
      type: 'CONTAINER',
      dateKey: '2026-11-30',
      channel: 'CONTAINER',
    })
    // 上海时间 2026-12-02 00:00:00。
    expect(resolveShipmentDeparture(timelineFact({
      loadedAt: new Date('2026-12-01T16:00:00.000Z'),
    }))).toEqual({
      type: 'CONTAINER',
      dateKey: '2026-12-02',
      channel: 'CONTAINER',
    })
  })

  it('maps sea express vendors to channels and prefers container when both facts exist', () => {
    expect(resolveShipmentDeparture(timelineFact({
      seaExpressDispatchedAt: new Date('2026-12-01T16:00:00.000Z'),
      seaExpressVendor: 'YOUJI',
    }))).toEqual({
      type: 'SEA_EXPRESS',
      dateKey: '2026-12-02',
      channel: 'SEA_EXPRESS_YOUJI',
    })
    expect(resolveShipmentDeparture(timelineFact({
      seaExpressDispatchedAt: new Date('2026-12-01T16:00:00.000Z'),
      seaExpressVendor: 'SLH',
    }))?.channel).toBe('SEA_EXPRESS_SLH')
    expect(resolveShipmentDeparture(timelineFact({
      seaExpressDispatchedAt: new Date('2026-12-01T16:00:00.000Z'),
      seaExpressVendor: null,
    }))).toEqual({ type: 'SEA_EXPRESS', dateKey: '2026-12-02', channel: null })
    expect(resolveShipmentDeparture(timelineFact({
      loadedAt: new Date('2026-12-01T16:00:00.000Z'),
      seaExpressDispatchedAt: new Date('2026-12-01T16:00:00.000Z'),
      seaExpressVendor: 'YOUJI',
    }))).toMatchObject({ type: 'CONTAINER', channel: 'CONTAINER' })
    expect(resolveShipmentDeparture(timelineFact())).toBeNull()
  })

  it('classifies current stage with storage pool precedence and shared view status order', () => {
    expect(resolveShipmentReportStage(timelineFact({
      ownerType: 'STORAGE_POOL',
      shippedAt: new Date('2026-11-01T00:00:00.000Z'),
      warehouseReceivedAt: new Date('2026-11-02T00:00:00.000Z'),
      loadedAt: new Date('2026-11-03T00:00:00.000Z'),
    }))).toBe('STORED')
    expect(resolveShipmentReportStage(timelineFact({
      shippedAt: new Date('2026-11-01T00:00:00.000Z'),
      warehouseReceivedAt: new Date('2026-11-02T00:00:00.000Z'),
      loadedAt: new Date('2026-11-03T00:00:00.000Z'),
      deliveredAt: new Date('2026-11-10T00:00:00.000Z'),
    }))).toBe('DELIVERED')
    expect(resolveShipmentReportStage(timelineFact({
      shippedAt: new Date('2026-11-01T00:00:00.000Z'),
      warehouseReceivedAt: new Date('2026-11-02T00:00:00.000Z'),
      loadedAt: new Date('2026-11-03T00:00:00.000Z'),
    }))).toBe('CONTAINER_LOADED')
    expect(resolveShipmentReportStage(timelineFact({
      shippedAt: new Date('2026-11-01T00:00:00.000Z'),
      warehouseReceivedAt: new Date('2026-11-02T00:00:00.000Z'),
      seaExpressDispatchedAt: new Date('2026-11-03T00:00:00.000Z'),
    }))).toBe('SEA_EXPRESS_DISPATCHED')
    expect(resolveShipmentReportStage(timelineFact({
      shippedAt: new Date('2026-11-01T00:00:00.000Z'),
      warehouseReceivedAt: new Date('2026-11-02T00:00:00.000Z'),
    }))).toBe('WAREHOUSE_RECEIVED')
    expect(resolveShipmentReportStage(timelineFact({
      shippedAt: new Date('2026-11-01T00:00:00.000Z'),
    }))).toBe('SHIPPED')
    expect(resolveShipmentReportStage(timelineFact())).toBeNull()
  })
})

describe('shipment report KPIs and distributions', () => {
  it('computes cohort progress counts, quantities and delivery duration samples', () => {
    const facts = [
      timelineFact({
        id: 'a',
        quantity: 2,
        shippedAt: new Date('2026-12-01T00:00:00.000Z'),
        warehouseReceivedAt: new Date('2026-12-01T06:00:00.000Z'),
        loadedAt: new Date('2026-12-03T00:00:00.000Z'),
        deliveredAt: new Date('2026-12-09T00:00:00.000Z'),
      }),
      timelineFact({
        id: 'b',
        quantity: 3,
        shippedAt: new Date('2026-12-02T00:00:00.000Z'),
        warehouseReceivedAt: new Date('2026-12-02T12:00:00.000Z'),
        seaExpressDispatchedAt: new Date('2026-12-04T00:00:00.000Z'),
      }),
      timelineFact({
        id: 'c',
        quantity: 1,
        shippedAt: new Date('2026-12-03T00:00:00.000Z'),
        warehouseReceivedAt: new Date('2026-12-03T12:00:00.000Z'),
      }),
    ]

    expect(buildShipmentReportKpis(facts)).toEqual({
      shippedShipmentCount: 3,
      shippedQuantity: 6,
      receivedShipmentCount: 3,
      receivedQuantity: 6,
      departedShipmentCount: 2,
      departedQuantity: 5,
      containerLoadedShipmentCount: 1,
      seaExpressShipmentCount: 1,
      deliveredShipmentCount: 1,
      deliveredQuantity: 2,
      averageDeliveryDays: '8.00',
      deliverySampleCount: 1,
    })
  })

  it('returns null average duration when no valid delivery sample exists', () => {
    expect(buildShipmentReportKpis([
      timelineFact({
        shippedAt: new Date('2026-12-05T00:00:00.000Z'),
        deliveredAt: new Date('2026-12-01T00:00:00.000Z'),
      }),
    ])).toMatchObject({
      deliveredShipmentCount: 1,
      averageDeliveryDays: null,
      deliverySampleCount: 0,
    })
    expect(buildShipmentReportKpis([])).toMatchObject({
      shippedShipmentCount: 0,
      shippedQuantity: 0,
      averageDeliveryDays: null,
      deliverySampleCount: 0,
    })
  })

  it('fills trend buckets with split container and sea express events and ignores clipped outer dates', () => {
    const buckets = enumerateShipmentReportBuckets('2026-12-15', '2026-12-20', 'month')
    expect(buckets).toEqual([
      { key: '2026-12-01', bucketStart: '2026-12-15', bucketEnd: '2026-12-20' },
    ])
    const points = buildShipmentReportTrendPoints(
      buckets,
      [
        timelineFact({
          id: 'in',
          quantity: 2,
          // 上海时间 2026-12-15 00:00:00。
          shippedAt: new Date('2026-12-14T16:00:00.000Z'),
          warehouseReceivedAt: new Date('2026-12-16T00:00:00.000Z'),
          loadedAt: new Date('2026-12-17T00:00:00.000Z'),
          containerLoadingDate: '2026-12-17',
          deliveredAt: new Date('2026-12-20T10:00:00.000Z'),
        }),
        timelineFact({
          id: 'sea',
          quantity: 3,
          shippedAt: new Date('2026-12-16T00:00:00.000Z'),
          seaExpressDispatchedAt: new Date('2026-12-18T00:00:00.000Z'),
          seaExpressVendor: 'SLH',
        }),
        // 属于同月但早于裁剪后的范围起点，不能计入。
        timelineFact({
          id: 'before-range',
          quantity: 9,
          shippedAt: new Date('2026-12-01T00:00:00.000Z'),
          warehouseReceivedAt: new Date('2026-12-02T00:00:00.000Z'),
          deliveredAt: new Date('2026-12-14T00:00:00.000Z'),
        }),
      ],
      'month',
    )
    expect(points).toEqual([
      {
        bucketStart: '2026-12-15',
        bucketEnd: '2026-12-20',
        shippedCount: 2,
        shippedQuantity: 5,
        receivedCount: 1,
        receivedQuantity: 2,
        containerLoadedCount: 1,
        containerLoadedQuantity: 2,
        seaExpressCount: 1,
        seaExpressQuantity: 3,
        deliveredCount: 1,
        deliveredQuantity: 2,
      },
    ])
  })

  it('zero-fills stage distribution and counts storage pool as stored', () => {
    expect(buildShipmentReportStageDistribution([
      timelineFact({ id: 'a', quantity: 2, shippedAt: new Date('2026-12-01T00:00:00.000Z') }),
      timelineFact({
        id: 'b',
        quantity: 3,
        ownerType: 'STORAGE_POOL',
        shippedAt: new Date('2026-12-01T00:00:00.000Z'),
        warehouseReceivedAt: new Date('2026-12-02T00:00:00.000Z'),
        loadedAt: new Date('2026-12-03T00:00:00.000Z'),
      }),
    ])).toEqual([
      { stage: 'SHIPPED', shipmentCount: 1, quantity: 2 },
      { stage: 'WAREHOUSE_RECEIVED', shipmentCount: 0, quantity: 0 },
      { stage: 'CONTAINER_LOADED', shipmentCount: 0, quantity: 0 },
      { stage: 'SEA_EXPRESS_DISPATCHED', shipmentCount: 0, quantity: 0 },
      { stage: 'DELIVERED', shipmentCount: 0, quantity: 0 },
      { stage: 'STORED', shipmentCount: 1, quantity: 3 },
    ])
  })

  it('ranks destination warehouses with label fallback and missing bucket', () => {
    const facts = [
      timelineFact({ id: 'a', quantity: 1, destinationWarehouseValue: 'WH_A' }),
      timelineFact({ id: 'b', quantity: 5, destinationWarehouseValue: 'WH_A' }),
      timelineFact({ id: 'c', quantity: 2, destinationWarehouseValue: 'WH_UNKNOWN' }),
      timelineFact({ id: 'd', quantity: 4, destinationWarehouseValue: null }),
    ]
    const labels = new Map([
      ['WH_A', { label: '华南仓', known: true }],
    ])
    expect(buildShipmentReportWarehouseRanking(facts, labels)).toEqual([
      {
        warehouseKey: 'VALUE:WH_A',
        warehouseValue: 'WH_A',
        warehouseLabel: '华南仓',
        known: true,
        shipmentCount: 2,
        quantity: 6,
      },
      {
        warehouseKey: 'MISSING',
        warehouseValue: null,
        warehouseLabel: '未记录',
        known: false,
        shipmentCount: 1,
        quantity: 4,
      },
      {
        warehouseKey: 'VALUE:WH_UNKNOWN',
        warehouseValue: 'WH_UNKNOWN',
        warehouseLabel: 'WH_UNKNOWN',
        known: false,
        shipmentCount: 1,
        quantity: 2,
      },
    ])
  })

  it('returns union top 10 so high quantity entries are kept even with low counts', () => {
    const facts = Array.from({ length: 12 }, (_, index) => timelineFact({
      id: `s-${index}`,
      quantity: index === 11 ? 999 : 1,
      destinationWarehouseValue: `WH_${index.toString().padStart(2, '0')}`,
    }))
    // 让 WH_11 只有 1 个货件但 999 件，其余仓库各有 2 个货件。
    const extra = Array.from({ length: 10 }, (_, index) => timelineFact({
      id: `extra-${index}`,
      quantity: 1,
      destinationWarehouseValue: `WH_${index.toString().padStart(2, '0')}`,
    }))
    const ranked = buildShipmentReportWarehouseRanking(
      [...facts, ...extra],
      new Map(),
      10,
    )
    // 两种口径各自 Top 10 的并集可以超过 10 项，由前端按当前口径排序后截取。
    expect(ranked).toHaveLength(11)
    expect(ranked.some(item => item.warehouseValue === 'WH_11')).toBe(true)
    expect(ranked.some(item => item.warehouseValue === 'WH_10')).toBe(false)
    expect(ranked[0]?.warehouseValue).toBe('WH_00')
  })

  it('filters channel distribution by departure date range and zero-fills channels', () => {
    expect(buildShipmentReportChannelDistribution([
      timelineFact({
        id: 'container',
        quantity: 2,
        // 柜次装柜日期 2026-12-01 在范围内。
        loadedAt: new Date('2026-12-05T00:00:00.000Z'),
        containerLoadingDate: '2026-12-01',
      }),
      timelineFact({
        id: 'slh',
        quantity: 3,
        seaExpressDispatchedAt: new Date('2026-12-02T03:00:00.000Z'),
        seaExpressVendor: 'SLH',
      }),
      timelineFact({
        id: 'youji',
        quantity: 5,
        seaExpressDispatchedAt: new Date('2026-12-02T15:00:00.000Z'),
        seaExpressVendor: 'YOUJI',
      }),
      timelineFact({
        id: 'unknown-vendor',
        quantity: 7,
        seaExpressDispatchedAt: new Date('2026-12-02T03:00:00.000Z'),
      }),
      timelineFact({
        id: 'outside',
        quantity: 11,
        seaExpressDispatchedAt: new Date('2026-12-03T00:00:00.000Z'),
        seaExpressVendor: 'SLH',
      }),
    ], '2026-12-01', '2026-12-02')).toEqual([
      { channel: 'CONTAINER', shipmentCount: 1, quantity: 2 },
      { channel: 'SEA_EXPRESS_SLH', shipmentCount: 1, quantity: 3 },
      { channel: 'SEA_EXPRESS_YOUJI', shipmentCount: 1, quantity: 5 },
    ])
    expect(buildShipmentReportChannelDistribution([], '2026-12-01', '2026-12-02')).toEqual([
      { channel: 'CONTAINER', shipmentCount: 0, quantity: 0 },
      { channel: 'SEA_EXPRESS_SLH', shipmentCount: 0, quantity: 0 },
      { channel: 'SEA_EXPRESS_YOUJI', shipmentCount: 0, quantity: 0 },
    ])
  })

  it('ranks only sales-order owned issuers and falls back for missing names', () => {
    expect(buildShipmentReportIssuerRanking([
      timelineFact({ id: 'a', quantity: 2, issuerUserId: 'u1' }),
      timelineFact({ id: 'b', quantity: 1, issuerUserId: 'u1' }),
      timelineFact({ id: 'c', quantity: 5, issuerUserId: 'u2' }),
      timelineFact({ id: 'storage', quantity: 9, ownerType: 'STORAGE_POOL', issuerUserId: null }),
      timelineFact({ id: 'company', quantity: 4, ownerType: 'COMPANY', issuerUserId: null }),
    ], new Map([['u1', '运营甲']]))).toEqual([
      { userId: 'u1', displayName: '运营甲', shipmentCount: 2, quantity: 3 },
      { userId: 'u2', displayName: '未知用户', shipmentCount: 1, quantity: 5 },
    ])
  })

  it('summarizes container volume totals with null propagation and zero empty results', () => {
    expect(buildShipmentReportContainerVolumeSummary([])).toEqual({
      containerBatchCount: 0,
      packageCount: 0,
      grossWeightKg: '0.00',
      volumeCai: '0.00',
      chargeableVolumeCai: '0.00',
    })
    expect(buildShipmentReportContainerVolumeSummary([
      containerFact({
        containerBatchId: 'b1',
        packageCount: 2,
        grossWeightKg: '10.50',
        volumeCai: '1.20',
        chargeableVolumeCai: '1.50',
      }),
      containerFact({
        containerBatchId: 'b1',
        packageCount: 3,
        grossWeightKg: '20.25',
        volumeCai: '2.30',
        chargeableVolumeCai: '2.50',
      }),
      containerFact({
        containerBatchId: 'b2',
        packageCount: 1,
        grossWeightKg: null,
        volumeCai: '1.00',
        chargeableVolumeCai: null,
      }),
    ])).toEqual({
      containerBatchCount: 2,
      packageCount: 6,
      grossWeightKg: null,
      volumeCai: '4.50',
      chargeableVolumeCai: null,
    })
  })

  it('sums container volume by loading date with null propagation when a metric is missing', () => {
    const buckets = enumerateShipmentReportBuckets('2026-12-01', '2026-12-02', 'day')
    expect(buildShipmentReportContainerVolumeTrendPoints(
      buckets,
      [
        containerFact({ containerBatchId: 'b1', loadingDate: '2026-12-01', packageCount: 2, grossWeightKg: '10.50', volumeCai: '1.20', chargeableVolumeCai: '1.50' }),
        containerFact({ containerBatchId: 'b1', loadingDate: '2026-12-01', packageCount: 3, grossWeightKg: '20.25', volumeCai: '2.30', chargeableVolumeCai: '2.50' }),
        containerFact({ containerBatchId: 'b2', loadingDate: '2026-12-01', packageCount: 1, grossWeightKg: null, volumeCai: '1.00', chargeableVolumeCai: '1.00' }),
        containerFact({ containerBatchId: 'b3', loadingDate: '2026-12-02', packageCount: 4, grossWeightKg: '5.00', volumeCai: null, chargeableVolumeCai: '3.00' }),
        containerFact({ containerBatchId: 'outside', loadingDate: '2026-11-30', packageCount: 9 }),
      ],
      'day',
    )).toEqual([
      {
        bucketStart: '2026-12-01',
        bucketEnd: '2026-12-01',
        containerBatchCount: 2,
        packageCount: 6,
        grossWeightKg: null,
        volumeCai: '4.50',
        chargeableVolumeCai: '5.00',
      },
      {
        bucketStart: '2026-12-02',
        bucketEnd: '2026-12-02',
        containerBatchCount: 1,
        packageCount: 4,
        grossWeightKg: '5.00',
        volumeCai: null,
        chargeableVolumeCai: '3.00',
      },
    ])
  })
})

describe('shipment report timeliness and storage', () => {
  it('computes average and percentile stage durations by completion date', () => {
    const buckets = enumerateShipmentReportBuckets('2026-12-02', '2026-12-12', 'day')
    const points = buildShipmentReportTimelinessTrendPoints(
      buckets,
      [
        // 发货 → 到仓 1 天，到仓后 2 天装柜，装柜后 5 天签收。
        timelineFact({
          id: 'a',
          shippedAt: new Date('2026-12-01T02:00:00.000Z'),
          warehouseReceivedAt: new Date('2026-12-02T02:00:00.000Z'),
          loadedAt: new Date('2026-12-04T02:00:00.000Z'),
          containerLoadingDate: '2026-12-04',
          deliveredAt: new Date('2026-12-09T02:00:00.000Z'),
        }),
        // 同一天到仓的第二个样本；装柜 4 天后，签收 9 天后。
        timelineFact({
          id: 'b',
          shippedAt: new Date('2026-12-01T02:00:00.000Z'),
          warehouseReceivedAt: new Date('2026-12-02T02:00:00.000Z'),
          seaExpressDispatchedAt: new Date('2026-12-06T02:00:00.000Z'),
          seaExpressVendor: 'SLH',
          deliveredAt: new Date('2026-12-11T02:00:00.000Z'),
        }),
        // 第三个样本用海快，时长用于验证 P90 线性插值。
        timelineFact({
          id: 'c',
          shippedAt: new Date('2026-12-01T02:00:00.000Z'),
          warehouseReceivedAt: new Date('2026-12-02T02:00:00.000Z'),
          loadedAt: new Date('2026-12-07T02:00:00.000Z'),
          containerLoadingDate: '2026-12-07',
          deliveredAt: new Date('2026-12-12T02:00:00.000Z'),
        }),
        // 缺时间戳或负时序不进入样本。
        timelineFact({
          id: 'invalid',
          shippedAt: new Date('2026-12-05T02:00:00.000Z'),
          warehouseReceivedAt: new Date('2026-12-04T02:00:00.000Z'),
        }),
      ],
      'day',
    )

    // 12-02 到仓 3 个样本：1 天 ×3 → avg/p50/p90 均为 1.00。
    expect(points[0]).toMatchObject({
      bucketStart: '2026-12-02',
      bucketEnd: '2026-12-02',
      shipToReceiveAvgDays: '1.00',
      shipToReceiveP50Days: '1.00',
      shipToReceiveP90Days: '1.00',
      shipToReceiveSampleCount: 3,
      receiveToDepartSampleCount: 0,
      receiveToDepartAvgDays: null,
    })
    // 12-04 装柜 1 个样本，2 天。
    expect(points[2]).toMatchObject({
      bucketStart: '2026-12-04',
      receiveToDepartAvgDays: '2.00',
      receiveToDepartP50Days: '2.00',
      receiveToDepartP90Days: '2.00',
      receiveToDepartSampleCount: 1,
    })
    // 12-06 海快 1 个样本 4 天。
    expect(points[4]).toMatchObject({
      bucketStart: '2026-12-06',
      receiveToDepartAvgDays: '4.00',
      receiveToDepartSampleCount: 1,
    })
    // 12-07 装柜 1 个样本 5 天。
    expect(points[5]).toMatchObject({
      bucketStart: '2026-12-07',
      receiveToDepartAvgDays: '5.00',
      receiveToDepartSampleCount: 1,
    })
    // 12-09 签收 1 个样本 5 天。
    expect(points[7]).toMatchObject({
      bucketStart: '2026-12-09',
      departToDeliverAvgDays: '5.00',
      departToDeliverP50Days: '5.00',
      departToDeliverP90Days: '5.00',
      departToDeliverSampleCount: 1,
    })
    // 12-11 签收 1 个样本 5 天（海快 12-06 → 12-11）。
    expect(points[9]).toMatchObject({
      bucketStart: '2026-12-11',
      departToDeliverAvgDays: '5.00',
      departToDeliverSampleCount: 1,
    })
    // 12-12 签收 1 个样本 5 天（装柜 12-07 → 12-12）。
    expect(points[10]).toMatchObject({
      bucketStart: '2026-12-12',
      departToDeliverAvgDays: '5.00',
      departToDeliverSampleCount: 1,
    })
    expect(points).toHaveLength(11)

    const stats = buildShipmentReportTimelinessTrendPoints(
      [{
        key: '2026-12-09',
        bucketStart: '2026-12-09',
        bucketEnd: '2026-12-09',
      }],
      [
        // 到仓完成于 12-09：3 个 1 天样本；负时序样本排除。
        timelineFact({
          id: 'a1',
          shippedAt: new Date('2026-12-08T00:00:00.000Z'),
          warehouseReceivedAt: new Date('2026-12-09T00:00:00.000Z'),
        }),
        timelineFact({
          id: 'a2',
          shippedAt: new Date('2026-12-08T00:00:00.000Z'),
          warehouseReceivedAt: new Date('2026-12-09T00:00:00.000Z'),
        }),
        timelineFact({
          id: 'a3',
          shippedAt: new Date('2026-12-08T00:00:00.000Z'),
          warehouseReceivedAt: new Date('2026-12-09T00:00:00.000Z'),
        }),
        timelineFact({
          id: 'a-negative',
          shippedAt: new Date('2026-12-10T00:00:00.000Z'),
          warehouseReceivedAt: new Date('2026-12-09T00:00:00.000Z'),
        }),
        // 装柜完成于 12-09：1 天、2 天两个样本；负时序样本排除。
        timelineFact({
          id: 'b1',
          warehouseReceivedAt: new Date('2026-12-08T00:00:00.000Z'),
          loadedAt: new Date('2026-12-09T00:00:00.000Z'),
          containerLoadingDate: '2026-12-09',
        }),
        timelineFact({
          id: 'b2',
          warehouseReceivedAt: new Date('2026-12-07T00:00:00.000Z'),
          loadedAt: new Date('2026-12-09T00:00:00.000Z'),
          containerLoadingDate: '2026-12-09',
        }),
        timelineFact({
          id: 'b-negative',
          warehouseReceivedAt: new Date('2026-12-13T00:00:00.000Z'),
          loadedAt: new Date('2026-12-09T00:00:00.000Z'),
          containerLoadingDate: '2026-12-09',
        }),
      ],
      'day',
    )
    expect(stats[0]).toMatchObject({
      shipToReceiveAvgDays: '1.00',
      shipToReceiveP50Days: '1.00',
      shipToReceiveP90Days: '1.00',
      shipToReceiveSampleCount: 3,
      receiveToDepartAvgDays: '1.50',
      receiveToDepartP50Days: '1.50',
      receiveToDepartP90Days: '1.90',
      receiveToDepartSampleCount: 2,
      departToDeliverAvgDays: null,
      departToDeliverSampleCount: 0,
    })
  })

  it('summarizes current storage snapshot by origin scope and excludes claimed or voided records', () => {
    const facts = [
      storageFact({ id: 'a', status: 'IN_STORAGE', quantity: 2, locationScope: 'OVERSEAS', warehouseValue: 'RF_TZ' }),
      storageFact({ id: 'b', status: 'RESERVED', quantity: 3, locationScope: 'OVERSEAS', warehouseValue: 'RF_TZ', warehouseLabel: '台中海外仓' }),
      storageFact({ id: 'c', status: 'IN_STORAGE', quantity: 1, locationScope: 'MAINLAND', warehouseValue: 'B5' }),
      storageFact({ id: 'd', status: 'CLAIMED', quantity: 9, locationScope: 'OVERSEAS', warehouseValue: 'RF_TZ' }),
      storageFact({ id: 'e', status: 'VOIDED', quantity: 9, locationScope: 'MAINLAND', warehouseValue: 'B5' }),
    ]
    expect(buildShipmentReportStorageOverview(facts, new Map([['MAINLAND:B5', '深圳 B5 仓']]))).toEqual({
      totalShipmentCount: 3,
      totalQuantity: 6,
      items: [
        {
          locationScope: 'OVERSEAS',
          warehouseValue: 'RF_TZ',
          warehouseLabel: '台中海外仓',
          shipmentCount: 2,
          quantity: 5,
        },
        {
          locationScope: 'MAINLAND',
          warehouseValue: 'B5',
          warehouseLabel: '深圳 B5 仓',
          shipmentCount: 1,
          quantity: 1,
        },
      ],
    })
  })

  it('splits storage flow trend by release and claim date in Shanghai days', () => {
    const buckets = enumerateShipmentReportBuckets('2026-12-01', '2026-12-02', 'day')
    expect(buildShipmentReportStorageTrendPoints(
      buckets,
      [
        storageFact({
          id: 'released-only',
          status: 'IN_STORAGE',
          quantity: 2,
          createdAt: new Date('2026-11-30T16:00:00.000Z'), // 上海 12-01
        }),
        storageFact({
          id: 'released-claimed',
          status: 'CLAIMED',
          quantity: 3,
          createdAt: new Date('2026-12-01T16:00:00.000Z'), // 上海 12-02
          claimedAt: new Date('2026-12-02T16:00:00.000Z'), // 上海 12-03（范围外）
        }),
        storageFact({
          id: 'claimed-later-in-range',
          status: 'CLAIMED',
          quantity: 5,
          createdAt: new Date('2026-11-20T00:00:00.000Z'), // 范围外
          claimedAt: new Date('2026-12-01T03:00:00.000Z'), // 上海 12-01
        }),
        storageFact({
          id: 'voided',
          status: 'VOIDED',
          quantity: 9,
          createdAt: new Date('2026-12-01T03:00:00.000Z'),
        }),
      ],
      'day',
    )).toEqual([
      {
        bucketStart: '2026-12-01',
        bucketEnd: '2026-12-01',
        releasedShipmentCount: 1,
        releasedQuantity: 2,
        claimedShipmentCount: 1,
        claimedQuantity: 5,
      },
      {
        bucketStart: '2026-12-02',
        bucketEnd: '2026-12-02',
        releasedShipmentCount: 1,
        releasedQuantity: 3,
        claimedShipmentCount: 0,
        claimedQuantity: 0,
      },
    ])
  })
})
