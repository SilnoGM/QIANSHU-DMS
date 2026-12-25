import DesignSystem
import SwiftUI
import UIKit

/// 账号头像：有真实头像图片时显示图片，否则回退到姓名/用户名首字圆形底。
///
/// 默认使用品牌绿底白字；排行榜奖牌等需要奖牌配色的场景可覆盖 fallback 颜色。
/// 用于首页右上角椭圆入口（28pt）与个人中心资料卡（64pt）；内容区域使用圆形裁切而非玻璃。
struct AccountAvatarView: View {
    let displayName: String
    let username: String
    let image: UIImage?
    var size: CGFloat = 64
    var fallbackBackground: Color = AppColor.brand
    var fallbackForeground: Color = AppColor.onBrand

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: size, height: size)
                    .clipShape(Circle())
                    .overlay {
                        Circle()
                            .strokeBorder(AppColor.hair, lineWidth: 0.5)
                    }
            }
            else {
                Text(initial)
                    .font(initialFont)
                    .foregroundStyle(fallbackForeground)
                    .frame(width: size, height: size)
                    .background(fallbackBackground, in: Circle())
                    .overlay {
                        Circle()
                            .strokeBorder(AppColor.hair, lineWidth: 0.5)
                    }
            }
        }
        .accessibilityHidden(true)
    }

    private var initialFont: Font {
        size >= 56 ? AppTypography.pageTitle : AppTypography.secondary.weight(.semibold)
    }

    private var initial: String {
        let trimmedName = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        let source = trimmedName.isEmpty ? username : trimmedName
        guard let first = source.trimmingCharacters(in: .whitespacesAndNewlines).first else {
            return "?"
        }
        return String(first).uppercased()
    }
}
