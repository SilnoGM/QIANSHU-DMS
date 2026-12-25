import Foundation
import Home
import Testing

@Suite("HomeFormatting")
struct HomeFormattingTests {
    /// 目标卡金额：万/亿缩写与边界舍入与 Web 口径一致。
    @Test
    func targetAmountFormattingMatchesWebRules() {
        #expect(HomeFormatting.formatTwdAmount(nil) == "—")
        #expect(HomeFormatting.formatTwdAmount(Decimal(3680)) == "NT$3,680")
        #expect(HomeFormatting.formatTwdAmount(Decimal(string: "3680.50")!) == "NT$3,680.5")
        #expect(HomeFormatting.formatTwdAmount(Decimal(10_000)) == "NT$1万")
        #expect(HomeFormatting.formatTwdAmount(Decimal(125_000)) == "NT$12.5万")
        #expect(HomeFormatting.formatTwdAmount(Decimal(100_000_000)) == "NT$1亿")
        #expect(HomeFormatting.formatTwdAmount(Decimal(123_456_789)) == "NT$1.235亿")
        // 9999.9999 万按 1 位小数舍入为 10000.0 万，提前切换亿，避免出现「NT$10000万」。
        #expect(HomeFormatting.formatTwdAmount(Decimal(99_999_999)) == "NT$1亿")
    }

    /// 排行榜金额：零值固定 NT$0，≥1 万保留 1 位小数并带空格「万」，小于 1 万整数千分位。
    @Test
    func leaderboardAmountFormattingMatchesWebRules() {
        #expect(HomeFormatting.formatLeaderboardAmount(nil) == "NT$0")
        #expect(HomeFormatting.formatLeaderboardAmount(Decimal(0)) == "NT$0")
        #expect(HomeFormatting.formatLeaderboardAmount(Decimal(5000)) == "NT$5,000")
        #expect(HomeFormatting.formatLeaderboardAmount(Decimal(10_000)) == "NT$1.0 万")
        #expect(HomeFormatting.formatLeaderboardAmount(Decimal(123_456)) == "NT$12.3 万")
        #expect(HomeFormatting.formatLeaderboardAmount(Decimal(1_234_567)) == "NT$123.5 万")
    }

    /// 日历金额：缩略万固定 2 位小数，亿至多 3 位；非缩略保留最多 2 位小数。
    @Test
    func calendarAmountFormattingMatchesWebRules() {
        #expect(HomeFormatting.formatCalendarAmount(nil, compact: true) == "—")
        #expect(HomeFormatting.formatCalendarAmount(Decimal(3680), compact: false) == "NT$3,680")
        #expect(HomeFormatting.formatCalendarAmount(Decimal(123_456), compact: false) == "NT$123,456")
        #expect(HomeFormatting.formatCalendarAmount(Decimal(123_456), compact: true) == "NT$12.35万")
        #expect(HomeFormatting.formatCalendarAmount(Decimal(99_999), compact: true) == "NT$10.00万")
        #expect(HomeFormatting.formatCalendarAmount(Decimal(100_000_000), compact: true) == "NT$1亿")
        #expect(HomeFormatting.formatCalendarAmount(Decimal(99_995_000), compact: true) == "NT$1亿")
    }

    /// 完整金额固定两位小数并带千分位，用于目标调整通知前后值对比。
    @Test
    func fullAmountFormattingUsesTwoFractionDigits() {
        #expect(HomeFormatting.formatTwdFull(nil) == "—")
        #expect(HomeFormatting.formatTwdFull(Decimal(1_200_000)) == "NT$1,200,000.00")
        #expect(HomeFormatting.formatTwdFull(Decimal(string: "3680.5")!) == "NT$3,680.50")
    }

    /// 百分比保留服务端原始小数位；空值显示占位符。
    @Test
    func percentFormattingPreservesServerText() {
        #expect(HomeFormatting.formatPercent(nil) == "—")
        #expect(HomeFormatting.formatPercent("68.4") == "68.4%")
        #expect(HomeFormatting.formatPercentValue("68.4") == "68.4")
        #expect(HomeFormatting.formatPercentValue(nil) == "—")
    }

    /// 涨跌幅：两位小数、方向箭头、四舍五入为 0 按持平处理、非法值返回 nil。
    @Test
    func comparisonPercentFormattingMatchesWebRules() {
        #expect(HomeFormatting.formatComparisonPercent(nil) == nil)
        #expect(HomeFormatting.formatComparisonPercent("abc") == nil)
        #expect(HomeFormatting.formatComparisonPercent("12.3") == ComparisonPercent(direction: .up, text: "↑12.30%"))
        #expect(HomeFormatting.formatComparisonPercent("-56.04") == ComparisonPercent(direction: .down, text: "↓56.04%"))
        #expect(HomeFormatting.formatComparisonPercent("0") == ComparisonPercent(direction: .flat, text: "→0.00%"))
        #expect(HomeFormatting.formatComparisonPercent("-0.004") == ComparisonPercent(direction: .flat, text: "→0.00%"))
        #expect(HomeFormatting.formatComparisonPercent("0.005") == ComparisonPercent(direction: .up, text: "↑0.01%"))
    }

    /// 进度条填充值限制在 0...100，真实百分比文字不受影响。
    @Test
    func progressClampLimitsToZeroThroughHundred() {
        #expect(HomeFormatting.clampProgressPercent(nil) == 0)
        #expect(HomeFormatting.clampProgressPercent("-5") == 0)
        #expect(HomeFormatting.clampProgressPercent("68.4") == 68.4)
        #expect(HomeFormatting.clampProgressPercent("150") == 100)
    }

    /// 客户名按 code point 截断为 3 个字符并追加省略号。
    @Test
    func customerNameTruncationUsesCodePoints() {
        #expect(HomeFormatting.truncateCustomerName("王小明") == "王小明")
        #expect(HomeFormatting.truncateCustomerName("王小明月") == "王小明...")
        #expect(HomeFormatting.truncateCustomerName("😀😀😀😀") == "😀😀😀...")
        #expect(HomeFormatting.truncateCustomerName("") == "")
    }

    /// 时间固定按业务时区 Asia/Shanghai 输出 HH:mm，不受设备时区影响。
    @Test
    func shanghaiTimeFormattingUsesBusinessTimezone() {
        #expect(HomeFormatting.formatShanghaiTime(makeDate("2026-12-03T06:05:00Z")) == "14:05")
        #expect(HomeFormatting.formatShanghaiTime(makeDate("2026-12-03T16:05:00Z")) == "00:05")
        #expect(HomeFormatting.formatShanghaiDateTime(makeDate("2026-12-03T06:05:00Z")) == "2026-12-03 14:05")
        #expect(HomeFormatting.formatOrderCount(2) == "2单")
    }
}
