import DesignSystem
import SwiftUI
import UIKit

/// 看机预约照片缩略图：读取会话缓存，加载中显示进度、失败显示占位。
struct MachineViewingPhotoImageView: View {
    let assetID: String
    let store: MachineViewingPhotoStore

    var body: some View {
        ZStack {
            AppColor.tile

            if let image = store.image(assetID: assetID) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipped()
            }
            else if store.didFail(assetID: assetID) {
                Image(systemName: "photo")
                    .font(.system(size: 22, weight: .regular))
                    .foregroundStyle(AppColor.titanium2)
                    .accessibilityLabel("照片加载失败")
            }
            else {
                ProgressView()
                    .controlSize(.small)
                    .tint(AppColor.titanium)
                    .accessibilityLabel("正在加载照片")
            }
        }
        .task(id: assetID) {
            _ = await store.loadImage(assetID: assetID)
        }
    }
}

/// 看机预约照片全屏查看器：深色背景、捏合缩放与玻璃圆关闭按钮。
struct MachineViewingPhotoViewerView: View {
    let assetID: String
    let store: MachineViewingPhotoStore

    @Environment(\.dismiss) private var dismiss
    @State private var scale: CGFloat = 1
    @State private var baseScale: CGFloat = 1

    var body: some View {
        ZStack {
            Color.black
                .ignoresSafeArea()

            if let image = store.image(assetID: assetID) {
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
                    .accessibilityLabel("看机预约照片")
            }
            else if store.didFail(assetID: assetID) {
                VStack(spacing: AppSpacing.md) {
                    Image(systemName: "photo")
                        .font(.system(size: 34, weight: .regular))
                        .foregroundStyle(.white.opacity(0.8))
                    Text("照片加载失败")
                        .font(AppTypography.secondary)
                        .foregroundStyle(.white)
                }
            }
            else {
                ProgressView()
                    .controlSize(.large)
                    .tint(.white)
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            HStack {
                Spacer()
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 17, weight: .medium))
                        .foregroundStyle(.white)
                        .frame(width: AppControlSize.glassCircle, height: AppControlSize.glassCircle)
                        .background(Color.black.opacity(0.45), in: Circle())
                        .overlay {
                            Circle()
                                .strokeBorder(Color.white.opacity(0.22), lineWidth: 0.5)
                        }
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("关闭照片")
            }
            .padding(.horizontal, AppSpacing.pageHorizontal)
            .padding(.vertical, AppSpacing.sm)
        }
        .task(id: assetID) {
            _ = await store.loadImage(assetID: assetID)
        }
    }
}


/// 本地预览照片的全屏查看器（新上传照片保存前使用）。
struct MachineViewingLocalImageViewer: View {
    let image: UIImage

    @Environment(\.dismiss) private var dismiss
    @State private var scale: CGFloat = 1
    @State private var baseScale: CGFloat = 1

    var body: some View {
        ZStack {
            Color.black
                .ignoresSafeArea()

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
                .accessibilityLabel("看机预约照片")
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            HStack {
                Spacer()
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 17, weight: .medium))
                        .foregroundStyle(.white)
                        .frame(width: AppControlSize.glassCircle, height: AppControlSize.glassCircle)
                        .background(Color.black.opacity(0.45), in: Circle())
                        .overlay {
                            Circle()
                                .strokeBorder(Color.white.opacity(0.22), lineWidth: 0.5)
                        }
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("关闭照片")
            }
            .padding(.horizontal, AppSpacing.pageHorizontal)
            .padding(.vertical, AppSpacing.sm)
        }
    }
}
