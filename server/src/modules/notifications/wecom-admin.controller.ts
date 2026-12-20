import { Body, Controller, Delete, Get, HttpCode, Param, Patch, Post, Put, Req } from '@nestjs/common'
import { ApiOperation, ApiTags } from '@nestjs/swagger'

import { getRequestId } from '../../infrastructure/http/request-id.middleware'
import { ApiApplicationContract } from '../../openapi/api-contract.decorator'
import type { ApiContractErrorOptions } from '../../openapi/contract-metadata'
import { ApiContractResponse } from '../../openapi/contract-response.decorator'
import { getRequestAuthContext } from '../auth/auth-context'
import { RequirePermissions } from '../auth/decorators/auth.decorators'
import {
  WecomAppCreateDto,
  WecomAppDto,
  WecomAppMemberParamDto,
  WecomAppMemberVerifyBatchDto,
  WecomAppMemberVerifyBatchResultDto,
  WecomAppSecretUpdateDto,
  WecomAppTestResultDto,
  WecomAppUpdateDto,
  WecomBindingCreateDto,
  WecomBindingDto,
  WecomBindingVerifyDto,
  WecomChannelDto,
  WecomChannelUpdateDto,
  WecomEventRoutesDto,
  WecomEventRoutesUpdateDto,
  WecomMemberVerificationResultDto,
  WecomMembershipCreateDto,
  WecomMembershipDto,
  WecomTargetCreateDto,
  WecomTargetDto,
  WecomTargetUpdateDto,
  WecomTestResultDto,
  WecomUuidParamDto,
} from './wecom-admin.dto'
import { WecomAdminService, type WecomAdminContext } from './wecom-admin.service'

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
      { status: 422, codes: ['VALIDATION_FAILED'] },
      ...errors,
    ],
  })
}

function context(request: object): WecomAdminContext {
  return {
    actorUserId: getRequestAuthContext(request).userId,
    requestId: getRequestId(request),
  }
}

const secretErrors: ApiContractErrorOptions[] = [
  { status: 503, codes: ['WECOM_SECRET_KEY_MISSING'] },
]

@ApiTags('notifications')
@Controller('notifications/wecom')
export class WecomAdminController {
  constructor(private readonly wecom: WecomAdminService) {}

  @ApiOperation({
    summary: '查询通知企微渠道详情',
    description: '按请求标识查询通知企微渠道详情；受登录身份、操作权限与数据范围约束。',
  })
  @Get('channel')
  @RequirePermissions('wecom-channel:read')
  @ApiContractResponse({ status: 200, type: WecomChannelDto })
  @contract('notifications_wecom_channel_get')
  getChannel() {
    return this.wecom.getChannel()
  }

  @ApiOperation({
    summary: '更新通知企微渠道',
    description: '更新通知企微渠道；并发写操作按接口要求携带版本号，并返回更新后的数据。',
  })
  @Put('channel')
  @RequirePermissions('wecom-channel:update')
  @ApiContractResponse({ status: 200, type: WecomChannelDto })
  @contract('notifications_wecom_channel_update', true, [
    { status: 409, codes: ['WECOM_CHANNEL_STATE_CHANGED'] },
    { status: 422, codes: ['WECOM_CHANNEL_QUIET_HOURS_INVALID'] },
    { status: 503, codes: ['WECOM_CHANNEL_NOT_CONFIGURED'] },
  ])
  updateChannel(@Body() input: WecomChannelUpdateDto, @Req() request: object) {
    return this.wecom.updateChannel(context(request), input)
  }

  @ApiOperation({
    summary: '查询通知企微应用列表',
    description: '分页查询通知企微应用，支持接口声明的筛选、分页与排序条件。',
  })
  @Get('apps')
  @RequirePermissions('wecom-app:read')
  @ApiContractResponse({ status: 200, type: [WecomAppDto] })
  @contract('notifications_wecom_apps_list')
  listApps() {
    return this.wecom.listApps()
  }

  @ApiOperation({
    summary: '创建通知企微应用',
    description: '创建通知企微应用；请求字段按 DTO 校验，成功后返回创建结果。',
  })
  @Post('apps')
  @HttpCode(201)
  @RequirePermissions('wecom-app:manage')
  @ApiContractResponse({ status: 201, type: WecomAppDto })
  @contract('notifications_wecom_apps_create', true, [
    { status: 409, codes: ['WECOM_APP_EXISTS'] },
    { status: 503, codes: ['WECOM_SECRET_KEY_MISSING'] },
  ])
  createApp(@Body() input: WecomAppCreateDto, @Req() request: object) {
    return this.wecom.createApp(context(request), input)
  }

