import Foundation
import Networking

/// 海运柜次明细修改类型（含取消代收的界面快捷类型）。
public enum OceanContainerChangeKind: String, Sendable, Equatable, CaseIterable {
    /// 修改收件人信息。
    case recipient = "RECIPIENT"
    /// 修改代收款。
    case cod = "COD"
    /// 取消代收（提交为 COD 金额 0.00）。
    case cancelCOD = "CANCEL_COD"

    /// 抽屉标题（与 Web 一致）。
    public var title: String {
        switch self {
        case .recipient: "修改收件人信息"
        case .cod: "修改代收款"
        case .cancelCOD: "取消代收"
        }
    }

    /// 步骤标题（取消代收少一步编辑）。
    public var stepTitles: [String] {
        switch self {
        case .cancelCOD: ["确认取消", "发送确认", "完成"]
        case .recipient, .cod: ["修改", "核对复制", "发送确认", "完成"]
        }
    }

    /// 是否取消代收流程。
    public var isCancellation: Bool {
        self == .cancelCOD
    }
}

/// 修改表单草稿（与 Web `OceanChangeDraft` 一致）。
public struct OceanContainerChangeDraft: Equatable, Sendable {
    /// 收件人姓名输入。
    public var recipientName: String
    /// 收件人电话输入。
    public var recipientPhone: String
    /// 收件地址输入。
    public var recipientAddress: String
    /// 备注输入。
    public var remark: String
    /// 代收金额输入（空为 nil，表示取消代收）。
    public var codAmountTwd: String?

    /// 从最新明细初始化草稿。
    public init(line: OceanContainerLine) {
        self.recipientName = line.recipientName ?? ""
        self.recipientPhone = line.recipientPhone ?? ""
        self.recipientAddress = line.recipientAddress ?? ""
        self.remark = line.remark ?? ""
        self.codAmountTwd = line.codAmountTwd
    }

    public init(
        recipientName: String = "",
        recipientPhone: String = "",
        recipientAddress: String = "",
        remark: String = "",
        codAmountTwd: String? = nil
    ) {
        self.recipientName = recipientName
        self.recipientPhone = recipientPhone
        self.recipientAddress = recipientAddress
        self.remark = remark
        self.codAmountTwd = codAmountTwd
    }
}

/// 经校验并归一化的修改意图（发送/核对/复制共用快照）。
public enum OceanContainerChangeIntent: Equatable, Sendable {
    /// 收件人信息修改（各字段已去空白、空串转 nil、换行归一为 LF）。
    case recipient(recipientName: String?, recipientPhone: String?, recipientAddress: String?, remark: String?)
    /// 代收款修改（nil 表示清空/取消代收，`"0.00"` 表示零元）。
    case cod(codAmountTwd: String?)

    /// 对应网络契约的 kind 值。
    public var networkKind: OceanContainerChangeKindValue {
        switch self {
        case .recipient: .recipient
        case .cod: .cod
        }
    }
}

/// 收件人信息字段（与 Web `RECIPIENT_FIELDS` 顺序一致）。
public enum OceanContainerChangeField: String, Sendable, Equatable, CaseIterable {
    case recipientName
    case recipientPhone
    case recipientAddress
    case remark

    /// 字段标签。
    public var title: String {
        switch self {
        case .recipientName: "客户姓名"
        case .recipientPhone: "客户电话"
        case .recipientAddress: "收件地址"
        case .remark: "备注"
        }
    }

    /// 最大 Unicode 码点数。
    public var limit: Int {
        switch self {
        case .recipientName, .recipientPhone: 128
        case .recipientAddress, .remark: 2000
        }
    }
}

/// 差异行键。
public enum OceanContainerChangeDiffKey: String, Sendable, Equatable {
    case recipientName
    case recipientPhone
    case recipientAddress
    case remark
    case codAmountTwd

    /// 差异行标签。
    public var title: String {
        switch self {
        case .recipientName: "客户姓名"
        case .recipientPhone: "客户电话"
        case .recipientAddress: "收件地址"
        case .remark: "备注"
        case .codAmountTwd: "代收货款（TWD）"
        }
    }
}

/// 修改前/后差异行。
public struct OceanContainerChangeDiffRow: Equatable, Sendable, Identifiable {
    /// 字段键。
    public let key: OceanContainerChangeDiffKey
    /// 字段标签。
    public let title: String
    /// 修改前原始归一化值（nil 表示空）。
    public let before: String?
    /// 修改后归一化值（nil 表示清空）。
    public let after: String?

