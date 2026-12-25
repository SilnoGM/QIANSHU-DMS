import { operationsOceanLineSelect, serializeOperationsOceanAllLine, serializeOperationsOceanLine } from './operations-ocean-container.service'

describe('operations ocean shipment number', () => {
  it('reads the linked shipment number and identifier without deriving them from its mark', () => {
    expect(operationsOceanLineSelect.shipment.select).toHaveProperty('shipmentNo', true)
    expect(operationsOceanLineSelect.shipment.select).toHaveProperty('id', true)
    const row = {
      shipment: { id: 'part-1', shipmentNo: 'PKG/20260917-00007', shippingMarkText: 'TEST/货件-01', purchaseOrder: { id: 'po', orderNo: 'PO/01', salesOrder: null } },
    } as unknown as Parameters<typeof serializeOperationsOceanLine>[0]
    expect(serializeOperationsOceanLine(row)).toMatchObject({ shipmentId: 'part-1', shipmentNo: 'PKG/20260917-00007', shippingMark: 'TEST/货件-01' })
  })

  it('returns null when no shipment is linked', () => {
    const row = { shipment: null } as unknown as Parameters<typeof serializeOperationsOceanLine>[0]
    expect(serializeOperationsOceanLine(row)).toMatchObject({ shipmentId: null, shipmentNo: null })
  })

  it('hides the shipment identifier from non-owned rows in the all-lines response', () => {
    const row = {
      shipment: {
        id: 'part-1',
        shipmentNo: 'PKG/20260917-00007',
        shippingMarkText: 'TEST/货件-01',
        purchaseOrder: { id: 'po', orderNo: 'PO/01', salesOrder: null },
        ownershipCurrent: { ownerSalesOrder: { id: 'sale-1', orderNo: 'SO/01', issuerUserId: 'owner-1' } },
      },
    } as unknown as Parameters<typeof serializeOperationsOceanLine>[0]
    expect(serializeOperationsOceanAllLine(row, 'owner-1')).toMatchObject({ mine: true, shipmentId: 'part-1' })
    expect(serializeOperationsOceanAllLine(row, 'other-user')).toMatchObject({ mine: false, shipmentId: null })
  })
})
