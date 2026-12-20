import { Reflector } from '@nestjs/core'

import { REQUIRED_PERMISSIONS_METADATA } from '../auth/decorators/auth.decorators'
import { OrderProfitReportController } from './order-profit-report.controller'
import { OrderProfitReportQueryService } from './order-profit-report-query.service'

describe('OrderProfitReportController contract', () => {
  it('requires sales order read permission for all report endpoints', () => {
    const reflector = new Reflector()
    for (const method of ['overview', 'orders', 'issuerOptions'] as const) {
      expect(reflector.get(
        REQUIRED_PERMISSIONS_METADATA,
        OrderProfitReportController.prototype[method],
      )).toEqual(['sales-orders:read'])
    }
  })

  it('delegates to the query service with the trusted actor id', async () => {
    const queries = {
      overview: jest.fn().mockResolvedValue({}),
      orders: jest.fn().mockResolvedValue({ items: [], total: 0, page: 1, pageSize: 20 }),
      issuerOptions: jest.fn().mockResolvedValue({ canSelectIssuer: false, items: [] }),
    }
    const controller = new OrderProfitReportController(
      queries as unknown as OrderProfitReportQueryService,
    )
    const query = { dateFrom: '2026-12-01', dateTo: '2026-12-02' }
    const listQuery = { ...query, page: 1, pageSize: 20 }

    await controller.overview(query, 'actor-1')
    await controller.orders(listQuery, 'actor-1')
    await controller.issuerOptions('actor-1')

    expect(queries.overview).toHaveBeenCalledWith(query, 'actor-1')
    expect(queries.orders).toHaveBeenCalledWith(listQuery, 'actor-1')
    expect(queries.issuerOptions).toHaveBeenCalledWith('actor-1')
  })
})
