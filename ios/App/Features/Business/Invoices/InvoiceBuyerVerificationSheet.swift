import DesignSystem
import SwiftUI

/// 开票主体信息核验抽屉：展示抬头与统编，先打开工商登记查询，再确认或返回重填。
struct InvoiceBuyerVerificationSheet: View {
    let buyerName: String
    let buyerTaxID: String
    let linkURL: URL?
    @Binding var linkOpened: Bool
    let onOpenLink: () -> Void
    let onConfirm: () -> Void
    let onRefill: () -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        SalesOrderActionSheetScaffold(
            title: "核验开票主体信息",
            maxContentHeight: 420,
            maxSheetHeight: 600
        ) {
            dismiss()
        } content: {
            VStack(alignment: .leading, spacing: AppSpacing.md) {
                infoRow(title: "抬头名称", value: buyerName)
                infoRow(title: "统一编号", value: buyerTaxID, monospaced: true)
                if linkOpened {
                    Text("若新窗口没有自动打开，可手动点击下方链接。")
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium)
                        .fixedSize(horizontal: false, vertical: true)
                    if let linkURL {
                        Button {
                            onOpenLink()
                        } label: {
                            Label("前往核验", systemImage: "arrow.up.right.square")
                                .font(AppTypography.caption.weight(.medium))
                                .foregroundStyle(AppColor.brand)
                                .frame(minHeight: AppControlSize.minimumTouchTarget, alignment: .leading)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                else {
                    Text("打开前先到工商登记查询页核对抬头与统一编号。")
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.horizontal, AppSpacing.pageHorizontal)
            .padding(.top, AppSpacing.sm)
            .padding(.bottom, AppSpacing.xl)
            .frame(maxWidth: .infinity, alignment: .leading)
        } footer: {
            QsSheetFooter {
                QsDestructiveButton("有误重填", systemImage: "arrow.uturn.backward") {
                    onRefill()
                }
            } trailing: {
                if linkOpened {
                    QsPrimaryButton("核验无误", systemImage: "checkmark") {
                        onConfirm()
                    }
                }
                else {
                    QsPrimaryButton("前往核验", systemImage: "arrow.up.right.square") {
                        onOpenLink()
                    }
                }
            }
        }
    }

    private func infoRow(title: String, value: String, monospaced: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(AppTypography.captionSmall)
                .foregroundStyle(AppColor.titanium2Text)
            Text(value)
                .font(monospaced ? AppTypography.body.monospacedDigit() : AppTypography.body)
                .foregroundStyle(AppColor.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
