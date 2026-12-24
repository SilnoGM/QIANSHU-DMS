import DesignSystem
import SwiftUI
import UIKit

/// 账号头像：有真实头像图片时显示图片，否则回退到姓名/用户名首字品牌绿圆形底。
///
/// 用于首页右上角椭圆入口（28pt）与个人中心资料卡（64pt）；内容区域使用圆形裁切而非玻璃。
struct AccountAvatarView: View {
    let displayName: String
    let username: String
    let image: UIImage?
    var size: CGFloat = 64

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
                    .foregroundStyle(AppColor.onBrand)
                    .frame(width: size, height: size)
                    .background(AppColor.brand, in: Circle())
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
