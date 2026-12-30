import Foundation

/// 运费预估输入（全部来自装柜明细只读字段）。
public struct OceanFreightEstimateInput: Equatable, Sendable {
    /// 整行毛重（kg）。
    public let grossWeightKg: String?
    /// 长度（cm）。
    public let lengthCm: String?
    /// 宽度（cm）。
    public let widthCm: String?
    /// 高度（cm）。
    public let heightCm: String?
    /// 包装件数。
    public let packageCount: Int
    /// 代收货款（TWD）。
    public let codAmountTwd: String?

    public init(
        grossWeightKg: String?,
        lengthCm: String?,
        widthCm: String?,
        heightCm: String?,
        packageCount: Int,
        codAmountTwd: String?
    ) {
        self.grossWeightKg = grossWeightKg
        self.lengthCm = lengthCm
        self.widthCm = widthCm
        self.heightCm = heightCm
        self.packageCount = packageCount
        self.codAmountTwd = codAmountTwd
    }
}

/// 运费取值依据（两者都有时固定取较大值）。
public enum OceanFreightBasis: String, Sendable, Equatable {
    /// 按材积与按重量均有值，取较大值。
    case both = "BOTH"
    /// 仅按材积。
    case volume = "VOLUME"
    /// 仅按重量。
    case weight = "WEIGHT"

    /// 计算过程展示标签（与 Web 一致）。
    public var title: String {
        switch self {
        case .both: "取较大值"
        case .volume: "仅按材积"
        case .weight: "仅按重量"
        }
    }
}

/// 运费预估结果：仅运营侧参考，不落库、不参与账单复算。
public struct OceanFreightEstimate: Equatable, Sendable {
    /// 计费材积（向上取整到 0.5 材，去尾零展示，如 `18`、`18.5`）。
    public let chargeableVolumeCai: String?
    /// 计费重量原文（有效两位小数的非负毛重）。
    public let weightKg: String?
    /// 按材积运费（CNY 两位小数）。
    public let byVolume: String?
    /// 按重量运费（CNY 两位小数）。
    public let byWeight: String?
    /// 运费（CNY 两位小数）。
    public let freight: String?
    /// 运费取值依据。
    public let basis: OceanFreightBasis?
    /// 重货附加费（CNY 两位小数）。
    public let surcharge: String?
    /// 代收手续费（CNY 两位小数）。
    public let codHandling: String?
    /// 预估运费合计（CNY 两位小数）；nil 表示无可用运费数据，不展示预估区。
    public let total: String?

    public init(
        chargeableVolumeCai: String?,
        weightKg: String?,
        byVolume: String?,
        byWeight: String?,
        freight: String?,
        basis: OceanFreightBasis?,
        surcharge: String?,
        codHandling: String?,
        total: String?
    ) {
        self.chargeableVolumeCai = chargeableVolumeCai
        self.weightKg = weightKg
        self.byVolume = byVolume
        self.byWeight = byWeight
        self.freight = freight
        self.basis = basis
        self.surcharge = surcharge
        self.codHandling = codHandling
        self.total = total
    }
}

/// 海运装柜明细运费预估纯逻辑（与 Web `freight-estimate.logic.ts` 及服务端 `ocean-freight-calculation` 口径一致）。
public enum OceanContainerFreightLogic {
    /// 体积费率（CNY/材）。
    public static let volumeRateCny = "30.00"
    /// 重量费率（CNY/kg）。
    public static let weightRateCny = "5.00"
    /// 体积除数（契约共享值）。
    public static let volumeDivisor = 28316
    /// 重货阈值（kg）。
    public static let heavyCargoThresholdKg: Decimal = 150
    /// 重货附加费（CNY）。
    public static let heavyCargoSurchargeCny = "100.00"
    /// 代收手续费（CNY）。
    public static let codHandlingFeeCny = "30.00"
    /// 底部口径说明（与 Web 一致）。
    public static let estimateNote = "不含台币杂费（偏远/派送/卸货等），实际以顺联航对账单为准。"

    /// 计算计费材积：`长×宽×高×箱数 ÷ 28316` 向上取整到 0.5 材；尺寸或箱数缺失/非法返回 nil。
    public static func calculateChargeableVolume(
        lengthCm: String?,
        widthCm: String?,
        heightCm: String?,
        packageCount: Int
    ) -> Decimal? {
        guard packageCount > 0,
              let length = parseNonNegativeInteger(lengthCm),
              let width = parseNonNegativeInteger(widthCm),
              let height = parseNonNegativeInteger(heightCm)
        else {
            return nil
        }
        let product = length * width * height * Decimal(packageCount)
        guard product > 0 else { return nil }
        // Web 公式：(2n*product + divisor - 1) / divisor 整除 = ceil(2*product/divisor)，再除以 2 得到 0.5 材步进。
        let numerator = product * 2 + Decimal(volumeDivisor - 1)
        let quotient = NSDecimalNumber(decimal: numerator)
            .dividing(by: NSDecimalNumber(value: volumeDivisor))
            .decimalValue
        var halfUnits = Decimal()
        var quotientInput = quotient
        NSDecimalRound(&halfUnits, &quotientInput, 0, .down)
        return halfUnits / 2
    }

