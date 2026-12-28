import DesignSystem
import SalesOrders
import SwiftUI

/// 开单最终核对内容：只读展示基础信息、客户地址、产品明细、金额与出单凭证备注。
struct SalesOrderCreateReviewContent: View {
    let draft: SalesOrderCreateDraft
    let issuerDisplayName: String
    let voucherTitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            SalesOrderFormSection(title: "基础信息") {
                keyValueRow("出单日期", draft.orderDate.isEmpty ? "未填写" : draft.orderDate)
                keyValueRow("出单人", issuerDisplayName)
                keyValueRow("订单币种", draft.currency.title)
                keyValueRow("订单类型", draft.isReplacementParts ? "补发配件" : "新订单")
            }

            SalesOrderFormSection(title: "客户信息") {
                keyValueRow("客户姓名", draft.customerName)
                keyValueRow("客户电话", draft.customerPhone)
                if let fbName = SalesOrderEditingSupport.normalizeOptionalText(draft.customerFbName) {
                    keyValueRow("客户FB名称", fbName)
                }
                if let lineName = SalesOrderEditingSupport.normalizeOptionalText(draft.customerLineName) {
                    keyValueRow("客户LINE名称", lineName)
                }
                keyValueRow(
                    "三级地区",
                    draft.region.displayText.isEmpty ? "未选择" : draft.region.displayText
                )
                keyValueRow("详细地址", SalesOrderAddressValidator.normalizedAddressDetail(draft.addressDetail))
                keyValueRow("完整地址", fullAddress)
            }

            SalesOrderFormSection(title: "产品明细", subtitle: "共 \(draft.lines.count) 行") {
                VStack(alignment: .leading, spacing: AppSpacing.sm) {
                    ForEach(draft.lines) { line in
                        lineSummary(line)
                    }
                }
            }

            SalesOrderFormSection(title: "销售金额") {
                keyValueRow("明细汇总", modelAmount(
                    SalesOrderCreateLogic.linesSubtotalAmount(lines: draft.lines)?.canonicalString
                ))
                keyValueRow("手填销售总价", modelAmount(
                    SalesOrderEditingSupport.canonicalAmount(draft.agreedTotalAmount)
                ))
                keyValueRow("定金", modelAmount(
                    SalesOrderEditingSupport.canonicalAmount(draft.depositDueAmount)
                ))
                keyValueRow("尾款", modelAmount(
                    SalesOrderEditingSupport.canonicalAmount(draft.balanceDueAmount)
                ))
            }

            SalesOrderFormSection(title: "出单凭证与备注") {
                if let voucher = draft.voucher {
                    keyValueRow("凭证文件名", voucher.originalFilename)
                    keyValueRow("文件类型", "\(voucher.mimeType) · \(voucher.sizeBytes) bytes")
                    keyValueRow("系统标题预览", voucherTitle)
                }
                else {
                    keyValueRow("出单凭证", "未上传")
                }
                keyValueRow(
                    "订单备注",
                    SalesOrderEditingSupport.normalizeOptionalText(draft.remark) ?? "未填写"
                )
            }
        }
    }

    private var fullAddress: String {
        let region = [
            draft.region.countryName,
            draft.region.provinceName,
            draft.region.cityName,
        ].joined()
        let detail = SalesOrderAddressValidator.normalizedAddressDetail(draft.addressDetail)
        return region + detail
    }

    private func keyValueRow(_ title: String, _ value: String) -> some View {
        HStack(alignment: .top, spacing: AppSpacing.md) {
            Text(title)
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium)
                .frame(width: 92, alignment: .leading)
            Text(value.isEmpty ? "未填写" : value)
                .font(AppTypography.secondary.weight(.medium))
                .foregroundStyle(AppColor.ink)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func modelAmount(_ canonical: String?) -> String {
        guard let canonical else { return "—" }
        return SalesOrderFormFormatting.amount(canonical, currency: draft.currency)
    }

    private func lineSummary(_ line: SalesOrderLineDraft) -> some View {
        let unitPrice = SalesOrderEditingSupport.canonicalAmount(line.actualUnitPriceAmount) ?? "0.00"
        let unitPriceText = SalesOrderFormFormatting.amount(unitPrice, currency: draft.currency)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: AppSpacing.sm) {
                SalesOrderFormBadge(
                    title: line.lineType.title,
                    style: line.lineType == .catalog ? .info : .warning
                )
                if !line.productNo.isEmpty {
                    Text(line.productNo)
                        .font(AppTypography.caption.monospaced())
                        .foregroundStyle(AppColor.titanium)
                }
                Spacer(minLength: 0)
                Text(SalesOrderCreateLogic.lineSubtotalAmount(for: line)
                    .map { SalesOrderFormFormatting.amount($0.canonicalString, currency: draft.currency) } ?? "—")
                    .font(AppTypography.secondary.weight(.semibold).monospacedDigit())
                    .foregroundStyle(AppColor.ink)
            }

            Text(line.name.isEmpty ? "未命名产品" : line.name)
                .font(AppTypography.secondary.weight(.medium))
                .foregroundStyle(AppColor.ink)
                .fixedSize(horizontal: false, vertical: true)

            Text("\(unitPriceText) × \(line.quantity)")
                .font(AppTypography.caption.monospacedDigit())
                .foregroundStyle(AppColor.titanium)

            if let description = SalesOrderEditingSupport.normalizeOptionalText(line.description) {
                Text(description)
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(AppSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .qsInnerTile(cornerRadius: 12)
    }
}
