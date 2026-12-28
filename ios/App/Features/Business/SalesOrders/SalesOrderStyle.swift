import DesignSystem
import SalesOrders
import SwiftUI
import UIKit

/// 销售订单语义色与 SF Symbol 映射：领域层只输出语义色，App 层映射到设计系统令牌。
extension SalesOrderTone {
    /// 映射到 `QsStatusTag` 的色调。
    var tagTone: QsStatusTagTone {
        switch self {
        case .success: .success
        case .warning: .warning
        case .info: .info
        case .danger: .danger
        case .neutral: .neutral
        }
    }

    /// 状态徽标文字/圆点色。
    var foreground: Color {
        switch self {
        case .success: AppColor.brand
        case .warning: AppColor.warning
        case .info: AppColor.info
        case .danger: AppColor.destructive
        case .neutral: AppColor.titanium
        }
    }

    /// 状态徽标圆点填充色（与文字色区分，保持 6pt 小圆点柔和）。
    var dot: Color {
        switch self {
        case .success: AppColor.brand
        case .warning: AppColor.warningFill
        case .info: AppColor.infoFill
        case .danger: AppColor.destructive
        case .neutral: AppColor.titanium2
        }
    }

    /// 状态徽标底色。
    var background: Color {
        switch self {
        case .success: AppColor.brandWash
        case .warning: AppColor.warningWash
        case .info: AppColor.infoWash
        case .danger: AppColor.destructiveWash
        case .neutral: AppColor.titanium2.opacity(0.16)
        }
    }

    /// 状态徽标描边色。
    var border: Color {
        switch self {
        case .success: AppColor.brandBorder
        case .warning: AppColor.warningBorder
        case .info: AppColor.infoBorder
        case .danger: AppColor.destructiveBorder
        case .neutral: AppColor.hair
        }
    }
}

extension SalesOrderDocumentType {
    /// 单据类型对应的 SF Symbol。
    var systemImage: String {
        switch self {
        case .orderIssuanceVoucher: "doc.text.image"
        case .paymentVoucher: "banknote"
        case .deliveryReceipt: "shippingbox"
        }
    }
}

/// 核心状态微胶囊配色（圆角矩形、无圆点）：仅订单状态、履约、付款三个核心状态使用淡色胶囊。
struct SalesOrderTagStyle: Sendable {
    let foreground: Color
    let background: Color
    let border: Color

    static let warning = SalesOrderTagStyle(
        foreground: AppColor.warning,
        background: AppColor.warningWash,
        border: AppColor.warningBorder
    )
    static let info = SalesOrderTagStyle(
        foreground: AppColor.info,
        background: AppColor.infoWash,
        border: AppColor.infoBorder
    )
    static let accentViolet = SalesOrderTagStyle(
        foreground: AppColor.accentViolet,
        background: AppColor.accentVioletWash,
        border: AppColor.accentVioletBorder
    )
    static let brand = SalesOrderTagStyle(
        foreground: AppColor.brand,
        background: AppColor.brandWash,
        border: AppColor.brandBorder
    )
}

extension SalesOrderDocumentType {
    /// 单据类型标签配色，对齐 Web：出单凭证天蓝、收款凭证品牌绿、签收单琥珀。
    var tagStyle: SalesOrderTagStyle {
        switch self {
        case .orderIssuanceVoucher: .info
        case .paymentVoucher: .brand
        case .deliveryReceipt: .warning
        }
    }
}

extension SalesOrderFulfillmentStatus {
    /// 履约状态微标签配色：琥珀（待采购）→ 天蓝（待发货/待入仓）→ 淡紫（待装柜/待签收）→ 品牌绿（已签收）。
    var microTagStyle: SalesOrderTagStyle {
        switch self {
        case .pending: .warning
        case .preparing, .landTransit: .info
        case .warehouseArrived, .seaTransit: .accentViolet
        case .signed: .brand
        }
    }
}

extension SalesOrderPaymentStatus {
    /// 付款状态微标签配色：琥珀（未付款）/ 天蓝（部分已付）/ 品牌绿（已付清）。
    var microTagStyle: SalesOrderTagStyle {
        switch self {
        case .unpaid: .warning
        case .partiallyPaid: .info
        case .paid: .brand
        }
    }
}

/// 销售订单核心状态微胶囊（履约/付款）：圆角矩形、无圆点、无前缀，仅体现持久化字段状态。
struct SalesOrderMicroTag: View {
    let title: String
    let style: SalesOrderTagStyle

    var body: some View {
        Text(title)
            .font(AppTypography.captionSmall.weight(.medium))
            .foregroundStyle(style.foreground)
            .lineLimit(1)
            .padding(.horizontal, 6)
            .frame(height: 22)
            .background(
                style.background,
                in: RoundedRectangle(cornerRadius: AppRadius.small, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: AppRadius.small, style: .continuous)
                    .strokeBorder(style.border, lineWidth: 0.75)
            }
            .fixedSize()
            .accessibilityLabel(title)
    }
}

