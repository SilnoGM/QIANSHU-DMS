import DesignSystem
import OceanContainers
import SwiftUI
import UIKit

/// 装柜明细抽屉：重点信息、收件人信息（支持复制）、装载资料与运费预估计算过程。
///
/// 每次打开由模型重新向服务端请求最新明细（个人或全部接口由当前范围决定）。
struct OceanContainerLineDetailSheet: View {
    let model: OceanContainersListModel

    @Environment(\.dismiss) private var dismiss
    @State private var showFreightBreakdown = false
    @State private var notice: (message: String, isError: Bool)?
    @State private var noticeTask: Task<Void, Never>?

    var body: some View {
        SalesOrderActionSheetScaffold(
            title: "装柜明细",
            subtitle: model.drawerTarget?.containerName,
            isCloseDisabled: false,
            maxContentHeight: 680,
            maxSheetHeight: 860
        ) {
            close()
        } content: {
            content
        } footer: {
            QsSheetFooter {
                QsSecondaryButton("关闭") {
                    close()
                }
            } trailing: {
                QsPrimaryButton(
                    "复制收件信息",
                    systemImage: "doc.on.doc",
                    isDisabled: model.drawerLine == nil
                ) {
                    copyRecipient()
                }
            }
        }
        .onDisappear {
            noticeTask?.cancel()
        }
    }

