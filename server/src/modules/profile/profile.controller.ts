import {
  Body,
  Controller,
  Get,
  Head,
  Headers,
  HttpCode,
  HttpStatus,
  Param,
  Patch,
  Post,
  Req,
  Res,
  StreamableFile,
} from '@nestjs/common'
import { ApiBody, ApiConsumes, ApiTags } from '@nestjs/swagger'

import { getRequestId } from '../../infrastructure/http/request-id.middleware'
import { ApiApplicationContract } from '../../openapi/api-contract.decorator'
import { ApiContractResponse } from '../../openapi/contract-response.decorator'
import { getRequestAuthContext } from '../auth/auth-context'
import { RequireAuthenticatedSession } from '../auth/decorators/auth.decorators'
import type { SalesOrderDocumentMultipartRequest } from '../sales-orders/documents/sales-order-document-multipart.parser'
import { CurrentUserProfileDto } from './dto/current-user-profile.dto'
import {
  ProfileAvatarParamDto,
  ProfileAvatarUploadDto,
} from './dto/profile-avatar.dto'
import { UpdateCurrentUserProfileRequestDto } from './dto/update-current-user-profile-request.dto'
import { ProfileAvatarService } from './profile-avatar.service'
import {
  deliverAvatar,
  type AvatarContentResponse,
} from './profile-avatar.delivery'
import { UserProfileService } from './user-profile.service'

/**
 * 本人资料 HTTP 边界不接受任何用户标识；GET 与 PATCH 的唯一目标都来自
 * AuthenticationGuard 已绑定的 RequestAuthContext。
 */
@ApiTags('profile')
@Controller('profile')
@RequireAuthenticatedSession()
export class ProfileController {
  constructor(
    private readonly profile: UserProfileService,
    private readonly avatars: ProfileAvatarService,
  ) {}

  @Get()
  @ApiContractResponse({ status: HttpStatus.OK, type: CurrentUserProfileDto })
  @ApiApplicationContract({
    summary: '查询资料详情',
    description: '按请求标识查询资料详情；受登录身份、操作权限与数据范围约束。',
    operationId: 'profile_get',
    session: 'required',
    authorization: false,
    privateNoStore: true,
    errors: [
      { status: 403, codes: ['PASSWORD_CHANGE_REQUIRED'] },
    ],
  })
  get(@Req() request: object): Promise<CurrentUserProfileDto> {
    return this.profile.getCurrent(getRequestAuthContext(request).userId)
  }

  @Patch()
  @ApiContractResponse({ status: HttpStatus.OK, type: CurrentUserProfileDto })
  @ApiApplicationContract({
    summary: '更新资料',
    description: '更新资料；并发写操作按接口要求携带版本号，并返回更新后的数据。',
    operationId: 'profile_update',
    session: 'required',
    authorization: false,
    csrf: true,
    badRequest: true,
    conflict: true,
    validation: true,
    privateNoStore: true,
    errors: [
      {
        status: 403,
        codes: ['CSRF_REJECTED', 'PASSWORD_CHANGE_REQUIRED'],
      },
      {
        status: 409,
        codes: ['EMAIL_ALREADY_EXISTS', 'MOBILE_ALREADY_EXISTS'],
      },
    ],
  })
  update(
    @Body() dto: UpdateCurrentUserProfileRequestDto,
    @Req() request: object,
  ): Promise<CurrentUserProfileDto> {
    const auth = getRequestAuthContext(request)
    return this.profile.updateCurrent(
      { actorUserId: auth.userId, requestId: getRequestId(request) },
      dto,
    )
  }

  @Post('avatar-uploads')
  @HttpCode(HttpStatus.CREATED)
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
  @ApiContractResponse({ status: HttpStatus.CREATED, type: ProfileAvatarUploadDto })
  @ApiApplicationContract({
    summary: '上传资料头像',
    description: '上传资料头像文件；服务端校验文件类型与大小后返回媒体资产信息。',
    operationId: 'profile_avatar_upload',
    session: 'required',
    authorization: false,
    csrf: true,
    badRequest: true,
    validation: true,
    privateNoStore: true,
    errors: [
      {
        status: 403,
        codes: ['CSRF_REJECTED', 'PASSWORD_CHANGE_REQUIRED'],
      },
      {
        status: 422,
        codes: [
          'PROFILE_AVATAR_INVALID',
          'PROFILE_AVATAR_TOO_LARGE',
          'PROFILE_AVATAR_UNAVAILABLE',
          'VALIDATION_FAILED',
        ],
      },
      {
        status: 503,
        codes: ['MEDIA_STORAGE_UNAVAILABLE'],
      },
    ],
  })
  uploadAvatar(
    @Req() request: SalesOrderDocumentMultipartRequest,
  ): Promise<ProfileAvatarUploadDto> {
    return this.avatars.upload(getRequestAuthContext(request).userId, request)
  }

  @Get('avatars/:id/content')
  @ApiContractResponse({
    status: HttpStatus.OK,
    content: Object.fromEntries(
      ['image/jpeg', 'image/png', 'image/webp'].map(mime => [
        mime,
        { schema: { type: 'string', format: 'binary' } },
      ]),
    ),
  })
  @ApiContractResponse({
    status: HttpStatus.NOT_MODIFIED,
    description: '头像 ETag 匹配，内容未修改。',
  })
  @ApiApplicationContract({
    summary: '读取资料头像内容',
    description: '读取资料头像的二进制内容，响应使用实际媒体类型而非 JSON 包装。',
    operationId: 'profile_avatar_content',
    session: 'required',
    authorization: false,
    badRequest: true,
    validation: true,
    privateNoStore: true,
    errors: [
      { status: 403, codes: ['PASSWORD_CHANGE_REQUIRED'] },
      { status: 404, codes: ['PROFILE_AVATAR_NOT_FOUND'] },
      { status: 422, codes: ['VALIDATION_FAILED'] },
      { status: 503, codes: ['MEDIA_STORAGE_UNAVAILABLE'] },
    ],
  })
  async avatar(
    @Param() params: ProfileAvatarParamDto,
    @Headers('if-none-match') tag: unknown,
    @Req() request: object,
    @Res({ passthrough: true }) response: AvatarContentResponse,
  ): Promise<StreamableFile | undefined> {
    return deliverAvatar(
      await this.avatars.content(
        getRequestAuthContext(request).userId,
        params.id,
        tag,
        'GET',
      ),
      response,
    )
  }

  @Head('avatars/:id/content')
  @ApiApplicationContract({
    summary: '读取资料头像响应头',
    description: '读取资料头像的响应头信息，不返回响应体。',
    operationId: 'profile_avatar_head_content',
    session: 'required',
    authorization: false,
    badRequest: true,
    validation: true,
    privateNoStore: true,
    errors: [
      { status: 403, codes: ['PASSWORD_CHANGE_REQUIRED'] },
      { status: 404, codes: ['PROFILE_AVATAR_NOT_FOUND'] },
      { status: 422, codes: ['VALIDATION_FAILED'] },
      { status: 503, codes: ['MEDIA_STORAGE_UNAVAILABLE'] },
    ],
  })
  async avatarHead(
    @Param() params: ProfileAvatarParamDto,
    @Headers('if-none-match') tag: unknown,
    @Req() request: object,
    @Res({ passthrough: true }) response: AvatarContentResponse,
  ): Promise<void> {
    deliverAvatar(
      await this.avatars.content(
        getRequestAuthContext(request).userId,
        params.id,
        tag,
        'HEAD',
      ),
      response,
    )
  }
}
