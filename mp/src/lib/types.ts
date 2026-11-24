export interface MpUser {
  id: string
  username: string
  displayName: string
  mustChangePassword: boolean
}

export interface MpBinding {
  id: string
  maskedOpenid: string
  boundAt: string
  lastLoginAt: string | null
  current: boolean
}

export interface MpMe {
  user: MpUser
  permissions: string[]
  bindings: MpBinding[]
  currentBindingId: string | null
}

export interface MpLoginBoundResponse {
  status: 'BOUND'
  token: string
  me: MpMe
}

export interface MpLoginUnboundResponse {
  status: 'UNBOUND'
}

export type MpLoginResponse = MpLoginBoundResponse | MpLoginUnboundResponse

export interface MpBindResponse {
  token: string
  me: MpMe
  addedBinding: boolean
}

export interface MpBindingsResponse {
  items: MpBinding[]
}
