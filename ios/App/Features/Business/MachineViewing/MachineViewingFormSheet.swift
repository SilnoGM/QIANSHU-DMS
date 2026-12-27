import Auth
import DesignSystem
import MachineViewing
import PhotosUI
import SwiftUI
import UIKit

/// 预约 / 编辑预约表单 Sheet：预约信息、客户信息、备注与照片（最多 3 张，全链路）。
///
/// 使用 large detent，顶部 QsSheetGrabber + 关闭圆，正文可滚动，底部 35% 取消 + 65% 提交；
/// 新建请求使用 `Idempotency-Key` 幂等键（未知结果保留、明确失败换新），提交中禁止关闭。
struct MachineViewingFormSheet: View {
    let session: AppSession
    let context: AuthContext
    let editing: MachineViewing?
    let onSaved: (MachineViewing, Bool) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var model: MachineViewingFormModel
    @State private var photoPickerItem: PhotosPickerItem?
    @State private var isPreparingPhoto = false
    @State private var pickerError: String?
    @State private var viewerTarget: MachineViewingFormPhotoTarget?

    init(
        session: AppSession,
        context: AuthContext,
        editing: MachineViewing?,
        onSaved: @escaping (MachineViewing, Bool) -> Void
    ) {
        self.session = session
        self.context = context
        self.editing = editing
        self.onSaved = onSaved
        _model = State(initialValue: MachineViewingFormModel(
            mode: editing.map { .edit($0) } ?? .create,
            service: session.machineViewing,
            loadIssuerPrefix: {
                try? await session.loadProfile()?.issuerPrefix
            },
            onUnauthorized: {
                session.handleSessionExpiry()
            }
        ))
    }

    private var photoStore: MachineViewingPhotoStore {
        session.machineViewingPhotos
    }

    private var isPhotoBusy: Bool {
        isPreparingPhoto || model.isUploadingPhoto
    }

    private var isBusy: Bool {
        model.isSubmitting || isPhotoBusy
    }

    private var photoErrorMessage: String? {
        pickerError ?? model.fieldErrors[.photos]
    }

