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
import { ApiTags } from '@nestjs/swagger'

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

  @Get('targets/current')
  @RequirePermissions(SALES_PERFORMANCE_READ_PERMISSION)
  @ApiContractResponse({ status: HttpStatus.OK, type: SalesPerformanceCurrentTargetsDto })
  @contract('sales_performance_targets_current')
  currentTargets(@CurrentUserId() userId: string): Promise<SalesPerformanceCurrentTargetsDto> {
    return this.queries.currentTargets(userId)
  }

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

  @Get('targets/notice')
  @RequirePermissions(SALES_PERFORMANCE_READ_PERMISSION)
  @ApiContractResponse({ status: HttpStatus.OK, type: SalesPerformanceTargetNoticeResponseDto })
  @contract('sales_performance_targets_notice')
  targetNotice(@CurrentUserId() userId: string): Promise<SalesPerformanceTargetNoticeResponseDto> {
    return this.queries.targetNotice(userId)
  }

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

  @Get('targets')
  @RequirePermissions(SALES_PERFORMANCE_MANAGE_PERMISSION)
  @ApiContractResponse({ status: HttpStatus.OK, type: SalesPerformanceAdminTargetListDto })
  @contract('sales_performance_targets_admin_list')
  adminTargets(@Query() query: SalesPerformanceTargetAdminListQueryDto): Promise<SalesPerformanceAdminTargetListDto> {
    return this.queries.adminTargets(query)
  }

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
