#if DEBUG
import DesignSystem
import SwiftUI

/// 通知页原型：从首页右上角铃铛进入，站内收件箱支持状态筛选、全部已读与详情操作。
struct PrototypeNotificationsView: View {
    let model: TabPrototypeModel

    @State private var filter: PrototypeNotificationFilter = .all

    private var visibleNotifications: [PrototypeNotification] {
        model.notifications(for: filter)
    }

    var body: some View {
        ScrollView {
            LazyVStack(spacing: AppSpacing.md) {
                Picker("通知状态", selection: $filter) {
                    ForEach(PrototypeNotificationFilter.allCases, id: \.self) { item in
                        Text(item.title).tag(item)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.bottom, AppSpacing.xs)

                if visibleNotifications.isEmpty {
                    emptyState
                }
                else {
                    ForEach(visibleNotifications) { item in
                        NavigationLink {
                            PrototypeNotificationDetailView(model: model, notificationID: item.id)
                        } label: {
                            PrototypeNotificationRow(item: item)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(.horizontal, AppSpacing.pageHorizontal)
            .padding(.top, AppSpacing.sm)
            .padding(.bottom, AppSpacing.xxl)
        }
        .background(AppColor.groupedBackground)
        .navigationTitle("通知")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("全部已读") {
                    model.markAllRead()
                }
                .font(AppTypography.secondaryButton)
                .disabled(model.unreadCount == 0)
            }
        }
    }

    private var emptyState: some View {
        QsEmptyState(
            title: emptyTitle,
            message: emptyMessage,
            systemImage: filter == .unread ? "checkmark.circle" : "bell"
        )
        .padding(.top, AppSpacing.xxl)
    }

    private var emptyTitle: String {
        switch filter {
        case .all:
            "暂无通知"
        case .unread:
            "没有未读通知"
        case .archived:
            "暂无归档通知"
        }
    }

    private var emptyMessage: String {
        switch filter {
        case .all:
            "有新通知时会出现在这里。"
        case .unread:
            "所有通知都已处理完毕。"
        case .archived:
            "归档后的通知会收纳在这里。"
        }
    }
}

/// 首页右上角通知铃铛：未读时显示红点并更新无障碍文案，不依赖颜色单独表达状态。
struct PrototypeNotificationBellButton: View {
    let unreadCount: Int
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: unreadCount > 0 ? "bell.fill" : "bell")
                .font(.body.weight(.medium))
                .frame(width: AppControlSize.minimumTouchTarget, height: AppControlSize.minimumTouchTarget)
                .overlay(alignment: .topTrailing) {
                    if unreadCount > 0 {
                        Circle()
                            .fill(AppColor.error)
                            .frame(width: 9, height: 9)
                            .overlay {
                                Circle()
                                    .strokeBorder(AppColor.groupedBackground, lineWidth: 1.5)
                            }
                            .offset(x: -8, y: 8)
                    }
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(unreadCount > 0 ? "通知，\(unreadCount) 条未读" : "通知")
    }
}

/// 通知详情原型：进入即标为已读，支持标记未读与归档。
struct PrototypeNotificationDetailView: View {
    let model: TabPrototypeModel
    let notificationID: String

    @Environment(\.dismiss) private var dismiss

    private var item: PrototypeNotification? {
        model.notification(id: notificationID)
    }

    var body: some View {
        ScrollView {
            if let item {
                VStack(alignment: .leading, spacing: AppSpacing.lg) {
                    detailCard(item)
                    actionButtons(item)
                }
                .padding(.horizontal, AppSpacing.pageHorizontal)
                .padding(.top, AppSpacing.sm)
                .padding(.bottom, AppSpacing.xxl)
            }
            else {
                QsEmptyState(
                    title: "通知不存在",
                    message: "该通知可能已被移除。",
                    systemImage: "bell.slash"
                )
                .padding(.top, AppSpacing.xxl)
            }
        }
        .background(AppColor.groupedBackground)
        .navigationTitle("通知详情")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            model.markRead(id: notificationID)
        }
    }

    private func detailCard(_ item: PrototypeNotification) -> some View {
        VStack(alignment: .leading, spacing: AppSpacing.md) {
            HStack(spacing: AppSpacing.sm) {
                Text(item.domain.title)
                    .font(AppTypography.caption.weight(.medium))
                    .foregroundStyle(item.domain.tint)
                    .padding(.horizontal, AppSpacing.sm)
                    .padding(.vertical, 3)
                    .background(item.domain.tint.opacity(0.12), in: Capsule())

                Spacer(minLength: AppSpacing.sm)

                Text(item.timeText)
                    .font(AppTypography.caption)
                    .monospacedDigit()
                    .foregroundStyle(AppColor.textTertiary)
            }

            Text(item.title)
                .font(.title3.weight(.semibold))
                .foregroundStyle(AppColor.textPrimary)
                .fixedSize(horizontal: false, vertical: true)

            Text(item.body)
                .font(AppTypography.body)
                .foregroundStyle(AppColor.textPrimary)
                .lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(AppSpacing.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface()
    }

    private func actionButtons(_ item: PrototypeNotification) -> some View {
        VStack(spacing: AppSpacing.md) {
            QsSecondaryButton(item.isRead ? "标记为未读" : "标记为已读") {
                if item.isRead {
                    model.markUnread(id: item.id)
                    dismiss()
                }
                else {
                    model.markRead(id: item.id)
                }
            }

            QsSecondaryButton(item.isArchived ? "取消归档" : "归档") {
                model.toggleArchive(id: item.id)
                dismiss()
            }
        }
    }
}

/// 通知列表行：未读圆点 + 业务域标签 + 标题 + 正文摘要。
private struct PrototypeNotificationRow: View {
    let item: PrototypeNotification

    var body: some View {
        HStack(alignment: .top, spacing: AppSpacing.md) {
            Circle()
                .fill(item.isRead ? Color.clear : AppColor.brand)
                .frame(width: 8, height: 8)
                .padding(.top, 7)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                HStack(spacing: AppSpacing.sm) {
                    Text(item.domain.title)
                        .font(AppTypography.caption.weight(.medium))
                        .foregroundStyle(item.domain.tint)
                        .padding(.horizontal, AppSpacing.sm)
                        .padding(.vertical, 3)
                        .background(item.domain.tint.opacity(0.12), in: Capsule())

                    Spacer(minLength: AppSpacing.sm)

                    Text(item.timeText)
                        .font(AppTypography.caption)
                        .monospacedDigit()
                        .foregroundStyle(AppColor.textTertiary)
                }

                Text(item.title)
                    .font(item.isRead ? AppTypography.body : AppTypography.body.weight(.semibold))
                    .foregroundStyle(AppColor.textPrimary)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)

                Text(item.body)
                    .font(AppTypography.secondary)
                    .foregroundStyle(AppColor.textSecondary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }
        }
        .padding(AppSpacing.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface()
        .contentShape(RoundedRectangle(cornerRadius: AppRadius.card, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(item.isRead ? "" : "未读，")\(item.domain.title)，\(item.title)，\(item.timeText)")
    }
}

/// 通知业务域语义色；标签始终带文字，不依赖颜色单独表达。
extension PrototypeNotificationDomain {
    var tint: Color {
        switch self {
        case .sales, .operations:
            AppColor.brand
        case .purchase, .shipment, .finance:
            AppColor.info
        case .invoice, .reconciliation:
            AppColor.warning
        case .system:
            AppColor.textSecondary
        }
    }
}

#Preview("通知页") {
    NavigationStack {
        PrototypeNotificationsView(model: TabPrototypeModel())
    }
}
#endif