  @ApiOperation({
    summary: '更新通知企微应用',
    description: '更新通知企微应用；并发写操作按接口要求携带版本号，并返回更新后的数据。',
  })
  @Patch('apps/:id')
  @RequirePermissions('wecom-app:manage')
  @ApiContractResponse({ status: 200, type: WecomAppDto })
  @contract('notifications_wecom_apps_update', true, [
    { status: 404, codes: ['WECOM_APP_NOT_FOUND'] },
    { status: 409, codes: ['WECOM_APP_STATE_CHANGED', 'WECOM_APP_EXISTS'] },
  ])
  updateApp(@Param() params: WecomUuidParamDto, @Body() input: WecomAppUpdateDto, @Req() request: object) {
    return this.wecom.updateApp(context(request), params.id, input)
  }

  @ApiOperation({
    summary: '更新通知企微应用密钥',
    description: '更新通知企微应用密钥；并发写操作按接口要求携带版本号，并返回更新后的数据。',
  })
  @Put('apps/:id/secret')
  @RequirePermissions('wecom-app-secret:update')
  @ApiContractResponse({ status: 200, type: WecomAppDto })
  @contract('notifications_wecom_apps_secret_update', true, [
    { status: 404, codes: ['WECOM_APP_NOT_FOUND'] },
    ...secretErrors,
  ])
  updateAppSecret(
    @Param() params: WecomUuidParamDto,
    @Body() input: WecomAppSecretUpdateDto,
    @Req() request: object,
  ) {
    return this.wecom.updateAppSecret(context(request), params.id, input)
  }

  @ApiOperation({
    summary: '测试通知企微应用',
    description: '测试通知企微应用，返回执行结果且不改变正式业务数据。',
  })
  @Post('apps/:id/test')
  @HttpCode(200)
  @RequirePermissions('wecom-app:manage')
  @ApiContractResponse({ status: 200, type: WecomAppTestResultDto })
  @contract('notifications_wecom_apps_test', true, [
    { status: 404, codes: ['WECOM_APP_NOT_FOUND'] },
    { status: 422, codes: ['WECOM_APP_NOT_CONFIGURED', 'WECOM_APP_TEST_FAILED'] },
    ...secretErrors,
  ])
  testApp(@Param() params: WecomUuidParamDto, @Req() request: object) {
    return this.wecom.testApp(context(request), params.id)
  }

  @ApiOperation({
    summary: '查询通知企微应用事件详情',
    description: '按请求标识查询通知企微应用事件详情；受登录身份、操作权限与数据范围约束。',
  })
  @Get('apps/:id/events')
  @RequirePermissions('wecom-app:read')
  @ApiContractResponse({ status: 200, type: WecomEventRoutesDto })
  @contract('notifications_wecom_apps_events_get', false, [{ status: 404, codes: ['WECOM_APP_NOT_FOUND'] }])
  getAppEvents(@Param() params: WecomUuidParamDto) {
    return this.wecom.getAppEvents(params.id)
  }

  @ApiOperation({
    summary: '更新通知企微应用事件',
    description: '更新通知企微应用事件；并发写操作按接口要求携带版本号，并返回更新后的数据。',
  })
  @Put('apps/:id/events')
  @RequirePermissions('wecom-app:manage')
  @ApiContractResponse({ status: 200, type: WecomEventRoutesDto })
  @contract('notifications_wecom_apps_events_update', true, [
    { status: 404, codes: ['WECOM_APP_NOT_FOUND'] },
    { status: 409, codes: ['WECOM_EVENT_ROUTE_CONFLICT'] },
    { status: 422, codes: ['WECOM_EVENT_TYPE_INVALID'] },
  ])
  setAppEvents(
    @Param() params: WecomUuidParamDto,
    @Body() input: WecomEventRoutesUpdateDto,
    @Req() request: object,
  ) {
    return this.wecom.setAppEvents(context(request), params.id, input)
  }

  @ApiOperation({
    summary: '查询通知企微应用成员列表',
    description: '分页查询通知企微应用成员，支持接口声明的筛选、分页与排序条件。',
  })
  @Get('apps/:id/members')
  @RequirePermissions('wecom-membership:read')
  @ApiContractResponse({ status: 200, type: [WecomMembershipDto] })
  @contract('notifications_wecom_apps_members_list', false, [{ status: 404, codes: ['WECOM_APP_NOT_FOUND'] }])
  listAppMembers(@Param() params: WecomUuidParamDto) {
    return this.wecom.listAppMembers(params.id)
  }

