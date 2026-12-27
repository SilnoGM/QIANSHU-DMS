import SwiftUI

/// 兼容选项类型别名，等同于 `QsSegmentedTabOption`。
public typealias QsSegmentedOption<Value: Hashable> = QsSegmentedTabOption<Value>

/// 旧等分分段胶囊入口；已统一到 `QsSegmentedTabs(layout: .equalWidth)`，本类型仅作薄封装兼容。
@available(*, deprecated, message: "请使用 QsSegmentedTabs(options:selection:layout:.equalWidth)")
public struct QsSegmentedCapsule<Value: Hashable>: View {
    private let options: [QsSegmentedOption<Value>]
    @Binding private var selection: Value
    private let isDisabled: Bool

    public init(
        options: [QsSegmentedOption<Value>],
        selection: Binding<Value>,
        isDisabled: Bool = false
    ) {
        self.options = options
        self._selection = selection
        self.isDisabled = isDisabled
    }

    public var body: some View {
        QsSegmentedTabs(
            options: options,
            selection: $selection,
            layout: .equalWidth,
            isDisabled: isDisabled
        )
    }
}
