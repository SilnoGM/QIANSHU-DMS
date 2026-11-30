const SHANGHAI_OFFSET_MS = 8 * 60 * 60 * 1000

/** 小程序运行在手机本地时区；展示统一按 Asia/Shanghai 墙钟。 */
export function formatShanghai(iso: string | null): string {
  if (iso === null) {
    return '—'
  }

  const date = new Date(iso)
  if (Number.isNaN(date.getTime())) {
    return '—'
  }

  const shifted = new Date(date.getTime() + SHANGHAI_OFFSET_MS)
  const pad = (value: number): string => String(value).padStart(2, '0')

  return `${shifted.getUTCFullYear()}-${pad(shifted.getUTCMonth() + 1)}-${pad(shifted.getUTCDate())} ${pad(shifted.getUTCHours())}:${pad(shifted.getUTCMinutes())}`
}
