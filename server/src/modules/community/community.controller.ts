import {
  Body,
  Controller,
  Delete,
  Get,
  Head,
  HttpCode,
  HttpStatus,
  Param,
  Patch,
  Post,
  Put,
  Query,
  Req,
  Res,
  StreamableFile,
} from '@nestjs/common'
import { ApiBody, ApiConsumes, ApiTags } from '@nestjs/swagger'

import { getRequestId } from '../../infrastructure/http/request-id.middleware'
import { ApiApplicationContract } from '../../openapi/api-contract.decorator'
import type { ApiContractErrorOptions } from '../../openapi/contract-metadata'
import { ApiContractResponse } from '../../openapi/contract-response.decorator'
import { getRequestAuthContext } from '../auth/auth-context'
import { RequireAuthenticatedSession, RequirePermissions } from '../auth/decorators/auth.decorators'
import { CurrentUserId } from '../auth/decorators/current-user-id.decorator'
import { COMMUNITY_PERMISSION_CODES } from '../access-control/permission.constants'
import type { SalesOrderDocumentMultipartRequest } from '../sales-orders/documents/sales-order-document-multipart.parser'
import {
  CommunityAdminPostDto,
  CommunityAdminPostListQueryDto,
  CommunityAdminPostPageDto,
  CommunityCommentCreateDto,
  CommunityCommentDto,
  CommunityCommentListQueryDto,
  CommunityCommentPageDto,
  CommunityLikeResultDto,
  CommunityNeighborQueryDto,
  CommunityPostCreateDto,
  CommunityPostDto,
  CommunityPostFeaturedUpdateDto,
  CommunityPostIdParamsDto,
  CommunityPostImageParamsDto,
  CommunityPostImageUploadDto,
  CommunityPostListQueryDto,
  CommunityPostNeighborsDto,
  CommunityPostPageDto,
  CommunityPostStatusUpdateDto,
  CommunityPostUpdateDto,
  CommunityRelatedPostListDto,
  CommunityViewResultDto,
} from './community.dto'
import { CommunityPostImageService, type CommunityPostImageContent } from './community-image.service'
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

interface ContentResponse {
  status(value: number): unknown
  setHeader(name: string, value: string): unknown
}

function deliverImage(result: CommunityPostImageContent, response: ContentResponse) {
  response.status(HttpStatus.OK)
  for (const [name, value] of Object.entries(result.headers)) {
    response.setHeader(name, value)
  }
  return result.stream ? new StreamableFile(result.stream) : undefined
}

const IMAGE_CONTENT = Object.fromEntries(
  ['image/jpeg', 'image/png', 'image/webp'].map(mime => [
    mime,
    { schema: { type: 'string', format: 'binary' } },
  ]),
)

@ApiTags('community')
@Controller('community')
export class CommunityPostController {
  constructor(
    private readonly posts: CommunityPostService,
    private readonly images: CommunityPostImageService,
  ) {}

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

  @Get('posts/:id')
  @RequireAuthenticatedSession()
  @ApiContractResponse({ status: HttpStatus.OK, type: CommunityPostDto })
  @loginContract('community_posts_get', false, [
    { status: 404, codes: ['COMMUNITY_POST_NOT_FOUND'] },
  ])
  get(
    @Param() params: CommunityPostIdParamsDto,
    @CurrentUserId() userId: string,
  ): Promise<CommunityPostDto> {
    return this.posts.getPublished(userId, params.id)
  }

  @Patch('posts/:id')
  @RequireAuthenticatedSession()
  @ApiContractResponse({ status: HttpStatus.OK, type: CommunityPostDto })
  @loginContract('community_posts_update', true, [
    { status: 404, codes: ['COMMUNITY_POST_NOT_FOUND'] },
    { status: 409, codes: ['COMMUNITY_POST_STATE_CHANGED'] },
  ])
  update(
    @Param() params: CommunityPostIdParamsDto,
    @Body() body: CommunityPostUpdateDto,
    @Req() request: object,
  ): Promise<CommunityPostDto> {
    return this.posts.update(context(request), params.id, body)
  }

  @Get('manage/posts/:id')
  @RequirePermissions(COMMUNITY_MANAGE_PERMISSION)
  @ApiContractResponse({ status: HttpStatus.OK, type: CommunityAdminPostDto })
  @manageContract('community_posts_admin_get', [
    { status: 404, codes: ['COMMUNITY_POST_NOT_FOUND'] },
  ])
  getManaged(
    @Param() params: CommunityPostIdParamsDto,
    @CurrentUserId() userId: string,
  ): Promise<CommunityAdminPostDto> {
    return this.posts.getForManage(userId, params.id)
  }

