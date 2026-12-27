import AVKit
import DesignSystem
import ProductCatalog
import SwiftUI

/// 详情页视频播放入口：记录待播放的产品视频媒体项。
struct ProductVideoTarget: Identifiable {
    let productID: String
    let video: ProductMediaItem

    var id: String {
        "\(productID)-\(video.id)"
    }
}

/// 产品视频全屏播放页：按需下载视频字节到临时文件并由 AVPlayer 播放。
///
/// 产品媒体接口要求 Bearer 鉴权且为私有内容，因此不直接暴露远程 URL 给 AVPlayer，
/// 而是先通过 `ProductCatalogServing.mediaData` 下载（64MB 上限）写入临时文件播放；
/// 仅支持 AVPlayer 原生容器（mp4 / mov / m4v），WebM 等格式提示不支持；退出时清理临时文件。
struct ProductVideoPlayerView: View {
    let productID: String
    let video: ProductMediaItem
    let service: (any ProductCatalogServing)?
    let onUnauthorized: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var player: AVPlayer?
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var temporaryURL: URL?
    @State private var retryToken = 0

    var body: some View {
        ZStack {
            Color.black
                .ignoresSafeArea()

            if isLoading {
                VStack(spacing: AppSpacing.md) {
                    ProgressView()
                        .controlSize(.large)
                        .tint(.white)
                    Text("正在加载视频…")
                        .font(AppTypography.secondary)
                        .foregroundStyle(.white)
                }
            }
            else if let errorMessage {
                VStack(spacing: AppSpacing.lg) {
                    Image(systemName: "exclamationmark.triangle")
                        .font(.system(size: 36, weight: .regular))
                        .foregroundStyle(.white.opacity(0.85))
                        .accessibilityHidden(true)

                    Text(errorMessage)
                        .font(AppTypography.secondary)
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)

                    HStack(spacing: AppSpacing.md) {
                        Button("关闭") {
                            dismiss()
                        }
                        .font(AppTypography.secondary.weight(.medium))
                        .foregroundStyle(.white)
                        .frame(minWidth: 88, minHeight: AppControlSize.minimumTouchTarget)
                        .background(Color.white.opacity(0.16), in: Capsule())
                        .contentShape(Capsule())

                        Button("重试") {
                            retryToken += 1
                        }
                        .font(AppTypography.secondary.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(minWidth: 88, minHeight: AppControlSize.minimumTouchTarget)
                        .background(AppColor.brand, in: Capsule())
                        .contentShape(Capsule())
                    }
                }
                .padding(AppSpacing.xl)
            }
            else if let player {
                VideoPlayer(player: player)
                    .ignoresSafeArea()
            }
            else {
                VStack(spacing: AppSpacing.md) {
                    ProgressView()
                        .controlSize(.large)
                        .tint(.white)
                    Text("正在加载视频…")
                        .font(AppTypography.secondary)
                        .foregroundStyle(.white)
                }
            }
        }
        .overlay(alignment: .topLeading) {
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
            .accessibilityLabel("关闭视频")
            .padding(.horizontal, AppSpacing.pageHorizontal)
            .padding(.vertical, AppSpacing.sm)
        }
        .task(id: retryToken) {
            await load()
        }
        .onDisappear {
            cleanup()
        }
    }

    /// 按文件后缀选择临时文件容器；WebM 等 AVPlayer 不支持的格式直接提示。
    private var playbackExtension: String? {
        let ext = (video.originalFilename as NSString).pathExtension.lowercased()
        switch ext {
        case "mp4", "mov", "m4v":
            return ext
        case "webm":
            return nil
        default:
            return "mp4"
        }
    }

    private func load() async {
        guard let service else {
            errorMessage = "视频服务不可用，请稍后重试"
            return
        }
        guard let fileExtension = playbackExtension else {
            errorMessage = "该视频格式（WebM）暂不支持在 APP 内播放"
            return
        }
        cleanup()
        isLoading = true
        errorMessage = nil
        do {
            let data = try await service.mediaData(productID: productID, mediaID: video.id, variant: nil)
            guard !Task.isCancelled else {
                return
            }
            guard !data.isEmpty else {
                isLoading = false
                errorMessage = "视频内容为空，无法播放"
                return
            }
            let url = FileManager.default.temporaryDirectory
                .appendingPathComponent("product-video-\(UUID().uuidString).\(fileExtension)")
            try data.write(to: url, options: .atomic)
            temporaryURL = url
            let newPlayer = AVPlayer(url: url)
            player = newPlayer
            isLoading = false
            newPlayer.play()
        }
        catch is CancellationError {
            isLoading = false
        }
        catch {
            isLoading = false
            if let catalogError = error as? ProductCatalogError {
                if catalogError.isUnauthorized {
                    onUnauthorized()
                    dismiss()
                    return
                }
                errorMessage = catalogError.userMessage
            }
            else {
                errorMessage = "视频加载失败，请稍后重试"
            }
        }
    }

    private func cleanup() {
        player?.pause()
        player = nil
        if let temporaryURL {
            try? FileManager.default.removeItem(at: temporaryURL)
        }
        temporaryURL = nil
    }
}