    /// 构建计费材积公式文案（不含「→ 计费材积」部分，由展示层拼接）。
    ///
    /// 例：`100×50×50×2 ÷ 28316 = 17.66`；系统材积缺失时只返回前半段。
    public static func volumeFormula(
        input: OceanFreightEstimateInput,
        storedVolumeCai: String?
    ) -> String? {
        guard calculateChargeableVolume(
            lengthCm: input.lengthCm,
            widthCm: input.widthCm,
            heightCm: input.heightCm,
            packageCount: input.packageCount
        ) != nil,
              let length = OceanContainerLogic.nonEmpty(input.lengthCm),
              let width = OceanContainerLogic.nonEmpty(input.widthCm),
              let height = OceanContainerLogic.nonEmpty(input.heightCm)
        else {
            return nil
        }
        let base = "\(length)×\(width)×\(height)×\(input.packageCount) ÷ \(volumeDivisor)"
        if let stored = OceanContainerLogic.nonEmpty(storedVolumeCai) {
            return "\(base) = \(stored)"
        }
        return base
    }

    /// 计算运费预估；无任何可用计费依据时 `total` 为 nil。
    public static func calculate(_ input: OceanFreightEstimateInput) -> OceanFreightEstimate {
        let volume = calculateChargeableVolume(
            lengthCm: input.lengthCm,
            widthCm: input.widthCm,
            heightCm: input.heightCm,
            packageCount: input.packageCount
        )
        let weightText = parseWeight(input.grossWeightKg)
        let weight = weightText.flatMap { Decimal(string: $0, locale: Locale(identifier: "en_US_POSIX")) }

        let chargeableVolumeText = volume.map { compactString($0) }
        let byVolume = volume.map {
            OceanContainerLogic.fixedString($0 * Decimal(string: volumeRateCny)!, places: 2)
        }
        let byWeight = weight.map {
            OceanContainerLogic.fixedString($0 * Decimal(string: weightRateCny)!, places: 2)
        }

        var freight: String?
        var basis: OceanFreightBasis?
        if let byVolume, let byWeight {
            basis = .both
            let volumeValue = Decimal(string: byVolume)!
            let weightValue = Decimal(string: byWeight)!
            freight = volumeValue >= weightValue ? byVolume : byWeight
        }
        else if let byVolume {
            basis = .volume
            freight = byVolume
        }
        else if let byWeight {
            basis = .weight
            freight = byWeight
        }

        guard let freight else {
            return OceanFreightEstimate(
                chargeableVolumeCai: chargeableVolumeText,
                weightKg: weightText,
                byVolume: byVolume,
                byWeight: byWeight,
                freight: nil,
                basis: nil,
                surcharge: nil,
                codHandling: nil,
                total: nil
            )
        }

        let surcharge = weight != nil && weight! >= heavyCargoThresholdKg ? heavyCargoSurchargeCny : nil
        let codHandling = hasPositiveCod(input.codAmountTwd) ? codHandlingFeeCny : nil
        let totalValue = Decimal(string: freight)!
            + Decimal(string: surcharge ?? "0")!
            + Decimal(string: codHandling ?? "0")!
        return OceanFreightEstimate(
            chargeableVolumeCai: chargeableVolumeText,
            weightKg: weightText,
            byVolume: byVolume,
            byWeight: byWeight,
            freight: freight,
            basis: basis,
            surcharge: surcharge,
            codHandling: codHandling,
            total: OceanContainerLogic.fixedString(totalValue, places: 2)
        )
    }

    private static func parseNonNegativeInteger(_ raw: String?) -> Decimal? {
        guard let text = OceanContainerLogic.nonEmpty(raw),
              text.allSatisfy({ $0.isASCII && $0.isNumber }),
              !text.isEmpty
        else {
            return nil
        }
        return Decimal(string: text, locale: Locale(identifier: "en_US_POSIX"))
    }

    private static func parseWeight(_ raw: String?) -> String? {
        guard let text = OceanContainerLogic.nonEmpty(raw) else { return nil }
        let pattern = #"^\d+(?:\.\d{1,2})?$"#
        guard text.range(of: pattern, options: .regularExpression) != nil else {
            return nil
        }
        return text
    }

    private static func hasPositiveCod(_ raw: String?) -> Bool {
        guard let text = OceanContainerLogic.nonEmpty(raw),
              let value = Decimal(string: text, locale: Locale(identifier: "en_US_POSIX"))
        else {
            return false
        }
        return value > 0
    }

    private static func compactString(_ value: Decimal) -> String {
        var text = OceanContainerLogic.fixedString(value, places: 2)
        while text.contains("."), text.hasSuffix("0") {
            text.removeLast()
        }
        if text.hasSuffix(".") {
            text.removeLast()
        }
        return text
    }
}