/// 补发配件标签：淡紫胶囊，用于列表顶栏编号前与详情页标签区。
struct SalesOrderReplacementTag: View {
    var body: some View {
        Text("补发配件")
            .font(AppTypography.captionSmall.weight(.medium))
            .foregroundStyle(AppColor.accentViolet)
            .lineLimit(1)
            .padding(.horizontal, 7)
            .frame(height: 24)
            .background(AppColor.accentVioletWash, in: Capsule())
            .overlay {
                Capsule()
                    .strokeBorder(AppColor.accentVioletBorder, lineWidth: 0.75)
            }
            .fixedSize()
            .accessibilityLabel("补发配件订单")
    }
}

/// 电话拨号胶囊：浅灰底 + 深色字 + 蓝色电话小图标，号码分段展示，44pt 命中区。
///
/// 列表卡片与详情页客户信息共用，避免两处样式或格式化行为分叉；拨号仍使用原始号码提取数字。
struct SalesOrderPhoneButton: View {
    let phone: String

    private var normalized: String {
        phone.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var display: String {
        SalesOrdersFormatting.formatPhone(normalized)
    }

    var body: some View {
        if normalized.isEmpty {
            Text("未填电话")
                .font(AppTypography.captionSmall)
                .foregroundStyle(AppColor.titanium2Text)
        }
        else if let url = telephoneURL(normalized) {
            Link(destination: url) {
                capsule
            }
            .buttonStyle(.plain)
            .accessibilityLabel("拨打电话 \(display)")
        }
        else {
            capsule
                .accessibilityLabel("联系电话 \(display)")
        }
    }

    private var capsule: some View {
        HStack(spacing: 5) {
            Image(systemName: "phone.fill")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(AppColor.info)
                .accessibilityHidden(true)

            Text(display)
                .font(AppTypography.caption.weight(.medium).monospacedDigit())
                .foregroundStyle(AppColor.ink)
                .lineLimit(1)
        }
        .padding(.horizontal, 10)
        .frame(height: 32)
        .background(AppColor.tile, in: Capsule())
        .contentShape(Capsule())
        .padding(.vertical, 6)
    }

    private func telephoneURL(_ raw: String) -> URL? {
        let digits = raw.filter { $0.isNumber || $0 == "+" }
        guard !digits.isEmpty else { return nil }
        return URL(string: "tel:\(digits)")
    }
}

/// 销售订单主要状态徽标：6pt 圆点 + 语义色文字 + 浅色胶囊（沿用看机预约状态徽标）。
struct SalesOrderStatusBadge: View {
    let title: String
    let tone: SalesOrderTone

    var body: some View {
        HStack(spacing: 4) {
            Circle()
                .fill(tone.dot)
                .frame(width: 6, height: 6)
                .accessibilityHidden(true)

            Text(title)
                .font(AppTypography.caption.weight(.medium))
                .foregroundStyle(tone.foreground)
                .lineLimit(1)
        }
        .padding(.horizontal, AppSpacing.sm)
        .frame(height: 28)
        .background(tone.background, in: Capsule())
        .overlay {
            Capsule()
                .strokeBorder(tone.border, lineWidth: 0.75)
        }
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("状态：\(title)")
    }
}

/// 订单详情人员展示：圆形头像缩略图 + 用户名（对齐 Web `QsPersonDisplay` 的内联样式）。
///
/// 头像复用会话级 `CommunityImageStore`（Bearer 加载、并发合并、退出清空）；无头像、空地址或加载失败时
/// 回退中性灰底姓名首字，避免在详情页内联操作人位置出现过重的品牌色块。
struct SalesOrderPersonLabel: View {
    let name: String
    let avatarURL: String
    let imageStore: CommunityImageStore
    var avatarSize: CGFloat = 18
    var font: Font = AppTypography.caption
    var foregroundStyle: Color = AppColor.titanium2Text
    var spacing: CGFloat = 4

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var normalizedAvatarURL: String? {
        let trimmed = avatarURL.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private var fallbackInitial: String {
        guard let first = trimmedName.first else {
            return "?"
        }
        return String(first).uppercased()
    }

    var body: some View {
        HStack(spacing: spacing) {
            avatar
                .accessibilityHidden(true)

            if !trimmedName.isEmpty {
                Text(trimmedName)
                    .font(font)
                    .foregroundStyle(foregroundStyle)
                    .lineLimit(1)
            }
        }
        .accessibilityElement(children: .combine)
        .task(id: normalizedAvatarURL) {
            await imageStore.loadAvatar(url: normalizedAvatarURL)
        }
    }

    @ViewBuilder
    private var avatar: some View {
        if let image = imageStore.avatar(for: normalizedAvatarURL) {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .frame(width: avatarSize, height: avatarSize)
                .clipShape(Circle())
                .overlay {
                    Circle()
                        .strokeBorder(AppColor.hair, lineWidth: 0.5)
                }
        }
        else {
            Text(fallbackInitial)
                .font(.system(size: max(avatarSize * 0.48, 9), weight: .semibold))
                .foregroundStyle(AppColor.titanium)
                .frame(width: avatarSize, height: avatarSize)
                .background(AppColor.titanium2.opacity(0.16), in: Circle())
        }
    }
}
