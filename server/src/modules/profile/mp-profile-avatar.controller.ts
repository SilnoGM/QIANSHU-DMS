import {
  Controller,
  Get,
  Headers,
  Req,
  Res,
  StreamableFile,
} from '@nestjs/common'
import { ApiTags } from '@nestjs/swagger'

import { ApiApplicationContract } from '../../openapi/api-contract.decorator'
import { ApiContractResponse } from '../../openapi/contract-response.decorator'
import { getRequestAuthContext } from '../auth/auth-context'
import {
  AllowPasswordChangeRequired,
  RequireAuthenticatedSession,
} from '../auth/decorators/auth.decorators'
import {
  deliverAvatar,
  type AvatarContentResponse,
} from './profile-avatar.delivery'
import { ProfileAvatarService } from './profile-avatar.service'

const AVATAR_CONTENT = Object.fromEntries(
  ['image/jpeg', 'image/png', 'image/webp'].map(mime => [
    mime,
    { schema: { type: 'string', format: 'binary' } },
  ]),
)

/**
 * 小程序头像读取专用表面：只认 Bearer MP 会话，且只返回当前用户自己的头像。
 */
@ApiTags('mp')
@Controller('mp/profile')
export class MpProfileAvatarController {
  constructor(private readonly avatars: ProfileAvatarService) {}

  @Get('avatar')
  @RequireAuthenticatedSession()
  @AllowPasswordChangeRequired()
  @ApiContractResponse({ status: 200, content: AVATAR_CONTENT })
  @ApiApplicationContract({
    summary: '查询小程序头像资料',
    description: '返回小程序头像配置资料。',
    operationId: 'mp_profile_avatar',
    session: 'required',
    auth: 'bearer',
    privateNoStore: true,
    errors: [
      { status: 401, codes: ['AUTHENTICATION_REQUIRED'] },
      { status: 404, codes: ['MP_AVATAR_NOT_FOUND'] },
      { status: 503, codes: ['MEDIA_STORAGE_UNAVAILABLE'] },
    ],
  })
  async avatar(
    @Headers('if-none-match') tag: unknown,
    @Req() request: object,
    @Res({ passthrough: true }) response: AvatarContentResponse,
  ): Promise<StreamableFile | undefined> {
    return deliverAvatar(
      await this.avatars.contentForUser(
        getRequestAuthContext(request).userId,
        tag,
        'GET',
      ),
      response,
    )
  }
}
