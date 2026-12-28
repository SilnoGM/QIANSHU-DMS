import DesignSystem
import SalesOrders
import SwiftUI

/// 销售订单开单/改单分组：外置 13pt 浅灰标题 + 16pt 白色内容卡，与订单详情视觉一致。
struct SalesOrderFormSection<Content: View>: View {
    let title: String
    let subtitle: String?
    private let content: Content

    init(
        title: String,
        subtitle: String? = nil,
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.subtitle = subtitle
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(AppColor.titanium)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium2Text)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.horizontal, 12)

            QsContentCard(padding: 16, cornerRadius: 16) {
                VStack(alignment: .leading, spacing: AppSpacing.md) {
                    content
                }
            }
        }
    }
}

/// 可点击的选择字段（日期、地区、币种等）：字段标签 + tile 表面 + 当前值 + 箭头。
struct SalesOrderFormSelectField: View {
    let title: String
    let value: String?
    let placeholder: String
    var errorMessage: String?
    var isDisabled: Bool = false
    var isRequired: Bool = false
    let action: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.md) {
            HStack(spacing: 4) {
                Text(title)
                    .font(AppTypography.fieldLabel)
                    .foregroundStyle(AppColor.titanium)
                if isRequired {
                    Text("*")
                        .font(AppTypography.fieldLabel)
                        .foregroundStyle(AppColor.destructive)
                        .accessibilityHidden(true)
                }
            }

            Button(action: action) {
                HStack(spacing: AppSpacing.sm) {
                    Text(value?.isEmpty == false ? value! : placeholder)
                        .font(AppTypography.body)
                        .foregroundStyle(value?.isEmpty == false ? AppColor.ink : AppColor.titanium2Text)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(AppColor.titanium)
                        .accessibilityHidden(true)
                }
                .padding(.horizontal, AppSpacing.md)
                .frame(maxWidth: .infinity, minHeight: AppControlSize.inputHeight, alignment: .leading)
                .background(
                    AppColor.tile,
                    in: RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
                )
                .overlay {
                    RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
                        .strokeBorder(
                            hasError ? AppColor.destructive : AppColor.hair,
                            lineWidth: hasError ? 1.5 : 1
                        )
                }
                .opacity(isDisabled ? 0.55 : 1)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(isDisabled)
            .accessibilityLabel(title)
            .accessibilityValue(value?.isEmpty == false ? value! : placeholder)

            if let errorMessage, !errorMessage.isEmpty {
                QsInlineError(errorMessage)
            }
        }
    }

    private var hasError: Bool {
        guard let errorMessage else { return false }
        return !errorMessage.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

/// 只读信息字段（币种、出单人、订单号等）：与输入框同宽的 tile 表面。
struct SalesOrderFormReadOnlyField: View {
    let title: String
    let value: String
    var helperText: String?

    var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.md) {
            Text(title)
                .font(AppTypography.fieldLabel)
                .foregroundStyle(AppColor.titanium)

            Text(value)
                .font(AppTypography.body)
                .foregroundStyle(AppColor.ink)
                .frame(maxWidth: .infinity, minHeight: AppControlSize.inputHeight, alignment: .leading)
                .padding(.horizontal, AppSpacing.md)
                .background(
                    AppColor.tile.opacity(0.7),
                    in: RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
                )
                .overlay {
                    RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
                        .strokeBorder(AppColor.hair.opacity(0.7), lineWidth: 1)
                }

            if let helperText, !helperText.isEmpty {
                Text(helperText)
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// 紧凑单行输入（用于明细行卡片内字段）：小标签 + 44pt tile 输入框 + 错误提示。
struct SalesOrderCompactInput: View {
    let label: String
    @Binding var text: String
    var placeholder: String = ""
    var keyboardType: UIKeyboardType = .default
    var errorMessage: String?
    var isDisabled: Bool = false
    var showsErrorMessage: Bool = true

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium)

            TextField(placeholder, text: $text)
                .font(AppTypography.body)
                .foregroundStyle(AppColor.ink)
                .keyboardType(keyboardType)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .disabled(isDisabled)
                .padding(.horizontal, AppSpacing.sm)
                .frame(maxWidth: .infinity, minHeight: AppControlSize.inputHeight, alignment: .leading)
                .background(
                    AppColor.tile,
                    in: RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
                )
                .overlay {
                    RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
                        .strokeBorder(
                            hasError ? AppColor.destructive : AppColor.hair,
                            lineWidth: hasError ? 1.5 : 1
                        )
                }
                .opacity(isDisabled ? 0.55 : 1)
                .accessibilityLabel(label)
                .accessibilityValue(text)

            if showsErrorMessage, let errorMessage, !errorMessage.isEmpty {
                QsInlineError(errorMessage)
            }
        }
    }

    private var hasError: Bool {
        guard let errorMessage else { return false }
        return !errorMessage.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

/// 轻量类型徽标（产品库产品 / 自定义产品 / 已取消等）。
struct SalesOrderFormBadge: View {
    let title: String
    let style: SalesOrderTagStyle

    var body: some View {
        Text(title)
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(style.foreground)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(style.background, in: Capsule())
            .overlay {
                Capsule()
                    .strokeBorder(style.border, lineWidth: 0.75)
            }
    }
}

/// 表单提示条：危险红 / 警示琥珀 / 信息天蓝 / 成功品牌绿。
struct SalesOrderFormNotice: View {
    enum Style {
        case warning
        case danger
        case info
        case success

        var foreground: Color {
            switch self {
            case .warning: AppColor.warning
            case .danger: AppColor.destructive
            case .info: AppColor.info
            case .success: AppColor.brand
            }
        }

        var background: Color {
            switch self {
            case .warning: AppColor.warningWash
            case .danger: AppColor.destructiveWash
            case .info: AppColor.infoWash
            case .success: AppColor.brandWash
            }
        }

        var border: Color {
            switch self {
            case .warning: AppColor.warningBorder
            case .danger: AppColor.destructiveBorder
            case .info: AppColor.infoBorder
            case .success: AppColor.brandBorder
            }
        }

        var systemImage: String {
            switch self {
            case .warning: "exclamationmark.triangle.fill"
            case .danger: "exclamationmark.circle.fill"
            case .info: "info.circle.fill"
            case .success: "checkmark.circle.fill"
            }
        }
    }

    let style: Style
    let message: String

    var body: some View {
        HStack(alignment: .top, spacing: AppSpacing.sm) {
            Image(systemName: style.systemImage)
                .font(AppTypography.caption)
                .foregroundStyle(style.foreground)
                .padding(.top, 2)
                .accessibilityHidden(true)

            Text(message)
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.ink)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(AppSpacing.md)
        .background(
            style.background,
            in: RoundedRectangle(cornerRadius: AppRadius.innerTileLarge, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: AppRadius.innerTileLarge, style: .continuous)
                .strokeBorder(style.border, lineWidth: 1)
        }
    }
}

/// 表单字段字数统计。
struct SalesOrderFormCharacterCount: View {
    let count: Int
    let limit: Int

    var body: some View {
        Text("\(count)/\(limit)")
            .font(AppTypography.caption.monospacedDigit())
            .foregroundStyle(count > limit ? AppColor.destructive : AppColor.titanium)
    }
}

/// 出单/编辑日期选择抽屉：限制不能选择未来日期，按 Asia/Shanghai 业务日输出 `YYYY-MM-DD`。
struct SalesOrderDatePickerSheet: View {
    let title: String
    @Binding var dateString: String

    @Environment(\.dismiss) private var dismiss
    @State private var selectedDate: Date

    init(title: String, dateString: Binding<String>) {
        self.title = title
        self._dateString = dateString
        _selectedDate = State(initialValue: Self.date(from: dateString.wrappedValue) ?? Date())
    }

    private var latestDate: Date {
        let today = Self.date(from: SalesOrderEditingSupport.businessToday()) ?? Date()
        let startOfToday = Calendar.shanghai.startOfDay(for: today)
        return Calendar.shanghai.date(bySettingHour: 12, minute: 0, second: 0, of: startOfToday) ?? startOfToday
    }

    var body: some View {
        ZStack {
            AirBackground()

            VStack(spacing: 0) {
                QsSheetGrabber()

                QsSheetHeader(title: title) {
                    dismiss()
                }

                ScrollView {
                    DatePicker(
                        title,
                        selection: $selectedDate,
                        in: ...latestDate,
                        displayedComponents: .date
                    )
                    .datePickerStyle(.graphical)
                    .environment(\.locale, Locale(identifier: "zh_CN"))
                    .labelsHidden()
                    .padding(.horizontal, AppSpacing.pageHorizontal)
                    .padding(.top, AppSpacing.sm)

                    Text("只能选择今天或历史日期")
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium)
                        .padding(.top, AppSpacing.sm)
                }
                .scrollIndicators(.hidden)

                QsSheetFooterBar {
                    QsPrimaryButton("确定") {
                        dateString = Self.string(from: selectedDate)
                        dismiss()
                    }
                    .padding(.horizontal, AppSpacing.pageHorizontal)
                    .padding(.top, AppSpacing.md)
                    .padding(.bottom, AppSpacing.sm)
                }
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.hidden)
    }

    private static func date(from value: String) -> Date? {
        let parts = value.split(separator: "-")
        guard parts.count == 3,
              let year = Int(parts[0]),
              let month = Int(parts[1]),
              let day = Int(parts[2])
        else {
            return nil
        }
        var components = DateComponents()
        components.year = year
        components.month = month
        components.day = day
        components.hour = 12
        return Calendar.shanghai.date(from: components)
    }

    private static func string(from date: Date) -> String {
        let components = Calendar.shanghai.dateComponents([.year, .month, .day], from: date)
        guard let year = components.year, let month = components.month, let day = components.day else {
            return SalesOrderEditingSupport.businessToday()
        }
        return String(format: "%04d-%02d-%02d", year, month, day)
    }
}

extension Calendar {
    /// 业务时区（Asia/Shanghai）公历日历。
    static var shanghai: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai") ?? .current
        return calendar
    }
}

/// 金额格式展示：使用订单详情一致的千分位整数/两位小数（仅展示，不用于提交）。
enum SalesOrderFormFormatting {
    static func amount(_ raw: String, currency: SalesOrderCurrency? = nil) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let value = SalesOrderAmount(trimmed) else {
            return "—"
        }
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = 2
        formatter.maximumFractionDigits = 2
        formatter.usesGroupingSeparator = true
        let number = NSDecimalNumber(string: value.canonicalString)
        let text = formatter.string(from: number) ?? value.canonicalString
        if let currency {
            return "\(currency.rawValue) \(text)"
        }
        return text
    }
}