  @Put('posts/:id/like')
  @RequireAuthenticatedSession()
  @ApiContractResponse({ status: HttpStatus.OK, type: CommunityLikeResultDto })
  @loginContract('community_posts_like', true, [
    { status: 404, codes: ['COMMUNITY_POST_NOT_FOUND'] },
  ])
  like(
    @Param() params: CommunityPostIdParamsDto,
    @CurrentUserId() userId: string,
  ): Promise<CommunityLikeResultDto> {
    return this.posts.setLike(userId, params.id, true)
  }

  @Delete('posts/:id/like')
  @RequireAuthenticatedSession()
  @ApiContractResponse({ status: HttpStatus.OK, type: CommunityLikeResultDto })
  @loginContract('community_posts_unlike', true, [
    { status: 404, codes: ['COMMUNITY_POST_NOT_FOUND'] },
  ])
  unlike(
    @Param() params: CommunityPostIdParamsDto,
    @CurrentUserId() userId: string,
  ): Promise<CommunityLikeResultDto> {
    return this.posts.setLike(userId, params.id, false)
  }

  @Post('posts/:id/views')
  @RequireAuthenticatedSession()
  @ApiContractResponse({ status: HttpStatus.OK, type: CommunityViewResultDto })
  @loginContract('community_posts_view', true, [
    { status: 404, codes: ['COMMUNITY_POST_NOT_FOUND'] },
  ])
  recordView(
    @Param() params: CommunityPostIdParamsDto,
    @CurrentUserId() userId: string,
  ): Promise<CommunityViewResultDto> {
    return this.posts.recordView(userId, params.id)
  }

  @Get('posts/:id/related')
  @RequireAuthenticatedSession()
  @ApiContractResponse({ status: HttpStatus.OK, type: CommunityRelatedPostListDto })
  @loginContract('community_posts_related', false, [
    { status: 404, codes: ['COMMUNITY_POST_NOT_FOUND'] },
  ])
  related(
    @Param() params: CommunityPostIdParamsDto,
    @CurrentUserId() userId: string,
  ): Promise<CommunityRelatedPostListDto> {
    return this.posts.related(userId, params.id)
  }

  @Get('posts/:id/neighbors')
  @RequireAuthenticatedSession()
  @ApiContractResponse({ status: HttpStatus.OK, type: CommunityPostNeighborsDto })
  @loginContract('community_posts_neighbors', false, [
    { status: 404, codes: ['COMMUNITY_POST_NOT_FOUND'] },
  ])
  neighbors(
    @Param() params: CommunityPostIdParamsDto,
    @Query() query: CommunityNeighborQueryDto,
    @CurrentUserId() userId: string,
  ): Promise<CommunityPostNeighborsDto> {
    return this.posts.neighbors(userId, params.id, query.category)
  }

  @Get('posts/:id/comments')
  @RequireAuthenticatedSession()
  @ApiContractResponse({ status: HttpStatus.OK, type: CommunityCommentPageDto })
  @loginContract('community_comments_list', false, [
    { status: 404, codes: ['COMMUNITY_POST_NOT_FOUND'] },
  ])
  comments(
    @Param() params: CommunityPostIdParamsDto,
    @Query() query: CommunityCommentListQueryDto,
    @CurrentUserId() userId: string,
  ): Promise<CommunityCommentPageDto> {
    return this.posts.listComments(userId, params.id, query)
  }

  @Post('posts/:id/comments')
  @RequireAuthenticatedSession()
  @ApiContractResponse({ status: HttpStatus.CREATED, type: CommunityCommentDto })
  @loginContract('community_comments_create', true, [
    { status: 404, codes: ['COMMUNITY_POST_NOT_FOUND', 'COMMUNITY_COMMENT_NOT_FOUND'] },
  ])
  createComment(
    @Param() params: CommunityPostIdParamsDto,
    @Body() body: CommunityCommentCreateDto,
    @Req() request: object,
  ): Promise<CommunityCommentDto> {
    return this.posts.createComment(context(request), params.id, body)
  }

