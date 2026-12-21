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
import { ApiOperation, ApiBody, ApiConsumes, ApiTags } from '@nestjs/swagger'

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
  CommunityCommentPinParamsDto,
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

function ownerOrManageContract(operationId: string, errors: ApiContractErrorOptions[] = []) {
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

  @ApiOperation({
    summary: '查询社区帖子列表',
    description: '分页查询社区帖子，支持接口声明的筛选、分页与排序条件。',
  })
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

  @ApiOperation({
    summary: '查询社区帖子详情',
    description: '按请求标识查询社区帖子详情；受登录身份、操作权限与数据范围约束。',
  })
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

  @ApiOperation({
    summary: '更新社区帖子',
    description: '更新社区帖子；并发写操作按接口要求携带版本号，并返回更新后的数据。',
  })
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

  @ApiOperation({
    summary: '查询社区帖子管理端详情',
    description: '按请求标识查询社区帖子管理端详情；受登录身份、操作权限与数据范围约束。',
  })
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

  @ApiOperation({
    summary: '点赞社区帖子',
    description: '为社区帖子点赞，重复操作按幂等规则处理。',
  })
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

  @ApiOperation({
    summary: '取消点赞社区帖子',
    description: '取消对社区帖子的点赞。',
  })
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

  @ApiOperation({
    summary: '浏览社区帖子',
    description: '记录社区帖子浏览行为并返回相关数据。',
  })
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

  @ApiOperation({
    summary: '查询社区帖子相关内容',
    description: '返回与当前帖子相关的推荐内容。',
  })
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

  @ApiOperation({
    summary: '查询相邻社区帖子',
    description: '返回当前帖子相邻的上一篇与下一篇。',
  })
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

  @ApiOperation({
    summary: '查询社区评论列表',
    description: '分页查询社区评论，支持接口声明的筛选、分页与排序条件。',
  })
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

  @ApiOperation({
    summary: '创建社区评论',
    description: '创建社区评论；请求字段按 DTO 校验，成功后返回创建结果。',
  })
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

  @ApiOperation({
    summary: '置顶社区评论',
    description: '将贴文的一条根评论设为唯一置顶评论；仅贴文作者或拥有社群管理权限的管理员可操作，重复置顶同一评论保持幂等。',
  })
  @Put('posts/:postId/comments/:commentId/pin')
  @HttpCode(HttpStatus.NO_CONTENT)
  @RequireAuthenticatedSession()
  @ApiContractResponse({ status: HttpStatus.NO_CONTENT })
  @ownerOrManageContract('community_comments_pin', [
    { status: 404, codes: ['COMMUNITY_POST_NOT_FOUND', 'COMMUNITY_COMMENT_NOT_FOUND'] },
  ])
  async pinComment(
    @Param() params: CommunityCommentPinParamsDto,
    @Req() request: object,
  ): Promise<void> {
    await this.posts.setCommentPinned(context(request), params.postId, params.commentId, true)
  }

  @ApiOperation({
    summary: '取消置顶社区评论',
    description: '取消贴文指定评论的置顶状态；仅贴文作者或拥有社群管理权限的管理员可操作，目标不是当前置顶评论时保持幂等。',
  })
  @Delete('posts/:postId/comments/:commentId/pin')
  @HttpCode(HttpStatus.NO_CONTENT)
  @RequireAuthenticatedSession()
  @ApiContractResponse({ status: HttpStatus.NO_CONTENT })
  @ownerOrManageContract('community_comments_unpin', [
    { status: 404, codes: ['COMMUNITY_POST_NOT_FOUND', 'COMMUNITY_COMMENT_NOT_FOUND'] },
  ])
  async unpinComment(
    @Param() params: CommunityCommentPinParamsDto,
    @Req() request: object,
  ): Promise<void> {
    await this.posts.setCommentPinned(context(request), params.postId, params.commentId, false)
  }

  @ApiOperation({
    summary: '删除本人的社区评论',
    description: '删除本人的社区评论指定记录；存在进行中或受保护关联时按业务规则拒绝。',
  })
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

  @ApiOperation({
    summary: '删除社区评论管理',
    description: '删除社区评论管理指定记录；存在进行中或受保护关联时按业务规则拒绝。',
  })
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

  @ApiOperation({
    summary: '上传社区帖子图片',
    description: '上传社区帖子图片文件；服务端校验文件类型与大小后返回媒体资产信息。',
  })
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
        mediaType: { type: 'string', enum: ['IMAGE'], description: '上传媒体类型。', example: 'IMAGE' },
        file: { type: 'string', format: 'binary', description: '上传文件内容。' },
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

  @ApiOperation({
    summary: '读取社区帖子图片内容',
    description: '读取社区帖子图片的二进制内容，响应使用实际媒体类型而非 JSON 包装。',
  })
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

  @ApiOperation({
    summary: '读取社区帖子图片响应头',
    description: '读取社区帖子图片的响应头信息，不返回响应体。',
  })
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

  @ApiOperation({
    summary: '创建社区帖子',
    description: '创建社区帖子；请求字段按 DTO 校验，成功后返回创建结果。',
  })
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

  @ApiOperation({
    summary: '删除本人的社区帖子',
    description: '删除本人的社区帖子指定记录；存在进行中或受保护关联时按业务规则拒绝。',
  })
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

  @ApiOperation({
    summary: '查询社区帖子管理端列表',
    description: '分页查询社区帖子管理端，支持接口声明的筛选、分页与排序条件。',
  })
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

  @ApiOperation({
    summary: '更新社区帖子状态',
    description: '更新社区帖子状态；并发写操作按接口要求携带版本号，并返回更新后的数据。',
  })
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

  @ApiOperation({
    summary: '更新社区帖子精选',
    description: '更新社区帖子精选；并发写操作按接口要求携带版本号，并返回更新后的数据。',
  })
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
