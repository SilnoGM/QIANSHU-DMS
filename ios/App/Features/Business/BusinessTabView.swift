import Auth
import DesignSystem
import SwiftUI

/// 业务 Tab 根视图：持有独立 NavigationStack，根页面为业务目录（常用业务 + 工作台 Tabs + 分组宫格）。
///
/// 目录入口首批统一进入空页面；压栈后隐藏底部主导航，返回根页面恢复当前工作台与滚动位置。
/// 进入任意入口时通过 `BusinessTabModel.open` 统一记录打开次数并刷新常用区。
struct BusinessTabView: View {
    let context: AuthContext
    @Binding var isBottomBarHidden: Bool
    @State private var model: BusinessTabModel
    @State private var path: [BusinessDestinationID] = []

    init(context: AuthContext, isBottomBarHidden: Binding<Bool>) {
        self.context = context
        self._isBottomBarHidden = isBottomBarHidden
        _model = State(initialValue: BusinessTabModel(context: context))
    }

    var body: some View {
        NavigationStack(path: $path) {
            ZStack {
                AirBackground()

                BusinessHomeView(model: model) { destination in
                    open(destination)
                }
            }
            .safeAreaBar(edge: .top, spacing: 0) {
                GlassPageHeader(title: "业务")
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: BusinessDestinationID.self) { id in
                BusinessPlaceholderView(destinationID: id)
            }
        }
        .onChange(of: path.isEmpty) { _, isEmpty in
            isBottomBarHidden = !isEmpty
        }
        .onAppear {
            isBottomBarHidden = !path.isEmpty
        }
    }

    /// 进入业务入口：先计数并切换所属工作台，再压栈到对应页面。
    private func open(_ destination: BusinessDestination) {
        model.open(destination)
        path.append(destination.id)
    }
}
