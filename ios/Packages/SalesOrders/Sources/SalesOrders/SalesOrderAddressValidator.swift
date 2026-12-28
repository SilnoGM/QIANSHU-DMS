import Foundation

/// 销售订单详细地址规范化与「重复填写已选地区」校验。
///
/// 规则与服务端 `sales-order-address.ts` 对齐：NFKC + 删除全部 Unicode 空白；
/// 台湾地区比较时折叠 12 个繁体地区字形；为地区名生成全称/去行政后缀简称变体，
/// 仅检查地址开头，且「省/市简称 + 不同行政后缀」不误判为重复（例如新竹县不拦截新竹市）。
public enum SalesOrderAddressValidator {
    private static let administrativeSuffixes = [
        "联邦直辖区", "聯邦直轄區",
        "特别行政区", "特別行政區",
        "自治区", "自治區",
        "自治州", "自治县", "自治縣",
        "行政区", "行政區",
        "地区", "地區",
        "省", "市", "县", "縣", "区", "區", "盟", "旗",
    ]

    private static let taiwanTraditionalFolds: [Character: Character] = [
        "國": "国", "臺": "台", "灣": "湾", "縣": "县",
        "連": "连", "門": "门", "蘭": "兰", "雲": "云",
        "義": "义", "東": "东", "蓮": "莲", "園": "园",
    ]

    /// 保存前规范化详细地址：NFKC 并移除全部 Unicode 空白（含中间空白）。
    public static func normalizedAddressDetail(_ raw: String) -> String {
        let nfkc = raw.precomposedStringWithCompatibilityMapping
        return String(nfkc.unicodeScalars.filter { !isUnicodeWhitespace($0) })
    }

    /// 判断详细地址是否以所选地区的完整/简称前缀开头（重复填写地区）。
    public static func containsSelectedRegion(
        addressDetail: String,
        region: SalesOrderRegionSelection
    ) -> Bool {
        let countryFull = normalizedRegionName(region.countryName)
        let taiwanFold = foldIfTaiwan(countryFull) == "中国台湾"
        let detail = foldForComparison(addressDetail, taiwanFold: taiwanFold)
        guard !detail.isEmpty else { return false }

        let countryVariants = variants(for: region.countryName, taiwanFold: taiwanFold)
        let provinceVariants = variants(for: region.provinceName, taiwanFold: taiwanFold)
        let cityVariants = variants(for: region.cityName, taiwanFold: taiwanFold)
        guard !cityVariants.isEmpty else { return false }

        // 候选前缀：国家+省+市、省+市、市；各层混用全称/简称，但记录城市简称被剥离的后缀。
        var candidates: [(prefix: String, strippedCitySuffix: String?)] = []
        for country in countryVariants {
            for province in provinceVariants {
                for city in cityVariants {
                    candidates.append((
                        country.value + province.value + city.value,
                        city.strippedSuffix
                    ))
                }
            }
        }
        for province in provinceVariants {
            for city in cityVariants {
                candidates.append((province.value + city.value, city.strippedSuffix))
            }
        }
        for city in cityVariants {
            candidates.append((city.value, city.strippedSuffix))
        }

        for candidate in candidates where !candidate.prefix.isEmpty {
            guard detail.hasPrefix(candidate.prefix) else { continue }
            if let strippedSuffix = candidate.strippedCitySuffix {
                let remainder = String(detail.dropFirst(candidate.prefix.count))
                if let remainderSuffix = leadingAdministrativeSuffix(in: remainder),
                   remainderSuffix != strippedSuffix {
                    // 地区简称后跟另一个行政后缀（如「新竹」+「市」）不是重复填写新竹县。
                    continue
                }
            }
            return true
        }
        return false
    }

    // MARK: - 文本变体

    private struct RegionNameVariant {
        let value: String
        let strippedSuffix: String?
    }

    private static func normalizedRegionName(_ raw: String) -> String {
        normalizedAddressDetail(raw.precomposedStringWithCompatibilityMapping)
    }

    private static func foldForComparison(_ raw: String, taiwanFold: Bool) -> String {
        let normalized = normalizedAddressDetail(raw)
        guard taiwanFold else { return normalized }
        return String(normalized.map { taiwanTraditionalFolds[$0] ?? $0 })
    }

    private static func foldIfTaiwan(_ normalized: String) -> String {
        String(normalized.map { taiwanTraditionalFolds[$0] ?? $0 })
    }

    private static func variants(
        for rawName: String,
        taiwanFold: Bool
    ) -> [RegionNameVariant] {
        let full = foldForComparison(rawName, taiwanFold: taiwanFold)
        guard !full.isEmpty else { return [] }
        var result = [RegionNameVariant(value: full, strippedSuffix: nil)]
        for suffix in administrativeSuffixes.sorted(by: { $0.count > $1.count }) where full.hasSuffix(suffix) {
            let shortened = String(full.dropLast(suffix.count))
            if !shortened.isEmpty {
                result.append(RegionNameVariant(value: shortened, strippedSuffix: suffix))
            }
            break
        }
        return result
    }

    private static func leadingAdministrativeSuffix(in text: String) -> String? {
        for suffix in administrativeSuffixes.sorted(by: { $0.count > $1.count }) where text.hasPrefix(suffix) {
            return suffix
        }
        return nil
    }

    private static func isUnicodeWhitespace(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.value {
        case 0x0009...0x000D, 0x0020, 0x0085, 0x00A0, 0x1680,
             0x2000...0x200A, 0x2028, 0x2029, 0x202F, 0x205F, 0x3000:
            true
        default:
            false
        }
    }
}