    /// 构造差异行（供核对/成功摘要与测试复用）。
    public init(
        key: OceanContainerChangeDiffKey,
        title: String,
        before: String?,
        after: String?
    ) {
        self.key = key
        self.title = title
        self.before = before
        self.after = after
    }

    public var id: String { key.rawValue }
}

/// 修改流程错误（文案与 Web `operationsOcean.change` 一致）。
public enum OceanContainerChangeError: Error, Equatable, Sendable {
    case invalidAmount
    case invalidText
    case textTooLong
    case unchanged
    case alreadyNoCod
    case copyFailed
    case loadFailed
    case saveFailed
    case conflict
    case unknownResult
    case undoFailed
    case undoConflict
    case undoUnknown

    /// 可直接展示的文案。
    public var message: String {
        switch self {
        case .invalidAmount: "请输入非负金额，最多保留两位小数。"
        case .invalidText: "收件人信息含有无效控制字符，请移除后重试。"
        case .textTooLong: "收件人信息超出长度限制，请缩短后重试。"
        case .unchanged: "尚未修改任何信息。"
        case .alreadyNoCod: "当前代收金额已为 0，无需重复取消。"
        case .copyFailed: "复制失败，请重试或检查剪贴板权限。"
        case .loadFailed: "无法读取最新明细，请重试或确认该明细仍归属于本人。"
        case .saveFailed: "修改保存失败，请重试。"
        case .conflict: "明细已发生变化，请重新读取最新信息后核对并发送修改。"
        case .unknownResult: "暂时无法确认更改是否成功，请再次点击“已发送，确认更改”核对结果。系统会重试同一次更改，确认结果前请保持此窗口。"
        case .undoFailed: "撤销失败，请重试，或关闭后重新查看最新明细。"
        case .undoConflict: "明细已被再次修改或本次更改已撤销，无法直接恢复，以免覆盖其他修改。请关闭后查看最新信息。"
        case .undoUnknown: "暂时无法确认撤销是否成功，请再次点击“撤销更改”核对结果。确认结果前请保持此窗口。"
        }
    }
}

/// 修改/撤销成功结果。
public struct OceanContainerChangeResult: Equatable, Sendable {
    /// 服务端返回的最新个人明细。
    public let line: OceanContainerLine
    /// 本次变更或冲正的审计记录 ID。
    public let changeID: String

    public init(line: OceanContainerLine, changeID: String) {
        self.line = line
        self.changeID = changeID
    }
}

/// 海运柜次明细修改纯逻辑：草稿校验归一化、差异计算与顺联航群通知复制文案。
public enum OceanContainerChangeLogic {
    /// 复制成功提示。
    public static let copiedMessage = "修改内容已复制，请发送到顺联航群"
    /// 撤销成功提示。
    public static let undoneMessage = "已撤销更改"
    /// 保存成功标题。
    public static let savedMessage = "更改成功"
    /// 取消代收成功标题。
    public static let cancelSavedMessage = "代收已取消"
    /// 保存成功摘要。
    public static let savedSummaryMessage = "以下资料已更新。"
    /// 发送确认标题。
    public static let confirmSentTitle = "确定已发送到顺联航群了吗？"
    /// 发送确认提示。
    public static let confirmSentHint = "确认已发送以下修改后，再更新系统资料。"
    /// 核对复制提示。
    public static let sendHint = "核对无误后，点击复制修改并发送到顺联航群。"
    /// 编辑步骤提示。
    public static let editHint = "请核对当前资料后修改；确认修改前，系统将保留原有信息。"
    /// 自动关闭提示（秒数占位由调用方拼接）。
    public static let successHintPrefix = "窗口将在 "
    public static let successHintSuffix = " 秒后关闭，关闭前可撤销本次更改。"
    /// 自动关闭暂停提示。
    public static let undoPausedHint = "自动关闭已暂停，请根据下方提示处理撤销结果。"
    /// 清空值展示。
    public static let clearedText = "—（清空）"
    /// 无代收展示。
    public static let noCodText = "无代收"
    /// 取消代收后金额展示。
    public static let cancelledAmountText = "0（无代收）"
    /// 取消代收确认文案。
    public static let cancelQuestion = "确定要取消代收吗？"
    public static let cancelHint = "取消代收会将原代收金额改为 0（无代收）。复制通知并发送到顺联航群，确认已发送后生效。"
    public static let cancelConfirmCopyButton = "确定取消并复制取消代收信息"
    /// 代收金额上限（28 位整数 + 2 位小数）。
    public static let codMaxIntegerDigits = 28

