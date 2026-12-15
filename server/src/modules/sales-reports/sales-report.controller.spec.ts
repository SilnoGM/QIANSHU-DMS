import { Reflector } from '@nestjs/core'

import { REQUIRED_PERMISSIONS_METADATA } from '../auth/decorators/auth.decorators'
import { SalesReportController } from './sales-report.controller'
import { SalesReportQueryService } from './sales-report-query.service'

describe('SalesReportController contract', () => {
  it('requires sales order read permission for both report endpoints', () => {
    const reflector = new Reflector()
    expect(reflector.get(
      REQUIRED_PERMISSIONS_METADATA,
      SalesReportController.prototype.overview,
    )).toEqual(['sales-orders:read'])
    expect(reflector.get(
      REQUIRED_PERMISSIONS_METADATA,
      SalesReportController.prototype.issuerOptions,
    )).toEqual(['sales-orders:read'])
  })

  it('delegates to the query service with the trusted actor id', async () => {
    const queries = {
      overview: jest.fn().mockResolvedValue({}),
      issuerOptions: jest.fn().mockResolvedValue({ canSelectIssuer: false, items: [] }),
    }
    const controller = new SalesReportController(
      queries as unknown as SalesReportQueryService,
    )
    const query = { dateFrom: '2026-12-01', dateTo: '2026-12-02' }

    await controller.overview(query, 'actor-1')
    await controller.issuerOptions('actor-1')

    expect(queries.overview).toHaveBeenCalledWith(query, 'actor-1')
    expect(queries.issuerOptions).toHaveBeenCalledWith('actor-1')
  })
})
