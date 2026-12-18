import {
  Body,
  Controller,
  Get,
  HttpCode,
  HttpStatus,
  Param,
  Post,
  Put,
  Query,
  Req,
} from '@nestjs/common'
import { ApiOperation, ApiTags } from '@nestjs/swagger'

import { getRequestId } from '../../infrastructure/http/request-id.middleware'
import { ApiApplicationContract } from '../../openapi/api-contract.decorator'
import type { ApiContractErrorOptions } from '../../openapi/contract-metadata'
import { ApiContractResponse } from '../../openapi/contract-response.decorator'
import { getRequestAuthContext } from '../auth/auth-context'
import { RequirePermissions } from '../auth/decorators/auth.decorators'
import { CurrentUserId } from '../auth/decorators/current-user-id.decorator'
import {
  SALES_PERFORMANCE_MANAGE_PERMISSION,
  SALES_PERFORMANCE_READ_PERMISSION,
} from './sales-performance.contract'
import {
  SalesPerformanceAdminTargetListDto,
  SalesPerformanceCurrentTargetsDto,
  SalesPerformanceLeaderboardDto,
  SalesPerformanceLeaderboardQueryDto,
  SalesPerformanceTargetAdminListQueryDto,
  SalesPerformanceTargetAdminUpdateDto,
  SalesPerformanceTargetNoticeAckDto,
  SalesPerformanceTargetNoticeResponseDto,
  SalesPerformanceTargetSelfUpdateDto,
  SalesPerformanceTargetUserIdParamsDto,
} from './sales-performance.dto'
import { SalesPerformanceCommandService, type SalesPerformanceCommandContext } from './sales-performance-command.service'
import { SalesPerformanceQueryService } from './sales-performance-query.service'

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
      {
        status: 403,
        codes: ['FORBIDDEN', 'PASSWORD_CHANGE_REQUIRED', ...(mutation ? ['CSRF_REJECTED'] : [])],
      },
      { status: 422, codes: ['VALIDATION_FAILED', 'SALES_PERFORMANCE_TARGET_INVALID'] },
      ...errors,
    ],
  })
}

function context(request: object): SalesPerformanceCommandContext {
  return {
    actorUserId: getRequestAuthContext(request).userId,
    requestId: getRequestId(request),
  }
}

@ApiTags('sales-performance')
@Controller('sales-performance')
export class SalesPerformanceController {
  constructor(
    private readonly queries: SalesPerformanceQueryService,
    private readonly commands: SalesPerformanceCommandService,
  ) {}

  @ApiOperation({
    summary: '查询当前销售业绩目标',
    description: '查询当前生效的销售业绩目标数据。',
  })
  @Get('targets/current')
  @RequirePermissions(SALES_PERFORMANCE_READ_PERMISSION)
  @ApiContractResponse({ status: HttpStatus.OK, type: SalesPerformanceCurrentTargetsDto })
  @contract('sales_performance_targets_current')
  currentTargets(@CurrentUserId() userId: string): Promise<SalesPerformanceCurrentTargetsDto> {
    return this.queries.currentTargets(userId)
  }

  @ApiOperation({
    summary: '更新我的销售业绩目标',
    description: '更新我的销售业绩目标；并发写操作按接口要求携带版本号，并返回更新后的数据。',
  })
  @Put('targets/self')
  @RequirePermissions(SALES_PERFORMANCE_READ_PERMISSION)
  @ApiContractResponse({ status: HttpStatus.OK, type: SalesPerformanceCurrentTargetsDto })
  @contract('sales_performance_targets_self_update', true, [
    { status: 403, codes: ['SALES_PERFORMANCE_PARTICIPANT_ONLY'] },
    { status: 409, codes: ['SALES_PERFORMANCE_TARGET_LOCKED'] },
  ])
  async updateSelf(
    @Body() body: SalesPerformanceTargetSelfUpdateDto,
    @Req() request: object,
    @CurrentUserId() userId: string,
  ): Promise<SalesPerformanceCurrentTargetsDto> {
    await this.commands.updateSelf(context(request), body)
    return this.queries.currentTargets(userId)
  }

