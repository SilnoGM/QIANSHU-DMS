#if DEBUG
import Auth
import DesignSystem
import SwiftUI

/// 业务 Tab 原型：按任务域分组的权限化模块目录，支持搜索与进入模块占位页。
struct TabPrototypeBusinessView: View {
    let context: AuthContext

    @State private var searchText = ""

    private var visibleGroups: [PrototypeModuleGroup] {
        PrototypeModuleGroup.visibleGroups(
            permissions: context.permissions,
            searchText: searchText
        )
    }

    private let columns = [
        GridItem(.flexible(), spacing: AppSpacing.md),
        GridItem(.flexible(), spacing: AppSpacing.md),
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                if visibleGroups.isEmpty {
                    emptyState
                }
                else {
                    LazyVStack(alignment: .leading, spacing: AppSpacing.xl) {
                        ForEach(visibleGroups) { group in
                            VStack(alignment: .leading, spacing: AppSpacing.md) {
                                Text(group.title)
                                    .font(AppTypography.sectionTitle)
                                    .foregroundStyle(AppColor.textPrimary)

                                LazyVGrid(columns: columns, spacing: AppSpacing.md) {
                                    ForEach(group.modules) { module in
                                        NavigationLink {
                                            PrototypeModulePlaceholderView(module: module)
                                        } label: {
                                            PrototypeModuleTile(module: module)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }
                        }
                    }
                    .padding(.horizontal, AppSpacing.pageHorizontal)
                    .padding(.top, AppSpacing.sm)
                    .padding(.bottom, AppSpacing.xxl)
                }
            }
            .background(AppColor.groupedBackground)
            .navigationTitle("业务")
            .navigationBarTitleDisplayMode(.large)
            .searchable(text: $searchText, prompt: "搜索功能")
        }
    }

    private var emptyState: some View {
        QsEmptyState(
            title: searchText.isEmpty ? "暂无可用功能" : "未找到相关功能",
            message: searchText.isEmpty
                ? "当前账号暂无可用业务功能，请联系管理员分配权限。"
                : "换个关键词试试，或回到首页从常用入口进入。",
            systemImage: "square.grid.2x2"
        )
        .padding(.top, AppSpacing.xxl)
    }
}

/// 业务目录模块块：图标 + 名称，最小高度 60pt，保证触控命中与双列布局稳定。
private struct PrototypeModuleTile: View {
    let module: PrototypeModule

    var body: some View {
        HStack(spacing: AppSpacing.md) {
            Image(systemName: module.systemImage)
                .font(.headline.weight(.semibold))
                .foregroundStyle(AppColor.brand)
                .frame(width: 36, height: 36)
                .background(
                    AppColor.brand.opacity(0.10),
                    in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                )
                .accessibilityHidden(true)

            Text(module.title)
                .font(AppTypography.body.weight(.medium))
                .foregroundStyle(AppColor.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .multilineTextAlignment(.leading)

            Spacer(minLength: 0)
        }
        .padding(.horizontal, AppSpacing.md)
        .padding(.vertical, AppSpacing.md)
        .frame(maxWidth: .infinity, minHeight: 60, alignment: .leading)
        .background(
            AppColor.groupedSurface,
            in: RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
                .strokeBorder(AppColor.separator.opacity(0.3), lineWidth: 0.5)
        }
        .contentShape(RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(module.title)
    }
}
#endif
