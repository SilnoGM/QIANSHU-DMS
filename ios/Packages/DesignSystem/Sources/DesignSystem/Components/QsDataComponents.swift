import SwiftUI

/// 数据统计小 tile：caption + 等宽数值 + 可选单位，使用 12pt 同心内嵌块。
public struct QsStatTile: View {
    private let caption: String
    private let value: String
    private let unit: String?
    private let cornerRadius: CGFloat

    public init(
        _ caption: String,
        value: String,
        unit: String? = nil,
        cornerRadius: CGFloat = AppRadius.innerTile
    ) {
        self.caption = caption
        self.value = value
        self.unit = unit
        self.cornerRadius = cornerRadius
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            Text(caption)
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium)
                .lineLimit(1)
                .minimumScaleFactor(0.8)

            HStack(alignment: .firstTextBaseline, spacing: AppSpacing.xs) {
                Text(value)
                    .font(AppTypography.accountName)
                    .monospacedDigit()
                    .foregroundStyle(AppColor.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)

                if let unit, !unit.isEmpty {
                    Text(unit)
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium)
                        .lineLimit(1)
                }
            }
        }
        .padding(AppSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .qsInnerTile(cornerRadius: cornerRadius)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(unit.map { "\(caption) \(value) \($0)" } ?? "\(caption) \(value)")
    }
}

/// 数据 Hero 数字：56–64pt 半粗等宽数字，随 Dynamic Type 缩放并设 72pt 上限。
///
/// 用于看板/详情核心指标；默认档视觉为 60pt，与外部规范保持一致。
public struct QsHeroNumber: View {
    private let caption: String?
    private let value: String
    private let unit: String?
    @ScaledMetric(relativeTo: .largeTitle) private var numeralSize: CGFloat = 60

    public init(caption: String? = nil, value: String, unit: String? = nil) {
        self.caption = caption
        self.value = value
        self.unit = unit
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            if let caption, !caption.isEmpty {
                Text(caption)
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium)
            }

            HStack(alignment: .firstTextBaseline, spacing: AppSpacing.xs) {
                Text(value)
                    .font(.system(size: min(numeralSize, 72), weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(AppColor.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)

                if let unit, !unit.isEmpty {
                    Text(unit)
                        .font(AppTypography.secondary.weight(.medium))
                        .foregroundStyle(AppColor.titanium)
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityText)
    }

    private var accessibilityText: String {
        [caption, value, unit]
            .compactMap { $0 }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }
}

/// 极简趋势线：ink 曲线、ink→brand 面积渐变、品牌绿末点与光晕、3 条水平 hairline。
///
/// 仅用于小尺寸数据趋势，不绘制坐标轴与纵向网格；无数据或单点时不绘制曲线。
public struct QsSparkline: View {
    private let values: [Double]
    private let lineWidth: CGFloat

    public init(values: [Double], lineWidth: CGFloat = 1.6) {
        self.values = values
        self.lineWidth = lineWidth
    }

    public var body: some View {
        GeometryReader { proxy in
            let points = normalizedPoints(in: proxy.size)

            ZStack {
                ForEach(0..<3, id: \.self) { index in
                    let y = proxy.size.height * CGFloat(index) / 2
                    Path { path in
                        path.move(to: CGPoint(x: 0, y: y))
                        path.addLine(to: CGPoint(x: proxy.size.width, y: y))
                    }
                    .stroke(AppColor.hair, lineWidth: 0.5)
                }

                if points.count >= 2 {
                    areaPath(points: points, height: proxy.size.height)
                        .fill(
                            LinearGradient(
                                colors: [AppColor.ink.opacity(0.08), AppColor.brand.opacity(0)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )

                    linePath(points: points)
                        .stroke(
                            AppColor.ink,
                            style: StrokeStyle(
                                lineWidth: lineWidth,
                                lineCap: .round,
                                lineJoin: .round
                            )
                        )

                    if let last = points.last {
                        Circle()
                            .fill(AppColor.brand.opacity(0.18))
                            .frame(width: 14, height: 14)
                            .position(last)

                        Circle()
                            .fill(AppColor.brand)
                            .frame(width: 6, height: 6)
                            .position(last)
                    }
                }
            }
        }
        .accessibilityHidden(true)
    }

    /// 将原始数值映射到带末点光晕安全边距的绘图坐标。
    private func normalizedPoints(in size: CGSize) -> [CGPoint] {
        guard values.count >= 2 else {
            return []
        }
        let minimum = values.min() ?? 0
        let maximum = values.max() ?? 1
        let range = maximum - minimum
        let inset: CGFloat = 7
        let width = max(size.width - inset * 2, 1)
        let height = max(size.height - inset * 2, 1)

        return values.enumerated().map { index, value in
            let x = inset + width * CGFloat(index) / CGFloat(values.count - 1)
            let normalized = range > 0 ? (value - minimum) / range : 0.5
            let y = inset + height * (1 - CGFloat(normalized))
            return CGPoint(x: x, y: y)
        }
    }

    /// Catmull-Rom 转三次贝塞尔的平滑路径。
    private func linePath(points: [CGPoint]) -> Path {
        Path { path in
            guard let first = points.first else {
                return
            }
            path.move(to: first)
            for index in 0..<(points.count - 1) {
                let p0 = index > 0 ? points[index - 1] : points[index]
                let p1 = points[index]
                let p2 = points[index + 1]
                let p3 = index + 2 < points.count ? points[index + 2] : p2
                let control1 = CGPoint(
                    x: p1.x + (p2.x - p0.x) / 6,
                    y: p1.y + (p2.y - p0.y) / 6
                )
                let control2 = CGPoint(
                    x: p2.x - (p3.x - p1.x) / 6,
                    y: p2.y - (p3.y - p1.y) / 6
                )
                path.addCurve(to: p2, control1: control1, control2: control2)
            }
        }
    }

    /// 在曲线路径基础上闭合到底边形成面积填充。
    private func areaPath(points: [CGPoint], height: CGFloat) -> Path {
        var path = linePath(points: points)
        if let first = points.first, let last = points.last {
            path.addLine(to: CGPoint(x: last.x, y: height))
            path.addLine(to: CGPoint(x: first.x, y: height))
            path.closeSubpath()
        }
        return path
    }
}
