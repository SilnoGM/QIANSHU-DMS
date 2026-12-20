import { Controller, Get, HttpStatus, Query } from '@nestjs/common'
import { ApiTags } from '@nestjs/swagger'

import { ApiApplicationContract } from '../../openapi/api-contract.decorator'
import { ApiContractResponse } from '../../openapi/contract-response.decorator'
import { RequireAnyPermissions } from '../auth/decorators/auth.decorators'
import { CurrentUserId } from '../auth/decorators/current-user-id.decorator'
import {
  ShipmentReportIssuerOptionsDto,
  ShipmentReportOverviewDto,
  ShipmentReportOverviewQueryDto,
} from './shipment-report.dto'
import {
  ShipmentReportQueryService,
  type ShipmentReportIssuerOptions,
  type ShipmentReportOverview,
} from './shipment-report-query.service'

const SHIPMENT_REPORT_ANY_PERMISSIONS = [
  'purchase-orders:read',
  'purchase-orders:payment',
] as const
const READ_FORBIDDEN_ERRORS = ['FORBIDDEN', 'PASSWORD_CHANGE_REQUIRED'] as const

@ApiTags('shipment-reports')
@Controller('shipment-reports')
export class ShipmentReportController {
  constructor(private readonly queries: ShipmentReportQueryService) {}

  @Get('overview')
  @RequireAnyPermissions(...SHIPMENT_REPORT_ANY_PERMISSIONS)
  @ApiContractResponse({ status: HttpStatus.OK, type: ShipmentReportOverviewDto })
  @ApiApplicationContract({
    summary: '查询货件报表概览',
    description: '返回货件报表概览指标与汇总信息。',
    operationId: 'shipment_reports_overview',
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
    @Query() query: ShipmentReportOverviewQueryDto,
    @CurrentUserId() actorUserId: string,
  ): Promise<ShipmentReportOverview> {
    return this.queries.overview(query, actorUserId)
  }

  @Get('issuer-options')
  @RequireAnyPermissions(...SHIPMENT_REPORT_ANY_PERMISSIONS)
  @ApiContractResponse({ status: HttpStatus.OK, type: ShipmentReportIssuerOptionsDto })
  @ApiApplicationContract({
    summary: '查询货件报表出单人选项',
    description: '查询货件报表出单人可选项，供表单与筛选器使用。',
    operationId: 'shipment_reports_issuer_options',
    session: 'required',
    authorization: true,
    badRequest: true,
    validation: true,
    privateNoStore: true,
    errors: [
      { status: 403, codes: [...READ_FORBIDDEN_ERRORS] },
    ],
  })
  issuerOptions(
    @CurrentUserId() actorUserId: string,
  ): Promise<ShipmentReportIssuerOptions> {
    return this.queries.issuerOptions(actorUserId)
  }
}
