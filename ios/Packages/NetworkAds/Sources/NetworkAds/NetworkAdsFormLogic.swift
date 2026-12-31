import Foundation

/// 广告充值表单校验与粘贴识别纯逻辑（逐条对齐 Web `recharge-form.ts`）。
public enum NetworkAdsFormLogic {
    public static let accountTextMaxLength = 128
    public static let remarkMaxLength = 500
    public static let pasteMaxLength = 2000
    public static let nameMaxLength = 128

    /// Web 必填字段顺序。
    public enum RequiredField: String, Sendable, Equatable, CaseIterable {
        case adAccountName
        case adAccountNo
        case rechargeAmount
        case paymentQr

        /// 字段中文名。
        public var title: String {
            switch self {
            case .adAccountName: "广告账户名称"
            case .adAccountNo: "广告账户编号"
            case .rechargeAmount: "充值金额"
            case .paymentQr: "收款二维码"
            }
        }
    }

    /// 粘贴识别结果状态（用于展示对应文案）。
    public enum PasteStatus: Sendable, Equatable {
        case idle
        case success
        case numberOnly
        case nameOnly
        case failed
    }

    /// 限制文本长度（Unicode 标量截断，避免超过服务端 128/500 限制）。
    public static func limitText(_ value: String, maxLength: Int) -> String {
        String(value.unicodeScalars.prefix(maxLength))
    }

    /// 规范化金额：正数、最多 28 位整数与两位小数，输出固定两位小数字符串。
    /// 非法返回 nil。
    public static func normalizePositiveAmount(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.range(of: "^(?:0|[1-9][0-9]{0,27})(?:\\.[0-9]{1,2})?$", options: .regularExpression) != nil else {
            return nil
        }
        let parts = trimmed.split(separator: ".", maxSplits: 1, omittingEmptySubsequences: false)
        let integer = String(parts[0])
        let fraction = parts.count > 1 ? String(parts[1]) : ""
        let paddedFraction = fraction.padding(toLength: 2, withPad: "0", startingAt: 0)
        guard integer != "0" || paddedFraction != "00" else { return nil }
        return "\(integer).\(paddedFraction)"
    }

