import { Body, Controller, Get, HttpCode, HttpStatus, Param, Patch, Post, Query, Req } from '@nestjs/common'
import { ApiOperation, ApiBody, ApiConsumes, ApiTags } from '@nestjs/swagger'

import { getRequestId } from '../../infrastructure/http/request-id.middleware'
import { ApiApplicationContract } from '../../openapi/api-contract.decorator'
import type { ApiContractErrorOptions } from '../../openapi/contract-metadata'
import { ApiContractResponse } from '../../openapi/contract-response.decorator'
import { getRequestAuthContext } from '../auth/auth-context'
import { RequirePermissions } from '../auth/decorators/auth.decorators'
import { SEA_EXPRESS_PERMISSIONS, vendorFromPath } from './sea-express.contract'
import {
  DispatchSeaExpressDto,
  SeaExpressBillImportResultDto,
  SeaExpressLinkRowDto,
  SeaExpressRowDto,
  SeaExpressRowIdParamDto,
  SeaExpressRowListQueryDto,
  SeaExpressRowPageDto,
  SeaExpressReverseDto,
  SeaExpressRowUpdateDto,
  SeaExpressSettleDto,
  SeaExpressSettleResultDto,
  SeaExpressShipmentCandidateDto,
  SeaExpressShipmentCandidateQueryDto,
  SeaExpressVendorParamDto,
  VoidSeaExpressDto,
} from './sea-express.dto'
import { readSeaExpressBillUpload, type SeaExpressBillUploadRequest } from './sea-express-bill-multipart'
import { SeaExpressBillService } from './sea-express-bill.service'
import { SeaExpressDispatchService, type SeaExpressCommandContext } from './sea-express-dispatch.service'
import { SeaExpressQueryService } from './sea-express-query.service'
import { SeaExpressSettlementService } from './sea-express-settlement.service'

function contract(operationId: string, mutation = false, errors: ApiContractErrorOptions[] = []) {
  return ApiApplicationContract({
    operationId,
    session: 'required',
    authorization: true,
    csrf: mutation,
    badRequest: true,
    validation: true,
    privateNoStore: true,
    errors: [
      { status: 403, codes: ['FORBIDDEN', 'PASSWORD_CHANGE_REQUIRED', ...(mutation ? ['CSRF_REJECTED'] : [])] },
      { status: 422, codes: ['VALIDATION_FAILED', 'SEA_EXPRESS_VALIDATION_FAILED', 'SEA_EXPRESS_WAREHOUSE_NOT_ALLOWED', 'SEA_EXPRESS_SHIPMENT_NOT_RECEIVED'] },
      ...errors,
    ],
  })
}

function context(request: object): SeaExpressCommandContext {
  return { actorUserId: getRequestAuthContext(request).userId, requestId: getRequestId(request) }
}

const notFound: ApiContractErrorOptions = {
  status: 404,
  codes: ['SEA_EXPRESS_ROW_NOT_FOUND', 'SEA_EXPRESS_SHIPMENT_NOT_FOUND'],
}
const conflict: ApiContractErrorOptions = {
  status: 409,
  codes: [
    'SEA_EXPRESS_ALREADY_DISPATCHED',
    'SEA_EXPRESS_STATE_CHANGED',
    'SEA_EXPRESS_STATUS_NOT_ALLOWED',
    'SEA_EXPRESS_SHIPMENT_IN_STORAGE',
  ],
}

/**
 * 海快出货与对账。顺联航（slh）与优集（youji）使用两张独立表，
 * 路由用 vendor 区分，服务层不做跨渠道回退。
 */
@ApiTags('sea-express')
@Controller('sea-express')
export class SeaExpressController {
  constructor(
    private readonly queries: SeaExpressQueryService,
    private readonly dispatchService: SeaExpressDispatchService,
    private readonly billService: SeaExpressBillService,
    private readonly settlementService: SeaExpressSettlementService,
  ) {}

