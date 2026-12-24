import Community
import DesignSystem
import SwiftUI
import UIKit

/// 社群作者头像：优先加载同源头像内容，失败或为空时回退姓名首字品牌绿圆形。
struct CommunityAvatarView: View {
    let author: CommunityAuthor
    let imageStore: CommunityImageStore
    var size: CGFloat = 32

    var body: some View {
        let image = imageStore.avatar(for: author.avatarUrl)
        AccountAvatarView(
            displayName: author.displayName,
            username: author.displayName,
            image: image,
            size: size
        )
        .task(id: author.avatarUrl) {
            await imageStore.loadAvatar(url: author.avatarUrl)
        }
    }
}

/// 社群正文图片：通过 Bearer 鉴权内存加载，支持点击全屏查看。
struct CommunityImageView: View {
    let assetID: String
    let alt: String?
    let imageStore: CommunityImageStore
    let onTap: (String) -> Void

    @State private var didFail = false

    var body: some View {
        Group {
            if let image = imageStore.image(for: assetID) {
                Button {
                    onTap(assetID)
                } label: {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: .infinity)
                        .clipShape(RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
                                .strokeBorder(AppColor.hair, lineWidth: 0.5)
                        }
                        .contentShape(RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(alt?.isEmpty == false ? "查看图片：\(alt ?? "")" : "查看正文图片")
            }
            else if didFail {
                placeholder(icon: "exclamationmark.triangle", text: "图片无法加载")
            }
            else {
                placeholder(icon: "photo", text: "图片加载中…")
                    .overlay {
                        ProgressView()
                            .controlSize(.small)
                            .tint(AppColor.titanium)
                            .accessibilityHidden(true)
                    }
            }
        }
        .task(id: assetID) {
            await imageStore.loadImage(assetID: assetID)
            if imageStore.image(for: assetID) == nil {
                didFail = true
            }
        }
    }

    private func placeholder(icon: String, text: String) -> some View {
        VStack(spacing: AppSpacing.sm) {
            Image(systemName: icon)
                .font(AppTypography.secondary)
                .foregroundStyle(AppColor.titanium2Text)
                .accessibilityHidden(true)
            Text(text)
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium2Text)
        }
        .frame(maxWidth: .infinity, minHeight: 140)
        .background(
            AppColor.tile,
            in: RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
        )
    }
}

/// 全屏图片查看器：深色背景、捏合缩放、玻璃圆关闭按钮。
struct CommunityImageViewer: View {
    let assetID: String
    let imageStore: CommunityImageStore
    @Environment(\.dismiss) private var dismiss

    @State private var scale: CGFloat = 1
    @State private var baseScale: CGFloat = 1

    var body: some View {
        ZStack {
            Color.black
                .ignoresSafeArea()

            if let image = imageStore.image(for: assetID) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .scaleEffect(scale)
                    .gesture(
                        MagnifyGesture()
                            .onChanged { value in
                                scale = min(max(baseScale * value.magnification, 1), 4)
                            }
                            .onEnded { _ in
                                baseScale = scale
                            }
                    )
                    .accessibilityLabel("正文图片")
            }
            else {
                ProgressView()
                    .tint(.white)
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            HStack {
                Spacer()
                QsGlassIconButton(
                    systemImage: "xmark",
                    accessibilityLabel: "关闭图片"
                ) {
                    dismiss()
                }
            }
            .padding(.horizontal, AppSpacing.pageHorizontal)
            .padding(.vertical, AppSpacing.sm)
        }
        .statusBarHidden(false)
    }
}
