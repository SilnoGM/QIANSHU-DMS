import DesignSystem
import SalesOrders
import SwiftUI

/// Phase 4 通用标签配色：成功/警示/危险/中性，与详情微标签视觉一致。
let phase4SuccessTagStyle = SalesOrderTagStyle.brand
let phase4WarningTagStyle = SalesOrderTagStyle.warning
let phase4InfoTagStyle = SalesOrderTagStyle.info
let phase4DangerTagStyle = SalesOrderTagStyle(
    foreground: AppColor.destructive,
    background: AppColor.destructiveWash,
    border: AppColor.destructiveBorder
)
let phase4NeutralTagStyle = SalesOrderTagStyle(
    foreground: AppColor.titanium,
    background: AppColor.titanium2.opacity(0.16),
    border: AppColor.hair
)

/// Phase 4 选项选择项（仓库、供应商等字典选项统一模型）。
struct SalesOrderPickerOption: Identifiable, Hashable {
    let id: String
    let title: String
    let subtitle: String?
    let isDisabled: Bool

    init(id: String, title: String, subtitle: String? = nil, isDisabled: Bool = false) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.isDisabled = isDisabled
    }
}

/// 选项选择请求：由页面状态驱动 `.sheet(item:)`，回调返回选中值。
struct SalesOrderPickerRequest: Identifiable {
    let id = UUID()
    let title: String
    let options: [SalesOrderPickerOption]
    let selectedID: String?
    let onSelect: (String) -> Void
}

/// 通用底部选项列表（用于仓库、供应商等字典选择）。
struct SalesOrderOptionPickerSheet: View {
    let request: SalesOrderPickerRequest

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        SalesOrderActionSheetScaffold(
            title: request.title,
            maxContentHeight: 520,
            maxSheetHeight: 720
        ) {
            dismiss()
        } content: {
            VStack(spacing: AppSpacing.sm) {
                if request.options.isEmpty {
                    QsEmptyState(
                        title: "暂无可选项",
                        message: "请联系管理员维护对应字典配置",
                        systemImage: "tray"
                    )
                    .padding(.vertical, AppSpacing.xl)
                }
                else {
                    ForEach(request.options) { option in
                        Button {
                            guard !option.isDisabled else { return }
                            request.onSelect(option.id)
                            dismiss()
                        } label: {
                            HStack(alignment: .center, spacing: AppSpacing.sm) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(option.title)
                                        .font(AppTypography.body.weight(.medium))
                                        .foregroundStyle(option.isDisabled ? AppColor.titanium2Text : AppColor.ink)
                                        .multilineTextAlignment(.leading)
                                    if let subtitle = option.subtitle, !subtitle.isEmpty {
                                        Text(subtitle)
                                            .font(AppTypography.caption)
                                            .foregroundStyle(AppColor.titanium)
                                            .multilineTextAlignment(.leading)
                                    }
                                }
                                Spacer(minLength: 0)
                                if request.selectedID == option.id {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 13, weight: .semibold))
                                        .foregroundStyle(AppColor.brand)
                                }
                            }
                            .padding(AppSpacing.md)
                            .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                            .background(
                                AppColor.tile,
                                in: RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
                            )
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .disabled(option.isDisabled)
                    }
                }
            }
            .padding(.horizontal, AppSpacing.pageHorizontal)
            .padding(.top, AppSpacing.md)
            .padding(.bottom, AppSpacing.xl)
        } footer: {
            EmptyView()
        }
    }
}

/// Phase 4 只读键值行：左标签、右值，金额使用等宽数字。
struct SalesOrderInfoRow: View {
    let title: String
    let value: String
    var monospaced: Bool = true
    var valueColor: Color = AppColor.ink

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: AppSpacing.md) {
            Text(title)
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium2Text)
                .fixedSize(horizontal: true, vertical: false)
            Spacer(minLength: 0)
            Text(value)
                .font(
                    monospaced
                        ? AppTypography.secondary.weight(.medium).monospacedDigit()
                        : AppTypography.secondary.weight(.medium)
                )
                .foregroundStyle(valueColor)
                .multilineTextAlignment(.trailing)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// Phase 4 灰色信息卡：与收款条目卡一致的 tile 背景与圆角，用于列表条目。
