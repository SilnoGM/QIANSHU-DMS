import Foundation
import Observation
import ShipmentStorage

/// 寄仓详情视图页签。
enum GoodsStorageDetailTab: String, CaseIterable, Identifiable {
    case basic
    case container

    var id: String { rawValue }

    /// 页签标题。
    var title: String {
        switch self {
        case .basic: "基础信息"
        case .container: "装柜信息"
        }
    }
}

/// 寄仓详情抽屉模型：每次打开重新读取详情，支持失败重试与基础信息/装柜信息切换。
@MainActor
@Observable
final class GoodsStorageDetailModel {
    let record: ShipmentStorageRecord
    let service: (any ShipmentStorageServing)?
    private let onUnauthorized: @MainActor () -> Void

    private(set) var detail: ShipmentStorageDetail?
    private(set) var selectedTab: GoodsStorageDetailTab = .basic
    private(set) var isLoading = false
    private(set) var errorMessage: String?

    private var generation = 0

    init(
        record: ShipmentStorageRecord,
        service: (any ShipmentStorageServing)?,
        onUnauthorized: @escaping @MainActor () -> Void
    ) {
        self.record = record
        self.service = service
        self.onUnauthorized = onUnauthorized
    }

    /// 当前展示的记录：详情加载完成后使用最新详情中的记录。
    var displayRecord: ShipmentStorageRecord {
        detail?.record ?? record
    }

    /// 装柜信息分组（按装柜唛头）。
    var containerGroups: [ShipmentStorageContainerGroup] {
        ShipmentStorageLogic.groupContainerItems(detail?.containerLoadingItems ?? [])
    }

    /// 装柜信息页签标题（含分组数量）。
    var containerTabTitle: String {
        "装柜信息 \(containerGroups.count)"
    }

    /// 重新读取详情；每次调用清空旧详情并展示加载态。
    func load() async {
        generation += 1
        let current = generation
        detail = nil
        errorMessage = nil
        isLoading = true
        guard let service else {
            isLoading = false
            errorMessage = ShipmentStorageError.notConfigured.userMessage
            return
        }
        do {
            let loaded = try await service.detail(id: record.id)
            guard current == generation else { return }
            detail = loaded
            isLoading = false
        }
        catch is CancellationError {
            guard current == generation else { return }
            isLoading = false
        }
        catch {
            guard current == generation else { return }
            isLoading = false
            if let storageError = error as? ShipmentStorageError, storageError.isUnauthorized {
                onUnauthorized()
                return
            }
            errorMessage = Self.failureMessage(error)
        }
    }

    /// 切换详情页签。
    func selectTab(_ tab: GoodsStorageDetailTab) {
        selectedTab = tab
    }

    private static func failureMessage(_ error: Error) -> String {
        if let storageError = error as? ShipmentStorageError,
           let apiError = storageError.apiError
        {
            let message = apiError.message.trimmingCharacters(in: .whitespacesAndNewlines)
            if !message.isEmpty {
                return message
            }
        }
        return "寄仓详情加载失败"
    }
}
