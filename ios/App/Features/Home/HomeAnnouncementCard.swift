import DesignSystem
import Home
import SwiftUI

/// 首页公告区：内容表面卡片 + 横向分页公告，6 秒自动切换，分页指示器在卡片底部。
///
/// 与 Web 渐变轮播的差异：不做整卡渐变与 hover 暂停，主题色只用于图标槽和小标签；
/// 仅 `http(s)` 链接展示 CTA 并用系统浏览器打开（iOS 无 Web 路由与 WebView）。
struct HomeAnnouncementCard: View {
    let model: AnnouncementBoardModel

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.openURL) private var openURL
    @State private var currentID: String?

    var body: some View {
        QsContentCard(padding: 0) {
            content
        }
        .task {
            await model.loadInitialIfNeeded()
        }
    }

    @ViewBuilder
    private var content: some View {
        if model.isLoading, model.items.isEmpty {
            skeleton
        }
        else if let error = model.errorMessage, model.items.isEmpty {
            HomeCardStateView(
                systemImage: "exclamationmark.triangle",
                title: error,
                tone: .destructive,
                retryTitle: "重试"
            ) {
                Task {
                    await model.retry()
                }
            }
        }
        else if model.items.isEmpty {
            HomeCardStateView(systemImage: "megaphone", title: "暂无公告")
        }
        else {
            VStack(spacing: 0) {
                if let error = model.errorMessage {
                    QsErrorBanner(error, onRetry: {
                        Task {
                            await model.refresh()
                        }
                    })
                    .padding(.horizontal, AppSpacing.lg)
                    .padding(.top, AppSpacing.md)
                }
                carousel
            }
        }
    }

    private var carousel: some View {
        VStack(spacing: 0) {
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: 0) {
                    ForEach(model.items) { item in
                        page(item)
                            .containerRelativeFrame(.horizontal)
                            .id(item.id)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.paging)
            .scrollIndicators(.hidden)
            .scrollPosition(id: $currentID)
            .accessibilityLabel("通知公告")

            if model.items.count > 1 {
                pagerIndicator
                    .padding(.bottom, AppSpacing.sm)
            }
        }
        .onAppear {
            if currentID == nil {
                currentID = model.items.first?.id
            }
        }
        .onChange(of: model.items.map(\.id)) { _, ids in
            if currentID == nil || ids.contains(currentID ?? "") == false {
                currentID = ids.first
            }
        }
        .task(id: autoAdvanceIdentifier) {
            await runAutoAdvance()
        }
    }

    private var autoAdvanceIdentifier: String {
        let ids = model.items.map(\.id).joined(separator: ",")
        return "\(ids)|\(reduceMotion)|\(currentID ?? "")"
    }

    /// 每页展示 6 秒后切换下一页；当前页变化（含用户手滑）会重建任务重置计时，Reduce Motion 下不自动切换。
    private func runAutoAdvance() async {
        guard !reduceMotion, model.items.count > 1 else {
            return
        }
        do {
            try await Task.sleep(for: .seconds(6))
        }
        catch {
            return
        }
        guard !Task.isCancelled else {
            return
        }
        advanceToNextPage()
    }

    private func advanceToNextPage() {
        guard let currentID, let index = model.items.firstIndex(where: { $0.id == currentID }) else {
            return
        }
        let nextIndex = (index + 1) % model.items.count
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.35)) {
            self.currentID = model.items[nextIndex].id
        }
    }

    private var currentPageIndex: Int {
        guard let currentID, let index = model.items.firstIndex(where: { $0.id == currentID }) else {
            return 0
        }
        return index
    }

    private var pagerIndicator: some View {
        HStack(spacing: 6) {
            ForEach(Array(model.items.enumerated()), id: \.element.id) { index, item in
                Capsule()
                    .fill(index == currentPageIndex ? AppColor.brand : AppColor.titanium2.opacity(0.35))
                    .frame(width: index == currentPageIndex ? 16 : 6, height: 6)
                    .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: currentPageIndex)
                    .accessibilityHidden(true)
                    .id(item.id)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("第 \(currentPageIndex + 1) 条，共 \(model.items.count) 条公告")
    }

    private func page(_ item: AnnouncementItem) -> some View {
        let style = AnnouncementThemeStyle(theme: item.theme)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: AppSpacing.sm) {
                Image(systemName: "megaphone.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(style.accent)
                    .frame(width: 28, height: 28)
                    .background(
                        style.wash,
                        in: RoundedRectangle(cornerRadius: AppRadius.iconWell, style: .continuous)
                    )
                    .accessibilityHidden(true)

                if let badgeText = item.badgeText {
                    HomeMiniTag(
                        text: badgeText,
                        foreground: style.accent,
                        background: style.wash,
                        border: style.border
                    )
                }
                HomeMiniTag(
                    text: "公告",
                    foreground: AppColor.titanium,
                    background: AppColor.tile,
                    border: AppColor.hair
                )
                Spacer(minLength: AppSpacing.xs)

                // 操作链接并入标题行右侧：整卡不再额外占用一行 CTA 高度，达到收矮效果。
                if let url = Self.openableURL(item.linkUrl) {
                    linkAction(item: item, url: url)
                }
            }
            .frame(minHeight: AppControlSize.minimumTouchTarget)

            Text(item.title)
                .font(AppTypography.accountName)
                .foregroundStyle(AppColor.ink)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)

            if let subtitle = item.subtitle {
                Text(subtitle)
                    .font(AppTypography.secondary)
                    .foregroundStyle(AppColor.titanium)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, AppSpacing.lg)
        .padding(.top, 6)
        .padding(.bottom, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func linkAction(item: AnnouncementItem, url: URL) -> some View {
        Button {
            openURL(url)
        } label: {
            HStack(spacing: 3) {
                Text(item.ctaLabel ?? "查看详情")
                    .lineLimit(1)
                Image(systemName: "arrow.right")
                    .font(.system(size: 11, weight: .semibold))
            }
            .font(AppTypography.secondary.weight(.semibold))
            .foregroundStyle(AppColor.brand)
            .padding(.horizontal, AppSpacing.xs)
            .frame(minHeight: AppControlSize.minimumTouchTarget)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(item.ctaLabel ?? "查看详情")：\(item.title)")
    }

    private var skeleton: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            HStack(spacing: AppSpacing.sm) {
                HomeSkeletonBlock(width: 28, height: 28, cornerRadius: AppRadius.iconWell)
                HomeSkeletonBlock(width: 56, height: 20, cornerRadius: AppRadius.small)
            }
            HomeSkeletonBlock(height: 18)
            HomeSkeletonBlock(width: 200, height: 14)
        }
        .padding(.horizontal, AppSpacing.lg)
        .padding(.vertical, AppSpacing.md)
        .accessibilityHidden(true)
    }

    /// 只接受 http(s) 链接；站内 `/` 路径在 iOS 无法路由，不展示 CTA。
    static func openableURL(_ raw: String?) -> URL? {
        guard let raw else {
            return nil
        }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let url = URL(string: trimmed), let scheme = url.scheme?.lowercased() else {
            return nil
        }
        guard scheme == "http" || scheme == "https", url.host != nil else {
            return nil
        }
        return url
    }
}

/// 公告主题的小面积强调色映射；不在卡片上铺渐变背景。
private struct AnnouncementThemeStyle {
    let accent: Color
    let wash: Color
    let border: Color

    init(theme: AnnouncementTheme) {
        switch theme {
        case .green:
            accent = AppColor.brand
            wash = AppColor.brandWash
            border = AppColor.brandBorder
        case .blue:
            accent = AppColor.info
            wash = AppColor.infoWash
            border = AppColor.infoBorder
        case .purple:
            accent = AppColor.accentViolet
            wash = AppColor.accentVioletWash
            border = AppColor.accentVioletBorder
        case .amber:
            accent = AppColor.warning
            wash = AppColor.warningWash
            border = AppColor.warningBorder
        }
    }
}
