/**
 * 外链 iframe 只允许 http(s) 公网地址。
 * 该判断同时用于点击入口与隐藏 iframe 路由的 beforeEnter，避免 query 被手工改成内网地址。
 */
export function isPrivateOrReservedHost(hostname: string): boolean {
  const host = hostname.trim().toLocaleLowerCase('en-US').replace(/^\[|\]$/gu, '').replace(/\.$/u, '')
  if (host === '' || host === 'localhost' || host.endsWith('.localhost') || host.endsWith('.local') || host.endsWith('.internal')) {
    return true
  }
  if (!host.includes('.') && !host.includes(':')) {
    return true
  }

  if (host.includes(':')) {
    return host === '::'
      || host === '::1'
      || /^f[cd][0-9a-f]{2}:/u.test(host)
      || /^fe[89ab][0-9a-f]:/u.test(host)
      || /^::ffff:127\./u.test(host)
      || /^::ffff:10\./u.test(host)
      || /^::ffff:192\.168\./u.test(host)
      || /^::ffff:172\.(?:1[6-9]|2\d|3[01])\./u.test(host)
  }

  const ipv4 = host.match(/^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})$/u)
  if (ipv4 === null) {
    return false
  }
  const octets = ipv4.slice(1).map(Number)
  if (octets.some(value => value > 255)) {
    return true
  }
  const [first, second] = octets
  return first === 0
    || first === 10
    || first === 127
    || (first === 169 && second === 254)
    || (first === 172 && second >= 16 && second <= 31)
    || (first === 192 && second === 168)
    || (first === 100 && second >= 64 && second <= 127)
    || (first === 198 && (second === 18 || second === 19))
    || first >= 224
}

export function isEmbeddableExternalLink(raw: string, pageProtocol: string): boolean {
  let parsed: URL
  try {
    parsed = new URL(raw)
  }
  catch {
    return false
  }
  if (parsed.protocol !== 'http:' && parsed.protocol !== 'https:') {
    return false
  }
  if (pageProtocol === 'https:' && parsed.protocol === 'http:') {
    return false
  }
  return !isPrivateOrReservedHost(parsed.hostname)
}