    /// 从明细构造草稿。
    public static func draft(from line: OceanContainerLine) -> OceanContainerChangeDraft {
        OceanContainerChangeDraft(line: line)
    }

    /// 校验并归一化修改草稿。
    public static func normalize(
        kind: OceanContainerChangeKind,
        draft: OceanContainerChangeDraft
    ) -> Result<OceanContainerChangeIntent, OceanContainerChangeError> {
        if kind == .cancelCOD {
            return .success(.cod(codAmountTwd: "0.00"))
        }
        if kind == .cod {
            switch normalizeCodAmount(draft.codAmountTwd) {
            case .success(let value):
                return .success(.cod(codAmountTwd: value))
            case .failure(let error):
                return .failure(error)
            }
        }
        let values: [(OceanContainerChangeField, String)] = [
            (.recipientName, draft.recipientName),
            (.recipientPhone, draft.recipientPhone),
            (.recipientAddress, draft.recipientAddress),
            (.remark, draft.remark),
        ]
        for (_, value) in values where hasInvalidControlCharacters(value) {
            return .failure(.invalidText)
        }
        var normalized: [OceanContainerChangeField: String?] = [:]
        for (field, value) in values {
            let trimmed = normalizeRecipientText(value)
            if let trimmed, trimmed.unicodeScalars.count > field.limit {
                return .failure(.textTooLong)
            }
            normalized[field] = trimmed
        }
        return .success(.recipient(
            recipientName: normalized[.recipientName] ?? nil,
            recipientPhone: normalized[.recipientPhone] ?? nil,
            recipientAddress: normalized[.recipientAddress] ?? nil,
            remark: normalized[.remark] ?? nil
        ))
    }

    /// 计算修改前后差异行；无变化返回空数组。
    public static func diff(
        line: OceanContainerLine,
        intent: OceanContainerChangeIntent
    ) -> [OceanContainerChangeDiffRow] {
        switch intent {
        case .cod(let amount):
            let originalDraft = draft(from: line)
            let original: String?
            if case .success(.cod(let value)) = normalize(kind: .cod, draft: originalDraft) {
                original = value
            }
            else {
                original = line.codAmountTwd
            }
            guard original != amount else { return [] }
            return [
                OceanContainerChangeDiffRow(
                    key: .codAmountTwd,
                    title: OceanContainerChangeDiffKey.codAmountTwd.title,
                    before: original,
                    after: amount
                ),
            ]
        case .recipient(let name, let phone, let address, let remark):
            let pairs: [(OceanContainerChangeField, String?, String?)] = [
                (.recipientName, line.recipientName, name),
                (.recipientPhone, line.recipientPhone, phone),
                (.recipientAddress, line.recipientAddress, address),
                (.remark, line.remark, remark),
            ]
            return pairs.compactMap { field, originalValue, nextValue in
                let before = normalizeRecipientText(originalValue)
                guard before != nextValue else { return nil }
                return OceanContainerChangeDiffRow(
                    key: diffKey(for: field),
                    title: field.title,
                    before: before,
                    after: nextValue
                )
            }
        }
    }

    /// 当前草稿中尚未归一化的有效差异字段（用于编辑态「已修改」标记，按 Web 行为使用归一化后比较）。
    public static func changedFields(
        line: OceanContainerLine,
        draft: OceanContainerChangeDraft
    ) -> Set<OceanContainerChangeField> {
        var result: Set<OceanContainerChangeField> = []
        let values = [
            OceanContainerChangeField.recipientName: draft.recipientName,
            OceanContainerChangeField.recipientPhone: draft.recipientPhone,
            OceanContainerChangeField.recipientAddress: draft.recipientAddress,
            OceanContainerChangeField.remark: draft.remark,
        ]
        let originals = [
            OceanContainerChangeField.recipientName: line.recipientName,
            OceanContainerChangeField.recipientPhone: line.recipientPhone,
            OceanContainerChangeField.recipientAddress: line.recipientAddress,
            OceanContainerChangeField.remark: line.remark,
        ]
        for field in OceanContainerChangeField.allCases {
            if normalizeRecipientText(originals[field] ?? nil) != normalizeRecipientText(values[field]) {
                result.insert(field)
            }
        }
        return result
    }

