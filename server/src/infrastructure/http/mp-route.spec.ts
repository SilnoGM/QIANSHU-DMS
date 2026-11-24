import { isMpPreAuthRequest, isMpRequest, isMpRoutePath } from './mp-route'

describe('isMpRoutePath', () => {
  it.each([
    '/api/mp/auth/login',
    '/API/MP/auth/login',
    '/api/mp/invoice-requests?page=1',
  ])('matches %s', (path) => {
    expect(isMpRoutePath(path)).toBe(true)
  })

  it.each([
    '/api/mp',
    '/api/mpfoo',
    '/api/invoice-requests',
    '/mp/auth/login',
    '',
    '/api/%6dp/auth/login',
  ])('rejects %s', (path) => {
    expect(isMpRoutePath(path)).toBe(false)
  })
})

describe('isMpRequest', () => {
  it('reads url and strips the query string', () => {
    expect(isMpRequest({ url: '/api/mp/auth/me?x=1' })).toBe(true)
  })

  it('falls back to originalUrl', () => {
    expect(isMpRequest({ originalUrl: '/api/mp/auth/me' })).toBe(true)
  })

  it('returns false for malformed requests', () => {
    expect(isMpRequest(null)).toBe(false)
    expect(isMpRequest({})).toBe(false)
    expect(isMpRequest({ url: 42 })).toBe(false)
  })
})

describe('isMpPreAuthRequest', () => {
  it('matches only login and bind', () => {
    expect(isMpPreAuthRequest({ url: '/api/mp/auth/login' })).toBe(true)
    expect(isMpPreAuthRequest({ url: '/api/mp/auth/bind?x=1' })).toBe(true)
    expect(isMpPreAuthRequest({ url: '/api/mp/auth/me' })).toBe(false)
    expect(isMpPreAuthRequest({ url: '/api/invoice-requests' })).toBe(false)
  })
})
