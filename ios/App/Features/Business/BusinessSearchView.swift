import DesignSystem
import SwiftUI

/// 业务搜索弹窗：顶部自动聚焦搜索输入框，实时展示匹配到的可见业务入口列表。
///
/// 搜索全部在本地目录完成（不发起网络请求），范围仅限当前账号有权限的入口；
/// 选中结果后回调调用方关闭弹窗并压栈进入对应页面，打开计数仍由 `BusinessTabModel` 统一记录。
struct BusinessSearchView: View {
    let model: BusinessTabModel
    let onSelect: (BusinessDestination) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var query: String
    @FocusState private var isSearchFocused: Bool

    init(
        model: BusinessTabModel,
        initialQuery: String = "",
        onSelect: @escaping (BusinessDestination) -> Void
    ) {
        self.model = model
        self.onSelect = onSelect
        _query = State(initialValue: initialQuery)
    }

    private var trimmedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var results: [BusinessDestination] {
        model.search(query)
    }

    var body: some View {
        ZStack {
            AirBackground()

            VStack(spacing: 0) {
                QsSheetGrabber()

                VStack(alignment: .leading, spacing: AppSpacing.lg) {
                    searchHeader

                    if trimmedQuery.isEmpty {
                        Spacer(minLength: 0)
                        QsEmptyState(
                            title: "搜索业务",
                            message: "输入业务名称、分组或工作台关键词",
                            systemImage: "magnifyingglass"
                        )
                        Spacer(minLength: 0)
                    }
                    else if results.isEmpty {
                        Spacer(minLength: 0)
                        QsEmptyState(
                            title: "未找到匹配业务",
                            message: "换一个关键词试试",
                            systemImage: "magnifyingglass"
                        )
                        Spacer(minLength: 0)
                    }
                    else {
                        Text("匹配到 \(results.count) 个业务入口")
                            .font(AppTypography.caption)
                            .foregroundStyle(AppColor.titanium)
                            .padding(.horizontal, AppSpacing.pageHorizontal)

                        ScrollView {
                            LazyVStack(spacing: AppSpacing.sm) {
                                ForEach(results) { destination in
                                    BusinessSearchResultRow(destination: destination) {
                                        onSelect(destination)
                                    }
                                }
                            }
                            .padding(.horizontal, AppSpacing.pageHorizontal)
                            .padding(.bottom, AppSpacing.xxl)
                        }
                        .scrollIndicators(.hidden)
                        .scrollDismissesKeyboard(.interactively)
                    }
                }
                .padding(.top, AppSpacing.md)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.hidden)
        .task {
            try? await Task.sleep(for: .milliseconds(300))
            isSearchFocused = true
        }
    }

    private var searchHeader: some View {
        HStack(spacing: AppSpacing.sm) {
            QsSearchField("业务搜索", text: $query, focus: $isSearchFocused)

            Button("取消") {
                dismiss()
            }
            .font(AppTypography.secondary.weight(.medium))
            .foregroundStyle(AppColor.brand)
            .frame(minWidth: AppControlSize.minimumTouchTarget, minHeight: AppControlSize.minimumTouchTarget)
            .accessibilityLabel("取消搜索")
        }
        .padding(.horizontal, AppSpacing.pageHorizontal)
    }
}

/// 搜索结果行：图标槽 + 业务名称 + 「工作台 · 分组 · 说明副标题」单行上下文，右侧箭头。
///
/// 上下文行用于区分同名入口（如运营与采运都有「看机预约」），并保持与目录一致的
/// 白色入口卡视觉；整行可点击进入对应业务空页面。
private struct BusinessSearchResultRow: View {
    let destination: BusinessDestination
    let onSelect: () -> Void

    var body: some View {
        Button(action: onSelect) {
            HStack(spacing: AppSpacing.md) {
                ZStack {
                    RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
                        .fill(AppColor.tile)

                    Image(systemName: destination.symbol)
                        .font(.system(size: 18, weight: .medium))
                        .foregroundStyle(AppColor.brand)
                }
                .frame(width: 44, height: 44)
                .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: AppSpacing.xs) {
                    Text(destination.title)
                        .font(AppTypography.accountName)
                        .foregroundStyle(AppColor.ink)
                        .multilineTextAlignment(.leading)
                        .lineLimit(1)

                    Text(contextLine)
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium2Text)
                        .multilineTextAlignment(.leading)
                        .lineLimit(1)
                }

                Spacer(minLength: 0)

                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(AppColor.titanium2)
                    .accessibilityHidden(true)
            }
            .padding(AppSpacing.md)
            .frame(maxWidth: .infinity, minHeight: 68, alignment: .leading)
            .modifier(QsContentCardModifier(cornerRadius: AppRadius.innerTileLarge))
            .contentShape(RoundedRectangle(cornerRadius: AppRadius.innerTileLarge, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(destination.title)，\(contextLine)")
    }

    /// 结果上下文：工作台短名、分组名与说明副标题（如「运营 · 销售订单 · 待跟进订单」）。
    private var contextLine: String {
        let workbenchTitle = BusinessCatalog.workbench(withID: destination.workbenchID)?.title
        let groupTitle = destination.groupID.flatMap(BusinessCatalog.group(withID:))?.title
        return [workbenchTitle, groupTitle, destination.subtitle]
            .compactMap { $0 }
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
    }
}