  @Delete('comments/:id')
  @HttpCode(HttpStatus.NO_CONTENT)
  @RequireAuthenticatedSession()
  @ApiContractResponse({ status: HttpStatus.NO_CONTENT })
  @loginContract('community_comments_delete_own', true, [
    { status: 404, codes: ['COMMUNITY_COMMENT_NOT_FOUND'] },
  ])
  async deleteOwnComment(
    @Param() params: CommunityPostIdParamsDto,
    @Req() request: object,
  ): Promise<void> {
    await this.posts.deleteComment(context(request), params.id, false)
  }

  @Delete('manage/comments/:id')
  @HttpCode(HttpStatus.NO_CONTENT)
  @RequirePermissions(COMMUNITY_MANAGE_PERMISSION)
  @ApiContractResponse({ status: HttpStatus.NO_CONTENT })
  @manageContract('community_comments_delete_manage', [
    { status: 404, codes: ['COMMUNITY_COMMENT_NOT_FOUND'] },
  ])
  async deleteManagedComment(
    @Param() params: CommunityPostIdParamsDto,
    @Req() request: object,
  ): Promise<void> {
    await this.posts.deleteComment(context(request), params.id, true)
  }

  @Post('post-images')
  @HttpCode(HttpStatus.CREATED)
  @RequireAuthenticatedSession()
  @ApiConsumes('multipart/form-data')
  @ApiBody({
    schema: {
      type: 'object',
      required: ['mediaType', 'file'],
      additionalProperties: false,
      properties: {
        mediaType: { type: 'string', enum: ['IMAGE'] },
        file: { type: 'string', format: 'binary' },
      },
    },
  })
  @ApiContractResponse({ status: HttpStatus.CREATED, type: CommunityPostImageUploadDto })
  @loginContract('community_post_images_upload', true, [
    {
      status: 422,
      codes: ['COMMUNITY_POST_IMAGE_INVALID', 'COMMUNITY_POST_IMAGE_TOO_LARGE'],
    },
    { status: 409, codes: ['COMMUNITY_POST_IMAGE_UNAVAILABLE'] },
    { status: 503, codes: ['MEDIA_STORAGE_UNAVAILABLE'] },
  ])
  uploadPostImage(
    @Req() request: SalesOrderDocumentMultipartRequest,
  ): Promise<CommunityPostImageUploadDto> {
    return this.images.upload(getRequestAuthContext(request).userId, request)
  }

  @Get('post-images/:assetId/content')
  @RequireAuthenticatedSession()
  @ApiContractResponse({ status: HttpStatus.OK, content: IMAGE_CONTENT })
  @loginContract('community_post_images_content', false, [
    { status: 404, codes: ['COMMUNITY_POST_IMAGE_NOT_FOUND'] },
    { status: 503, codes: ['MEDIA_STORAGE_UNAVAILABLE'] },
  ])
  async postImageContent(
    @Param() params: CommunityPostImageParamsDto,
    @CurrentUserId() userId: string,
    @Res({ passthrough: true }) response: ContentResponse,
  ): Promise<StreamableFile | undefined> {
    return deliverImage(await this.images.content(userId, params.assetId, 'GET'), response)
  }

  @Head('post-images/:assetId/content')
  @RequireAuthenticatedSession()
  @ApiContractResponse({ status: HttpStatus.OK, description: '社群正文图片响应头。' })
  @loginContract('community_post_images_head_content', false, [
    { status: 404, codes: ['COMMUNITY_POST_IMAGE_NOT_FOUND'] },
    { status: 503, codes: ['MEDIA_STORAGE_UNAVAILABLE'] },
  ])
  async headPostImageContent(
    @Param() params: CommunityPostImageParamsDto,
    @CurrentUserId() userId: string,
    @Res({ passthrough: true }) response: ContentResponse,
  ): Promise<void> {
    deliverImage(await this.images.content(userId, params.assetId, 'HEAD'), response)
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

  @Patch('manage/posts/:id/featured')
  @HttpCode(HttpStatus.NO_CONTENT)
  @RequirePermissions(COMMUNITY_MANAGE_PERMISSION)
  @ApiContractResponse({ status: HttpStatus.NO_CONTENT })
  @manageContract('community_posts_featured_update', [
    { status: 404, codes: ['COMMUNITY_POST_NOT_FOUND'] },
    { status: 409, codes: ['COMMUNITY_POST_STATE_CHANGED'] },
  ])
  async updateFeatured(
    @Param() params: CommunityPostIdParamsDto,
    @Body() body: CommunityPostFeaturedUpdateDto,
    @Req() request: object,
  ): Promise<void> {
    await this.posts.setFeatured(context(request), params.id, body)
  }
}
