import { Body, Controller, Get, HttpCode, HttpStatus, Param, Post, Query, Req } from '@nestjs/common'
import { ApiTags } from '@nestjs/swagger'

import { getRequestId } from '../../../infrastructure/http/request-id.middleware'
import { ApiApplicationContract } from '../../../openapi/api-contract.decorator'
import { ApiContractResponse } from '../../../openapi/contract-response.decorator'
import { getRequestAuthContext } from '../../auth/auth-context'
import { CurrentUserId, resolveDataScopeActor } from '../../auth/decorators/current-user-id.decorator'
import { RequirePermissions } from '../../auth/decorators/auth.decorators'
import { PurchaseShipmentDeliverRequestDto, PurchaseShipmentDeliverResultDto, PurchaseShipmentDetailDto, PurchaseShipmentFilterDto, PurchaseShipmentIdParamDto, PurchaseShipmentListQueryDto, PurchaseShipmentPageDto, PurchaseShipmentStatusCountsDto, PurchaseShipmentWarehouseMoveRequestDto } from './purchase-shipment.dto'
import { PurchaseShipmentDeliveryService } from './purchase-shipment-delivery.service'
import { PurchaseShipmentQueryService } from './purchase-shipment-query.service'
import { PurchaseShipmentWarehouseMoveService } from './purchase-shipment-warehouse-move.service'
import { CreateShipmentLoadGroupDto, ReleaseShipmentLoadGroupDto, ShipmentLoadGroupDto, ShipmentLoadGroupIdParamDto } from './shipment-load-group.dto'
import { ShipmentLoadGroupService } from './shipment-load-group.service'

@ApiTags('purchase-order-parts')
@Controller('purchase-order-parts')
export class PurchaseShipmentController {
  constructor(
    private readonly queries: PurchaseShipmentQueryService,
    private readonly deliveries: PurchaseShipmentDeliveryService,
    private readonly loadGroups: ShipmentLoadGroupService,
    private readonly warehouseMoves: PurchaseShipmentWarehouseMoveService,
  ) {}

  @Get()
  @RequirePermissions('purchase-orders:read')
  @ApiContractResponse({ status: HttpStatus.OK, type: PurchaseShipmentPageDto })
  @ApiApplicationContract({
    summary: '查询采购货件列表',
    description: '分页查询采购货件，支持接口声明的筛选、分页与排序条件。',
    operationId: 'purchase_shipments_list', session: 'required', authorization: true, badRequest: true, validation: true, privateNoStore: true,
    errors: [{ status: 403, codes: ['FORBIDDEN', 'PASSWORD_CHANGE_REQUIRED'] }, { status: 422, codes: ['VALIDATION_FAILED'] }],
  })
  list(
    @Query() query: PurchaseShipmentListQueryDto,
    @CurrentUserId() actorUserId: string = resolveDataScopeActor(),
  ): Promise<PurchaseShipmentPageDto> {
    return this.queries.list(query, actorUserId)
  }

  @Get('status-counts')
  @RequirePermissions('purchase-orders:read')
  @ApiContractResponse({ status: HttpStatus.OK, type: PurchaseShipmentStatusCountsDto })
  @ApiApplicationContract({
    summary: '查询采购货件状态统计',
    description: '按状态统计采购货件数量，返回各状态计数。',
    operationId: 'purchase_shipments_status_counts', session: 'required', authorization: true, badRequest: true, validation: true, privateNoStore: true,
    errors: [{ status: 403, codes: ['FORBIDDEN', 'PASSWORD_CHANGE_REQUIRED'] }, { status: 422, codes: ['VALIDATION_FAILED'] }],
  })
  statusCounts(
    @Query() query: PurchaseShipmentFilterDto,
    @CurrentUserId() actorUserId: string = resolveDataScopeActor(),
  ): Promise<PurchaseShipmentStatusCountsDto> {
    return this.queries.statusCounts(query, actorUserId)
  }

  @Get(':partId')
  @RequirePermissions('purchase-orders:read')
  @ApiContractResponse({ status: HttpStatus.OK, type: PurchaseShipmentDetailDto })
  @ApiApplicationContract({
    summary: '查询采购货件详情',
    description: '按请求标识查询采购货件详情。',
    operationId: 'purchase_shipments_detail', session: 'required', authorization: true, badRequest: true, validation: true, resourceLocator: true, privateNoStore: true,
    errors: [{ status: 403, codes: ['FORBIDDEN', 'PASSWORD_CHANGE_REQUIRED'] }, { status: 404, codes: ['PURCHASE_ORDER_PART_NOT_FOUND'] }, { status: 422, codes: ['VALIDATION_FAILED'] }],
  })
  detail(
    @Param() params: PurchaseShipmentIdParamDto,
    @CurrentUserId() actorUserId: string = resolveDataScopeActor(),
  ): Promise<PurchaseShipmentDetailDto> {
    return this.queries.getById(params.partId, actorUserId)
  }

  @Post('load-groups')
  @HttpCode(HttpStatus.OK)
  @RequirePermissions('purchase-orders:update')
  @ApiContractResponse({ status: HttpStatus.OK, type: ShipmentLoadGroupDto })
  @ApiApplicationContract({
    summary: '创建货件装载组',
    description: '创建货件装载组；请求字段按 DTO 校验，成功后返回创建结果。',
    operationId: 'shipment_load_groups_create', session: 'required', authorization: true, csrf: true, badRequest: true,
    conflict: true, validation: true, privateNoStore: true,
    errors: [
      { status: 403, codes: ['CSRF_REJECTED', 'FORBIDDEN', 'PASSWORD_CHANGE_REQUIRED'] },
      { status: 404, codes: ['SHIPMENT_LOAD_GROUP_NOT_FOUND'] },
      { status: 409, codes: ['SHIPMENT_LOAD_GROUP_IDEMPOTENCY_CONFLICT', 'SHIPMENT_LOAD_GROUP_MEMBER_CONFLICT', 'SHIPMENT_LOAD_GROUP_STATE_CHANGED'] },
      { status: 422, codes: ['SHIPMENT_LOAD_GROUP_NOT_ALLOWED', 'VALIDATION_FAILED'] },
    ],
  })
  createLoadGroup(
    @Body() dto: CreateShipmentLoadGroupDto,
    @Req() request: object,
  ): Promise<ShipmentLoadGroupDto> {
    return this.loadGroups.create(
      { actorUserId: getRequestAuthContext(request).userId, requestId: getRequestId(request) },
      dto,
    )
  }

