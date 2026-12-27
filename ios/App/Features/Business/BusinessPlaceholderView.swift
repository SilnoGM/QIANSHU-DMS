import DesignSystem
import SwiftUI

/// 业务入口通用空页面：首批仅展示入口名称、所属工作台/分组路径与待接入说明。
///
/// 玻璃返回圆与边缘右滑返回沿用压栈页规范；不放置任何假操作按钮或模拟数据。
/// 后续替换为真实业务页时，直接从业务目录的导航目标映射到对应页面即可。
struct BusinessPlaceholderView: View {
    let destinationID: BusinessDestinationID
    @Environment(\.dismiss) private var dismiss

    private var destination: BusinessDestination? {
        BusinessCatalog.destination(withID: destinationID)
    }

    var body: some View {
        ZStack {
            AirBackground()

            GeometryReader { geometry in
                ScrollView {
                    QsEmptyState(
                        title: destination?.title ?? "业务页面",
                        message: message,
                        systemImage: destination?.symbol ?? "square.grid.2x2"
                    )
                    .frame(maxWidth: .infinity, minHeight: geometry.size.height)
                }
                .scrollIndicators(.hidden)
                .scrollEdgeEffectStyle(.soft, for: .top)
            }
        }
        .safeAreaBar(edge: .top, spacing: 0) {
            GlassBackBar(backLabel: "返回") {
                dismiss()
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .navigationBarBackButtonHidden(true)
        .qsEnablesInteractivePopGesture()
    }

    /// 空页面说明：第一行显示工作台与分组路径，第二行说明页面将在后续版本接入。
    private var message: String {
        guard let destination else {
            return "未找到对应业务入口"
        }
        let workbenchTitle = BusinessCatalog.workbench(withID: destination.workbenchID)?.fullTitle
        let groupTitle = destination.groupID.flatMap(BusinessCatalog.group(withID:))?.title
        let path = [workbenchTitle, groupTitle]
            .compactMap { $0 }
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
        return path.isEmpty
            ? "该业务页面将在后续版本接入"
            : "\(path)\n该业务页面将在后续版本接入"
    }
}