    /// 仅校验视觉缺失字段；金额格式由 `normalizePositiveAmount` 另行校验。
    public static func missingFields(
        accountType: AdvertisingAccountType,
        adAccountName: String,
        adAccountNo: String,
        rechargeAmount: String,
        paymentQrMediaAssetID: String?
    ) -> [RequiredField] {
        var missing: [RequiredField] = []
        if adAccountName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            missing.append(.adAccountName)
        }
        if adAccountNo.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            missing.append(.adAccountNo)
        }
        if rechargeAmount.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            missing.append(.rechargeAmount)
        }
        if accountType == .personal && paymentQrMediaAssetID == nil {
            missing.append(.paymentQr)
        }
        return missing
    }


    /// 图片字节魔数识别（仅支持 JPEG/PNG/WebP），供上传前校验与 multipart MIME 使用。
    public static func detectImageMimeType(_ data: Data) -> String? {
        if data.count >= 3, data[data.startIndex] == 0xFF, data[data.startIndex + 1] == 0xD8, data[data.startIndex + 2] == 0xFF {
            return "image/jpeg"
        }
        if data.count >= 8, Array(data.prefix(8)) == [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A] {
            return "image/png"
        }
        if data.count >= 12 {
            let bytes = Array(data.prefix(12))
            if String(bytes: bytes[0..<4], encoding: .ascii) == "RIFF",
               String(bytes: bytes[8..<12], encoding: .ascii) == "WEBP"
            {
                return "image/webp"
            }
        }
        return nil
    }

    /// 按 MIME 生成上传文件名。
    public static func uploadFileName(for mimeType: String) -> String {
        switch mimeType {
        case "image/png": "advertising-recharge-qr.png"
        case "image/webp": "advertising-recharge-qr.webp"
        default: "advertising-recharge-qr.jpg"
        }
    }

    // MARK: - 粘贴识别

    private static let labelPattern = "(?:广告|廣告)\\s*(?:账户|帳戶|帐号|帳號|账号)\\s*(?:编号|編號)"
    private static let shortLabelPattern = "编号|編號"
    private static let headingPattern = "广告|廣告|账户|帳戶|帐号|帳號|编号|編號"
    private static let numberPattern = "^[0-9]{6,32}$"
    private static let nameOnlyPattern = "^[A-Za-z0-9][A-Za-z0-9_.-]{0,127}$"

    private static func normalizePasteLines(_ input: String) -> [String] {
        input.precomposedStringWithCompatibilityMapping
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map { line in
                String(line.unicodeScalars.filter { scalar in
                    !(0x200B...0x200D).contains(scalar.value) && scalar.value != 0xFEFF
                })
                .trimmingCharacters(in: .whitespacesAndNewlines)
            }
            .filter { !$0.isEmpty }
    }

    private static func digitsOf(_ line: String) -> String? {
        let digits = line.filter { $0 != " " && $0 != "-" && $0 != "\t" }
        return digits.range(of: numberPattern, options: .regularExpression) != nil ? digits : nil
    }

    private static func labeledNumber(_ line: String) -> String? {
        var labelRange = line.range(of: labelPattern, options: .regularExpression)
        if labelRange == nil {
            labelRange = line.range(of: shortLabelPattern, options: .regularExpression)
        }
        guard let labelRange else { return nil }
        let tail = String(line[labelRange.upperBound...])
        guard let digitsRange = tail.range(of: "[0-9][0-9\\s-]*", options: .regularExpression) else {
            return nil
        }
        return digitsOf(String(tail[digitsRange]))
    }

    /// 解析运营从广告后台/群聊复制的文本。
    ///
    /// 规则与 Web 一致：首行可作名称；编号优先取标签后 6–32 位数字，其次取纯数字行；
    /// 标签行、标题行、冒号结尾行不作为名称；仅单行编码时只识别名称。
    public static func parsePaste(_ input: String) -> AdvertisingRechargePasteResult {
        let lines = normalizePasteLines(input)
        guard !lines.isEmpty else {
            return AdvertisingRechargePasteResult(adAccountName: nil, adAccountNo: nil, conflictingNumbers: false)
        }

        var number: String?
        var numberLineIndex = -1
        for (index, line) in lines.enumerated() {
            if let candidate = labeledNumber(line) {
                number = candidate
                numberLineIndex = index
                break
            }
        }
        if number == nil {
            for (index, line) in lines.enumerated() {
                if let candidate = digitsOf(line) {
                    number = candidate
                    numberLineIndex = index
                    break
                }
            }
        }

        let nameLineIndex = lines.enumerated().first { index, line in
            index != numberLineIndex
                && line.range(of: headingPattern, options: .regularExpression) == nil
                && !line.hasSuffix(":")
        }?.offset
        let nameCandidate = nameLineIndex.map { lines[$0] }
        let name: String?
        if let nameCandidate {
            let allowed = number != nil
                || nameCandidate.range(of: nameOnlyPattern, options: .regularExpression) != nil
            name = allowed ? String(nameCandidate.prefix(nameMaxLength)) : nil
        }
        else {
            name = nil
        }
        let nameDigits = name.flatMap(digitsOf)
        return AdvertisingRechargePasteResult(
            adAccountName: name,
            adAccountNo: number,
            conflictingNumbers: nameDigits != nil && number != nil && nameDigits != number
        )
    }

    /// 根据识别结果给出状态与提示结构（提示文案由 UI 层生成）。
    public static func pasteStatus(for result: AdvertisingRechargePasteResult) -> PasteStatus {
        if result.adAccountName == nil && result.adAccountNo == nil { return .failed }
        if result.adAccountName == nil { return .numberOnly }
        if result.adAccountNo == nil { return .nameOnly }
        return .success
    }
}
