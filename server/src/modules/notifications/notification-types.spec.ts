import {
  IMPLEMENTED_NOTIFICATION_EVENT_TYPES,
  NOTIFICATION_EVENT_DYNAMIC_TARGET_LABELS,
  NOTIFICATION_EVENT_VARIABLES,
  notificationEventVariableDefinitions,
} from './notification.types'

describe('notification dynamic target labels', () => {
  it('describes who receives every implemented event in COMMAND_TARGET mode', () => {
    for (const eventType of IMPLEMENTED_NOTIFICATION_EVENT_TYPES) {
      expect(NOTIFICATION_EVENT_DYNAMIC_TARGET_LABELS[eventType]?.trim().length).toBeGreaterThan(0)
    }
  })
})

describe('sales receipt notification submitter variable', () => {
  it.each([
    'SALES_RECEIPT_REVIEW_PENDING',
    'SALES_RECEIPT_VOUCHER_SENT',
    'SALES_RECEIPT_APPROVED',
    'SALES_RECEIPT_REJECTED',
  ] as const)('exposes submitterName on %s', (eventType) => {
    expect(NOTIFICATION_EVENT_VARIABLES[eventType]).toContain('submitterName')
    const definition = notificationEventVariableDefinitions(eventType)?.find(variable => variable.name === 'submitterName')
    expect(definition).toMatchObject({
      label: '提交人',
      required: true,
      sensitive: false,
      maxLength: 128,
    })
  })
})
