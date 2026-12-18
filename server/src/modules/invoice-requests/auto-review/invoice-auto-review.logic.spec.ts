import {
  classifyInvoiceAutoReviewFailure,
  classifyInvoiceAutoReviewRequest,
  invoiceAutoReviewRetryDelayMs,
} from './invoice-auto-review.logic'

describe('classifyInvoiceAutoReviewRequest', () => {
  const pending = { status: 'PENDING_REVIEW', version: 1, submittedOnBehalfByUserId: null }

  it('proceeds for a pending request matching the job version', () => {
    expect(classifyInvoiceAutoReviewRequest(pending, 1)).toEqual({ action: 'PROCEED' })
  })

  it('treats already notified or later states as done', () => {
    for (const status of ['NOTIFIED', 'ISSUED', 'SETTLED']) {
      expect(classifyInvoiceAutoReviewRequest({ ...pending, status }, 1)).toEqual({ action: 'DONE' })
    }
  })

  it('treats cancelled or returned requests as cancelled', () => {
    for (const status of ['CANCELLED', 'RETURNED']) {
      expect(classifyInvoiceAutoReviewRequest({ ...pending, status }, 1)).toEqual({ action: 'CANCELLED' })
    }
  })

  it('cancels a superseded job when the request was resubmitted at a newer version', () => {
    expect(classifyInvoiceAutoReviewRequest({ ...pending, version: 3 }, 1)).toEqual({ action: 'CANCELLED' })
  })

  it('blocks terminal states and imported requests instead of retrying forever', () => {
    expect(classifyInvoiceAutoReviewRequest({ ...pending, submittedOnBehalfByUserId: 'actor' }, 1))
      .toMatchObject({ action: 'BLOCKED', retryable: false })
    expect(classifyInvoiceAutoReviewRequest({ ...pending, version: 0 }, 1))
      .toMatchObject({ action: 'BLOCKED', retryable: false })
  })
})

describe('classifyInvoiceAutoReviewFailure', () => {
  it('marks missing/permission/status errors terminal and state conflicts retryable', () => {
    expect(classifyInvoiceAutoReviewFailure('INVOICE_REQUEST_NOT_FOUND')).toBe('TERMINAL')
    expect(classifyInvoiceAutoReviewFailure('INVOICE_REQUEST_STATUS_NOT_ALLOWED')).toBe('TERMINAL')
    expect(classifyInvoiceAutoReviewFailure('INVOICE_REQUEST_STATE_CHANGED')).toBe('RETRYABLE')
    expect(classifyInvoiceAutoReviewFailure('UNKNOWN')).toBe('RETRYABLE')
  })

  it('returns retry delays then null when attempts exhausted', () => {
    expect(invoiceAutoReviewRetryDelayMs(1)).toBe(60_000)
    expect(invoiceAutoReviewRetryDelayMs(2)).toBe(300_000)
    expect(invoiceAutoReviewRetryDelayMs(3)).toBe(900_000)
    expect(invoiceAutoReviewRetryDelayMs(4)).toBeNull()
  })
})
