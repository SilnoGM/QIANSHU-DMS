import {
  Body,
  Controller,
  Delete,
  Get,
  HttpCode,
  HttpStatus,
  Param,
  Patch,
  Post,
  Query,
  Req,
} from '@nestjs/common'
import { ApiTags } from '@nestjs/swagger'

import { getRequestId } from '../../infrastructure/http/request-id.middleware'
import { ApiApplicationContract } from '../../openapi/api-contract.decorator'
import type { ApiContractErrorOptions } from '../../openapi/contract-metadata'
import { ApiContractResponse } from '../../openapi/contract-response.decorator'
import { getRequestAuthContext } from '../auth/auth-context'
import { RequireAuthenticatedSession, RequirePermissions } from '../auth/decorators/auth.decorators'
import { CurrentUserId } from '../auth/decorators/current-user-id.decorator'
import { COMMUNITY_PERMISSION_CODES } from '../access-control/permission.constants'
import {
  CommunityAdminPostListQueryDto,
  CommunityAdminPostPageDto,
  CommunityPostCreateDto,
  CommunityPostDto,
  CommunityPostIdParamsDto,
  CommunityPostListQueryDto,
  CommunityPostPageDto,
  CommunityPostStatusUpdateDto,
} from './community.dto'
import { CommunityPostService, type CommunityCommandContext } from './community.service'

const COMMUNITY_MANAGE_PERMISSION = COMMUNITY_PERMISSION_CODES[0]

function loginContract(operationId: string, mutation = false, errors: ApiContractErrorOptions[] = []) {
  return ApiApplicationContract({
    operationId,
    session: 'required',
    authorization: false,
    csrf: mutation,
    badRequest: true,
    validation: true,
    privateNoStore: true,
    errors: [
      {
        status: 403,
        codes: ['PASSWORD_CHANGE_REQUIRED', ...(mutation ? ['CSRF_REJECTED'] : [])],
      },
      { status: 422, codes: ['VALIDATION_FAILED', 'COMMUNITY_POST_INVALID'] },
      ...errors,
    ],
  })
}

function manageContract(operationId: string, errors: ApiContractErrorOptions[] = []) {
  return ApiApplicationContract({
    operationId,
    session: 'required',
    authorization: true,
    csrf: true,
    badRequest: true,
    validation: true,
    privateNoStore: true,
    errors: [
      { status: 403, codes: ['FORBIDDEN', 'PASSWORD_CHANGE_REQUIRED', 'CSRF_REJECTED'] },
      { status: 422, codes: ['VALIDATION_FAILED', 'COMMUNITY_POST_INVALID'] },
      ...errors,
    ],
  })
}

function context(request: object): CommunityCommandContext {
  return {
    actorUserId: getRequestAuthContext(request).userId,
    requestId: getRequestId(request),
  }
}

@ApiTags('community')
@Controller('community')
export class CommunityPostController {
  constructor(private readonly posts: CommunityPostService) {}

  @Get('posts')
  @RequireAuthenticatedSession()
  @ApiContractResponse({ status: HttpStatus.OK, type: CommunityPostPageDto })
  @loginContract('community_posts_list')
  list(
    @Query() query: CommunityPostListQueryDto,
    @CurrentUserId() userId: string,
  ): Promise<CommunityPostPageDto> {
    return this.posts.list(userId, query)
  }

  @Post('posts')
  @RequireAuthenticatedSession()
  @ApiContractResponse({ status: HttpStatus.CREATED, type: CommunityPostDto })
  @loginContract('community_posts_create', true)
  create(
    @Body() body: CommunityPostCreateDto,
    @Req() request: object,
  ): Promise<CommunityPostDto> {
    return this.posts.create(context(request), body)
  }

  @Delete('posts/:id')
  @HttpCode(HttpStatus.NO_CONTENT)
  @RequireAuthenticatedSession()
  @ApiContractResponse({ status: HttpStatus.NO_CONTENT })
  @loginContract('community_posts_delete_own', true, [
    { status: 404, codes: ['COMMUNITY_POST_NOT_FOUND'] },
  ])
  async deleteOwn(
    @Param() params: CommunityPostIdParamsDto,
    @Req() request: object,
  ): Promise<void> {
    await this.posts.deleteOwn(context(request), params.id)
  }

  @Get('manage/posts')
  @RequirePermissions(COMMUNITY_MANAGE_PERMISSION)
  @ApiContractResponse({ status: HttpStatus.OK, type: CommunityAdminPostPageDto })
  @manageContract('community_posts_admin_list')
  adminList(
    @Query() query: CommunityAdminPostListQueryDto,
    @CurrentUserId() userId: string,
  ): Promise<CommunityAdminPostPageDto> {
    return this.posts.adminList(userId, query)
  }

  @Patch('posts/:id/status')
  @HttpCode(HttpStatus.NO_CONTENT)
  @RequirePermissions(COMMUNITY_MANAGE_PERMISSION)
  @ApiContractResponse({ status: HttpStatus.NO_CONTENT })
  @manageContract('community_posts_status_update', [
    { status: 404, codes: ['COMMUNITY_POST_NOT_FOUND'] },
    { status: 409, codes: ['COMMUNITY_POST_STATE_CHANGED'] },
  ])
  async updateStatus(
    @Param() params: CommunityPostIdParamsDto,
    @Body() body: CommunityPostStatusUpdateDto,
    @Req() request: object,
  ): Promise<void> {
    await this.posts.updateStatus(context(request), params.id, body)
  }
}
