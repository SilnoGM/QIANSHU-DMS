import { ApiProperty } from '@nestjs/swagger'

import { AuthContextDto } from '../../auth/dto/auth-context.dto'

/**
 * 移动端登录与改密响应：在标准 AuthContext 外层携带 Bearer token。
 *
 * token 只允许出现在登录与改密响应中，`/me` 与业务接口不得返回；客户端应存入 Keychain。
 */
export class MobileAuthSessionDto extends AuthContextDto {
  @ApiProperty({
    description: 'Bearer 访问令牌；仅登录与改密响应返回，客户端必须存入 Keychain。',
    example: '<opaque-session-token>',
    type: 'string',
  })
  token!: string

  @ApiProperty({
    description: '访问令牌类型，固定为 Bearer。',
    enum: ['Bearer'],
    example: 'Bearer',
  })
  tokenType!: 'Bearer'
}
