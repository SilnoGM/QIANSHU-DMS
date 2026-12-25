import { Controller, Get, HttpStatus, Query } from '@nestjs/common'
import { ApiTags } from '@nestjs/swagger'

import { ApiApplicationContract } from '../../openapi/api-contract.decorator'
import { ApiContractResponse } from '../../openapi/contract-response.decorator'
import { RequireAnyPermissions } from '../auth/decorators/auth.decorators'
import { CurrentUserId } from '../auth/decorators/current-user-id.decorator'
import {
  DailyOperationsReportIssuerOptionsDto,
  DailyOperationsReportOverviewDto,
  DailyOperationsReportOverviewQueryDto,
} from './daily-operations-report.dto'
import { DAILY_OPERATIONS_REPORT_READ_PERMISSIONS } from './daily-operations-report.logic'
import {
  DailyOperationsReportQueryService,
  type DailyOperationsReportIssuerOptions,
  type DailyOperationsReportOverview,
} from './daily-operations-report-query.service'

const READ_FORBIDDEN_ERRORS = ['FORBIDDEN', 'PASSWORD_CHANGE_REQUIRED'] as const

/** 日常运营报表接口：四类费用概览与运营筛选选项，全部只读。 */
@ApiTags('daily-operations-reports')
@Controller('daily-operations-reports')
export class DailyOperationsReportController {
  constructor(private readonly queries: DailyOperationsReportQueryService) {}

  @Get('overview')
  @RequireAnyPermissions(...DAILY_OPERATIONS_REPORT_READ_PERMISSIONS)
  @ApiContractResponse({ status: HttpStatus.OK, type: DailyOperationsReportOverviewDto })
  @ApiApplicationContract({
    summary: '查询日常运营报表概览',
    description: '返回开发票、广告费、静态节点与各种杂费的 CNY 费用指标、公司/个人承担、趋势与杂费类别分布。',
    operationId: 'daily_operations_reports_overview',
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
  /** 查询日常运营报表概览。 */
  overview(
    @Query() query: DailyOperationsReportOverviewQueryDto,
    @CurrentUserId() actorUserId: string,
  ): Promise<DailyOperationsReportOverview> {
    return this.queries.overview(query, actorUserId)
  }

  @Get('issuer-options')
  @RequireAnyPermissions(...DAILY_OPERATIONS_REPORT_READ_PERMISSIONS)
  @ApiContractResponse({ status: HttpStatus.OK, type: DailyOperationsReportIssuerOptionsDto })
  @ApiApplicationContract({
    summary: '查询日常运营报表运营选项',
    description: '查询日常运营报表可筛选的运营人员；本人数据范围固定返回不可选择。',
    operationId: 'daily_operations_reports_issuer_options',
    session: 'required',
    authorization: true,
    badRequest: true,
    validation: true,
    privateNoStore: true,
    errors: [
      { status: 403, codes: [...READ_FORBIDDEN_ERRORS] },
    ],
  })
  /** 查询运营筛选可选项。 */
  issuerOptions(
    @CurrentUserId() actorUserId: string,
  ): Promise<DailyOperationsReportIssuerOptions> {
    return this.queries.issuerOptions(actorUserId)
  }
}
