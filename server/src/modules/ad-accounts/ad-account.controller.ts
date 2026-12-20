import {
  Body,
  Controller,
  Get,
  HttpCode,
  HttpStatus,
  Param,
  ParseUUIDPipe,
  Post,
  Query,
  Req,
} from '@nestjs/common'
import { ApiParam, ApiOperation, ApiTags } from '@nestjs/swagger'

import { getRequestId } from '../../infrastructure/http/request-id.middleware'
import { ApiApplicationContract } from '../../openapi/api-contract.decorator'
import type { ApiContractErrorOptions } from '../../openapi/contract-metadata'
import { ApiContractResponse } from '../../openapi/contract-response.decorator'
import { getRequestAuthContext } from '../auth/auth-context'
import { RequirePermissions } from '../auth/decorators/auth.decorators'
import { EmptyRequestDto } from '../auth/dto/empty-request.dto'
import {
  AdAccountAssignmentResultDto,
  AdAccountBalanceAlertSummaryDto,
  AdAccountReleaseResultDto,
  AdAccountAssigneeDto,
  AdAccountListDto,
  AssignableUsersQueryDto,
  AssignAdAccountRequestDto,
  SyncAdAccountsResultDto,
} from './ad-account.dto'
import { AdAccountCommandService } from './ad-account-command.service'
import { AdAccountQueryService } from './ad-account-query.service'
import { AdAccountSyncService } from './ad-account-sync.service'
import {
  adAccountSyncInProgress,
  adAccountVendorDisabled,
} from './ad-account.errors'

const AD_ACCOUNT_ID_PIPE = new ParseUUIDPipe()

function contract(
  operationId: string,
  mutation = false,
  errors: ApiContractErrorOptions[] = [],
) {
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
        codes: [
          'FORBIDDEN',
          'PASSWORD_CHANGE_REQUIRED',
          ...(mutation ? ['CSRF_REJECTED'] : []),
        ],
      },
      { status: 422, codes: ['VALIDATION_FAILED'] },
      ...errors,
    ],
  })
}

@ApiTags('ad-accounts')
@Controller('ad-accounts')
export class AdAccountController {
  constructor(
    private readonly queries: AdAccountQueryService,
    private readonly commands: AdAccountCommandService,
    private readonly sync: AdAccountSyncService,
  ) {}

  @ApiOperation({
    summary: '查询我的广告账户列表',
    description: '分页查询我的广告账户，支持接口声明的筛选、分页与排序条件。',
  })
  @Get('mine')
  @RequirePermissions('ad-accounts:read')
  @ApiContractResponse({ status: HttpStatus.OK, type: AdAccountListDto })
  @contract('ad_accounts_list_mine')
  mine(@Req() request: object): Promise<AdAccountListDto> {
    return this.queries.listMine(getRequestAuthContext(request).userId)
  }

  @ApiOperation({
    summary: '查询我的广告账户预警汇总',
    description: '汇总我的广告账户预警关键指标与状态数量。',
  })
  @Get('mine/alert-summary')
  @RequirePermissions('ad-accounts:read')
  @ApiContractResponse({ status: HttpStatus.OK, type: AdAccountBalanceAlertSummaryDto })
  @contract('ad_accounts_alert_summary_mine')
  mineAlertSummary(@Req() request: object): Promise<AdAccountBalanceAlertSummaryDto> {
    return this.queries.balanceAlertSummary(getRequestAuthContext(request).userId)
  }

  @ApiOperation({
    summary: '查询广告账户预警汇总',
    description: '汇总广告账户预警关键指标与状态数量。',
  })
  @Get('alert-summary')
  @RequirePermissions('ad-accounts:manage')
  @ApiContractResponse({ status: HttpStatus.OK, type: AdAccountBalanceAlertSummaryDto })
  @contract('ad_accounts_alert_summary')
  alertSummary(@Req() request: object): Promise<AdAccountBalanceAlertSummaryDto> {
    return this.queries.balanceAlertSummary(getRequestAuthContext(request).userId)
  }