  @ApiOperation({
    summary: '查询海运快运货件候选',
    description: '查询海运快运货件可选候选对象。',
  })
  @Get('shipment-candidates')
  @RequirePermissions(SEA_EXPRESS_PERMISSIONS.RECONCILE)
  @ApiContractResponse({ status: HttpStatus.OK, type: [SeaExpressShipmentCandidateDto] })
  @contract('sea_express_shipment_candidates')
  shipmentCandidates(@Query() query: SeaExpressShipmentCandidateQueryDto): Promise<SeaExpressShipmentCandidateDto[]> {
    return this.queries.shipmentCandidates(query.keyword)
  }

  @ApiOperation({
    summary: '查询海运快运行列表',
    description: '分页查询海运快运行，支持接口声明的筛选、分页与排序条件。',
  })
  @Get(':vendor/rows')
  @RequirePermissions(SEA_EXPRESS_PERMISSIONS.READ)
  @ApiContractResponse({ status: HttpStatus.OK, type: SeaExpressRowPageDto })
  @contract('sea_express_list_rows')
  list(
    @Param() params: SeaExpressVendorParamDto,
    @Query() query: SeaExpressRowListQueryDto,
  ): Promise<SeaExpressRowPageDto> {
    return this.queries.list(vendorFromPath(params.vendor), query)
  }

  @ApiOperation({
    summary: '查询海运快运行详情',
    description: '按请求标识查询海运快运行详情；受登录身份、操作权限与数据范围约束。',
  })
  @Get(':vendor/rows/:id')
  @RequirePermissions(SEA_EXPRESS_PERMISSIONS.READ)
  @ApiContractResponse({ status: HttpStatus.OK, type: SeaExpressRowDto })
  @contract('sea_express_get_row', false, [notFound])
  detail(@Param() params: SeaExpressRowIdParamDto): Promise<SeaExpressRowDto> {
    return this.queries.detail(vendorFromPath(params.vendor), params.id)
  }

  @ApiOperation({
    summary: '发出海运快运',
    description: '发出海运快运，记录发出事实并推进后续流转。',
  })
  @Post('dispatch')
  @RequirePermissions(SEA_EXPRESS_PERMISSIONS.DISPATCH)
  @HttpCode(HttpStatus.OK)
  @ApiContractResponse({ status: HttpStatus.OK, type: SeaExpressRowDto })
  @contract('sea_express_dispatch', true, [notFound, conflict])
  dispatch(
    @Body() dto: DispatchSeaExpressDto,
    @Req() request: object,
  ): Promise<SeaExpressRowDto> {
    return this.dispatchService.dispatch(context(request), dto)
  }

  @ApiOperation({
    summary: '作废海运快运行',
    description: '作废海运快运行，按业务规则校验并保留操作留痕。',
  })
  @Post(':vendor/rows/:id/void')
  @RequirePermissions(SEA_EXPRESS_PERMISSIONS.VOID)
  @HttpCode(HttpStatus.OK)
  @ApiContractResponse({ status: HttpStatus.OK, type: SeaExpressRowDto })
  @contract('sea_express_void_row', true, [notFound, conflict])
  void(
    @Param() params: SeaExpressRowIdParamDto,
    @Body() dto: VoidSeaExpressDto,
    @Req() request: object,
  ): Promise<SeaExpressRowDto> {
    return this.dispatchService.void(context(request), vendorFromPath(params.vendor), params.id, dto)
  }

  @ApiOperation({
    summary: '导入海运快运账单',
    description: '导入海运快运账单数据，按导入规则校验并返回处理结果。',
  })
  @Post(':vendor/bill-import')
  @RequirePermissions(SEA_EXPRESS_PERMISSIONS.RECONCILE)
  @HttpCode(HttpStatus.OK)
  @ApiConsumes('multipart/form-data')
  @ApiBody({ schema: { type: 'object', properties: { file: { type: 'string', format: 'binary', description: '上传文件内容。' } }, required: ['file'] } })
  @ApiContractResponse({ status: HttpStatus.OK, type: SeaExpressBillImportResultDto })
  @contract('sea_express_import_bill', true, [conflict])
  async importBill(
    @Param() params: SeaExpressVendorParamDto,
    @Req() request: object,
  ): Promise<SeaExpressBillImportResultDto> {
    const upload = await readSeaExpressBillUpload(request as unknown as SeaExpressBillUploadRequest)
    return this.billService.importBill(context(request), vendorFromPath(params.vendor), upload.fileName, upload.buffer)
  }

