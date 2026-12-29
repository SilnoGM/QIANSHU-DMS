import DesignSystem
import PhotosUI
import PurchaseShipments
import SwiftUI
import UIKit

/// 木架提报截图选择/预览字段：单张图片，提交时上传，支持移除与重选。
struct PackagingImagePickerField: View {
    let title: String
    let draft: PackagingImageDraft?
    let isUploading: Bool
    let isDisabled: Bool
    let errorMessage: String?
    let onPick: (PhotosPickerItem) async -> Void
    let onRemove: () -> Void

    @State private var pickerItem: PhotosPickerItem?

    private var isLocked: Bool {
        isDisabled || isUploading
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            SalesOrderActionFieldHeader(title: title, count: nil, maxLength: nil, isRequired: true)

            if let draft {
                HStack(alignment: .center, spacing: AppSpacing.md) {
                    Image(uiImage: draft.prepared.image)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 64, height: 64)
                        .clipShape(RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
                                .strokeBorder(AppColor.hair, lineWidth: 0.75)
                        }
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 4) {
                        Text(draft.prepared.fileName)
                            .font(AppTypography.secondary.weight(.medium))
                            .foregroundStyle(AppColor.ink)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        if isUploading {
                            HStack(spacing: AppSpacing.xs) {
                                ProgressView()
                                    .controlSize(.mini)
                                    .tint(AppColor.titanium)
                                Text("正在上传…")
                                    .font(AppTypography.caption)
                                    .foregroundStyle(AppColor.titanium)
                            }
                        }
                        else {
                            Text("待提交时上传")
                                .font(AppTypography.caption)
                                .foregroundStyle(AppColor.titanium)
                        }
                    }

                    Spacer(minLength: 0)

                    Button("移除", role: .destructive) {
                        onRemove()
                    }
                    .font(AppTypography.caption.weight(.medium))
                    .foregroundStyle(AppColor.destructive)
                    .disabled(isLocked)
                    .frame(minHeight: AppControlSize.minimumTouchTarget)
                }
                .padding(AppSpacing.md)
                .background(
                    AppColor.tile,
                    in: RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
                )
            }
            else {
                PhotosPicker(selection: $pickerItem, matching: .images, photoLibrary: .shared()) {
                    HStack(spacing: AppSpacing.sm) {
                        Image(systemName: "photo.badge.plus")
                            .font(.system(size: 15, weight: .semibold))
                        Text("添加截图")
                            .font(AppTypography.secondary.weight(.medium))
                    }
                    .foregroundStyle(isLocked ? AppColor.titanium2 : AppColor.brand)
                    .frame(maxWidth: .infinity, minHeight: 56)
                    .background(
                        AppColor.surface.opacity(0.6),
                        in: RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
                    )
                    .overlay {
                        RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
                            .strokeBorder(
                                isLocked ? AppColor.hair : AppColor.brandBorder,
                                style: StrokeStyle(lineWidth: 1, dash: [5, 4])
                            )
                    }
                    .contentShape(Rectangle())
                }
                .disabled(isLocked)
                .accessibilityLabel("\(title)添加截图")
            }

            if let errorMessage, !errorMessage.isEmpty {
                QsInlineError(errorMessage)
            }
        }
        .task(id: pickerItem) {
            guard let pickerItem else { return }
            await onPick(pickerItem)
            self.pickerItem = nil
        }
    }
}

/// OTHER 厂商收款方式编辑区：开关、收款人姓名与收款码上传/替换/移除。
struct PackagingRecipientMethodEditor: View {
    let method: PackagingRecipientMethod
    let draft: PackagingRecipientDraft
    let isDisabled: Bool
    let onToggle: (Bool) -> Void
    let onNameChange: (String) -> Void
    let onPickQR: (PhotosPickerItem) async -> Void
    let onRemoveQR: () -> Void

    @State private var pickerItem: PhotosPickerItem?