  @ApiOperation({
    summary: '查询广告账户可分配用户列表',
    description: '分页查询广告账户可分配用户，支持接口声明的筛选、分页与排序条件。',
  })
  @Get('assignable-users')
  @RequirePermissions('ad-accounts:manage')
  @ApiContractResponse({ status: HttpStatus.OK, type: [AdAccountAssigneeDto] })
  @contract('ad_accounts_list_assignable_users')
  assignableUsers(@Query() query: AssignableUsersQueryDto): Promise<AdAccountAssigneeDto[]> {
    return this.queries.assignableUsers(query.keyword)
  }

  @ApiOperation({
    summary: '查询广告账户列表',
    description: '分页查询广告账户，支持接口声明的筛选、分页与排序条件。',
  })
  @Get()
  @RequirePermissions('ad-accounts:manage')
  @ApiContractResponse({ status: HttpStatus.OK, type: AdAccountListDto })
  @contract('ad_accounts_list')
  list(): Promise<AdAccountListDto> {
    return this.queries.listAll()
  }

  @ApiOperation({
    summary: '同步广告账户',
    description: '同步广告账户，按上游或配置数据刷新本地结果。',
  })
  @Post('sync')
  @HttpCode(HttpStatus.OK)
  @RequirePermissions('ad-accounts:manage')
  @ApiContractResponse({ status: HttpStatus.OK, type: SyncAdAccountsResultDto })
  @contract('ad_accounts_sync', true, [
    { status: 409, codes: ['AD_ACCOUNT_SYNC_IN_PROGRESS', 'AD_ACCOUNT_VENDOR_DISABLED'] },
  ])
  async runSync(): Promise<SyncAdAccountsResultDto> {
    const result = await this.sync.sync()

    if (result.status === 'skipped') {
      if (result.reason === 'disabled') {
        adAccountVendorDisabled()
      }

      adAccountSyncInProgress()
    }

    return result
  }

  @ApiParam({ name: 'id', type: 'string', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  @ApiOperation({
    summary: '分配广告账户',
    description: '分配广告账户，校验候选范围与归属关系。',
  })
  @Post(':id/assign')
  @HttpCode(HttpStatus.OK)
  @RequirePermissions('ad-accounts:manage')
  @ApiContractResponse({ status: HttpStatus.OK, type: AdAccountAssignmentResultDto })
  @contract('ad_accounts_assign', true, [
    { status: 404, codes: ['AD_ACCOUNT_NOT_FOUND'] },
    { status: 409, codes: ['AD_ACCOUNT_ALREADY_ASSIGNED', 'AD_ACCOUNT_STATE_CHANGED'] },
    { status: 422, codes: ['AD_ACCOUNT_ASSIGNEE_INVALID'] },
  ])
  assign(
    @Param('id', AD_ACCOUNT_ID_PIPE) id: string,
    @Body() input: AssignAdAccountRequestDto,
    @Req() request: object,
  ): Promise<AdAccountAssignmentResultDto> {
    return this.commands.assign(id, input, {
      actorUserId: getRequestAuthContext(request).userId,
      requestId: getRequestId(request),
    })
  }

  @ApiParam({ name: 'id', type: 'string', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  @ApiOperation({
    summary: '放行广告账户',
    description: '放行广告账户，按业务规则校验并更新后续流转状态。',
  })
  @Post(':id/release')
  @HttpCode(HttpStatus.OK)
  @RequirePermissions('ad-accounts:manage')
  @ApiContractResponse({ status: HttpStatus.OK, type: AdAccountReleaseResultDto })
  @contract('ad_accounts_release', true, [
    { status: 404, codes: ['AD_ACCOUNT_NOT_FOUND'] },
    { status: 409, codes: ['AD_ACCOUNT_NOT_ASSIGNED', 'AD_ACCOUNT_STATE_CHANGED'] },
  ])
  release(
    @Param('id', AD_ACCOUNT_ID_PIPE) id: string,
    @Body() _input: EmptyRequestDto,
    @Req() request: object,
  ): Promise<AdAccountReleaseResultDto> {
    return this.commands.release(id, {
      actorUserId: getRequestAuthContext(request).userId,
      requestId: getRequestId(request),
    })
  }
}
