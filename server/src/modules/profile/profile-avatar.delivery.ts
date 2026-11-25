import { StreamableFile } from '@nestjs/common'

import type { ProfileAvatarContent } from './profile-avatar.service'

export interface AvatarContentResponse {
  setHeader(name: string, value: string): unknown
  status(value: number): unknown
}

/** Web 与小程序头像接口共用同一套响应头/流投递逻辑。 */
export function deliverAvatar(
  result: ProfileAvatarContent,
  response: AvatarContentResponse,
): StreamableFile | undefined {
  response.status(result.status)
  for (const [name, value] of Object.entries(result.headers)) {
    response.setHeader(name, value)
  }
  return result.stream ? new StreamableFile(result.stream) : undefined
}