    var body: some View {
        ZStack {
            AirBackground()

            VStack(spacing: 0) {
                QsSheetGrabber()

                MachineViewingSheetHeader(
                    title: model.title,
                    subtitle: editing?.appointmentNo,
                    isCloseDisabled: isBusy
                ) {
                    if !isBusy {
                        dismiss()
                    }
                }
                .padding(.horizontal, AppSpacing.pageHorizontal)
                .padding(.top, AppSpacing.md)
                .padding(.bottom, AppSpacing.md)

                Divider()
                    .overlay(AppColor.hair)

                ScrollView {
                    VStack(alignment: .leading, spacing: AppSpacing.cardGap) {
                        if let errorMessage = model.errorMessage {
                            QsErrorBanner(errorMessage)
                        }
                        appointmentCard
                        customerCard
                        remarkCard
                        photoCard
                    }
                    .padding(.horizontal, AppSpacing.pageHorizontal)
                    .padding(.top, AppSpacing.md)
                    .padding(.bottom, AppSpacing.xl)
                }
                .scrollIndicators(.hidden)
                .scrollDismissesKeyboard(.interactively)

                footer
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.hidden)
        .interactiveDismissDisabled(isBusy)
        .task {
            await model.prepare()
        }
        .onChange(of: photoPickerItem) { _, item in
            guard let item else {
                return
            }
            Task {
                await handlePhotoSelection(item)
            }
        }
        .fullScreenCover(item: $viewerTarget) { target in
            if let remoteID = target.remoteAssetID {
                MachineViewingPhotoViewerView(assetID: remoteID, store: photoStore)
            }
            else if let image = target.localImage {
                MachineViewingLocalImageViewer(image: image)
            }
        }
    }

    // MARK: - 表单卡片

    private var appointmentCard: some View {
        formCard("预约信息") {
            fieldBlock("看机地点", required: true, error: model.fieldErrors[.site]) {
                QsFlowLayout(spacing: AppSpacing.sm) {
                    ForEach(MachineViewingSite.allCases) { site in
                        ProductSelectableChip(
                            title: site.title,
                            isSelected: model.draft.site == site
                        ) {
                            model.selectSite(site)
                        }
                        .disabled(model.isSubmitting)
                    }
                }
            }

            fieldBlock("看机机型", required: true, error: model.fieldErrors[.machineType]) {
                QsFlowLayout(spacing: AppSpacing.sm) {
                    ForEach(MachineViewingMachineType.allCases) { type in
                        ProductSelectableChip(
                            title: type.title,
                            isSelected: model.draft.machineType == type
                        ) {
                            model.selectMachineType(type)
                        }
                        .disabled(model.isSubmitting)
                    }
                }
            }

            fieldBlock("预约时间", required: true, error: model.fieldErrors[.appointmentTime]) {
                VStack(alignment: .leading, spacing: AppSpacing.sm) {
                    HStack(spacing: AppSpacing.sm) {
                        Menu {
                            ForEach(1...12, id: \.self) { month in
                                Button("\(month)月") {
                                    model.selectMonth(month)
                                }
                            }
                        } label: {
                            selectorLabel("\(model.draft.month)月")
                        }
                        .buttonStyle(.plain)
                        .frame(maxWidth: .infinity)
                        .accessibilityLabel("预约月份")

                        Menu {
                            ForEach(dayOptions, id: \.self) { day in
                                Button("\(day)日") {
                                    model.selectDay(day)
                                }
                            }
                        } label: {
                            selectorLabel("\(model.draft.day)日")
                        }
                        .buttonStyle(.plain)
                        .frame(maxWidth: .infinity)
                        .accessibilityLabel("预约日")
                    }

                    QsSegmentedTabs(
                        options: MachineViewingPeriod.allCases.map {
                            QsSegmentedTabOption(title: $0.title, value: $0)
                        },
                        selection: Binding(
                            get: { model.draft.period },
                            set: { model.selectPeriod($0) }
                        ),
                        layout: .equalWidth,
                        style: .light,
                        isDisabled: model.isSubmitting
                    )

                    Menu {
                        Button("不指定") {
                            model.selectHour(nil)
                        }
                        ForEach(MachineViewingLimits.hours, id: \.self) { hour in
                            Button("\(hour)点") {
                                model.selectHour(hour)
                            }
                        }
                    } label: {
                        selectorLabel(
                            model.draft.hour.map { "\($0)点" } ?? "几点（选填）",
                            isPlaceholder: model.draft.hour == nil
                        )
                    }
                    .buttonStyle(.plain)
                    .disabled(model.isSubmitting)
                    .accessibilityLabel("预约小时")

                    HStack(spacing: AppSpacing.sm) {
                        Image(systemName: "calendar")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(AppColor.brand)
                            .accessibilityHidden(true)
                        Text("预约时间预览")
                            .font(AppTypography.caption)
                            .foregroundStyle(AppColor.titanium)
                        Spacer(minLength: 0)
                        Text(MachineViewingLogic.previewTime(model.draft))
                            .font(AppTypography.secondary.weight(.semibold).monospacedDigit())
                            .foregroundStyle(AppColor.ink)
                    }
                    .padding(.horizontal, AppSpacing.md)
                    .frame(minHeight: 40)
                    .background(
                        AppColor.brandWash,
                        in: RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
                    )
                    .overlay {
                        RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
                            .strokeBorder(AppColor.brandBorder, lineWidth: 0.5)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    private var customerCard: some View {
        formCard("客户信息") {
            QsTextField(
                "客户姓名",
                text: model.textBinding(for: \.customerName, field: .customerName),
                placeholder: "请输入客户姓名",
                errorMessage: model.fieldErrors[.customerName],
                isDisabled: model.isSubmitting,
                submitLabel: .next
            )

            QsTextField(
                "客户电话",
                text: model.textBinding(for: \.customerPhone, field: .customerPhone),
                placeholder: "选填",
                helperText: nil,
                errorMessage: model.fieldErrors[.customerPhone],
                isDisabled: model.isSubmitting,
                keyboardType: .phonePad,
                submitLabel: .done
            )

            QsTextField(
                "业务对接人",
                text: model.textBinding(for: \.contactPerson, field: .contactPerson),
                placeholder: "请输入业务对接人",
                helperText: editing == nil ? "默认为你的别名，可以修改" : nil,
                errorMessage: model.fieldErrors[.contactPerson],
                isDisabled: model.isSubmitting,
                submitLabel: .done
            )
        }
    }

    private var remarkCard: some View {
        formCard("备注") {
            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                MachineViewingFieldHeader(
                    title: "备注内容",
                    count: model.draft.remark.unicodeScalars.count,
                    maxLength: MachineViewingLimits.remarkMaxLength
                )
                MachineViewingTextArea(
                    placeholder: "选填，最多 100 字",
                    text: model.textBinding(for: \.remark, field: .remark),
                    maxLength: MachineViewingLimits.remarkMaxLength,
                    minHeight: 88,
                    isDisabled: model.isSubmitting
                )
                if let error = model.fieldErrors[.remark] {
                    QsInlineError(error)
                }
            }
        }
    }

    private var photoCard: some View {
        formCard("照片附件") {
            VStack(alignment: .leading, spacing: AppSpacing.md) {
                HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
                    Text("最多 3 张；支持 JPEG、PNG、WebP，单张不超过 10 MiB。")
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Text("\(model.draft.photos.count)/\(MachineViewingLimits.photoMaxCount)")
                        .font(AppTypography.caption.monospacedDigit())
                        .foregroundStyle(AppColor.titanium2Text)
                }

                ForEach(Array(model.draft.photos.enumerated()), id: \.element.id) { index, photo in
                    photoRow(photo, index: index, total: model.draft.photos.count)
                }

                PhotosPicker(
                    selection: $photoPickerItem,
                    matching: .images,
                    photoLibrary: .shared()
                ) {
                    HStack(spacing: AppSpacing.sm) {
                        if isPhotoBusy {
                            ProgressView()
                                .controlSize(.small)
                                .tint(AppColor.titanium)
                        }
                        else {
                            Image(systemName: "photo.badge.plus")
                                .font(.system(size: 15, weight: .semibold))
                        }
                        Text(photoAddTitle)
                            .font(AppTypography.secondary.weight(.medium))
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                    }
                    .foregroundStyle(canAddPhoto ? AppColor.brand : AppColor.titanium2)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .background(
                        AppColor.surface.opacity(0.6),
                        in: RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
                    )
                    .overlay {
                        RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
                            .strokeBorder(
                                canAddPhoto ? AppColor.brandBorder : AppColor.hair,
                                style: StrokeStyle(lineWidth: 1, dash: [5, 4])
                            )
                    }
                    .contentShape(Rectangle())
                }
                .disabled(!canAddPhoto)
                .accessibilityLabel(photoAddTitle)

                if let photoErrorMessage {
                    QsInlineError(photoErrorMessage)
                }
            }
        }
    }

    private var dayOptions: [Int] {
        MachineViewingLogic.viewingDayOptions(month: model.draft.month, now: Date())
    }

    private var canAddPhoto: Bool {
        !isBusy && model.remainingPhotoSlots > 0
    }

    private var photoAddTitle: String {
        if isPhotoBusy {
            return "正在上传照片…"
        }
        if model.remainingPhotoSlots <= 0 {
            return "已达 3 张上限"
        }
        return "添加照片（还可添加 \(model.remainingPhotoSlots) 张）"
    }

    private func photoRow(_ photo: MachineViewingDraftPhoto, index: Int, total: Int) -> some View {
        HStack(alignment: .center, spacing: AppSpacing.md) {
            Button {
                openPhoto(photo)
            } label: {
                ZStack {
                    if let localImage = model.localPreviews[photo.id] {
                        Image(uiImage: localImage)
                            .resizable()
                            .scaledToFill()
                    }
                    else if let remoteID = photo.mediaAssetID {
                        MachineViewingPhotoImageView(assetID: remoteID, store: photoStore)
                    }
                    else {
                        AppColor.tile
                        Image(systemName: "photo")
                            .foregroundStyle(AppColor.titanium2)
                    }
                }
                .frame(width: 76, height: 76)
                .clipShape(RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
                        .strokeBorder(AppColor.hair, lineWidth: 0.5)
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("查看第 \(index + 1) 张照片")

            VStack(alignment: .leading, spacing: AppSpacing.xs) {
                Toggle(isOn: Binding(
                    get: { photo.canTestRun },
                    set: { model.setCanTestRun(id: photo.id, isOn: $0) }
                )) {
                    Text("可试机")
                        .font(AppTypography.secondary)
                        .foregroundStyle(AppColor.ink)
                }
                .toggleStyle(.switch)
                .controlSize(.small)
                .disabled(model.isSubmitting)

                HStack(spacing: 0) {
                    Button {
                        model.movePhoto(id: photo.id, offset: -1)
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(index == 0 ? AppColor.titanium2 : AppColor.ink)
                            .frame(
                                width: AppControlSize.minimumTouchTarget,
                                height: AppControlSize.minimumTouchTarget
                            )
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(index == 0 || model.isSubmitting)
                    .accessibilityLabel("前移照片")

                    Button {
                        model.movePhoto(id: photo.id, offset: 1)
                    } label: {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(index == total - 1 ? AppColor.titanium2 : AppColor.ink)
                            .frame(
                                width: AppControlSize.minimumTouchTarget,
                                height: AppControlSize.minimumTouchTarget
                            )
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(index == total - 1 || model.isSubmitting)
                    .accessibilityLabel("后移照片")

                    Spacer(minLength: 0)

                    Button {
                        model.removePhoto(id: photo.id)
                    } label: {
                        HStack(spacing: AppSpacing.xs) {
                            Image(systemName: "trash")
                                .font(.system(size: 12, weight: .semibold))
                            Text("移除")
                                .font(AppTypography.caption.weight(.medium))
                        }
                        .foregroundStyle(AppColor.destructive)
                        .frame(minHeight: AppControlSize.minimumTouchTarget)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(model.isSubmitting)
                    .accessibilityLabel("移除第 \(index + 1) 张照片")
                }
            }
        }
        .padding(AppSpacing.sm)
        .background(
            AppColor.tile.opacity(0.6),
            in: RoundedRectangle(cornerRadius: AppRadius.innerTileLarge, style: .continuous)
        )
    }

    // MARK: - 底部操作栏

    private var footer: some View {
        MachineViewingCompactFooter {
            QsSecondaryButton("取消", isDisabled: isBusy) {
                dismiss()
            }
        } trailing: {
            QsPrimaryButton(
                model.submitTitle,
                isLoading: model.isSubmitting,
                isDisabled: isBusy
            ) {
                Task {
                    await submit()
                }
            }
        }
    }

    // MARK: - 组件与样式

    private func formCard<Content: View>(
        _ title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        QsContentCard(padding: AppSpacing.cardPaddingCompact) {
            VStack(alignment: .leading, spacing: AppSpacing.md) {
                Text(title)
                    .font(AppTypography.accountName)
                    .foregroundStyle(AppColor.ink)
                    .accessibilityAddTraits(.isHeader)
                content()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func fieldBlock<Content: View>(
        _ title: String,
        required: Bool = false,
        error: String?,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            MachineViewingFieldHeader(
                title: title,
                count: nil,
                maxLength: nil,
                isRequired: required
            )
            content()
            if let error {
                QsInlineError(error)
            }
        }
    }

    private func selectorLabel(_ title: String, isPlaceholder: Bool = false) -> some View {
        HStack(spacing: AppSpacing.xs) {
            Text(title)
                .font(AppTypography.secondary)
                .foregroundStyle(isPlaceholder ? AppColor.titanium : AppColor.ink)
                .lineLimit(1)
            Spacer(minLength: 0)
            Image(systemName: "chevron.down")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(AppColor.titanium2Text)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, AppSpacing.md)
        .frame(height: AppControlSize.minimumTouchTarget)
        .background(
            AppColor.tile,
            in: RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
                .strokeBorder(AppColor.hair, lineWidth: 0.75)
        }
    }

    // MARK: - 动作

    private func submit() async {
        if let saved = await model.submit() {
            onSaved(saved, model.editingRecord == nil)
            dismiss()
        }
    }

    @MainActor
    private func handlePhotoSelection(_ item: PhotosPickerItem) async {
        defer {
            photoPickerItem = nil
            isPreparingPhoto = false
        }
        guard model.remainingPhotoSlots > 0 else {
            return
        }
        isPreparingPhoto = true
        pickerError = nil
        do {
            guard let original = try await item.loadTransferable(type: Data.self) else {
                pickerError = "无法读取所选图片，请重试"
                return
            }
            let prepared = try MachineViewingPhotoPreparation.prepare(original)
            _ = await model.uploadPhoto(prepared)
        }
        catch let error as MachineViewingPhotoPreparationError {
            pickerError = error.message
        }
        catch is CancellationError {
            return
        }
        catch {
            pickerError = "无法读取所选图片，请重试"
        }
    }

    private func openPhoto(_ photo: MachineViewingDraftPhoto) {
        if let localImage = model.localPreviews[photo.id] {
            viewerTarget = MachineViewingFormPhotoTarget(id: photo.id, remoteAssetID: nil, localImage: localImage)
        }
        else if let remoteID = photo.mediaAssetID {
            viewerTarget = MachineViewingFormPhotoTarget(id: photo.id, remoteAssetID: remoteID, localImage: nil)
        }
    }
}

private struct MachineViewingFormPhotoTarget: Identifiable {
    let id: String
    let remoteAssetID: String?
    let localImage: UIImage?
}
