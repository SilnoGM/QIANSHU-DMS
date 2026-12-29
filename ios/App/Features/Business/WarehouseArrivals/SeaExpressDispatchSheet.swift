import DesignSystem
import PurchaseShipments
import SwiftUI

/// 发海快抽屉：货件摘要、顺联航确认或优集四项补充信息校验与提交。
struct SeaExpressDispatchSheet: View {
    let onUnauthorized: @MainActor () -> Void
    let onSubmitted: @MainActor (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var model: SeaExpressDispatchModel

    init(
        shipment: ShipmentListItem,
        service: (any SeaExpressDispatchServing)?,
        onUnauthorized: @escaping @MainActor () -> Void,
        onSubmitted: @escaping @MainActor (String) -> Void
    ) {
        self.onUnauthorized = onUnauthorized
        self.onSubmitted = onSubmitted
        _model = State(initialValue: SeaExpressDispatchModel(
            shipment: shipment,
            service: service,
            onUnauthorized: onUnauthorized
        ))
    }

    var body: some View {
        SalesOrderActionSheetScaffold(
            title: model.title,
            subtitle: model.subtitle,
            isCloseDisabled: model.isSubmitting,
            maxContentHeight: 580,
            maxSheetHeight: 800
        ) {
            if !model.isSubmitting {
                dismiss()
            }
        } content: {
            VStack(alignment: .leading, spacing: AppSpacing.lg) {
                if let error = model.errorMessage {
                    SalesOrderFormNotice(style: .danger, message: "操作失败：\(error)")
                }
                summarySection
                if model.isYouji {
                    youjiFieldsSection
                }
            }
            .padding(.horizontal, AppSpacing.pageHorizontal)
            .padding(.top, AppSpacing.md)
            .padding(.bottom, AppSpacing.xl)
            .frame(maxWidth: .infinity, alignment: .leading)
        } footer: {
            QsSheetFooter {
                QsSecondaryButton("取消", isDisabled: model.isSubmitting) {
                    dismiss()
                }
            } trailing: {
                QsPrimaryButton(
                    "确认发海快",
                    isLoading: model.isSubmitting,
                    isDisabled: !model.canSubmit
                ) {
                    Task { await model.submit() }
                }
            }
        }
        .onChange(of: model.completionMessage) { _, message in
            guard let message else { return }
            dismiss()
            onSubmitted(message)
        }
    }

    private var summarySection: some View {
        SalesOrderFormSection(title: "货件信息") {
            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                ForEach(model.summaryFields) { field in
                    VStack(alignment: .leading, spacing: 3) {
                        Text(field.label)
                            .font(AppTypography.captionSmall)
                            .foregroundStyle(AppColor.titanium2Text)
                        Text(field.value)
                            .font(AppTypography.secondary.weight(.medium))
                            .foregroundStyle(field.value == "—" ? AppColor.titanium2Text : AppColor.ink)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    private var youjiFieldsSection: some View {
        SalesOrderFormSection(title: "优集海快信息") {
            SalesOrderCompactInput(
                label: "出货重量（kg）",
                text: Binding(
                    get: { model.grossWeightKg },
                    set: { model.updateGrossWeightKg($0) }
                ),
                placeholder: "例如 12.50",
                keyboardType: .decimalPad,
                isDisabled: model.isSubmitting
            )
            SalesOrderCompactInput(
                label: "运费（RMB）",
                text: Binding(
                    get: { model.freightAmountCny },
                    set: { model.updateFreightAmountCny($0) }
                ),
                placeholder: "例如 95.00",
                keyboardType: .decimalPad,
                isDisabled: model.isSubmitting
            )
            SalesOrderCompactInput(
                label: "入仓单号",
                text: Binding(
                    get: { model.warehouseReceiptReference },
                    set: { model.updateWarehouseReceiptReference($0) }
                ),
                placeholder: "例如 WSLH00679",
                isDisabled: model.isSubmitting
            )
            SalesOrderCompactInput(
                label: "货物品名",
                text: Binding(
                    get: { model.goodsName },
                    set: { model.updateGoodsName($0) }
                ),
                placeholder: "例如 充电器 遥控器",
                isDisabled: model.isSubmitting
            )
        }
    }
}