    private var isLocked: Bool {
        isDisabled || draft.isUploadingQR
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.md) {
            Toggle(isOn: Binding(
                get: { draft.isEnabled },
                set: { onToggle($0) }
            )) {
                Text(method.title)
                    .font(AppTypography.secondary.weight(.semibold))
                    .foregroundStyle(AppColor.ink)
            }
            .tint(AppColor.brand)
            .disabled(isDisabled)
            .frame(minHeight: AppControlSize.minimumTouchTarget)
            .accessibilityLabel(method.title)

            if draft.isEnabled {
                VStack(alignment: .leading, spacing: AppSpacing.md) {
                    SalesOrderCompactInput(
                        label: "收款人名称",
                        text: Binding(
                            get: { draft.recipientName },
                            set: { onNameChange($0) }
                        ),
                        placeholder: "最多 128 字",
                        errorMessage: draft.nameError,
                        isDisabled: isDisabled || draft.isUploadingQR
                    )
                    qrField
                }
                .padding(AppSpacing.md)
                .background(
                    AppColor.tile,
                    in: RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
                )
            }
        }
    }

    @ViewBuilder
    private var qrField: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            SalesOrderActionFieldHeader(title: "收款码", count: nil, maxLength: nil, isRequired: true)

            if let previewData = draft.qrPreviewData, let image = UIImage(data: previewData) {
                HStack(alignment: .center, spacing: AppSpacing.md) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 64, height: 64)
                        .clipShape(RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
                                .strokeBorder(AppColor.hair, lineWidth: 0.75)
                        }
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 4) {
                        if draft.isUploadingQR {
                            HStack(spacing: AppSpacing.xs) {
                                ProgressView()
                                    .controlSize(.mini)
                                    .tint(AppColor.titanium)
                                Text("正在上传收款码…")
                                    .font(AppTypography.caption)
                                    .foregroundStyle(AppColor.titanium)
                            }
                        }
                        else {
                            Text("收款码已上传")
                                .font(AppTypography.caption)
                                .foregroundStyle(AppColor.brand)
                        }
                        PhotosPicker(selection: $pickerItem, matching: .images, photoLibrary: .shared()) {
                            Text("更换收款码")
                                .font(AppTypography.caption.weight(.medium))
                                .foregroundStyle(isLocked ? AppColor.titanium2 : AppColor.brand)
                        }
                        .disabled(isLocked)
                    }

                    Spacer(minLength: 0)

                    Button("移除", role: .destructive) {
                        onRemoveQR()
                    }
                    .font(AppTypography.caption.weight(.medium))
                    .foregroundStyle(AppColor.destructive)
                    .disabled(isLocked)
                    .frame(minHeight: AppControlSize.minimumTouchTarget)
                }
            }
            else {
                PhotosPicker(selection: $pickerItem, matching: .images, photoLibrary: .shared()) {
                    HStack(spacing: AppSpacing.sm) {
                        if draft.isUploadingQR {
                            ProgressView()
                                .controlSize(.small)
                                .tint(AppColor.titanium)
                        }
                        else {
                            Image(systemName: "qrcode")
                                .font(.system(size: 15, weight: .semibold))
                        }
                        Text(draft.isUploadingQR ? "正在上传收款码…" : "选择并上传收款码")
                            .font(AppTypography.secondary.weight(.medium))
                    }
                    .foregroundStyle(isDisabled ? AppColor.titanium2 : AppColor.brand)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .background(
                        AppColor.surface.opacity(0.6),
                        in: RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
                    )
                    .overlay {
                        RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
                            .strokeBorder(AppColor.brandBorder, style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
                    }
                }
                .disabled(isLocked)
                .accessibilityLabel("\(method.title)选择并上传收款码")
            }

            Text("每种方式 1 张，支持 JPG、PNG、WebP，最大 10 MB。")
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium)
                .fixedSize(horizontal: false, vertical: true)

            if let qrError = draft.qrError, !qrError.isEmpty {
                QsInlineError(qrError)
            }
            if let qrRequiredError = draft.qrRequiredError, !qrRequiredError.isEmpty {
                QsInlineError(qrRequiredError)
            }
        }
        .task(id: pickerItem) {
            guard let pickerItem else { return }
            await onPickQR(pickerItem)
            self.pickerItem = nil
        }
    }
}

/// 诚信木箱固定收款码缩略图：通过鉴权接口读取，失败显示占位，不阻断表单。
struct PackagingRemoteQRImageView: View {
    let mediaAssetID: String
    let loader: (String) async throws -> Data
    let onUnauthorized: @MainActor () -> Void

    @State private var image: UIImage?
    @State private var failed = false

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .accessibilityLabel("收款码")
            }
            else if failed {
                VStack(spacing: 4) {
                    Image(systemName: "qrcode")
                        .font(.system(size: 22, weight: .medium))
                        .foregroundStyle(AppColor.titanium2)
                    Text("读取失败")
                        .font(AppTypography.captionSmall)
                        .foregroundStyle(AppColor.titanium)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(AppColor.tile)
            }
            else {
                ProgressView()
                    .controlSize(.small)
                    .tint(AppColor.titanium)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(AppColor.tile)
            }
        }
        .frame(width: 72, height: 72)
        .clipShape(RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
                .strokeBorder(AppColor.hair, lineWidth: 0.75)
        }
        .task(id: mediaAssetID) {
            image = nil
            failed = false
            do {
                let data = try await loader(mediaAssetID)
                guard !Task.isCancelled else { return }
                if let loaded = UIImage(data: data) {
                    image = loaded
                }
                else {
                    failed = true
                }
            }
            catch is CancellationError {
                return
            }
            catch {
                if let shipmentError = error as? ShipmentError, shipmentError.isUnauthorized {
                    onUnauthorized()
                    return
                }
                if !Task.isCancelled {
                    failed = true
                }
            }
        }
    }
}

