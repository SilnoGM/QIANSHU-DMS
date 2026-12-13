export function communityImageContentUrl(assetId: string): string {
  return `/api/community/post-images/${encodeURIComponent(assetId)}/content`
}
