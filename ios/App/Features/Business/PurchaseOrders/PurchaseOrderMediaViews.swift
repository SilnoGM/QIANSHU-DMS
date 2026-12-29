import DesignSystem
import PurchaseOrders
import QuickLook
import SwiftUI
import UIKit

/// 采购详情页可预览的单据目标。
struct PurchaseOrderFileTarget: Identifiable {
    let id: String
    let orderID: String
    let documentID: String
    let title: String
    let originalFilename: String
    let mimeType: String
}

/// 采购单单据全屏查看器：鉴权下载后按类型展示图片（支持捏合缩放）或 QuickLook 文档。
///
/// PDF/Word/Excel 写入临时目录并在退出时清理；加载失败支持重试，401 交会话失效处理。
struct PurchaseOrderFileViewer: View {
    let target: PurchaseOrderFileTarget
    let service: (any PurchaseOrdersServing)?
    let onUnauthorized: @MainActor () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var state: LoadState = .loading
    @State private var loadToken = 0
    @State private var tempDirectory: URL?
    @State private var zoomScale: CGFloat = 1
    @State private var baseZoomScale: CGFloat = 1

    private enum LoadState {
        case loading
        case image(UIImage)
        case file(URL)
        case failed(String)
    }

    var body: some View {
        ZStack {
            Color.black
                .ignoresSafeArea()

            switch state {
            case .loading:
                ProgressView()
                    .controlSize(.large)
                    .tint(.white)

            case .image(let image):
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .scaleEffect(zoomScale)
                    .gesture(
                        MagnifyGesture()
                            .onChanged { value in
                                zoomScale = min(max(baseZoomScale * value.magnification, 1), 4)
                            }
                            .onEnded { _ in
                                baseZoomScale = zoomScale
                            }
                    )
                    .accessibilityLabel(target.title)

            case .file(let url):
                PurchaseOrderQuickLookPreview(url: url)
                    .ignoresSafeArea()

            case .failed(let message):
                VStack(spacing: AppSpacing.md) {
                    Image(systemName: "doc.text.magnifyingglass")
                        .font(.system(size: 34, weight: .regular))
                        .foregroundStyle(.white.opacity(0.8))
                    Text(message)
                        .font(AppTypography.secondary)
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, AppSpacing.xl)
                    Button("重试") {
                        loadToken += 1
                    }
                    .font(AppTypography.secondary.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, AppSpacing.lg)
                    .frame(minHeight: AppControlSize.minimumTouchTarget)
                    .background(Color.white.opacity(0.16), in: Capsule())
                    .buttonStyle(.plain)
                }
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            HStack(spacing: AppSpacing.sm) {
                Text(target.title)
                    .font(AppTypography.secondary.weight(.semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)

                Spacer(minLength: 0)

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
                .accessibilityLabel("关闭查看器")
            }
            .padding(.horizontal, AppSpacing.pageHorizontal)
            .padding(.vertical, AppSpacing.sm)
        }
        .task(id: loadToken) {
            await load()
        }
        .onDisappear {
            cleanupTemp()
        }
    }

    private func load() async {
        cleanupTemp()
        zoomScale = 1
        baseZoomScale = 1
        state = .loading
        guard let service else {
            state = .failed(PurchaseOrderError.notConfigured.userMessage)
            return
        }
        do {
            let data = try await service.documentData(
                orderID: target.orderID,
                documentID: target.documentID
            )
            if target.mimeType.lowercased().hasPrefix("image/"), let image = UIImage(data: data) {
                state = .image(image)
                return
            }
            let url = try writeTempFile(data: data, filename: target.originalFilename, mimeType: target.mimeType)
            state = .file(url)
        }
        catch is CancellationError {
            return
        }
        catch {
            if let purchaseError = error as? PurchaseOrderError {
                if purchaseError.isUnauthorized {
                    onUnauthorized()
                    return
                }
                if purchaseError.isNotFound {
                    state = .failed("文件不存在或已被清理")
                    return
                }
                state = .failed(purchaseError.userMessage)
            }
            else {
                state = .failed("文件加载失败，请稍后重试")
            }
        }
    }

    private func writeTempFile(data: Data, filename: String, mimeType: String) throws -> URL {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("purchase-order-viewer-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent(Self.safeFilename(filename, mimeType: mimeType))
        try data.write(to: url, options: .atomic)
        tempDirectory = directory
        return url
    }

    private func cleanupTemp() {
        guard let tempDirectory else { return }
        try? FileManager.default.removeItem(at: tempDirectory)
        self.tempDirectory = nil
    }

    /// 仅保留文件名并确保扩展名与 MIME 匹配，避免路径穿越或 QuickLook 无法识别类型。
    private static func safeFilename(_ rawName: String, mimeType: String) -> String {
        let base = (rawName as NSString).lastPathComponent.trimmingCharacters(in: .whitespacesAndNewlines)
        var name = base.isEmpty ? "document" : base
        if (name as NSString).pathExtension.isEmpty {
            name += ".\(fileExtension(for: mimeType))"
        }
        return name
    }

    private static func fileExtension(for mimeType: String) -> String {
        switch mimeType.lowercased() {
        case "application/pdf": "pdf"
        case "application/vnd.openxmlformats-officedocument.wordprocessingml.document": "docx"
        case "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet": "xlsx"
        case "image/png": "png"
        case "image/webp": "webp"
        default: "jpg"
        }
    }
}

/// QuickLook 预览包装：用于 PDF/Word/Excel 等系统文档。
private struct PurchaseOrderQuickLookPreview: UIViewControllerRepresentable {
    let url: URL

    func makeCoordinator() -> Coordinator {
        Coordinator(url: url)
    }

    func makeUIViewController(context: Context) -> QLPreviewController {
        let controller = QLPreviewController()
        controller.dataSource = context.coordinator
        return controller
    }

    func updateUIViewController(_ controller: QLPreviewController, context: Context) {
        context.coordinator.url = url
        controller.reloadData()
    }

    final class Coordinator: NSObject, QLPreviewControllerDataSource {
        var url: URL

        init(url: URL) {
            self.url = url
        }

        func numberOfPreviewItems(in controller: QLPreviewController) -> Int {
            1
        }

        func previewController(
            _ controller: QLPreviewController,
            previewItemAt index: Int
        ) -> any QLPreviewItem {
            url as NSURL
        }
    }
}