  @ApiOperation({
    summary: '创建通知企微应用成员',
    description: '创建通知企微应用成员；请求字段按 DTO 校验，成功后返回创建结果。',
  })
  @Post('apps/:id/members')
  @HttpCode(201)
  @RequirePermissions('wecom-membership:manage')
  @ApiContractResponse({ status: 201, type: WecomMembershipDto })
  @contract('notifications_wecom_apps_members_create', true, [
    { status: 404, codes: ['WECOM_APP_NOT_FOUND'] },
    { status: 422, codes: ['WECOM_BINDING_NOT_FOUND'] },
  ])
  addAppMember(
    @Param() params: WecomUuidParamDto,
    @Body() input: WecomMembershipCreateDto,
    @Req() request: object,
  ) {
    return this.wecom.addAppMember(context(request), params.id, input.userId)
  }

  @ApiOperation({
    summary: '验证通知企微应用成员批次',
    description: '验证通知企微应用成员批次，返回校验结果及必要的业务上下文。',
  })
  @Post('apps/:id/members/verify')
  @HttpCode(200)
  @RequirePermissions('wecom-membership:manage')
  @ApiContractResponse({ status: 200, type: WecomAppMemberVerifyBatchResultDto })
  @contract('notifications_wecom_apps_members_verify_batch', true, [
    { status: 404, codes: ['WECOM_APP_NOT_FOUND'] },
    { status: 422, codes: ['WECOM_APP_NOT_CONFIGURED', 'WECOM_APP_TEST_FAILED'] },
    ...secretErrors,
  ])
  verifyAppMembers(
    @Param() params: WecomUuidParamDto,
    @Body() input: WecomAppMemberVerifyBatchDto,
    @Req() request: object,
  ) {
    return this.wecom.verifyAppMembers(context(request), params.id, input)
  }

  @ApiOperation({
    summary: '验证通知企微应用成员',
    description: '验证通知企微应用成员，返回校验结果及必要的业务上下文。',
  })
  @Post('apps/:id/members/:userId/verify')
  @HttpCode(200)
  @RequirePermissions('wecom-membership:manage')
  @ApiContractResponse({ status: 200, type: WecomMemberVerificationResultDto })
  @contract('notifications_wecom_apps_members_verify', true, [
    { status: 404, codes: ['WECOM_APP_NOT_FOUND', 'WECOM_MEMBER_NOT_FOUND'] },
    {
      status: 422,
      codes: [
        'WECOM_APP_NOT_CONFIGURED',
        'WECOM_APP_TEST_FAILED',
        'WECOM_MEMBER_BINDING_UNVERIFIED',
        'WECOM_MEMBER_TEST_FAILED',
      ],
    },
    ...secretErrors,
  ])
  verifyAppMember(
    @Param() params: WecomAppMemberParamDto,
    @Req() request: object,
  ) {
    return this.wecom.verifyAppMember(context(request), params.id, params.userId)
  }

  @ApiOperation({
    summary: '删除通知企微应用成员',
    description: '删除通知企微应用成员指定记录；存在进行中或受保护关联时按业务规则拒绝。',
  })
  @Delete('apps/:id/members/:userId')
  @HttpCode(204)
  @RequirePermissions('wecom-membership:manage')
  @contract('notifications_wecom_apps_members_delete', true, [
    { status: 404, codes: ['WECOM_APP_NOT_FOUND', 'WECOM_MEMBERSHIP_NOT_FOUND'] },
  ])
  async removeAppMember(
    @Param() params: WecomAppMemberParamDto,
    @Req() request: object,
  ): Promise<void> {
    await this.wecom.removeAppMember(context(request), params.id, params.userId)
  }

  @ApiOperation({
    summary: '查询通知企微绑定列表',
    description: '分页查询通知企微绑定，支持接口声明的筛选、分页与排序条件。',
  })
  @Get('bindings')
  @RequirePermissions('wecom-membership:read')
  @ApiContractResponse({ status: 200, type: [WecomBindingDto] })
  @contract('notifications_wecom_bindings_list')
  listBindings() {
    return this.wecom.listBindings()
  }

  @ApiOperation({
    summary: '创建通知企微绑定',
    description: '创建通知企微绑定；请求字段按 DTO 校验，成功后返回创建结果。',
  })
  @Post('bindings')
  @HttpCode(201)
  @RequirePermissions('wecom-membership:manage')
  @ApiContractResponse({ status: 201, type: WecomBindingDto })
  @contract('notifications_wecom_bindings_create', true, [
    { status: 409, codes: ['WECOM_BINDING_EXISTS'] },
    { status: 422, codes: ['WECOM_BINDING_USER_INVALID'] },
  ])
  createBinding(@Body() input: WecomBindingCreateDto, @Req() request: object) {
    return this.wecom.createBinding(context(request), input)
  }

