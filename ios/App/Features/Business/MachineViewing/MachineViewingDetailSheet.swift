import DesignSystem
import MachineViewing
import SwiftUI

/// 看机预约详情 Sheet：预约/客户/备注与照片/反馈/提交信息 + 状态与权限驱动的底部操作。
///
/// 使用 large detent 并固定头部与底部操作栏；顶部关闭圆与底部操作都走 `onAction`/`dismiss`，
/// 由列表页统一调度后续表单或状态操作，避免多层 Sheet 叠加。
struct MachineViewingDetailSheet: View {
    let viewing: MachineViewing
    let canUpdate: Bool
    let photoStore: MachineViewingPhotoStore
    let onAction: (MachineViewingAction) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var viewerTarget: MachineViewingDetailPhotoTarget?

    private var footerActions: [MachineViewingAction] {
        MachineViewingLogic.actions(for: viewing, canUpdate: canUpdate, now: Date())
            .filter { $0 != .detail }
    }

    var body: some View {
        ZStack {
            AirBackground()

            VStack(spacing: 0) {
                QsSheetGrabber()

                MachineViewingSheetHeader(
                    title: "看机预约详情",
                    subtitle: viewing.appointmentNo
                ) {
                    dismiss()
                }
                .padding(.horizontal, AppSpacing.pageHorizontal)
                .padding(.top, AppSpacing.md)
                .padding(.bottom, AppSpacing.md)

                Divider()
                    .overlay(AppColor.hair)

                ScrollView {
                    VStack(alignment: .leading, spacing: AppSpacing.cardGap) {
                        appointmentCard
                        customerCard
                        remarkAndPhotosCard
                        feedbackCard
                        submittedCard
                    }
                    .padding(.horizontal, AppSpacing.pageHorizontal)
                    .padding(.top, AppSpacing.md)
                    .padding(.bottom, AppSpacing.xl)
                }
                .scrollIndicators(.hidden)

                footer
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.hidden)
        .fullScreenCover(item: $viewerTarget) { target in
            MachineViewingPhotoViewerView(assetID: target.id, store: photoStore)
        }
    }

    // MARK: - 卡片

    private var appointmentCard: some View {
        detailCard("预约信息") {
            HStack(alignment: .center, spacing: AppSpacing.sm) {
                detailTitle("状态")
                Spacer(minLength: 0)
                QsStatusTag(viewing.status.title, tone: statusTone(viewing.status))
            }
            .frame(minHeight: 32)
            hairline
            detailRow("预约时间", MachineViewingLogic.formatFullTime(
                appointmentDate: viewing.appointmentDate,
                period: viewing.period,
                hour: viewing.hour
            ))
            hairline
            detailRow("看机地点", viewing.site.title)
            hairline
            detailRow("看机机型", viewing.machineType.title, showsHairline: false)
        }
    }

    private var customerCard: some View {
        detailCard("客户信息") {
            detailRow("客户姓名", viewing.customerName)
            hairline
            detailRow("客户电话", viewing.customerPhone ?? "未填写")
            hairline
            detailRow("业务对接人", viewing.contactPerson, showsHairline: false)
        }
    }

    private var remarkAndPhotosCard: some View {
        detailCard("备注与照片") {
            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                detailTitle("备注")
                if let remark = normalized(viewing.remark) {
                    Text(remark)
                        .font(AppTypography.secondary)
                        .foregroundStyle(AppColor.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(AppSpacing.md)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            AppColor.tile,
                            in: RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
                        )
                        .textSelection(.enabled)
                }
                else {
                    Text("未填写备注")
                        .font(AppTypography.secondary)
                        .foregroundStyle(AppColor.titanium)
                }
            }

            Rectangle()
                .fill(AppColor.hair)
                .frame(height: 0.5)
                .padding(.vertical, AppSpacing.xs)

            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                detailTitle("照片附件")
                if viewing.photos.isEmpty {
                    Text("未上传照片")
                        .font(AppTypography.secondary)
                        .foregroundStyle(AppColor.titanium)
                }
                else {
                    LazyVGrid(
                        columns: Array(repeating: GridItem(.flexible(), spacing: AppSpacing.sm), count: 3),
                        spacing: AppSpacing.sm
                    ) {
                        ForEach(Array(viewing.photos.enumerated()), id: \.element.id) { index, photo in
                            Button {
                                viewerTarget = MachineViewingDetailPhotoTarget(id: photo.mediaAssetID)
                            } label: {
                                ZStack {
                                    Color.clear
                                        .aspectRatio(1, contentMode: .fit)
                                    MachineViewingPhotoImageView(assetID: photo.mediaAssetID, store: photoStore)
                                }
                                .clipShape(RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous))
                                .overlay {
                                    RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
                                        .strokeBorder(AppColor.hair, lineWidth: 0.5)
                                }
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("查看第 \(index + 1) 张照片，\(photo.canTestRun ? "可试机" : "不可试机")")
                        }
                    }
                }
            }
        }
    }

    private var feedbackCard: some View {
        detailCard("反馈信息") {
            if let feedback = normalized(viewing.feedback) {
                Text(feedback)
                    .font(AppTypography.secondary)
                    .foregroundStyle(AppColor.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(AppSpacing.md)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        AppColor.tile,
                        in: RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
                    )
                    .textSelection(.enabled)
            }
            else {
                Text("暂无反馈")
                    .font(AppTypography.secondary)
                    .foregroundStyle(AppColor.titanium)
            }
        }
    }

    private var submittedCard: some View {
        detailCard("提交信息") {
            HStack(spacing: AppSpacing.sm) {
                Text(String(viewing.createdBy.name.prefix(1)))
                    .font(AppTypography.caption.weight(.semibold))
                    .foregroundStyle(AppColor.brand)
                    .frame(width: 32, height: 32)
                    .background(AppColor.brandWash, in: Circle())
                    .accessibilityHidden(true)

                Text(viewing.createdBy.name)
                    .font(AppTypography.secondary.weight(.medium))
                    .foregroundStyle(AppColor.ink)

                Spacer(minLength: 0)

                Text(MachineViewingLogic.formatDateTime(viewing.createdAt))
                    .font(AppTypography.caption.monospacedDigit())
                    .foregroundStyle(AppColor.titanium)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("提交人 \(viewing.createdBy.name)，提交时间 \(MachineViewingLogic.formatDateTime(viewing.createdAt))")
        }
    }

    // MARK: - 底部操作栏

    @ViewBuilder
    private var footer: some View {
        VStack(spacing: 0) {
            Divider()
                .overlay(AppColor.hair)

            if footerActions.isEmpty {
                QsSecondaryButton("关闭") {
                    dismiss()
                }
                .padding(.horizontal, AppSpacing.pageHorizontal)
                .padding(.top, AppSpacing.md)
                .padding(.bottom, AppSpacing.sm)
            }
            else {
                HStack(spacing: AppSpacing.sm) {
                    ForEach(footerActions) { action in
                        Button {
                            onAction(action)
                        } label: {
                            HStack(spacing: AppSpacing.xs) {
                                Image(systemName: action.systemImage)
                                    .font(.system(size: 12, weight: .semibold))
                                Text(action.title)
                                    .font(AppTypography.caption.weight(.medium))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.85)
                            }
                            .foregroundStyle(color(for: action))
                            .frame(maxWidth: .infinity, minHeight: AppControlSize.minimumTouchTarget)
                            .background(
                                AppColor.surface,
                                in: Capsule()
                            )
                            .overlay {
                                Capsule()
                                    .strokeBorder(borderColor(for: action), lineWidth: 0.75)
                            }
                            .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(action.title)
                    }
                }
                .padding(.horizontal, AppSpacing.pageHorizontal)
                .padding(.top, AppSpacing.md)
                .padding(.bottom, AppSpacing.sm)
            }
        }
        .background { QsSheetFooterBackdrop() }
    }

    private func color(for action: MachineViewingAction) -> Color {
        if action.isDestructive {
            return AppColor.destructive
        }
        if action == .manualNotify {
            return AppColor.ink
        }
        return AppColor.brand
    }

    private func borderColor(for action: MachineViewingAction) -> Color {
        if action.isDestructive {
            return AppColor.destructiveBorder
        }
        if action == .manualNotify {
            return AppColor.hair
        }
        return AppColor.brandBorder
    }

    // MARK: - 样式辅助

    private func detailCard<Content: View>(
        _ title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        QsContentCard(padding: AppSpacing.cardPaddingCompact) {
            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                Text(title)
                    .font(AppTypography.accountName)
                    .foregroundStyle(AppColor.ink)
                    .accessibilityAddTraits(.isHeader)
                content()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func detailTitle(_ title: String) -> some View {
        Text(title)
            .font(AppTypography.caption)
            .foregroundStyle(AppColor.titanium)
    }

    private func detailRow(
        _ title: String,
        _ value: String,
        showsHairline: Bool = true
    ) -> some View {
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: AppSpacing.md) {
                Text(title)
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium)
                Spacer(minLength: AppSpacing.sm)
                Text(value)
                    .font(AppTypography.secondary.weight(.medium))
                    .foregroundStyle(AppColor.ink)
                    .multilineTextAlignment(.trailing)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(minHeight: 32)
            .accessibilityElement(children: .combine)

            if showsHairline {
                hairline
            }
        }
    }

    private var hairline: some View {
        Rectangle()
            .fill(AppColor.hair)
            .frame(height: 0.5)
    }

    private func normalized(_ value: String?) -> String? {
        guard let value else {
            return nil
        }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private func statusTone(_ status: MachineViewingStatus) -> QsStatusTagTone {
        switch status {
        case .pendingAppointment: .warning
        case .appointed: .info
        case .feedbackGiven: .success
        case .cancelled: .neutral
        }
    }
}

private struct MachineViewingDetailPhotoTarget: Identifiable {
    let id: String
}