/// 历史提报记录卡片：可选中、状态徽标、金额与提报/付款/备注信息。
struct PackagingHistoryRecordCard: View {
    let record: PackagingRequestSummary
    let index: Int
    let isSelected: Bool
    let isDisabled: Bool
    let avatarImageStore: CommunityImageStore
    let onSelect: () -> Void

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: 16, style: .continuous)
    }

    var body: some View {
        Button(action: onSelect) {
            VStack(alignment: .leading, spacing: AppSpacing.md) {
                HStack(alignment: .center, spacing: AppSpacing.sm) {
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 17, weight: .medium))
                        .foregroundStyle(isSelected ? AppColor.brand : AppColor.titanium2)
                        .accessibilityHidden(true)
                    Text("提报记录 \(index + 1)")
                        .font(AppTypography.secondary.weight(.semibold))
                        .foregroundStyle(AppColor.ink)
                    Spacer(minLength: 0)
                    SalesOrderFormBadge(title: record.status.title, style: statusTagStyle)
                }

                HStack(alignment: .center, spacing: AppSpacing.sm) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(record.packagingTypeName)
                            .font(AppTypography.secondary.weight(.medium))
                            .foregroundStyle(AppColor.ink)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                        Text(record.packagingVendor.title)
                            .font(AppTypography.caption)
                            .foregroundStyle(AppColor.titanium)
                    }
                    Spacer(minLength: 0)
                    Text(PackagingCostLogic.displayAmount(record: record))
                        .font(AppTypography.secondary.weight(.semibold).monospacedDigit())
                        .foregroundStyle(AppColor.ink)
                        .lineLimit(1)
                }
                .padding(AppSpacing.sm)
                .background(
                    AppColor.tile,
                    in: RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
                )

                VStack(alignment: .leading, spacing: AppSpacing.sm) {
                    HStack(alignment: .center, spacing: AppSpacing.sm) {
                        Text("提报人")
                            .font(AppTypography.caption)
                            .foregroundStyle(AppColor.titanium2Text)
                            .frame(width: 64, alignment: .leading)
                        SalesOrderPersonLabel(
                            name: record.submittedBy.displayName,
                            avatarURL: record.submittedBy.avatarURL,
                            imageStore: avatarImageStore,
                            avatarSize: 18,
                            font: AppTypography.caption,
                            foregroundStyle: AppColor.ink
                        )
                        Spacer(minLength: 0)
                    }
                    infoRow("提报时间", value: ShipmentFormatting.formatDateTime(record.submittedAt))
                    if record.status == .paid {
                        HStack(alignment: .center, spacing: AppSpacing.sm) {
                            Text("付款人")
                                .font(AppTypography.caption)
                                .foregroundStyle(AppColor.titanium2Text)
                                .frame(width: 64, alignment: .leading)
                            if let paidBy = record.paidBy {
                                SalesOrderPersonLabel(
                                    name: paidBy.displayName,
                                    avatarURL: paidBy.avatarURL,
                                    imageStore: avatarImageStore,
                                    avatarSize: 18,
                                    font: AppTypography.caption,
                                    foregroundStyle: AppColor.ink
                                )
                            }
                            else {
                                Text("—")
                                    .font(AppTypography.caption)
                                    .foregroundStyle(AppColor.titanium2Text)
                            }
                            Spacer(minLength: 0)
                        }
                        infoRow("付款时间", value: ShipmentFormatting.formatDateTime(record.paidAt))
                    }
                    if let remark = record.remark?.trimmingCharacters(in: .whitespacesAndNewlines), !remark.isEmpty {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("备注")
                                .font(AppTypography.caption)
                                .foregroundStyle(AppColor.titanium2Text)
                            Text(remark)
                                .font(AppTypography.caption)
                                .foregroundStyle(AppColor.ink)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
            .padding(AppSpacing.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(isSelected ? AppColor.brandWash : AppColor.surface, in: shape)
            .overlay {
                shape.strokeBorder(
                    isSelected ? AppColor.brandBorder : AppColor.hair,
                    lineWidth: isSelected ? 1.25 : 0.75
                )
            }
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
        .accessibilityLabel("提报记录 \(index + 1)，\(record.packagingTypeName)，\(record.status.title)，\(PackagingCostLogic.displayAmount(record: record))")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var statusTagStyle: SalesOrderTagStyle {
        switch record.status {
        case .pendingPayment: .warning
        case .paid: .brand
        case .cancelled: SalesOrderTagStyle(
            foreground: AppColor.titanium,
            background: AppColor.titanium2.opacity(0.16),
            border: AppColor.hair
        )
        }
    }

    private func infoRow(_ label: String, value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
            Text(label)
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium2Text)
                .frame(width: 64, alignment: .leading)
            Text(value)
                .font(AppTypography.caption.monospacedDigit())
                .foregroundStyle(AppColor.ink)
                .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
        }
    }
}