  @Post('load-groups/:groupId/release')
  @HttpCode(HttpStatus.OK)
  @RequirePermissions('purchase-orders:update')
  @ApiContractResponse({ status: HttpStatus.OK, type: ShipmentLoadGroupDto })
  @ApiApplicationContract({
    summary: '放行货件装载组',
    description: '放行货件装载组，按业务规则校验并更新后续流转状态。',
    operationId: 'shipment_load_groups_release', session: 'required', authorization: true, csrf: true, badRequest: true,
    resourceLocator: true, conflict: true, validation: true, privateNoStore: true,
    errors: [
      { status: 403, codes: ['CSRF_REJECTED', 'FORBIDDEN', 'PASSWORD_CHANGE_REQUIRED'] },
      { status: 404, codes: ['SHIPMENT_LOAD_GROUP_NOT_FOUND'] },
      { status: 409, codes: ['SHIPMENT_LOAD_GROUP_LOADED', 'SHIPMENT_LOAD_GROUP_STATE_CHANGED'] },
      { status: 422, codes: ['VALIDATION_FAILED'] },
    ],
  })
  releaseLoadGroup(
    @Param() params: ShipmentLoadGroupIdParamDto,
    @Body() dto: ReleaseShipmentLoadGroupDto,
    @Req() request: object,
  ): Promise<ShipmentLoadGroupDto> {
    return this.loadGroups.release(
      { actorUserId: getRequestAuthContext(request).userId, requestId: getRequestId(request) },
      params.groupId,
      dto,
    )
  }

  @Post(':partId/warehouse-moves')
  @HttpCode(HttpStatus.OK)
  @RequirePermissions('purchase-orders:warehouse-move')
  @ApiContractResponse({ status: HttpStatus.OK, type: PurchaseShipmentDetailDto })
  @ApiApplicationContract({
    summary: '移动采购货件仓库',
    description: '移动采购货件仓库，校验来源与目标归属后更新位置。',
    operationId: 'purchase_shipments_move_warehouse',
    session: 'required',
    authorization: true,
    csrf: true,
    badRequest: true,
    resourceLocator: true,
    conflict: true,
    validation: true,
    privateNoStore: true,
    errors: [
      { status: 403, codes: ['CSRF_REJECTED', 'FORBIDDEN', 'PASSWORD_CHANGE_REQUIRED'] },
      { status: 404, codes: ['PURCHASE_ORDER_PART_NOT_FOUND'] },
      { status: 409, codes: ['PURCHASE_SHIPMENT_WAREHOUSE_MOVE_STATE_CHANGED', 'PURCHASE_SHIPMENT_WAREHOUSE_MOVE_IDEMPOTENCY_CONFLICT'] },
      { status: 422, codes: ['PURCHASE_SHIPMENT_WAREHOUSE_MOVE_NOT_ALLOWED', 'VALIDATION_FAILED'] },
    ],
  })
  moveWarehouse(
    @Param() params: PurchaseShipmentIdParamDto,
    @Body() dto: PurchaseShipmentWarehouseMoveRequestDto,
    @Req() request: object,
  ): Promise<PurchaseShipmentDetailDto> {
    return this.warehouseMoves.move(
      { actorUserId: getRequestAuthContext(request).userId, requestId: getRequestId(request) },
      params.partId,
      dto,
    )
  }

  @Post(':partId/deliver')
  @HttpCode(HttpStatus.OK)
  @RequirePermissions('purchase-orders:update')
  @ApiContractResponse({ status: HttpStatus.OK, type: PurchaseShipmentDeliverResultDto })
  @ApiApplicationContract({
    summary: '交付采购货件',
    description: '交付采购货件，校验交付条件并记录签收事实。',
    operationId: 'purchase_shipments_deliver', session: 'required', authorization: true, csrf: true, badRequest: true,
    resourceLocator: true, conflict: true, validation: true, privateNoStore: true,
    errors: [
      { status: 403, codes: ['CSRF_REJECTED', 'FORBIDDEN', 'PASSWORD_CHANGE_REQUIRED'] },
      { status: 404, codes: ['PURCHASE_ORDER_PART_NOT_FOUND', 'SALES_ORDER_NOT_FOUND'] },
      { status: 409, codes: ['PURCHASE_SHIPMENT_DELIVERY_STATE_CHANGED'] },
      { status: 422, codes: ['PURCHASE_SHIPMENT_DELIVERY_NOT_ALLOWED', 'SALES_ORDER_FULFILLMENT_TRANSITION_INVALID', 'VALIDATION_FAILED'] },
    ],
  })
  deliver(
    @Param() params: PurchaseShipmentIdParamDto,
    @Body() dto: PurchaseShipmentDeliverRequestDto,
    @Req() request: object,
  ): Promise<PurchaseShipmentDeliverResultDto> {
    return this.deliveries.deliver(
      { actorUserId: getRequestAuthContext(request).userId, requestId: getRequestId(request) },
      params.partId,
      dto,
    )
  }
}
