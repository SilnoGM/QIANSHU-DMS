import { Controller, Get, HttpStatus, Query } from '@nestjs/common'
import { ApiTags } from '@nestjs/swagger'

import { ApiApplicationContract } from '../../openapi/api-contract.decorator'
import { ApiContractResponse } from '../../openapi/contract-response.decorator'
import { RequireAnyPermissions } from '../auth/decorators/auth.decorators'
import { CurrentUserId } from '../auth/decorators/current-user-id.decorator'
import {
  PurchaseReportBuyerOptionsDto,
  PurchaseReportOverviewDto,
  PurchaseReportOverviewQueryDto,
} from './purchase-report.dto'
import {
  PurchaseReportQueryService,
  type PurchaseReportBuyerOptions,
  type PurchaseReportOverview,
} from './purchase-report-query.service'

const PURCHASE_REPORT_ANY_PERMISSIONS = [
  'purchase-orders:read',
  'purchase-orders:payment',
] as const
const READ_FORBIDDEN_ERRORS = ['FORBIDDEN', 'PASSWORD_CHANGE_REQUIRED'] as const

@ApiTags('purchase-reports')
@Controller('purchase-reports')
export class PurchaseReportController {
  constructor(private readonly queries: PurchaseReportQueryService) {}

  @Get('overview')
  @RequireAnyPermissions(...PURCHASE_REPORT_ANY_PERMISSIONS)
  @ApiContractResponse({ status: HttpStatus.OK, type: PurchaseReportOverviewDto })
  @ApiApplicationContract({
    summary: '查询采购报表概览',
    description: '返回采购报表概览指标与汇总信息。',
    operationId: 'purchase_reports_overview',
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
    @Query() query: PurchaseReportOverviewQueryDto,
    @CurrentUserId() actorUserId: string,
  ): Promise<PurchaseReportOverview> {
    return this.queries.overview(query, actorUserId)
  }

  @Get('buyer-options')
  @RequireAnyPermissions(...PURCHASE_REPORT_ANY_PERMISSIONS)
  @ApiContractResponse({ status: HttpStatus.OK, type: PurchaseReportBuyerOptionsDto })
  @ApiApplicationContract({
    summary: '查询采购报表采购经办人选项',
    description: '查询采购报表采购经办人可选项，供表单与筛选器使用。',
    operationId: 'purchase_reports_buyer_options',
    session: 'required',
    authorization: true,
    badRequest: true,
    privateNoStore: true,
    errors: [
      { status: 403, codes: [...READ_FORBIDDEN_ERRORS] },
    ],
  })
  buyerOptions(
    @CurrentUserId() actorUserId: string,
  ): Promise<PurchaseReportBuyerOptions> {
    return this.queries.buyerOptions(actorUserId)
  }
}
