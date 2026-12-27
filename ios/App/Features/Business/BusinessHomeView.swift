import DesignSystem
import SwiftUI

/// 业务页主体：滚动内容顶部为常用业务宫格卡，其后为吸顶的工作台 Tabs 与按分组排列的入口卡片。
///
/// 工作台 Tabs 使用 Section Header 吸顶，常用卡随内容滚出；<=3 个工作台使用等分分段胶囊，
/// 4 个及以上使用横向滚动 Tabs。当前账号无任何可见工作台时展示空态。
struct BusinessHomeView: View {
    let model: BusinessTabModel
    let onOpen: (BusinessDestination) -> Void

    var body: some View {
        if model.visibleWorkbenches.isEmpty {
            emptyState
        }
        else {
            content
        }
    }

    private var content: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: AppSpacing.cardGap, pinnedViews: [.sectionHeaders]) {
                if !model.commonDestinations.isEmpty {
                    BusinessCommonGridCard(
                        destinations: model.commonDestinations,
                        onOpen: onOpen
                    )
                    .padding(.horizontal, AppSpacing.pageHorizontal)
                }

                if model.visibleWorkbenches.count > 1 {
                    Section {
                        sectionGroups
                    } header: {
                        workbenchSelector
                            .padding(.vertical, AppSpacing.sm)
                            .frame(maxWidth: .infinity)
                            .background {
                                pinnedTabsBackdrop
                            }
                    }
                }
                else {
                    // 仅有一个工作台时不需要 Tabs 切换，直接展示分组。
                    sectionGroups
                }
            }
            .padding(.top, AppSpacing.md)
            // 主壳底部是浮空玻璃导航胶囊，未计入滚动安全区；留出胶囊高度避免末尾卡片被遮挡。
            .padding(.bottom, AppSpacing.xxl + AppControlSize.glassCircle)
        }
        .scrollIndicators(.hidden)
        .scrollEdgeEffectStyle(.soft, for: .top)
    }

    /// 吸顶 Tabs 的柔和渐隐背景：用 air 色纵向渐变代替 `ultraThinMaterial` 矩形材质带，
    /// 避免出现灰色层与上下硬边；顶部/底部渐隐、中间保持接近背景的遮挡盖住滚动内容。
    private var pinnedTabsBackdrop: some View {
        LinearGradient(
            stops: [
                .init(color: AppColor.air.opacity(0), location: 0),
                .init(color: AppColor.air.opacity(0.94), location: 0.18),
                .init(color: AppColor.air.opacity(0.94), location: 0.78),
                .init(color: AppColor.air.opacity(0), location: 1),
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    /// 当前选中工作台的分组列表：分组标题与两列白色入口卡直接放在页面上，组间留出更大间距。
    private var sectionGroups: some View {
        VStack(alignment: .leading, spacing: AppSpacing.xl) {
            ForEach(model.sections) { section in
                BusinessDestinationGroup(
                    title: section.title,
                    destinations: section.destinations,
                    onOpen: onOpen
                )
            }
        }
        .padding(.horizontal, AppSpacing.pageHorizontal)
    }

    private var emptyState: some View {
        GeometryReader { geometry in
            ScrollView {
                QsEmptyState(
                    title: "暂无可用业务",
                    message: "当前账号未获得任何工作台权限，请联系管理员分配。",
                    systemImage: "square.grid.2x2"
                )
                .frame(maxWidth: .infinity, minHeight: geometry.size.height)
            }
            .scrollIndicators(.hidden)
            .scrollEdgeEffectStyle(.soft, for: .top)
        }
    }

    /// 工作台切换：2–3 项等分展示，4 项及以上横向滚动并自动滚到选中项。
    @ViewBuilder
    private var workbenchSelector: some View {
        let selection = Binding<String>(
            get: { model.selectedWorkbenchID ?? model.visibleWorkbenches.first?.id ?? "" },
            set: { model.select($0) }
        )

        QsSegmentedTabs(
            options: model.visibleWorkbenches.map {
                QsSegmentedTabOption(title: $0.title, value: $0.id)
            },
            selection: selection,
            layout: model.visibleWorkbenches.count <= 3 ? .equalWidth : .scrollable
        )
        .padding(.horizontal, AppSpacing.pageHorizontal)
    }
}

/// 常用业务宫格卡：白色内容卡 + 分组标题「常用」+ 4 列图标宫格（大字号降列）。
///
/// 常用区保留图标在上、标题在下的宫格形式，与分组的两列入口卡片区分。
struct BusinessCommonGridCard: View {
    let destinations: [BusinessDestination]
    let onOpen: (BusinessDestination) -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        QsContentCard(padding: AppSpacing.cardPaddingCompact) {
            VStack(alignment: .leading, spacing: AppSpacing.md) {
                Text("常用")
                    .font(AppTypography.secondary.weight(.semibold))
                    .foregroundStyle(AppColor.ink)
                    .accessibilityAddTraits(.isHeader)

                LazyVGrid(columns: columns, alignment: .leading, spacing: AppSpacing.md) {
                    ForEach(destinations) { destination in
                        QsGridMenuItem(
                            title: destination.title,
                            systemImage: destination.symbol
                        ) {
                            onOpen(destination)
                        }
                    }
                }
            }
        }
    }

    private var columns: [GridItem] {
        let count: Int
        if dynamicTypeSize.isAccessibilitySize {
            count = 2
        }
        else if dynamicTypeSize >= .xxLarge {
            count = 3
        }
        else {
            count = 4
        }
        return Array(
            repeating: GridItem(.flexible(), spacing: AppSpacing.sm, alignment: .top),
            count: count
        )
    }
}

/// 业务分组区域：可选分组标题 + 两列白色入口卡，直接放在页面背景上（无外层浅色容器）。
///
/// 普通字号 2 列，较大字号（xxLarge）及以上降为 1 列；标题为 nil 时直接展示入口卡（一级直接页面区）。
struct BusinessDestinationGroup: View {
    let title: String?
    let destinations: [BusinessDestination]
    let onOpen: (BusinessDestination) -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.md) {
            if let title {
                Text(title)
                    .font(AppTypography.accountName)
                    .foregroundStyle(AppColor.titanium)
                    .accessibilityAddTraits(.isHeader)
            }

            LazyVGrid(columns: columns, alignment: .leading, spacing: AppSpacing.md) {
                ForEach(destinations) { destination in
                    QsEntryCard(
                        title: destination.title,
                        subtitle: destination.subtitle,
                        systemImage: destination.symbol
                    ) {
                        onOpen(destination)
                    }
                }
            }
        }
    }

    private var columns: [GridItem] {
        // 较大字号以上降为单列，保证 7 字标题与副标题保持单行可读。
        let count = dynamicTypeSize >= .xxLarge ? 1 : 2
        return Array(
            repeating: GridItem(.flexible(), spacing: AppSpacing.md, alignment: .top),
            count: count
        )
    }
}
