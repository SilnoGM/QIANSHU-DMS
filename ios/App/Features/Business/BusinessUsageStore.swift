import Foundation
import Observation

/// 单个业务入口的使用记录：进入次数与最近打开时间。
struct BusinessUsageRecord: Codable, Equatable, Sendable {
    var count: Int
    var lastOpenedAt: Date
}

/// 按用户隔离的常用业务本地存储与排序。
///
/// 数据只保存在本机 `UserDefaults`（key 含用户 ID），不跨设备同步、不随退出登录清除；
/// 权限变化不会删除历史计数，展示时只从当前可见入口中筛选。存储损坏时回落为空记录，
/// 避免常用区阻塞业务页进入。`now` 由外部注入，便于对排序与时间先后进行单元测试。
@MainActor
@Observable
final class BusinessUsageStore {
    private let userID: String
    private let defaults: UserDefaults
    private let now: () -> Date
    private let storageKey: String
    private(set) var records: [BusinessDestinationID: BusinessUsageRecord]

    init(
        userID: String,
        defaults: UserDefaults = .standard,
        now: @escaping () -> Date = Date.init
    ) {
        self.userID = userID
        self.defaults = defaults
        self.now = now
        self.storageKey = "business.usage.v1.\(userID)"
        self.records = Self.load(defaults: defaults, key: storageKey)
    }

    /// 记录一次业务入口进入：次数 +1 并刷新最近打开时间。
    func recordOpen(_ id: BusinessDestinationID) {
        let timestamp = now()
        var record = records[id] ?? BusinessUsageRecord(count: 0, lastOpenedAt: timestamp)
        record.count += 1
        record.lastOpenedAt = timestamp
        records[id] = record
        persist()
    }

    /// 从当前可见入口中选取常用业务。
    ///
    /// 排序规则：有打开记录的入口优先，按打开次数降序、最近打开时间降序、目录展示顺序升序；
    /// 不足 `limit` 时用无记录的入口按 `defaultWeight` 降序与目录顺序补满（新用户默认推荐）。
    /// 最多返回 `limit` 个；权限收回或不在当前目录的入口即使有历史记录也不返回。
    func commonDestinations(
        from visibleDestinations: [BusinessDestination],
        limit: Int = BusinessCatalog.commonLimit
    ) -> [BusinessDestination] {
        guard limit > 0 else {
            return []
        }
        let orderIndex = Dictionary(
            uniqueKeysWithValues: visibleDestinations.enumerated().map { ($0.element.id, $0.offset) }
        )

        let opened = visibleDestinations
            .compactMap { destination -> (destination: BusinessDestination, record: BusinessUsageRecord, index: Int)? in
                guard let record = records[destination.id] else {
                    return nil
                }
                return (destination, record, orderIndex[destination.id] ?? .max)
            }
            .sorted { lhs, rhs in
                if lhs.record.count != rhs.record.count {
                    return lhs.record.count > rhs.record.count
                }
                if lhs.record.lastOpenedAt != rhs.record.lastOpenedAt {
                    return lhs.record.lastOpenedAt > rhs.record.lastOpenedAt
                }
                return lhs.index < rhs.index
            }
            .map(\.destination)

        let unopened = visibleDestinations
            .enumerated()
            .filter { records[$0.element.id] == nil }
            .sorted { lhs, rhs in
                if lhs.element.defaultWeight != rhs.element.defaultWeight {
                    return lhs.element.defaultWeight > rhs.element.defaultWeight
                }
                return lhs.offset < rhs.offset
            }
            .map(\.element)

        return Array((opened + unopened).prefix(limit))
    }

    private func persist() {
        let payload = Dictionary(uniqueKeysWithValues: records.map { ($0.key.rawValue, $0.value) })
        guard let data = try? JSONEncoder().encode(payload) else {
            return
        }
        defaults.set(data, forKey: storageKey)
    }

    private static func load(
        defaults: UserDefaults,
        key: String
    ) -> [BusinessDestinationID: BusinessUsageRecord] {
        guard let data = defaults.data(forKey: key),
              let decoded = try? JSONDecoder().decode([String: BusinessUsageRecord].self, from: data)
        else {
            return [:]
        }
        var result: [BusinessDestinationID: BusinessUsageRecord] = [:]
        for (rawID, record) in decoded where record.count > 0 {
            result[BusinessDestinationID(rawID)] = record
        }
        return result
    }
}