    /// 构建发送到顺联航群的修改通知文案（复制到剪贴板）。
    public static func copyText(
        containerName: String,
        line: OceanContainerLine,
        intent: OceanContainerChangeIntent,
        kind: OceanContainerChangeKind
    ) -> String {
        let title: String
        switch kind {
        case .cancelCOD:
            title = "代收款取消"
        case .recipient, .cod:
            switch intent {
            case .recipient: title = "收件人信息修改"
            case .cod: title = "代收款修改"
            }
        }
        let mark = OceanContainerLogic.nonEmpty(line.oceanShippingMarkText) ?? "—"
        let heading = ["‼️【\(title)】", "柜次：\(containerName)", "唛头：\(mark)"]
        switch intent {
        case .cod(let nextAmount):
            let originalDraft = draft(from: line)
            let beforeAmount: String?
            if case .success(.cod(let value)) = normalize(kind: .cod, draft: originalDraft) {
                beforeAmount = value
            }
            else {
                beforeAmount = line.codAmountTwd
            }
            if kind == .cancelCOD {
                return (heading + ["", "原代收：\(formatCodCopyAmount(beforeAmount, emptyText: noCodText))，取消代收"]).joined(separator: "\n")
            }
            return (heading + [
                "",
                "原代收：\(formatCodCopyAmount(beforeAmount, emptyText: noCodText))",
                "新代收改为：\(formatCodCopyAmount(nextAmount, emptyText: "取消代收"))",
            ]).joined(separator: "\n")
        case .recipient(let name, let phone, let address, let remark):
            let nextIntent = OceanContainerChangeIntent.recipient(
                recipientName: name,
                recipientPhone: phone,
                recipientAddress: address,
                remark: remark
            )
            let changes = diff(line: line, intent: nextIntent).map { row -> String in
                let rawAfter = row.after
                let displayValue: String
                if row.key == .recipientAddress {
                    displayValue = OceanContainerCopyLogic.stripAddressCountryPrefix(rawAfter)
                }
                else {
                    displayValue = rawAfter ?? ""
                }
                return "\(row.title)改为：\(displayValue.isEmpty ? "清空" : displayValue)"
            }
            return (heading + [""] + changes).joined(separator: "\n")
        }
    }

    /// 收件人文本归一化：换行统一为 LF、去首尾空白、空串转 nil。
    public static func normalizeRecipientText(_ value: String?) -> String? {
        guard let value else { return nil }
        let normalized = value
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        return OceanContainerLogic.nonEmpty(normalized)
    }

    /// 非负代收金额校验与规范化：空为 nil，最多两位小数且最多 28 位整数；返回固定两位小数。
    public static func normalizeCodAmount(
        _ raw: String?
    ) -> Result<String?, OceanContainerChangeError> {
        guard let raw else { return .success(nil) }
        if raw.isEmpty { return .success(nil) }
        let pattern = #"^(?:0|[1-9]\d{0,27})(?:\.\d{1,2})?$"#
        guard raw.range(of: pattern, options: .regularExpression) != nil else {
            return .failure(.invalidAmount)
        }
        let segments = raw.split(separator: ".", omittingEmptySubsequences: false)
        let integer = String(segments[0])
        let fraction = segments.count == 2 ? String(segments[1]) : ""
        let padded = fraction.padding(toLength: 2, withPad: "0", startingAt: 0)
        return .success("\(integer).\(padded)")
    }

    private static func hasInvalidControlCharacters(_ value: String) -> Bool {
        for scalar in value.unicodeScalars {
            if scalar == "\n" || scalar == "\r" || scalar == "\t" {
                continue
            }
            if scalar.properties.generalCategory == .control
                || scalar.properties.generalCategory == .surrogate
            {
                return true
            }
        }
        return false
    }

    private static func diffKey(for field: OceanContainerChangeField) -> OceanContainerChangeDiffKey {
        switch field {
        case .recipientName: .recipientName
        case .recipientPhone: .recipientPhone
        case .recipientAddress: .recipientAddress
        case .remark: .remark
        }
    }

    private static func formatCodCopyAmount(_ value: String?, emptyText: String) -> String {
        guard let value else { return emptyText }
        if let range = value.range(of: #"\.0+$"#, options: .regularExpression) {
            return "NT$ \(value[..<range.lowerBound])"
        }
        return "NT$ \(value)"
    }
}
