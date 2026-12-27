import SwiftUI
import UIKit

#Preview("DesignSystem 亮色") {
    DesignSystemPreviewContent()
        .preferredColorScheme(.light)
}

#Preview("DesignSystem 暗色") {
    DesignSystemPreviewContent()
        .preferredColorScheme(.dark)
}

#Preview("DesignSystem 大字体") {
    DesignSystemPreviewContent()
        .dynamicTypeSize(.accessibility3)
}

#Preview("DesignSystem 玻璃与数据组件") {
    GlassAndDataPreviewContent()
}

private struct DesignSystemPreviewContent: View {
    @State private var username = ""
    @State private var password = ""
    @State private var showConfirmation = false
    @State private var selectedSegment = "动态"
    @State private var searchText = ""

    var body: some View {
        ZStack {
            AirBackground()

            ScrollView {
                VStack(alignment: .leading, spacing: AppSpacing.lg) {
                    GlassPageHeaderPreview()

                    QsSegmentedTabs(
                        options: [
                            QsSegmentedTabOption(title: "动态", value: "动态"),
                            QsSegmentedTabOption(title: "关注", value: "关注"),
                            QsSegmentedTabOption(title: "推荐", value: "推荐"),
                        ],
                        selection: $selectedSegment,
                        layout: .equalWidth
                    )

                    QsSearchField("业务搜索", text: $searchText)

                    QsContentCard(padding: AppSpacing.cardPaddingHero) {
                        VStack(alignment: .leading, spacing: AppSpacing.lg) {
                            Text("内容卡片")
                                .font(AppTypography.accountName)
                                .foregroundStyle(AppColor.ink)

                            Text("26pt continuous 表面、rim 轮廓光与单层轻阴影；卡片永远不做玻璃。")
                                .font(AppTypography.secondary)
                                .foregroundStyle(AppColor.titanium)

                            QsTextField(
                                "用户名",
                                text: $username,
                                placeholder: "请输入用户名",
                                helperText: "使用测试环境账号",
                                textContentType: .username
                            )

                            QsSecureField(
                                "密码",
                                text: $password,
                                placeholder: "请输入密码",
                                errorMessage: "用户名或密码错误",
                                textContentType: .password
                            )

                            QsPrimaryButton("登录") {}

                            QsSecondaryButton("次要操作") {}

                            QsDestructiveButton("退出全部登录") {
                                showConfirmation = true
                            }
                        }
                    }

                    HStack(spacing: AppSpacing.sm) {
                        QsStatusTag("已完成", tone: .success)
                        QsStatusTag("待处理", tone: .warning)
                        QsStatusTag("已作废", tone: .danger)
                        QsStatusTag("信息", tone: .info)
                        QsStatusTag("常规", tone: .neutral)
                    }

                    QsErrorBanner(
                        "网络异常，请检查后重试",
                        onRetry: {},
                        onDismiss: {}
                    )

                    QsLoadingView("正在恢复会话…")

                    QsEmptyState(
                        title: "暂无数据",
                        message: "这里会显示后续加载的内容。",
                        systemImage: "tray",
                        actionTitle: "重试",
                        action: {}
                    )

                    QsContentCard {
                        VStack(spacing: 0) {
                            QsSettingsRow(
                                "修改密码",
                                subtitle: "定期更新登录密码",
                                systemImage: "lock",
                                action: {}
                            )

                            Divider()

                            QsSettingsRow(
                                "当前版本",
                                value: "0.0.2",
                                systemImage: "info.circle"
                            )
                        }
                    }
                }
                .padding(AppSpacing.pageHorizontal)
                .padding(.vertical, AppSpacing.xl)
            }
        }
        .qsConfirmationDialog(
            isPresented: $showConfirmation,
            title: "退出全部登录？",
            message: "此操作会使当前账号在所有设备上的登录失效。",
            confirmTitle: "退出全部登录",
            isDestructive: true,
            onConfirm: {}
        )
    }
}

private struct GlassPageHeaderPreview: View {
    var body: some View {
        HStack(alignment: .bottom, spacing: AppSpacing.md) {
            Text("首页")
                .font(AppTypography.largeTitle)
                .foregroundStyle(AppColor.ink)

            Spacer()

            GlassEffectContainer(spacing: 8) {
                HStack(spacing: 8) {
                    QsGlassIconButton(systemImage: "magnifyingglass", accessibilityLabel: "搜索") {}
                    QsGlassIconButton(systemImage: "bell", accessibilityLabel: "通知") {}
                }
            }
        }
    }
}

