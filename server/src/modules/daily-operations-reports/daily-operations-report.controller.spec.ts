import { Reflector } from '@nestjs/core'

import { REQUIRED_ANY_PERMISSIONS_METADATA } from '../auth/decorators/auth.decorators'
import { DailyOperationsReportController } from './daily-operations-report.controller'
import { DAILY_OPERATIONS_REPORT_READ_PERMISSIONS } from './daily-operations-report.logic'
import type { DailyOperationsReportQueryService } from './daily-operations-report-query.service'

describe('DailyOperationsReportController contract', () => {
  it('requires any supported expense read permission for both endpoints', () => {
    const reflector = new Reflector()
    expect(reflector.get(
      REQUIRED_ANY_PERMISSIONS_METADATA,
      DailyOperationsReportController.prototype.overview,
    )).toEqual([...DAILY_OPERATIONS_REPORT_READ_PERMISSIONS])
    expect(reflector.get(
      REQUIRED_ANY_PERMISSIONS_METADATA,
      DailyOperationsReportController.prototype.issuerOptions,
    )).toEqual([...DAILY_OPERATIONS_REPORT_READ_PERMISSIONS])
    expect(DAILY_OPERATIONS_REPORT_READ_PERMISSIONS).toEqual(expect.arrayContaining([
      'invoice-requests:read',
      'advertising-recharges:read-self',
      'advertising-recharges:read',
      'proxy-node-renewals:read-self',
      'proxy-node-renewals:read',
      'operating-misc-expenses:read',
      'operating-misc-expenses:read-self',
    ]))
  })

  it('delegates to the query service with the trusted actor id', async () => {
    const queries = {
      overview: jest.fn().mockResolvedValue({}),
      issuerOptions: jest.fn().mockResolvedValue({ canSelectIssuer: false, items: [] }),
    }
    const controller = new DailyOperationsReportController(
      queries as unknown as DailyOperationsReportQueryService,
    )
    const query = { dateFrom: '2026-12-01', dateTo: '2026-12-02' }

    await controller.overview(query, 'actor-1')
    await controller.issuerOptions('actor-1')

    expect(queries.overview).toHaveBeenCalledWith(query, 'actor-1')
    expect(queries.issuerOptions).toHaveBeenCalledWith('actor-1')
  })
})