  @ApiOperation({
    summary: '查询销售业绩目标通知',
    description: '返回销售业绩目标相关通知信息。',
  })
  @Get('targets/notice')
  @RequirePermissions(SALES_PERFORMANCE_READ_PERMISSION)
  @ApiContractResponse({ status: HttpStatus.OK, type: SalesPerformanceTargetNoticeResponseDto })
  @contract('sales_performance_targets_notice')
  targetNotice(@CurrentUserId() userId: string): Promise<SalesPerformanceTargetNoticeResponseDto> {
    return this.queries.targetNotice(userId)
  }

  @ApiOperation({
    summary: '确认销售业绩目标通知',
    description: '确认销售业绩目标通知告警或通知，更新已读/已确认状态。',
  })
  @Post('targets/notice/acknowledge')
  @HttpCode(HttpStatus.NO_CONTENT)
  @RequirePermissions(SALES_PERFORMANCE_READ_PERMISSION)
  @ApiContractResponse({ status: HttpStatus.NO_CONTENT })
  @contract('sales_performance_targets_notice_acknowledge', true, [
    { status: 409, codes: ['SALES_PERFORMANCE_TARGET_NOTICE_STALE'] },
  ])
  async acknowledgeTargetNotice(
    @Body() body: SalesPerformanceTargetNoticeAckDto,
    @Req() request: object,
  ): Promise<void> {
    await this.commands.acknowledgeNotice(context(request), body.version)
  }

  @ApiOperation({
    summary: '查询销售业绩目标管理端列表',
    description: '分页查询销售业绩目标管理端，支持接口声明的筛选、分页与排序条件。',
  })
  @Get('targets')
  @RequirePermissions(SALES_PERFORMANCE_MANAGE_PERMISSION)
  @ApiContractResponse({ status: HttpStatus.OK, type: SalesPerformanceAdminTargetListDto })
  @contract('sales_performance_targets_admin_list')
  adminTargets(@Query() query: SalesPerformanceTargetAdminListQueryDto): Promise<SalesPerformanceAdminTargetListDto> {
    return this.queries.adminTargets(query)
  }

  @ApiOperation({
    summary: '更新销售业绩目标管理端',
    description: '更新销售业绩目标管理端；并发写操作按接口要求携带版本号，并返回更新后的数据。',
  })
  @Put('targets/:userId')
  @HttpCode(HttpStatus.NO_CONTENT)
  @RequirePermissions(SALES_PERFORMANCE_MANAGE_PERMISSION)
  @ApiContractResponse({ status: HttpStatus.NO_CONTENT })
  @contract('sales_performance_targets_admin_update', true, [
    { status: 404, codes: ['SALES_PERFORMANCE_TARGET_USER_NOT_FOUND'] },
  ])
  async updateForUser(
    @Param() params: SalesPerformanceTargetUserIdParamsDto,
    @Body() body: SalesPerformanceTargetAdminUpdateDto,
    @Req() request: object,
  ): Promise<void> {
    await this.commands.updateForUser(context(request), params.userId, body)
  }

  @ApiOperation({
    summary: '查询销售业绩排行榜',
    description: '按业务口径返回销售业绩排行榜。',
  })
  @Get('leaderboard')
  @RequirePermissions(SALES_PERFORMANCE_READ_PERMISSION)
  @ApiContractResponse({ status: HttpStatus.OK, type: SalesPerformanceLeaderboardDto })
  @contract('sales_performance_leaderboard')
  leaderboard(
    @Query() query: SalesPerformanceLeaderboardQueryDto,
    @CurrentUserId() userId: string,
  ): Promise<SalesPerformanceLeaderboardDto> {
    return this.queries.leaderboard(
      query.period ?? 'MONTH',
      userId,
      query.limit ?? 12,
    )
  }
}
