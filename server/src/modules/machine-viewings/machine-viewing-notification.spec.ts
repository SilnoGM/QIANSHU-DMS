/* eslint-disable @typescript-eslint/no-unsafe-assignment, @typescript-eslint/no-unsafe-member-access -- Jest 匹配器返回 any，用于断言调用参数。 */
import {
  appointmentNotificationVariables,
  formatMachineViewingNoticeDate,
  formatMachineViewingNoticeTime,
  publishAppointmentNotification,
  rescheduleNotificationVariables,
  type MachineViewingNoticeAppointment,
} from './machine-viewing-notification'

function appointment(overrides: Partial<MachineViewingNoticeAppointment> = {}): MachineViewingNoticeAppointment {
  return {
    id: 'appointment-1',
    appointmentNo: 'MV/20261130-0001',
    appointmentDate: new Date('2026-11-30T00:00:00.000Z'),
    period: 'AM',
    hour: 11,
    site: 'NEW_TAIPEI_LINKOU',
    machineType: 'MINI_TILLER',
    customerName: '陈先生',
    customerPhone: '0912-345-678',
    contactPerson: '李华',
    scheduleRevision: 1,
    ...overrides,
  }
}

describe('machine viewing notification variables', () => {
  it('uses MM/DD dates and traditional 點 for hours', () => {
    expect(formatMachineViewingNoticeDate(new Date('2026-01-05T00:00:00.000Z'))).toBe('01/05')
    expect(formatMachineViewingNoticeTime(new Date('2026-11-30T00:00:00.000Z'), 'AM', 11)).toBe('11/30 上午 11點')
    expect(formatMachineViewingNoticeTime(new Date('2026-11-30T00:00:00.000Z'), 'PM', 3)).toBe('11/30 下午 3點')
    expect(formatMachineViewingNoticeTime(new Date('2026-11-30T00:00:00.000Z'), 'AM', null)).toBe('11/30 上午')
  })

  it('outputs short dates and traditional hours for appointment creation', () => {
    const variables = appointmentNotificationVariables(appointment())
    expect(variables.appointmentDate).toBe('11/30')
    expect(variables.hour).toBe('11點')
    expect(variables.period).toBe('上午')

    const withoutHour = appointmentNotificationVariables(appointment({ hour: null }))
    expect(withoutHour.appointmentDate).toBe('11/30')
    expect(withoutHour.hour).toBeNull()
  })

  it('uses the same format for both sides of a reschedule', () => {
    const variables = rescheduleNotificationVariables(
      appointment({ appointmentDate: new Date('2026-11-29T00:00:00.000Z'), hour: 10 }),
      appointment({ appointmentDate: new Date('2026-11-30T00:00:00.000Z'), hour: 11 }),
    )
    expect(variables.previousAppointmentTime).toBe('11/29 上午 10點')
    expect(variables.appointmentTime).toBe('11/30 上午 11點')
  })

  it('passes remark and tagged photo assets only when the appointment creator event is published', async () => {
    const publish = jest.fn().mockResolvedValue({
      notificationId: 'notification-1',
      duplicated: false,
      channels: [],
      warnings: [],
    })
    const transaction = {
      notification: {
        findUnique: jest.fn().mockResolvedValue({ status: 'COMPLETED' }),
      },
    }
    const now = new Date('2026-11-30T02:00:00.000Z')
    const appointmentWithMedia = appointment({
      remark: '客户想试机',
      photoMediaAssetIds: [
        '11111111-1111-4111-8111-111111111111',
        '22222222-2222-4222-8222-222222222222',
      ],
    })
    expect(appointmentNotificationVariables(appointmentWithMedia).remark).toBe('客户想试机')
    expect(appointmentNotificationVariables(appointment()).remark).toBe('')

    await expect(publishAppointmentNotification(
      transaction as never,
      { publish } as never,
      appointmentWithMedia,
      now,
      'actor-1',
    )).resolves.toBe(true)

    expect(publish).toHaveBeenCalledWith(expect.objectContaining({
      eventType: 'MACHINE_VIEWING_APPOINTMENT_CREATED',
      variables: expect.objectContaining({ remark: '客户想试机' }),
      media: [
        { assetId: '11111111-1111-4111-8111-111111111111', sourceKey: 'machineViewing.materialPhoto' },
        { assetId: '22222222-2222-4222-8222-222222222222', sourceKey: 'machineViewing.materialPhoto' },
      ],
      requestedByUserId: 'actor-1',
    }), { transaction, now })

    publish.mockClear()
    await publishAppointmentNotification(transaction as never, { publish } as never, appointment(), now)
    expect(publish.mock.calls[0]?.[0]).not.toHaveProperty('media')
  })
})
