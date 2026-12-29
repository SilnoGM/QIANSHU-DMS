import DesignSystem
import PurchaseShipments
import SalesOrders
import SwiftUI
import UIKit

/// 出货信息只读抽屉：展示货物/收货人/收款与费用/备注四组字段并复制固定模板文本。
///
/// 仅写系统剪贴板，不修改任何业务数据；复制后保留抽屉便于核对，可继续操作或关闭。
struct ShipmentShippingInfoSheet: View {
    let shipment: ShipmentListItem
    let salesOrderService: (any SalesOrdersServing)?
    let onUnauthorized: @MainActor () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var model: ShipmentShippingInfoModel
    @State private var notice: (message: String, isError: Bool)?
    @State private var noticeTask: Task<Void, Never>?

    init(
        shipment: ShipmentListItem,
        salesOrderService: (any SalesOrdersServing)?,
        onUnauthorized: @escaping @MainActor () -> Void
    ) {
        self.shipment = shipment
        self.salesOrderService = salesOrderService
        self.onUnauthorized = onUnauthorized
        let loader = salesOrderService.map(SalesOrderDetailServiceLoader.init(service:))
        _model = State(initialValue: ShipmentShippingInfoModel(
            shipment: shipment,
            salesOrderService: loader,
            onUnauthorized: onUnauthorized
        ))
    }

    var body: some View {
        SalesOrderActionSheetScaffold(
            title: "出货信息",
            subtitle: "\(ShipmentLogic.shipmentNoText(shipment.shipmentNo)) · \(shipment.purchaseOrder.orderNo)",
            maxContentHeight: 560,
            maxSheetHeight: 780
        ) {
            dismiss()
        } content: {
            VStack(alignment: .leading, spacing: AppSpacing.md) {
                if let notice {
                    SalesOrderFormNotice(
                        style: notice.isError ? .danger : .success,
                        message: notice.message
                    )
                }
                if model.isLoading {
                    QsLoadingView("正在加载出货信息…")
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, AppSpacing.xl)
                }
                else if let errorMessage = model.errorMessage {
                    QsErrorBanner(errorMessage, onRetry: {
                        Task { await model.load() }
                    })
                }
                else if model.info != nil {
                    fieldsCard
                    if model.missingSalesSource {
                        SalesOrderFormNotice(
                            style: .info,
                            message: "该货件没有销售来源，客户与代收资料暂缺。"
                        )
                    }
                }
            }
            .padding(.horizontal, AppSpacing.pageHorizontal)
            .padding(.top, AppSpacing.md)
            .padding(.bottom, AppSpacing.xl)
            .frame(maxWidth: .infinity, alignment: .leading)
        } footer: {
            QsSheetFooter {
                QsSecondaryButton("关闭") {
                    dismiss()
                }
            } trailing: {
                QsPrimaryButton(
                    "复制信息",
                    systemImage: "doc.on.doc",
                    isDisabled: !model.canCopy
                ) {
                    copyShippingInfo()
                }
            }
        }
        .task {
            await model.load()
        }
        .onDisappear {
            noticeTask?.cancel()
        }
    }

    private var fieldsCard: some View {
        QsContentCard(padding: AppSpacing.cardPaddingCompact, cornerRadius: 16) {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(model.fields.enumerated()), id: \.element.id) { index, field in
                    if index > 0, field.groupStart {
                        Rectangle()
                            .fill(AppColor.hair)
                            .frame(height: 0.5)
                            .padding(.vertical, 10)
                    }
                    else if index > 0 {
                        Spacer(minLength: 10)
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        Text(field.title)
                            .font(AppTypography.captionSmall)
                            .foregroundStyle(AppColor.titanium2Text)
                        Text(displayValue(field.value))
                            .font(field.key == .shippingMark ? AppTypography.caption.weight(.medium).monospacedDigit() : AppTypography.secondary)
                            .foregroundStyle(trimmed(field.value) == nil ? AppColor.titanium2Text : AppColor.ink)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    private func displayValue(_ value: String?) -> String {
        trimmed(value) ?? "—"
    }

    private func trimmed(_ value: String?) -> String? {
        let text = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return text.isEmpty ? nil : text
    }

    private func copyShippingInfo() {
        guard model.canCopy else { return }
        let text = model.copyText
        UIPasteboard.general.string = text
        UIAccessibility.post(notification: .announcement, argument: "出货信息已复制")
        showNotice("出货信息已复制", isError: false)
    }

    private func showNotice(_ message: String, isError: Bool) {
        noticeTask?.cancel()
        notice = (message, isError)
        noticeTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled else { return }
            if notice?.message == message {
                notice = nil
            }
        }
    }
}
