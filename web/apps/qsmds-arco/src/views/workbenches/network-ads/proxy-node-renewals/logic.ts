import type { EligibleProxyNodeDto, ProxyNodeRenewalDto } from '@/api/generated/types.gen'

export type ProxyNodeRenewalStatus = ProxyNodeRenewalDto['status']

export const PROXY_NODE_RENEWAL_STATUS_META: Record<ProxyNodeRenewalStatus, { labelKey: string, tagClass: string }> = {
  PENDING_PAYMENT_CODE: {
    labelKey: 'proxyNodeRenewal.status.pendingPaymentCode',
    tagClass: 'border-sky-500/35 bg-sky-500/10 text-sky-700 dark:text-sky-300',
  },
  PENDING: {
    labelKey: 'proxyNodeRenewal.status.pending',
    tagClass: 'border-amber-500/35 bg-amber-500/10 text-amber-700 dark:text-amber-300',
  },
  COMPLETED: {
    labelKey: 'proxyNodeRenewal.status.completed',
    tagClass: 'border-primary/35 bg-primary/10 text-primary dark:text-emerald-300',
  },
  REJECTED: {
    labelKey: 'proxyNodeRenewal.status.rejected',
    tagClass: 'border-destructive/35 bg-destructive/10 text-destructive',
  },
  WITHDRAWN: {
    labelKey: 'proxyNodeRenewal.status.withdrawn',
    tagClass: 'border-border bg-muted text-muted-foreground',
  },
  VOIDED: {
    labelKey: 'proxyNodeRenewal.status.voided',
    tagClass: 'border-border bg-muted text-muted-foreground',
  },
}

export function proxyNodeRenewalStatusMeta(status: ProxyNodeRenewalStatus) {
  return PROXY_NODE_RENEWAL_STATUS_META[status]
}

export const PROXY_NODE_RENEWAL_STATUS_FILTER_OPTIONS: { value: 'ALL' | ProxyNodeRenewalStatus, labelKey: string }[] = [
  { value: 'ALL', labelKey: 'proxyNodeRenewal.status.all' },
  ...(Object.keys(PROXY_NODE_RENEWAL_STATUS_META) as ProxyNodeRenewalStatus[]).map(status => ({
    value: status,
    labelKey: PROXY_NODE_RENEWAL_STATUS_META[status].labelKey,
  })),
]

export function resolveProxyNodeRenewalSourceKey(source: ProxyNodeRenewalDto['node']['source']): string {
  return source === 'IPFOXY' ? 'proxyNodeRenewal.source.ipfoxy' : 'proxyNodeRenewal.source.manual'
}

export function resolveProxyNodeRenewalSourceLabel(source: ProxyNodeRenewalDto['node']['source']): string {
  return source === 'IPFOXY' ? 'IPFoxy' : '手动维护'
}

export function resolveProxyNodeRenewalTypeLabel(ipType: string): string {
  if (ipType === 'MANUAL') {
    return '手动维护'
  }
  if (ipType === 'STATIC_DATACENTER') {
    return '静态数据中心'
  }
  if (ipType === 'STATIC_ISP') {
    return '静态住宅'
  }
  if (ipType === 'STATIC_ISP_PRO') {
    return '静态住宅 Pro'
  }
  return ipType
}

export function resolveProxyNodeRenewalCountryLabel(node: { countryCode?: string | null, countryName?: string | null }): string {
  const code = node.countryCode?.trim().toUpperCase() ?? ''
  const name = node.countryName?.trim() ?? ''
  if (code !== '' && name !== '') {
    return `${code}-${name}`
  }
  if (code !== '') {
    return code
  }
  if (name !== '') {
    return name
  }
  return '—'
}

export function proxyNodeRenewalNodeAddress(node: { host: string, port: number }): string {
  return `${node.host}:${node.port}`
}

const EXPIRY_FORMATTER = new Intl.DateTimeFormat('en-CA-u-ca-gregory-nu-latn', {
  year: 'numeric',
  month: '2-digit',
  day: '2-digit',
  hour: '2-digit',
  minute: '2-digit',
  hourCycle: 'h23',
  timeZone: 'Asia/Shanghai',
})

export function formatProxyNodeRenewalExpiry(value: string): string {
  const date = new Date(value)
  if (!Number.isFinite(date.getTime())) {
    return '—'
  }
  const parts = new Map(EXPIRY_FORMATTER.formatToParts(date).map(part => [part.type, part.value]))
  return `${parts.get('year')}-${parts.get('month')}-${parts.get('day')} ${parts.get('hour')}:${parts.get('minute')}`
}

export function eligibleNodeOptionLabel(node: EligibleProxyNodeDto): string {
  const address = proxyNodeRenewalNodeAddress(node)
  const region = resolveProxyNodeRenewalCountryLabel(node)
  const source = node.source === 'IPFOXY' ? 'IPFoxy' : '手动维护'
  const expiry = formatProxyNodeRenewalExpiry(node.expiresAt)
  return `${address} · ${region} · ${source} · 到期 ${expiry}`
}

export function buildProxyNodeRenewalCopyText(input: {
  readonly renewalNo: string
  readonly nodeHost: string
  readonly nodePort: number
  readonly countryLabel: string
  readonly sourceLabel: string
  readonly link: string
}): string {
  return [
    '【静态续费】',
    `节点：${input.nodeHost}:${input.nodePort}（${input.countryLabel}）`,
    `节点来源：${input.sourceLabel}`,
    `申请单号：${input.renewalNo}`,
    `静态续费链接：${input.link}`,
  ].join('\n')
}

export function buildProxyNodeRenewalDetailLink(origin: string, href: string): string {
  return `${origin.replace(/\/+$/u, '')}${href}`
}

export function proxyNodeRenewalQrUrl(id: string, scope: 'self' | 'finance'): string {
  return scope === 'self'
    ? `/api/proxy-node-renewals/me/${encodeURIComponent(id)}/qr-content`
    : `/api/proxy-node-renewals/${encodeURIComponent(id)}/qr-content`
}

export function proxyNodeRenewalProofUrl(id: string, scope: 'self' | 'finance'): string {
  return scope === 'self'
    ? `/api/proxy-node-renewals/me/${encodeURIComponent(id)}/payment-proof-content`
    : `/api/proxy-node-renewals/${encodeURIComponent(id)}/payment-proof-content`
}

export function sumProxyNodeRenewalCounts(
  counts: readonly { status: ProxyNodeRenewalStatus, count: number }[],
): Record<string, number> {
  const result: Record<string, number> = {}
  let all = 0
  for (const entry of counts) {
    result[entry.status] = entry.count
    all += entry.count
  }
  result.ALL = all
  return result
}