  @ApiOperation({
    summary: '验证通知企微绑定',
    description: '验证通知企微绑定，返回校验结果及必要的业务上下文。',
  })
  @Post('bindings/:id/verify')
  @HttpCode(200)
  @RequirePermissions('wecom-membership:manage')
  @ApiContractResponse({ status: 200, type: WecomTestResultDto })
  @contract('notifications_wecom_bindings_verify', true, [
    { status: 404, codes: ['WECOM_BINDING_NOT_FOUND'] },
    { status: 422, codes: ['WECOM_APP_NOT_CONFIGURED', 'WECOM_APP_TEST_FAILED', 'WECOM_TEST_CONTENT_TOO_LONG', 'WECOM_TEST_SEND_FAILED'] },
    ...secretErrors,
  ])
  verifyBinding(
    @Param() params: WecomUuidParamDto,
    @Body() input: WecomBindingVerifyDto,
    @Req() request: object,
  ) {
    return this.wecom.verifyBinding(context(request), params.id, input)
  }

  @ApiOperation({
    summary: '删除通知企微绑定',
    description: '删除通知企微绑定指定记录；存在进行中或受保护关联时按业务规则拒绝。',
  })
  @Delete('bindings/:id')
  @HttpCode(204)
  @RequirePermissions('wecom-membership:manage')
  @contract('notifications_wecom_bindings_delete', true, [
    { status: 404, codes: ['WECOM_BINDING_NOT_FOUND'] },
    { status: 409, codes: ['WECOM_BINDING_IN_USE'] },
  ])
  async deleteBinding(@Param() params: WecomUuidParamDto, @Req() request: object): Promise<void> {
    await this.wecom.deleteBinding(context(request), params.id)
  }

  @ApiOperation({
    summary: '查询通知企微目标列表',
    description: '分页查询通知企微目标，支持接口声明的筛选、分页与排序条件。',
  })
  @Get('targets')
  @RequirePermissions('wecom-target:read')
  @ApiContractResponse({ status: 200, type: [WecomTargetDto] })
  @contract('notifications_wecom_targets_list')
  listTargets() {
    return this.wecom.listTargets()
  }

  @ApiOperation({
    summary: '创建通知企微目标',
    description: '创建通知企微目标；请求字段按 DTO 校验，成功后返回创建结果。',
  })
  @Post('targets')
  @HttpCode(201)
  @RequirePermissions('wecom-target:manage')
  @ApiContractResponse({ status: 201, type: WecomTargetDto })
  @contract('notifications_wecom_targets_create', true, [
    { status: 409, codes: ['WECOM_TARGET_EXISTS'] },
    ...secretErrors,
  ])
  createTarget(@Body() input: WecomTargetCreateDto, @Req() request: object) {
    return this.wecom.createTarget(context(request), input)
  }

  @ApiOperation({
    summary: '更新通知企微目标',
    description: '更新通知企微目标；并发写操作按接口要求携带版本号，并返回更新后的数据。',
  })
  @Patch('targets/:id')
  @RequirePermissions('wecom-target:manage')
  @ApiContractResponse({ status: 200, type: WecomTargetDto })
  @contract('notifications_wecom_targets_update', true, [
    { status: 404, codes: ['WECOM_TARGET_NOT_FOUND'] },
    { status: 409, codes: ['WECOM_TARGET_STATE_CHANGED'] },
    ...secretErrors,
  ])
  updateTarget(
    @Param() params: WecomUuidParamDto,
    @Body() input: WecomTargetUpdateDto,
    @Req() request: object,
  ) {
    return this.wecom.updateTarget(context(request), params.id, input)
  }

  @ApiOperation({
    summary: '删除通知企微目标',
    description: '删除通知企微目标指定记录；存在进行中或受保护关联时按业务规则拒绝。',
  })
  @Delete('targets/:id')
  @HttpCode(204)
  @RequirePermissions('wecom-target:manage')
  @contract('notifications_wecom_targets_delete', true, [
    { status: 404, codes: ['WECOM_TARGET_NOT_FOUND'] },
    { status: 409, codes: ['WECOM_TARGET_IN_USE'] },
  ])
  async deleteTarget(@Param() params: WecomUuidParamDto, @Req() request: object): Promise<void> {
    await this.wecom.deleteTarget(context(request), params.id)
  }

  @ApiOperation({
    summary: '测试通知企微目标',
    description: '测试通知企微目标，返回执行结果且不改变正式业务数据。',
  })
  @Post('targets/:id/test')
  @HttpCode(200)
  @RequirePermissions('wecom-target:manage')
  @ApiContractResponse({ status: 200, type: WecomTestResultDto })
  @contract('notifications_wecom_targets_test', true, [
    { status: 404, codes: ['WECOM_TARGET_NOT_FOUND'] },
    { status: 422, codes: ['WECOM_TARGET_TEST_FAILED'] },
    ...secretErrors,
  ])
  testTarget(@Param() params: WecomUuidParamDto, @Req() request: object) {
    return this.wecom.testTarget(context(request), params.id)
  }
}
