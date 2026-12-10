import type { CreateManualProxyNodeRequestDto } from '../../../api/generated/types.gen'

export type ManualProtocol = 'VLESS' | 'SOCKS5' | 'HTTP' | 'SSH'

export interface ManualNodeFormValues {
  host: string
  port: string
  protocol: ManualProtocol
  publicIp: string
  countryCode: string
  countryName: string
  boughtAt: string
  expiresAt: string
  username: string
  password: string
  credentialUri: string
  remark: string
}

export interface ManualNodeFormValidationContext {
  /** 编辑时密码与链接留空表示保持原值。 */
  readonly editing: boolean
  readonly existingCredentialUri: string | null
}

const VLESS_PREFIX = 'vless://'

export function createEmptyManualNodeForm(): ManualNodeFormValues {
  return {
    host: '',
    port: '',
    protocol: 'VLESS',
    publicIp: '',
    countryCode: '',
    countryName: '',
    boughtAt: '',
    expiresAt: '',
    username: '',
    password: '',
    credentialUri: '',
    remark: '',
  }
}

export function toLocalInput(value: string): string {
  const date = new Date(value)
  if (Number.isNaN(date.getTime())) {
    return ''
  }
  const offset = date.getTimezoneOffset() * 60_000
  return new Date(date.getTime() - offset).toISOString().slice(0, 16)
}

export function toIsoOrNull(value: string): string | null {
  if (value === '') {
    return null
  }
  const date = new Date(value)
  return Number.isNaN(date.getTime()) ? null : date.toISOString()
}

/**
 * 手动节点表单校验。
 *
 * 编辑时密码与 VLESS 链接不回显，留空表示保持原值；因此不能把空密码
 * 当成「只填了账号」，也不能要求 VLESS 链接重新填写。
 */
export function validateManualNodeForm(
  form: ManualNodeFormValues,
  context: ManualNodeFormValidationContext,
): string | null {
  if (form.host.trim() === '') {
    return '请填写连接地址'
  }

  const port = Number(form.port)
  if (!Number.isInteger(port) || port < 1 || port > 65_535) {
    return '端口必须是 1 到 65535 的整数'
  }

  if (toIsoOrNull(form.expiresAt) === null) {
    return '请填写到期时间'
  }

  const username = form.username.trim()
  const password = form.password
  const passwordKept = context.editing && password === ''
  if (!passwordKept && (username === '') !== (password === '')) {
    return '账号和密码必须同时填写'
  }

  const credentialUri = form.credentialUri.trim()
  if (credentialUri !== '' && !credentialUri.startsWith(VLESS_PREFIX)) {
    return 'VLESS 链接必须以 vless:// 开头'
  }

  const existingCredentialUri = context.existingCredentialUri?.trim() ?? ''
  const hasCredentialUri = credentialUri !== ''
    || (context.editing && existingCredentialUri !== '')

  if (form.protocol === 'VLESS' && !hasCredentialUri) {
    return 'VLESS 节点必须填写专用链接'
  }

  if (form.protocol !== 'VLESS' && username === '' && !hasCredentialUri) {
    return '请填写账号密码或专用链接'
  }

  return null
}

/** 组装提交载荷；空字段不发送，编辑时未提供的凭据保持原值。 */
export function buildManualNodePayload(
  form: ManualNodeFormValues,
): CreateManualProxyNodeRequestDto {
  const boughtAt = form.boughtAt === '' ? null : toIsoOrNull(form.boughtAt)

  return {
    host: form.host.trim(),
    port: Number(form.port),
    protocol: form.protocol,
    expiresAt: toIsoOrNull(form.expiresAt) as string,
    ...(form.publicIp.trim() === '' ? {} : { publicIp: form.publicIp.trim() }),
    ...(form.countryCode.trim() === ''
      ? {}
      : { countryCode: form.countryCode.trim().toUpperCase() }),
    ...(form.countryName.trim() === ''
      ? {}
      : { countryName: form.countryName.trim() }),
    ...(boughtAt === null ? {} : { boughtAt }),
    ...(form.username.trim() === '' ? {} : { username: form.username.trim() }),
    ...(form.password === '' ? {} : { password: form.password }),
    ...(form.credentialUri.trim() === ''
      ? {}
      : { credentialUri: form.credentialUri.trim() }),
    ...(form.remark.trim() === '' ? {} : { remark: form.remark.trim() }),
  }
}
