import { ApiException } from '../../infrastructure/http/api.exception'

import { ProfileAvatarService } from './profile-avatar.service'

const USER_ID = '8ac94425-c78c-4b32-ae2d-e3ce808b0275'
const ASSET_ID = '7c1f2b3a-4d5e-4f60-8a91-b2c3d4e5f601'

function createService(avatarMediaAssetId: string | null) {
  const findUnique = jest.fn().mockResolvedValue(
    avatarMediaAssetId === null ? null : { avatarMediaAssetId },
  )
  const prisma = { userProfile: { findUnique } }
  const service = new ProfileAvatarService(
    prisma as never,
    {} as never,
    {} as never,
    {} as never,
    {} as never,
  )
  return { service, findUnique }
}

describe('ProfileAvatarService.contentForUser', () => {
  it('没有媒体头像时返回小程序专用 404', async () => {
    const { service } = createService(null)

    await expect(
      service.contentForUser(USER_ID, undefined, 'GET'),
    ).rejects.toMatchObject({
      code: 'MP_AVATAR_NOT_FOUND',
    })
  })

  it('只使用当前用户自己的头像资产读取内容', async () => {
    const { service, findUnique } = createService(ASSET_ID)
    const content = jest
      .spyOn(service, 'content')
      .mockResolvedValue({ status: 200, headers: {} })

    await expect(
      service.contentForUser(USER_ID, '"etag"', 'GET'),
    ).resolves.toEqual({ status: 200, headers: {} })

    expect(findUnique).toHaveBeenCalledWith({
      where: { userId: USER_ID },
      select: { avatarMediaAssetId: true },
    })
    expect(content).toHaveBeenCalledWith(USER_ID, ASSET_ID, '"etag"', 'GET')
  })

  it('把 Web 头像 404 映射为小程序错误码', async () => {
    const { service } = createService(ASSET_ID)
    jest.spyOn(service, 'content').mockRejectedValue(
      new ApiException(404, 'PROFILE_AVATAR_NOT_FOUND', '头像不存在'),
    )

    await expect(
      service.contentForUser(USER_ID, undefined, 'GET'),
    ).rejects.toMatchObject({
      code: 'MP_AVATAR_NOT_FOUND',
    })
  })
})
