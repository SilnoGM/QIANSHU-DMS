import PurchaseShipments

/// 木架提报抽屉所需的最小货件定位信息（到仓货件行与海运柜次明细分页共用）。
struct PackagingCostTarget: Equatable {
    let shipmentID: String
    let shipmentNo: String?
    let purchaseOrderNo: String?

    init(shipmentID: String, shipmentNo: String?, purchaseOrderNo: String?) {
        self.shipmentID = shipmentID
        self.shipmentNo = shipmentNo
        self.purchaseOrderNo = purchaseOrderNo
    }

    /// 从到仓货件列表行构造。
    init(shipment: ShipmentListItem) {
        self.shipmentID = shipment.id
        self.shipmentNo = shipment.shipmentNo
        self.purchaseOrderNo = shipment.purchaseOrder.orderNo
    }
}