    @ViewBuilder
    private var content: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            if let notice {
                SalesOrderFormNotice(
                    style: notice.isError ? .danger : .success,
                    message: notice.message
                )
            }
            if model.isLoadingDrawer, model.drawerLine == nil {
                QsLoadingView("正在加载装柜明细…")
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, AppSpacing.xl)
            }
            else if let error = model.drawerErrorMessage, model.drawerLine == nil {
                QsErrorBanner(error, onRetry: {
                    Task { await model.loadDrawerDetail() }
                })
            }
            else if let line = model.drawerLine {
                heroCard(line)
                recipientSection(line)
                loadingSection(line)
                freightSection(line)
            }
        }
        .padding(.horizontal, AppSpacing.pageHorizontal)
        .padding(.top, AppSpacing.md)
        .padding(.bottom, AppSpacing.xl)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func heroCard(_ line: OceanContainerLine) -> some View {
        let hasMark = OceanContainerLogic.nonEmpty(line.oceanShippingMarkText) != nil
        let mark = OceanContainerLogic.displayText(line.oceanShippingMarkText)
        let hasCod = OceanContainerLogic.nonEmpty(line.codAmountTwd) != nil
        return QsContentCard(padding: 16, cornerRadius: 16) {
            VStack(alignment: .leading, spacing: AppSpacing.md) {
                HStack(alignment: .top, spacing: AppSpacing.sm) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("海运唛头")
                            .font(AppTypography.captionSmall)
                            .foregroundStyle(AppColor.titanium2Text)
                        HStack(alignment: .top, spacing: 2) {
                            Text(mark)
                                .font(AppTypography.body.weight(.semibold))
                                .foregroundStyle(hasMark ? AppColor.brand : AppColor.titanium2Text)
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                            if hasMark {
                                WarehouseArrivalCopyButton(text: mark, accessibilityLabel: "海运唛头")
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    VStack(alignment: .trailing, spacing: 3) {
                        Text("代收货款（TWD）")
                            .font(AppTypography.captionSmall)
                            .foregroundStyle(AppColor.titanium2Text)
                        Text(OceanContainerLogic.displayAmount(line.codAmountTwd, currencyCode: "TWD"))
                            .font(AppTypography.feedNumber)
                            .foregroundStyle(hasCod ? AppColor.ink : AppColor.titanium2Text)
                            .multilineTextAlignment(.trailing)
                    }
                    .layoutPriority(1)
                }
                Rectangle()
                    .fill(AppColor.hair)
                    .frame(height: 0.5)
                VStack(alignment: .leading, spacing: AppSpacing.sm) {
                    fieldBlock("货件唛头", OceanContainerLogic.displayText(line.shippingMark))
                    fieldBlock("品名", line.goodsName)
                }
            }
        }
    }

    private func recipientSection(_ line: OceanContainerLine) -> some View {
        SalesOrderFormSection(title: "收件人信息") {
            LazyVGrid(
                columns: [
                    GridItem(.flexible(), alignment: .topLeading),
                    GridItem(.flexible(), alignment: .topLeading),
                ],
                alignment: .leading,
                spacing: AppSpacing.md
            ) {
                fieldBlock("客户姓名", OceanContainerLogic.displayText(line.recipientName))
                fieldBlock(
                    "客户电话",
                    OceanContainerLogic.displayText(line.recipientPhone),
                    monospaced: true
                )
            }
            fieldBlock("收件地址", OceanContainerLogic.displayText(line.recipientAddress))
            fieldBlock("备注", OceanContainerLogic.displayText(line.remark))
        }
    }

    private func loadingSection(_ line: OceanContainerLine) -> some View {
        let weight: String = {
            guard let formatted = OceanContainerLogic.formatWeight(line.grossWeightKg) else {
                return "—"
            }
            return "\(formatted) kg"
        }()
        let dimensions: String = {
            guard let formatted = OceanContainerLogic.formatDimensions(
                lengthCm: line.lengthCm,
                widthCm: line.widthCm,
                heightCm: line.heightCm
            ) else {
                return "—"
            }
            return "\(formatted) cm"
        }()
        let volume: String = {
            guard let formatted = OceanContainerLogic.formatVolume(line.volumeCai) else {
                return "—"
            }
            return "\(formatted) 材"
        }()
        return SalesOrderFormSection(title: "装载资料") {
            LazyVGrid(
                columns: [
                    GridItem(.flexible(), alignment: .topLeading),
                    GridItem(.flexible(), alignment: .topLeading),
                ],
                alignment: .leading,
                spacing: AppSpacing.md
            ) {
                fieldBlock("销售订单", OceanContainerLogic.displayText(line.salesOrderNo), monospaced: true)
                fieldBlock(
                    "入仓参考",
                    OceanContainerLogic.displayText(line.warehouseReceiptReference),
                    monospaced: true
                )
                fieldBlock("整行毛重", weight, monospaced: true)
                fieldBlock("每件尺寸", dimensions, monospaced: true)
                fieldBlock(
                    "包装件数",
                    OceanContainerLogic.packageText(count: line.packageCount, unit: line.packageUnit),
                    monospaced: true
                )
                fieldBlock("系统材积", volume, monospaced: true)
            }
        }
    }

    @ViewBuilder
    private func freightSection(_ line: OceanContainerLine) -> some View {
        let input = OceanFreightEstimateInput(
            grossWeightKg: line.grossWeightKg,
            lengthCm: line.lengthCm,
            widthCm: line.widthCm,
            heightCm: line.heightCm,
            packageCount: line.packageCount,
            codAmountTwd: line.codAmountTwd
        )
        let estimate = OceanContainerFreightLogic.calculate(input)
        if let total = estimate.total {
            SalesOrderFormSection(title: "运费预估") {
                HStack(alignment: .center, spacing: AppSpacing.sm) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("预估运费合计")
                            .font(AppTypography.caption)
                            .foregroundStyle(AppColor.titanium)
                        Text("CNY \(total)")
                            .font(AppTypography.feedNumber)
                            .foregroundStyle(AppColor.ink)
                    }
                    Spacer(minLength: 0)
                    Button {
                        showFreightBreakdown.toggle()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "info.circle")
                                .font(.system(size: 12, weight: .medium))
                            Text(showFreightBreakdown ? "收起计算过程" : "查看计算过程")
                                .font(AppTypography.caption.weight(.semibold))
                        }
                        .foregroundStyle(AppColor.brand)
                        .frame(minHeight: AppControlSize.minimumTouchTarget)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(showFreightBreakdown ? "收起运费预估计算过程" : "查看运费预估计算过程")
                }
                if showFreightBreakdown {
                    VStack(alignment: .leading, spacing: AppSpacing.sm) {
                        Rectangle()
                            .fill(AppColor.hair)
                            .frame(height: 0.5)
                        if let chargeableVolume = estimate.chargeableVolumeCai {
                            let formula = OceanContainerFreightLogic.volumeFormula(
                                input: input,
                                storedVolumeCai: line.volumeCai
                            )
                            let value = formula.map { "\($0) → \(chargeableVolume) 材（向上取整）" }
                                ?? "\(chargeableVolume) 材（向上取整）"
                            breakdownRow(label: "计费材积", value: value, monospaced: false)
                        }
                        if let weightKg = estimate.weightKg {
                            breakdownRow(label: "计费重量", value: "\(weightKg) kg")
                        }
                        if let byVolume = estimate.byVolume, let volume = estimate.chargeableVolumeCai {
                            breakdownRow(
                                label: "按材积（\(volume) 材 × ¥\(OceanContainerFreightLogic.volumeRateCny)）",
                                value: "CNY \(byVolume)"
                            )
                        }
                        if let byWeight = estimate.byWeight, let weightKg = estimate.weightKg {
                            breakdownRow(
                                label: "按重量（\(weightKg) kg × ¥\(OceanContainerFreightLogic.weightRateCny)）",
                                value: "CNY \(byWeight)"
                            )
                        }
                        if let freight = estimate.freight, let basis = estimate.basis {
                            breakdownRow(label: basis.title, value: "CNY \(freight)")
                        }
                        if let surcharge = estimate.surcharge {
                            breakdownRow(
                                label: "附加费（毛重 ≥ 150 kg）",
                                value: "CNY \(surcharge)"
                            )
                        }
                        if let codHandling = estimate.codHandling {
                            breakdownRow(
                                label: "代收手续费（本行有代收）",
                                value: "CNY \(codHandling)"
                            )
                        }
                        Rectangle()
                            .fill(AppColor.hair)
                            .frame(height: 0.5)
                        breakdownRow(label: "合计", value: "CNY \(total)", emphasized: true)
                        Text(OceanContainerFreightLogic.estimateNote)
                            .font(AppTypography.caption)
                            .foregroundStyle(AppColor.titanium2Text)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }

    private func breakdownRow(label: String, value: String, monospaced: Bool = true, emphasized: Bool = false) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
            Text(label)
                .font(emphasized ? AppTypography.caption.weight(.semibold) : AppTypography.caption)
                .foregroundStyle(emphasized ? AppColor.ink : AppColor.titanium2Text)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Text(value)
                .font(
                    monospaced
                        ? AppTypography.caption.weight(emphasized ? .semibold : .medium).monospacedDigit()
                        : AppTypography.caption.weight(emphasized ? .semibold : .medium)
                )
                .foregroundStyle(AppColor.ink)
                .multilineTextAlignment(.trailing)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func fieldBlock(_ title: String, _ value: String, monospaced: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(AppTypography.captionSmall)
                .foregroundStyle(AppColor.titanium2Text)
            Text(value)
                .font(monospaced ? AppTypography.caption.monospacedDigit() : AppTypography.secondary)
                .foregroundStyle(value == "—" ? AppColor.titanium2Text : AppColor.ink)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func close() {
        model.closeLineDetail()
        dismiss()
    }

    private func copyRecipient() {
        guard let line = model.drawerLine else { return }
        let text = OceanContainerCopyLogic.recipientCopyText(for: line)
        UIPasteboard.general.string = text
        if UIPasteboard.general.string == text {
            UIAccessibility.post(notification: .announcement, argument: OceanContainerCopyLogic.copySuccessMessage)
            showNotice(OceanContainerCopyLogic.copySuccessMessage, isError: false)
        }
        else {
            showNotice(OceanContainerCopyLogic.copyFailedMessage, isError: true)
        }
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