  @ApiOperation({
    summary: '更新海运快运行',
    description: '更新海运快运行；并发写操作按接口要求携带版本号，并返回更新后的数据。',
  })
  @Patch(':vendor/rows/:id')
  @RequirePermissions(SEA_EXPRESS_PERMISSIONS.RECONCILE)
  @ApiContractResponse({ status: HttpStatus.OK, type: SeaExpressRowDto })
  @contract('sea_express_update_row', true, [notFound, conflict])
  updateRow(
    @Param() params: SeaExpressRowIdParamDto,
    @Body() dto: SeaExpressRowUpdateDto,
    @Req() request: object,
  ): Promise<SeaExpressRowDto> {
    return this.billService.updateRow(context(request), vendorFromPath(params.vendor), params.id, dto)
  }

  @ApiOperation({
    summary: '关联海快账单行',
    description: '将海快账单行关联到指定货件，并校验匹配关系与归属。',
  })
  @Post(':vendor/rows/:id/link')
  @RequirePermissions(SEA_EXPRESS_PERMISSIONS.RECONCILE)
  @HttpCode(HttpStatus.OK)
  @ApiContractResponse({ status: HttpStatus.OK, type: SeaExpressRowDto })
  @contract('sea_express_link_row', true, [notFound, conflict])
  linkRow(
    @Param() params: SeaExpressRowIdParamDto,
    @Body() dto: SeaExpressLinkRowDto,
    @Req() request: object,
  ): Promise<SeaExpressRowDto> {
    return this.billService.linkRow(
      context(request),
      vendorFromPath(params.vendor),
      params.id,
      { shipmentId: dto.shipmentId, shipmentNo: dto.shipmentNo },
      dto.version,
    )
  }

  @ApiOperation({
    summary: '结算海运快运行',
    description: '结算海运快运行，按金额、币种与分摊口径写入结算结果。',
  })
  @Post(':vendor/rows/:id/settle')
  @RequirePermissions(SEA_EXPRESS_PERMISSIONS.SETTLE)
  @HttpCode(HttpStatus.OK)
  @ApiContractResponse({ status: HttpStatus.OK, type: SeaExpressSettleResultDto })
  @contract('sea_express_settle_row', true, [notFound, conflict])
  settle(
    @Param() params: SeaExpressRowIdParamDto,
    @Body() dto: SeaExpressSettleDto,
    @Req() request: object,
  ): Promise<SeaExpressSettleResultDto> {
    return this.settlementService.settle(context(request), vendorFromPath(params.vendor), params.id, dto)
  }

  @ApiOperation({
    summary: '冲正海运快运结算',
    description: '冲正海运快运结算，按原业务单据生成反向资金或账务记录。',
  })
  @Post(':vendor/rows/:id/settle-reverse')
  @RequirePermissions(SEA_EXPRESS_PERMISSIONS.SETTLE_REVERSE)
  @HttpCode(HttpStatus.OK)
  @ApiContractResponse({ status: HttpStatus.OK, type: SeaExpressRowDto })
  @contract('sea_express_reverse_settlement', true, [notFound, conflict])
  reverseSettlement(
    @Param() params: SeaExpressRowIdParamDto,
    @Body() dto: SeaExpressReverseDto,
    @Req() request: object,
  ): Promise<SeaExpressRowDto> {
    return this.settlementService.reverse(context(request), vendorFromPath(params.vendor), params.id, dto)
  }
}
