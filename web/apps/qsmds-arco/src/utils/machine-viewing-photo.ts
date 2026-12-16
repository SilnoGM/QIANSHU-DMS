/** 看机预约照片的私有内容地址；资产 ID 为已合成标签展示图 ID。 */
export function machineViewingPhotoContentUrl(mediaAssetId: string): string {
  return `/api/machine-viewings/photos/${encodeURIComponent(mediaAssetId)}/content`
}