struct SalesOrderPhase4Tile<Content: View>: View {
    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(AppSpacing.md)
        .background(
            AppColor.tile,
            in: RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
        )
    }
}

/// Phase 4 勾选行：44pt 触控热区，只读展示选中状态。
struct SalesOrderCheckRow: View {
    let title: String
    let subtitle: String?
    let isSelected: Bool
    let isEnabled: Bool
    let onToggle: () -> Void

    var body: some View {
        Button(action: onToggle) {
            HStack(alignment: .top, spacing: AppSpacing.sm) {
                Image(systemName: isSelected ? "checkmark.square.fill" : "square")
                    .font(.system(size: 19, weight: .medium))
                    .foregroundStyle(
                        isEnabled
                            ? (isSelected ? AppColor.brand : AppColor.titanium)
                            : AppColor.titanium2Text
                    )
                    .padding(.top, 1)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(AppTypography.secondary.weight(.medium))
                        .foregroundStyle(isEnabled ? AppColor.ink : AppColor.titanium2Text)
                        .multilineTextAlignment(.leading)
                    if let subtitle, !subtitle.isEmpty {
                        Text(subtitle)
                            .font(AppTypography.caption)
                            .foregroundStyle(AppColor.titanium)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, minHeight: AppControlSize.minimumTouchTarget, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .accessibilityLabel(title)
        .accessibilityValue(isSelected ? "已选中" : "未选中")
    }
}

/// Phase 4 分段胶囊选择器（产品模式、合并组处理方式等少量互斥选项）。
struct SalesOrderPhase4Segmented<Value: Hashable>: View {
    let options: [(value: Value, title: String)]
    let selection: Value
    let isDisabled: Bool
    let onSelect: (Value) -> Void

    var body: some View {
        HStack(spacing: 0) {
            ForEach(options.indices, id: \.self) { index in
                let option = options[index]
                Button {
                    guard !isDisabled else { return }
                    onSelect(option.value)
                } label: {
                    Text(option.title)
                        .font(AppTypography.secondary.weight(.medium))
                        .foregroundStyle(selection == option.value ? AppColor.surface : AppColor.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity, minHeight: 40)
                        .background(
                            selection == option.value ? AppColor.ink : Color.clear,
                            in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(isDisabled)
                .accessibilityAddTraits(selection == option.value ? .isSelected : [])
            }
        }
        .padding(3)
        .background(
            AppColor.tile,
            in: RoundedRectangle(cornerRadius: 13, style: .continuous)
        )
        .opacity(isDisabled ? 0.55 : 1)
    }
}

/// Phase 4 错误文案归一化：校验错误直接展示，销售订单错误按登录失效/普通失败处理。
enum SalesOrderPhase4ErrorMapper {
    static func message(for error: Error, fallback: String) -> String {
        if let validation = error as? SalesOrderPhase4ValidationError {
            return validation.message
        }
        if let salesOrderError = error as? SalesOrderError {
            return salesOrderError.userMessage
        }
        return fallback
    }

    static func isUnauthorized(_ error: Error) -> Bool {
        (error as? SalesOrderError)?.isUnauthorized == true
    }

    static func isOutcomeUnknown(_ error: Error) -> Bool {
        (error as? SalesOrderError)?.isOutcomeUnknown == true
    }

    static func isConflict(_ error: Error) -> Bool {
        (error as? SalesOrderError)?.isConflict == true
    }
}

/// 手机号/时间格式辅助与 Phase 4 弹窗通用成功页脚。
extension SalesOrdersFormatting {
    /// 将 Date 转为 UTC ISO8601（秒级）用于只读展示。
    static func isoDateTime(_ date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.string(from: date)
    }
}
