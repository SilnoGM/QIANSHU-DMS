import { Controller, Get, HttpStatus, Query } from '@nestjs/common'
import { ApiTags } from '@nestjs/swagger'

import { ApiApplicationContract } from '../../openapi/api-contract.decorator'
import { ApiContractResponse } from '../../openapi/contract-response.decorator'
import { RequirePermissions } from '../auth/decorators/auth.decorators'
import { CurrentUserId } from '../auth/decorators/current-user-id.decorator'
import {
  SalesReportIssuerOptionsDto,
  SalesReportOverviewDto,
  SalesReportOverviewQueryDto,
} from './sales-report.dto'
import {
  SalesReportQueryService,
  type SalesReportIssuerOptions,
  type SalesReportOverview,
} from './sales-report-query.service'

const SALES_REPORT_READ_PERMISSION = 'sales-orders:read'
const READ_FORBIDDEN_ERRORS = ['FORBIDDEN', 'PASSWORD_CHANGE_REQUIRED'] as const

@ApiTags('sales-reports')
@Controller('sales-reports')
export class SalesReportController {
  constructor(private readonly queries: SalesReportQueryService) {}

  @Get('overview')
  @RequirePermissions(SALES_REPORT_READ_PERMISSION)
  @ApiContractResponse({ status: HttpStatus.OK, type: SalesReportOverviewDto })
  @ApiApplicationContract({
    summary: '查询销售报表概览',
    description: '返回销售报表概览指标与汇总信息。',
    operationId: 'sales_reports_overview',
    session: 'required',
    authorization: true,
    badRequest: true,
    validation: true,
    privateNoStore: true,
    errors: [
      { status: 403, codes: [...READ_FORBIDDEN_ERRORS] },
      { status: 422, codes: ['VALIDATION_FAILED'] },
    ],
  })
  overview(
    @Query() query: SalesReportOverviewQueryDto,
    @CurrentUserId() actorUserId: string,
  ): Promise<SalesReportOverview> {
    return this.queries.overview(query, actorUserId)
  }

  @Get('issuer-options')
  @RequirePermissions(SALES_REPORT_READ_PERMISSION)
  @ApiContractResponse({ status: HttpStatus.OK, type: SalesReportIssuerOptionsDto })
  @ApiApplicationContract({
    summary: '查询销售报表出单人选项',
    description: '查询销售报表出单人可选项，供表单与筛选器使用。',
    operationId: 'sales_reports_issuer_options',
    session: 'required',
    authorization: true,
    badRequest: true,
    privateNoStore: true,
    errors: [
      { status: 403, codes: [...READ_FORBIDDEN_ERRORS] },
    ],
  })
  issuerOptions(
    @CurrentUserId() actorUserId: string,
  ): Promise<SalesReportIssuerOptions> {
    return this.queries.issuerOptions(actorUserId)
  }
}
