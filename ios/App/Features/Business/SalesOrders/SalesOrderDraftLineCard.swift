import DesignSystem
import SalesOrders
import SwiftUI

/// 开单与产品改单共用的明细行编辑卡片。
///
/// 行类型徽标 + 产品身份 + 名称/备注/本单售价/数量与小计；既有已采购行显示锁定提示并禁止移除，
/// 数量下限由调用方传入的 `quantityMinimum` 控制。
struct SalesOrderDraftLineCard: View {
    let line: SalesOrderLineDraft
    let currency: SalesOrderCurrency
    let isNameEditable: Bool
    let isRemovalAllowed: Bool
    let isEditable: Bool
    let quantityMinimum: Int?
    let errors: [SalesOrderLineField: String]
    let onNameChange: (String) -> Void
    let onDescriptionChange: (String) -> Void
    let onPriceChange: (String) -> Void
    let onQuantityChange: (String) -> Void
    let onIncrement: () -> Void
    let onDecrement: () -> Void
    let onRemove: () -> Void

    private var subtotal: String? {
        SalesOrderCreateLogic.lineSubtotalAmount(for: line)?.canonicalString
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.md) {
            header
            identitySection
            descriptionSection
            priceQuantitySection
            subtotalRow
            if let productError = errors[.productID], !productError.isEmpty {
                QsInlineError(productError)
            }
        }
        .padding(AppSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .qsInnerTile(cornerRadius: 12)
    }

    private var header: some View {
        HStack(spacing: AppSpacing.sm) {
            SalesOrderFormBadge(
                title: line.lineType.title,
                style: line.lineType == .catalog ? .info : .warning
            )
            if !line.productNo.isEmpty {
                Text(line.productNo)
                    .font(AppTypography.caption.monospaced())
                    .foregroundStyle(AppColor.titanium)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            if let lockedQuantity = quantityMinimum, lockedQuantity > 0,
               line.existingLineID != nil {
                HStack(spacing: 4) {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 10, weight: .semibold))
                    Text("已采购 \(lockedQuantity) 件")
                        .font(AppTypography.caption)
                }
                .foregroundStyle(AppColor.warning)
                .accessibilityLabel("已采购 \(lockedQuantity) 件，不可删除且数量不能低于已采购数量")
            }
            else if isRemovalAllowed {
                Button(role: .destructive) {
                    onRemove()
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(isEditable ? AppColor.destructive : AppColor.titanium2)
                        .frame(
                            width: AppControlSize.minimumTouchTarget,
                            height: AppControlSize.minimumTouchTarget
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(!isEditable)
                .accessibilityLabel("移除 \(line.name.isEmpty ? "明细行" : line.name)")
            }
        }
    }

    @ViewBuilder
    private var identitySection: some View {
        if isNameEditable {
            SalesOrderCompactInput(
                label: line.lineType == .custom ? "产品名称" : "名称",
                text: Binding(
                    get: { line.name },
                    set: onNameChange
                ),
                placeholder: "请输入产品名称",
                errorMessage: errors[.name],
                isDisabled: !isEditable
            )
        }
        else {
            VStack(alignment: .leading, spacing: 6) {
                Text(line.lineType == .custom ? "产品名称" : "目录产品")
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium)
                Text(line.name.isEmpty ? "未命名产品" : line.name)
                    .font(AppTypography.secondary.weight(.semibold))
                    .foregroundStyle(AppColor.ink)
                    .fixedSize(horizontal: false, vertical: true)
                if let error = errors[.name], !error.isEmpty {
                    QsInlineError(error)
                }
            }
        }
    }

    private var descriptionSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            SalesOrderActionTextArea(
                placeholder: "明细备注（选填，最多 1000 字）",
                text: Binding(
                    get: { line.description },
                    set: onDescriptionChange
                ),
                maxLength: SalesOrderEditingSupport.maxLineDescriptionLength,
                minHeight: 60,
                isDisabled: !isEditable
            )
            if let error = errors[.description], !error.isEmpty {
                QsInlineError(error)
            }
        }
    }

    private var priceQuantitySection: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            HStack(alignment: .top, spacing: AppSpacing.sm) {
                VStack(alignment: .leading, spacing: 6) {
                    SalesOrderCompactInput(
                        label: "本单售价",
                        text: Binding(
                            get: { line.actualUnitPriceAmount },
                            set: onPriceChange
                        ),
                        placeholder: "0.00",
                        keyboardType: .decimalPad,
                        errorMessage: errors[.actualUnitPriceAmount],
                        isDisabled: !isEditable,
                        showsErrorMessage: false
                    )
                    if let standard = line.standardUnitPriceAmount,
                       SalesOrderEditingSupport.canonicalAmount(standard) != nil {
                        Text("标准价 \(SalesOrderFormFormatting.amount(standard, currency: currency))")
                            .font(AppTypography.caption)
                            .foregroundStyle(AppColor.titanium)
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                VStack(alignment: .leading, spacing: 6) {
                    Text("数量")
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium)

                    HStack(spacing: 6) {
                        quantityButton(systemImage: "minus") {
                            onDecrement()
                        }
                        .disabled(!isEditable)

                        TextField(
                            "1",
                            text: Binding(
                                get: { line.quantity },
                                set: onQuantityChange
                            )
                        )
                        .font(AppTypography.body.monospacedDigit())
                        .foregroundStyle(AppColor.ink)
                        .multilineTextAlignment(.center)
                        .keyboardType(.numberPad)
                        .disabled(!isEditable)
                        .frame(width: 48, height: AppControlSize.inputHeight)
                        .background(
                            AppColor.surface.opacity(0.75),
                            in: RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
                        )
                        .overlay {
                            RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
                                .strokeBorder(
                                    (errors[.quantity]?.isEmpty == false) ? AppColor.destructive : AppColor.hair,
                                    lineWidth: (errors[.quantity]?.isEmpty == false) ? 1.5 : 1
                                )
                        }
                        .accessibilityLabel("数量")

                        quantityButton(systemImage: "plus") {
                            onIncrement()
                        }
                        .disabled(!isEditable)
                    }
                }
            }

            if let priceError = errors[.actualUnitPriceAmount], !priceError.isEmpty {
                QsInlineError(priceError)
            }
            if let quantityError = errors[.quantity], !quantityError.isEmpty {
                QsInlineError(quantityError)
            }
        }
    }

    private func quantityButton(systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(isEditable ? AppColor.ink : AppColor.titanium2Text)
                .frame(width: 36, height: AppControlSize.inputHeight)
                .background(
                    AppColor.surface.opacity(0.75),
                    in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                )
                .overlay {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(AppColor.hair, lineWidth: 0.75)
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(systemImage == "plus" ? "增加数量" : "减少数量")
    }

    private var subtotalRow: some View {
        HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
            Text("小计")
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium)
            Spacer(minLength: 0)
            Text(subtotal.map { SalesOrderFormFormatting.amount($0, currency: currency) } ?? "—")
                .font(AppTypography.secondary.weight(.semibold).monospacedDigit())
                .foregroundStyle(AppColor.ink)
        }
    }
}
