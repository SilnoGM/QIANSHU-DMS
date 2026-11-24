export function maskOpenid(openid: string): string {
  if (openid.length <= 8) {
    return '…'
  }
  return `${openid.slice(0, 4)}…${openid.slice(-4)}`
}