private struct GlassAndDataPreviewContent: View {
    var body: some View {
        ZStack {
            AirBackground()

            ScrollView {
                VStack(alignment: .leading, spacing: AppSpacing.lg) {
                    QsContentCard(
                        padding: AppSpacing.cardPaddingHero,
                        cornerRadius: AppRadius.cardHero
                    ) {
                        VStack(alignment: .leading, spacing: AppSpacing.lg) {
                            QsHeroNumber(caption: "单日安装", value: "2,580", unit: "次")

                            HStack(spacing: AppSpacing.md) {
                                QsStatTile("起点", value: "3")
                                QsStatTile("今日", value: "258")
                            }

                            QsSparkline(values: [12, 18, 15, 24, 21, 32, 28, 40, 46])
                                .frame(height: 90)
                        }
                    }

                    GlassEffectContainer(spacing: 10) {
                        HStack(spacing: 10) {
                            QsGlassIconButton(systemImage: "bookmark", accessibilityLabel: "收藏") {}

                            QsGlassCapsuleButton(
                                "问 AI 拆解打法",
                                systemImage: "sparkles"
                            ) {}
                        }
                    }

                    QsGlassOrb {
                        Image(systemName: "sparkles")
                            .font(.system(size: 24, weight: .medium))
                            .foregroundStyle(AppColor.ink)
                    }
                    .frame(maxWidth: .infinity)
                }
                .padding(AppSpacing.pageHorizontal)
                .padding(.vertical, AppSpacing.xl)
            }
        }
    }
}

#Preview("横向 Tabs 与宫格项") {
    ScrollableTabsAndGridPreviewContent()
}

private struct ScrollableTabsAndGridPreviewContent: View {
    @State private var selectedTab = "operations"

    var body: some View {
        ZStack {
            AirBackground()

            VStack(alignment: .leading, spacing: AppSpacing.lg) {
                QsSegmentedTabs(
                    options: [
                        QsSegmentedTabOption(title: "运营", value: "operations"),
                        QsSegmentedTabOption(title: "报表", value: "reports"),
                        QsSegmentedTabOption(title: "财务", value: "finance"),
                        QsSegmentedTabOption(title: "采运", value: "purchaseTransport"),
                        QsSegmentedTabOption(title: "管理", value: "admin"),
                        QsSegmentedTabOption(title: "系统", value: "system"),
                    ],
                    selection: $selectedTab,
                    layout: .scrollable
                )

                QsContentCard(padding: AppSpacing.cardPaddingCompact) {
                    VStack(alignment: .leading, spacing: AppSpacing.md) {
                        Text("常用")
                            .font(AppTypography.secondary.weight(.semibold))
                            .foregroundStyle(AppColor.ink)

                        LazyVGrid(
                            columns: Array(
                                repeating: GridItem(.flexible(), spacing: AppSpacing.sm, alignment: .top),
                                count: 4
                            ),
                            alignment: .leading,
                            spacing: AppSpacing.md
                        ) {
                            QsGridMenuItem(title: "产品库", systemImage: "shippingbox") {}
                            QsGridMenuItem(title: "看机预约", systemImage: "calendar") {}
                            QsGridMenuItem(title: "待办订单", systemImage: "list.bullet.clipboard") {}
                            QsGridMenuItem(title: "海运柜次", systemImage: "shippingbox.fill") {}
                        }
                    }
                }

                VStack(alignment: .leading, spacing: AppSpacing.md) {
                    Text("销售订单")
                        .font(AppTypography.accountName)
                        .foregroundStyle(AppColor.titanium)

                    LazyVGrid(
                        columns: Array(
                            repeating: GridItem(.flexible(), spacing: AppSpacing.md, alignment: .top),
                            count: 2
                        ),
                        alignment: .leading,
                        spacing: AppSpacing.md
                    ) {
                        QsEntryCard(
                            title: "待办订单",
                            subtitle: "待跟进订单",
                            systemImage: "list.bullet.clipboard"
                        ) {}
                        QsEntryCard(
                            title: "全部订单",
                            subtitle: "全部销售单",
                            systemImage: "doc.text"
                        ) {}
                    }
                }
            }
            .padding(AppSpacing.pageHorizontal)
        }
    }
}
