import { resolveApiBaseUrl } from './env'
import { getToken } from './token'
import type { MpUser } from './types'

const CACHE_KEY = 'qianshu_mp_avatar_cache'
const CACHE_FILE = 'profile-avatar'

interface AvatarCache {
  userId: string
  assetId: string
  path: string
}

function readCache(): AvatarCache | null {
  try {
    const value: unknown = wx.getStorageSync(CACHE_KEY)
    if (typeof value !== 'object' || value === null) {
      return null
    }
    const candidate = value as Partial<AvatarCache>
    if (
      typeof candidate.userId === 'string'
      && typeof candidate.assetId === 'string'
      && typeof candidate.path === 'string'
    ) {
      return {
        userId: candidate.userId,
        assetId: candidate.assetId,
        path: candidate.path,
      }
    }
  }
  catch {
    // 缓存不可用时直接走下载，不影响页面。
  }
  return null
}

function fileExists(filePath: string): Promise<boolean> {
  return new Promise<boolean>((resolve) => {
    wx.getFileSystemManager().access({
      path: filePath,
      success: () => resolve(true),
      fail: () => resolve(false),
    })
  })
}

function downloadAvatar(token: string): Promise<string> {
  return new Promise<string>((resolve, reject) => {
    wx.downloadFile({
      url: `${resolveApiBaseUrl()}/mp/profile/avatar`,
      header: { authorization: `Bearer ${token}` },
      success: (result) => {
        if (result.statusCode === 200 && result.tempFilePath.length > 0) {
          resolve(result.tempFilePath)
          return
        }
        reject(new Error(`avatar_http_${result.statusCode}`))
      },
      fail: () => reject(new Error('avatar_download_failed')),
    })
  })
}

function saveAvatar(tempFilePath: string): Promise<string> {
  return new Promise<string>((resolve, reject) => {
    wx.getFileSystemManager().saveFile({
      tempFilePath,
      filePath: `${wx.env.USER_DATA_PATH}/${CACHE_FILE}`,
      success: result => resolve(result.savedFilePath),
      fail: () => reject(new Error('avatar_save_failed')),
    })
  })
}

/**
 * 头像只在用户有媒体头像时下载；失败一律回退姓名首字，不阻塞资料页。
 * 缓存以 userId + avatarAssetId 为版本，换头像后自动重新下载。
 */
export async function resolveAvatar(user: MpUser): Promise<string | null> {
  const assetId = user.avatarAssetId
  if (assetId === null || assetId.length === 0) {
    return null
  }

  const cached = readCache()
  if (
    cached !== null
    && cached.userId === user.id
    && cached.assetId === assetId
    && await fileExists(cached.path)
  ) {
    return cached.path
  }

  const token = getToken()
  if (token === null) {
    return null
  }

  try {
    const tempFilePath = await downloadAvatar(token)
    const savedPath = await saveAvatar(tempFilePath)
    try {
      const cache: AvatarCache = {
        userId: user.id,
        assetId,
        path: savedPath,
      }
      wx.setStorageSync(CACHE_KEY, cache)
    }
    catch {
      // 仅本次运行可用；下次重新下载。
    }
    return savedPath
  }
  catch {
    return null
  }
}

/** 姓名首字作为无头像/加载失败时的稳定占位。 */
export function avatarInitial(displayName: string): string {
  const first = Array.from(displayName.trim())[0]
  return first ?? '?'
}
