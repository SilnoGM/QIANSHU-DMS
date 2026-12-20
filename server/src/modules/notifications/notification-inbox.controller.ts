import { Body, Controller, Get, HttpCode, Param, Post, Query, Req } from '@nestjs/common'
import { ApiOperation, ApiTags } from '@nestjs/swagger'

import { ApiApplicationContract } from '../../openapi/api-contract.decorator'
import type { ApiContractErrorOptions } from '../../openapi/contract-metadata'
import { ApiContractResponse } from '../../openapi/contract-response.decorator'
import { RequireAuthenticatedSession } from '../auth/decorators/auth.decorators'
import { getRequestAuthContext } from '../auth/auth-context'
import {
  NotificationInboxDetailDto,
  NotificationInboxIdParamDto,
  NotificationInboxNewDto,
  NotificationInboxNewQueryDto,
  NotificationInboxPageDto,
  NotificationInboxQueryDto,
  NotificationInboxReadAllDto,
  NotificationInboxReadAllResultDto,
  NotificationInboxUnreadCountDto,
} from './notification-inbox.dto'
import { NotificationInboxService } from './notification-inbox.service'

function contract(operationId: string, mutation = false, errors: ApiContractErrorOptions[] = []) {
  return ApiApplicationContract({
    operationId,
    session: 'required',
    authorization: false,
    csrf: mutation,
    badRequest: true,
    validation: true,
    privateNoStore: true,
    errors: [
      { status: 403, codes: ['PASSWORD_CHANGE_REQUIRED', ...(mutation ? ['CSRF_REJECTED'] : [])] },
      { status: 422, codes: ['VALIDATION_FAILED'] },
      ...errors,
    ],
  })
}

function userId(request: object): string {
  return getRequestAuthContext(request).userId
}

const notFound: ApiContractErrorOptions = {
  status: 404,
  codes: ['NOTIFICATION_INBOX_NOT_FOUND'],
}

@ApiTags('notification-inbox')
@RequireAuthenticatedSession()
@Controller('notifications/me/inbox')
export class NotificationInboxController {
  constructor(private readonly inbox: NotificationInboxService) {}

  @ApiOperation({
    summary: '查询站内通知未读数',
    description: '返回当前用户未读站内通知数量。',
  })
  @Get('unread-count')
  @ApiContractResponse({ status: 200, type: NotificationInboxUnreadCountDto })
  @contract('notification_inbox_unread_count')
  unreadCount(@Req() request: object) {
    return this.inbox.unreadCount(userId(request))
  }

  @ApiOperation({
    summary: '查询最新站内通知',
    description: '返回当前用户最新的未读站内通知列表。',
  })
  @Get('new')
  @ApiContractResponse({ status: 200, type: NotificationInboxNewDto })
  @contract('notification_inbox_new', false, [{ status: 422, codes: ['NOTIFICATION_INBOX_CURSOR_INVALID'] }])
  newItems(@Query() query: NotificationInboxNewQueryDto, @Req() request: object) {
    return this.inbox.newItems(userId(request), query)
  }

  @ApiOperation({
    summary: '读取通知收件箱全部',
    description: '读取通知收件箱全部，按权限与数据范围返回结果。',
  })
  @Post('read-all')
  @HttpCode(200)
  @ApiContractResponse({ status: 200, type: NotificationInboxReadAllResultDto })
  @contract('notification_inbox_read_all', true)
  readAll(@Body() input: NotificationInboxReadAllDto, @Req() request: object) {
    return this.inbox.readAll(userId(request), input ?? {})
  }

  @ApiOperation({
    summary: '查询通知收件箱列表',
    description: '分页查询通知收件箱，支持接口声明的筛选、分页与排序条件。',
  })
  @Get()
  @ApiContractResponse({ status: 200, type: NotificationInboxPageDto })
  @contract('notification_inbox_list')
  list(@Query() query: NotificationInboxQueryDto, @Req() request: object) {
    return this.inbox.list(userId(request), query)
  }

  @ApiOperation({
    summary: '查询通知收件箱详情',
    description: '按请求标识查询通知收件箱详情；受登录身份、操作权限与数据范围约束。',
  })
  @Get(':id')
  @ApiContractResponse({ status: 200, type: NotificationInboxDetailDto })
  @contract('notification_inbox_get', false, [notFound])
  get(@Param() params: NotificationInboxIdParamDto, @Req() request: object) {
    return this.inbox.get(userId(request), params.id)
  }

  @ApiOperation({
    summary: '读取通知收件箱',
    description: '读取通知收件箱，按权限与数据范围返回结果。',
  })
  @Post(':id/read')
  @HttpCode(200)
  @ApiContractResponse({ status: 200, type: NotificationInboxDetailDto })
  @contract('notification_inbox_read', true, [notFound])
  markRead(@Param() params: NotificationInboxIdParamDto, @Req() request: object) {
    return this.inbox.markRead(userId(request), params.id)
  }

  @ApiOperation({
    summary: '查询未读站内通知',
    description: '返回当前用户未读站内通知列表。',
  })
  @Post(':id/unread')
  @HttpCode(200)
  @ApiContractResponse({ status: 200, type: NotificationInboxDetailDto })
  @contract('notification_inbox_unread', true, [notFound])
  markUnread(@Param() params: NotificationInboxIdParamDto, @Req() request: object) {
    return this.inbox.markUnread(userId(request), params.id)
  }

  @ApiOperation({
    summary: '归档通知收件箱',
    description: '归档通知收件箱，隐藏常规列表中的记录并保留历史数据。',
  })
  @Post(':id/archive')
  @HttpCode(200)
  @ApiContractResponse({ status: 200, type: NotificationInboxDetailDto })
  @contract('notification_inbox_archive', true, [notFound])
  archive(@Param() params: NotificationInboxIdParamDto, @Req() request: object) {
    return this.inbox.archive(userId(request), params.id)
  }

  @ApiOperation({
    summary: '恢复通知收件箱',
    description: '恢复通知收件箱归档状态，使其重新参与常规业务。',
  })
  @Post(':id/unarchive')
  @HttpCode(200)
  @ApiContractResponse({ status: 200, type: NotificationInboxDetailDto })
  @contract('notification_inbox_unarchive', true, [notFound])
  unarchive(@Param() params: NotificationInboxIdParamDto, @Req() request: object) {
    return this.inbox.unarchive(userId(request), params.id)
  }
}
