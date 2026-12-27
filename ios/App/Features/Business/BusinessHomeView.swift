import DesignSystem
import SwiftUI

/// 业务页主体：滚动内容顶部为常用业务卡，其后为吸顶的工作台 Tabs 与按分组排列的宫格卡。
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
                    BusinessDestinationCard(
                        title: "常用",
                        destinations: model.commonDestinations,
                        onOpen: onOpen
                    )
                    .padding(.horizontal, AppSpacing.pageHorizontal)
                }

                if model.visibleWorkbenches.count > 1 {
                    Section {
                        sectionCards
                    } header: {
                        workbenchSelector
                            .padding(.vertical, AppSpacing.sm)
                            .frame(maxWidth: .infinity)
                            .background(.ultraThinMaterial)
                    }
                }
                else {
                    // 仅有一个工作台时不需要 Tabs 切换，直接展示分组宫格。
                    sectionCards
                }
            }
            .padding(.top, AppSpacing.md)
            // 主壳底部是浮空玻璃导航胶囊，未计入滚动安全区；留出胶囊高度避免末尾宫格被遮挡。
            .padding(.bottom, AppSpacing.xxl + AppControlSize.glassCircle)
        }
        .scrollIndicators(.hidden)
        .scrollEdgeEffectStyle(.soft, for: .top)
    }

    /// 当前选中工作台的分组宫格卡列表。
    private var sectionCards: some View {
        VStack(spacing: AppSpacing.cardGap) {
            ForEach(model.sections) { section in
                BusinessDestinationCard(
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

        if model.visibleWorkbenches.count <= 3 {
            QsSegmentedCapsule(
                options: model.visibleWorkbenches.map {
                    QsSegmentedOption(title: $0.title, value: $0.id)
                },
                selection: selection
            )
            .padding(.horizontal, AppSpacing.pageHorizontal)
        }
        else {
            QsScrollableTabBar(
                options: model.visibleWorkbenches.map {
                    QsScrollableTabOption(title: $0.title, value: $0.id)
                },
                selection: selection
            )
            .padding(.horizontal, AppSpacing.pageHorizontal)
        }
    }
}

/// 业务入口卡片：可选分组标题 + 自适应列数宫格。
///
/// 普通字号 4 列；较大字号降为 3 列，辅助功能大字号降为 2 列，避免长名称在最大
/// Dynamic Type 下被截断；标题为 nil 时直接展示宫格（单入口分组折叠后的平铺区）。
struct BusinessDestinationCard: View {
    let title: String?
    let destinations: [BusinessDestination]
    let onOpen: (BusinessDestination) -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        QsContentCard(padding: AppSpacing.cardPaddingCompact) {
            VStack(alignment: .leading, spacing: AppSpacing.md) {
                if let title {
                    Text(title)
                        .font(AppTypography.secondary.weight(.semibold))
                        .foregroundStyle(AppColor.ink)
                        .accessibilityAddTraits(.isHeader)
                }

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
