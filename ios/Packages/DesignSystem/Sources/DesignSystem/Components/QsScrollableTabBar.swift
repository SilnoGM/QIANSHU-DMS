import SwiftUI

/// 兼容选项类型别名，等同于 `QsSegmentedTabOption`。
public typealias QsScrollableTabOption<Value: Hashable> = QsSegmentedTabOption<Value>

/// 旧横向滚动 Tabs 入口；已统一到 `QsSegmentedTabs(layout: .scrollable)`，本类型仅作薄封装兼容。
@available(*, deprecated, message: "请使用 QsSegmentedTabs(options:selection:layout:.scrollable)")
public struct QsScrollableTabBar<Value: Hashable>: View {
    private let options: [QsScrollableTabOption<Value>]
    @Binding private var selection: Value

    public init(
        options: [QsScrollableTabOption<Value>],
        selection: Binding<Value>
    ) {
        self.options = options
        self._selection = selection
    }

    public var body: some View {
        QsSegmentedTabs(
            options: options,
            selection: $selection,
            layout: .scrollable
        )
    }
}
