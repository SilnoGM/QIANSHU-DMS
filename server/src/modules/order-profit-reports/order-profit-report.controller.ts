import { Controller, Get, HttpStatus, Query } from '@nestjs/common'
import { ApiTags } from '@nestjs/swagger'

import { ApiApplicationContract } from '../../openapi/api-contract.decorator'
import { ApiContractResponse } from '../../openapi/contract-response.decorator'
import { RequirePermissions } from '../auth/decorators/auth.decorators'
import { CurrentUserId } from '../auth/decorators/current-user-id.decorator'
import {
  OrderProfitReportIssuerOptionsDto,
  OrderProfitReportOrderListQueryDto,
  OrderProfitReportOrderPageDto,
  OrderProfitReportOverviewDto,
  OrderProfitReportOverviewQueryDto,
} from './order-profit-report.dto'
import {
  OrderProfitReportQueryService,
  type OrderProfitReportIssuerOptions,
  type OrderProfitReportOrderPage,
  type OrderProfitReportOverview,
} from './order-profit-report-query.service'

const ORDER_PROFIT_REPORT_READ_PERMISSION = 'sales-orders:read'
const READ_FORBIDDEN_ERRORS = ['FORBIDDEN', 'PASSWORD_CHANGE_REQUIRED'] as const

/** 订单利润报表接口：概览、分页列表与出单人选项，全部只读并复用销售单读权限。 */
@ApiTags('order-profit-reports')
@Controller('order-profit-reports')
export class OrderProfitReportController {
  constructor(private readonly queries: OrderProfitReportQueryService) {}

  @Get('overview')
  @RequirePermissions(ORDER_PROFIT_REPORT_READ_PERMISSION)
  @ApiContractResponse({ status: HttpStatus.OK, type: OrderProfitReportOverviewDto })
  @ApiApplicationContract({
    summary: '查询订单利润报表概览',
    description: '返回已完成订单的收入、五项成本、毛利指标、趋势、成本结构、毛利率分布与出单人排行。',
    operationId: 'order_profit_reports_overview',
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
  /** 查询已完成订单的利润概览与图表数据。 */
  overview(
    @Query() query: OrderProfitReportOverviewQueryDto,
    @CurrentUserId() actorUserId: string,
  ): Promise<OrderProfitReportOverview> {
    return this.queries.overview(query, actorUserId)
  }

  @Get('orders')
  @RequirePermissions(ORDER_PROFIT_REPORT_READ_PERMISSION)
  @ApiContractResponse({ status: HttpStatus.OK, type: OrderProfitReportOrderPageDto })
  @ApiApplicationContract({
    summary: '分页查询订单利润列表',
    description: '按每张已完成销售单返回收入、五项成本、毛利与核算状态，支持核算状态、异常与亏损筛选以及服务端排序分页。',
    operationId: 'order_profit_reports_orders',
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
  /** 分页查询订单利润明细列表。 */
  orders(
    @Query() query: OrderProfitReportOrderListQueryDto,
    @CurrentUserId() actorUserId: string,
  ): Promise<OrderProfitReportOrderPage> {
    return this.queries.orders(query, actorUserId)
  }

  @Get('issuer-options')
  @RequirePermissions(ORDER_PROFIT_REPORT_READ_PERMISSION)
  @ApiContractResponse({ status: HttpStatus.OK, type: OrderProfitReportIssuerOptionsDto })
  @ApiApplicationContract({
    summary: '查询订单利润报表出单人选项',
    description: '查询订单利润报表出单人可选项；本人数据范围固定返回不可选择。',
    operationId: 'order_profit_reports_issuer_options',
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
  ): Promise<OrderProfitReportIssuerOptions> {
    return this.queries.issuerOptions(actorUserId)
  }
}
