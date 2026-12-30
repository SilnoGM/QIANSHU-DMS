import DesignSystem
import OceanContainers
import SwiftUI

/// 海运柜次明细修改定位（抽屉标题、柜次名、明细与修改类型）。
struct OceanContainerChangeTarget: Identifiable, Equatable {
    let containerID: String
    let containerName: String
    let lineID: String
    let kind: OceanContainerChangeKind

    var id: String {
        "\(containerID)|\(lineID)|\(kind.rawValue)"
    }
}

/// 海运柜次木架补报弹窗定位（保留柜次与明细标识用于去重）。
struct OceanContainerPackagingTarget: Identifiable, Equatable {
    let containerID: String
    let lineID: String
    let target: PackagingCostTarget

    var id: String {
        "\(containerID)|\(lineID)"
    }
}

/// 海运柜次明细修改抽屉：编辑/取消确认 → 核对并复制通知 → 发送确认 → 完成与撤销。
///
/// 复制通知与发送确认独立于写入；未知结果重试复用冻结请求与幂等键，冲突后必须重新读取最新明细。
struct OceanContainerChangeSheet: View {
    let target: OceanContainerChangeTarget
    let service: (any OceanContainersServing)?
    let onUnauthorized: @MainActor () -> Void
    let onClosed: @MainActor (OceanContainerLine?, String?) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var model: OceanContainerChangeModel
    @State private var toastMessage: String?
    @State private var toastTask: Task<Void, Never>?

    init(
        target: OceanContainerChangeTarget,
        service: (any OceanContainersServing)?,
        onUnauthorized: @escaping @MainActor () -> Void,
        onClosed: @escaping @MainActor (OceanContainerLine?, String?) -> Void
    ) {
        self.target = target
        self.service = service
        self.onUnauthorized = onUnauthorized
        self.onClosed = onClosed
        _model = State(initialValue: OceanContainerChangeModel(
            containerID: target.containerID,
            lineID: target.lineID,
            containerName: target.containerName,
            kind: target.kind,
            service: service,
            onUnauthorized: onUnauthorized,
            onClosed: onClosed
        ))
    }

    var body: some View {
        SalesOrderActionSheetScaffold(
            title: target.kind.title,
            subtitle: target.containerName,
            isCloseDisabled: !model.canClose,
            maxContentHeight: 640,
            maxSheetHeight: 860,
            onClose: {
                model.close()
            }
        ) {
            content
        } footer: {
            footer
        }
        .task {
            await model.loadLatest()
        }
        .onDisappear {
            toastTask?.cancel()
            if !model.isCloseRequested {
                model.close()
            }
        }
    }

    // MARK: - 内容

    @ViewBuilder
    private var content: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            if let toastMessage {
                SalesOrderFormNotice(style: .success, message: toastMessage)
            }
            errorSection
            if model.isLoading, model.line == nil {
                QsLoadingView("正在读取最新明细…")
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, AppSpacing.xl)
            }
            else if let loadError = model.loadErrorMessage, model.line == nil {
                QsErrorBanner(loadError, retryTitle: "重试", onRetry: {
                    Task { await model.loadLatest() }
                })
            }
            else if let line = model.line {
                summaryCard(line)
                OceanChangeStepIndicator(
                    titles: model.stepTitles,
                    currentIndex: model.displayStepIndex,
                    isFinished: model.step == 3
                )
                stepBody(line)
            }
        }
        .padding(.horizontal, AppSpacing.pageHorizontal)
        .padding(.top, AppSpacing.sm)
        .padding(.bottom, AppSpacing.xl)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func summaryCard(_ line: OceanContainerLine) -> some View {
        QsContentCard(padding: 14, cornerRadius: 16) {
            HStack(alignment: .firstTextBaseline, spacing: AppSpacing.md) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("柜次")
                        .font(AppTypography.captionSmall)
                        .foregroundStyle(AppColor.titanium2Text)
                    Text(target.containerName)
                        .font(AppTypography.secondary.weight(.semibold))
                        .foregroundStyle(AppColor.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: AppSpacing.sm)
                VStack(alignment: .trailing, spacing: 3) {
                    Text("唛头")
                        .font(AppTypography.captionSmall)
                        .foregroundStyle(AppColor.titanium2Text)
                    Text(OceanContainerLogic.displayText(line.oceanShippingMarkText))
                        .font(AppTypography.captionData.weight(.semibold))
                        .foregroundStyle(OceanContainerLogic.nonEmpty(line.oceanShippingMarkText) == nil ? AppColor.titanium2Text : AppColor.brand)
                        .multilineTextAlignment(.trailing)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    @ViewBuilder
    private func stepBody(_ line: OceanContainerLine) -> some View {
        if model.step == 0, !model.isCancellation {
            switch target.kind {
            case .recipient:
                recipientEditor
            case .cod:
                codEditor(line)
            case .cancelCOD:
                EmptyView()
            }
        }
        else if model.intent != nil || model.isCancellation {
            stepSummary(line)
        }
    }

    private var recipientEditor: some View {
        VStack(alignment: .leading, spacing: AppSpacing.md) {
            Text(OceanContainerChangeLogic.editHint)
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium)
                .fixedSize(horizontal: false, vertical: true)
            OceanChangeFieldView(
                title: "客户姓名",
                isModified: model.changedRecipientFields.contains(.recipientName),
                isLocked: model.isLocked,
                text: Binding(
                    get: { model.draft.recipientName },
                    set: { model.updateRecipientName($0) }
                ),
                placeholder: "请输入客户姓名",
                keyboardType: .default,
                maxLength: OceanContainerChangeField.recipientName.limit
            )
            OceanChangeFieldView(
                title: "客户电话",
                isModified: model.changedRecipientFields.contains(.recipientPhone),
                isLocked: model.isLocked,
                text: Binding(
                    get: { model.draft.recipientPhone },
                    set: { model.updateRecipientPhone($0) }
                ),
                placeholder: "请输入客户电话",
                keyboardType: .phonePad,
                maxLength: OceanContainerChangeField.recipientPhone.limit
            )
            OceanChangeFieldView(
                title: "收件地址",
                isModified: model.changedRecipientFields.contains(.recipientAddress),
                isLocked: model.isLocked,
                text: Binding(
                    get: { model.draft.recipientAddress },
                    set: { model.updateRecipientAddress($0) }
                ),
                placeholder: "请输入收件地址",
                multiline: true,
                maxLength: OceanContainerChangeField.recipientAddress.limit
            )
            OceanChangeFieldView(
                title: "备注",
                isModified: model.changedRecipientFields.contains(.remark),
                isLocked: model.isLocked,
                text: Binding(
                    get: { model.draft.remark },
                    set: { model.updateRemark($0) }
                ),
                placeholder: "请输入备注（选填）",
                multiline: true,
                maxLength: OceanContainerChangeField.remark.limit
            )
        }
    }

    private func codEditor(_ line: OceanContainerLine) -> some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            Text(OceanContainerChangeLogic.editHint)
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium)
                .fixedSize(horizontal: false, vertical: true)
            let shape = RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
            HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
                Text("当前代收款")
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium)
                Spacer(minLength: 0)
                if OceanContainerLogic.nonEmpty(line.codAmountTwd) == nil {
                    Text("无代收")
                        .font(AppTypography.secondary.weight(.medium))
                        .foregroundStyle(AppColor.ink)
                }
                else {
                    Text(OceanContainerLogic.displayAmount(line.codAmountTwd, currencyCode: "TWD"))
                        .font(AppTypography.secondary.weight(.semibold).monospacedDigit())
                        .foregroundStyle(AppColor.ink)
                }
            }
            .padding(.horizontal, AppSpacing.md)
            .padding(.vertical, AppSpacing.md)
            .background(AppColor.tile, in: shape)
            .overlay {
                shape.strokeBorder(AppColor.hair, lineWidth: 0.75)
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("新代收金额（TWD）")
                    .font(AppTypography.fieldLabel)
                    .foregroundStyle(AppColor.ink)
                TextField("0.00", text: Binding(
                    get: { model.draft.codAmountTwd ?? "" },
                    set: { model.updateCodAmount($0) }
                ))
                .font(AppTypography.body.monospacedDigit())
                .foregroundStyle(AppColor.ink)
                .keyboardType(.decimalPad)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .disabled(model.isLocked)
                .padding(.horizontal, AppSpacing.sm)
                .frame(maxWidth: .infinity, minHeight: AppControlSize.inputHeight, alignment: .leading)
                .background(AppColor.tile, in: shape)
                .overlay {
                    shape.strokeBorder(AppColor.hair, lineWidth: 1)
                }
                .opacity(model.isLocked ? 0.55 : 1)
                .accessibilityLabel("新代收金额（TWD）")
                Text("保留两位小数；填写 0 表示零元，清空表示取消代收。")
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    @ViewBuilder
    private func stepSummary(_ line: OceanContainerLine) -> some View {
        let rows = displayDiff(line)
        VStack(alignment: .leading, spacing: AppSpacing.md) {
            if model.isCancellation, model.step < 2 {
                VStack(alignment: .leading, spacing: 4) {
                    Text(OceanContainerChangeLogic.cancelQuestion)
                        .font(AppTypography.secondary.weight(.semibold))
                        .foregroundStyle(AppColor.ink)
                    Text(OceanContainerChangeLogic.cancelHint)
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            else if model.step == 1 {
                HStack(alignment: .top, spacing: AppSpacing.sm) {
                    Image(systemName: "info.circle")
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium)
                        .padding(.top, 2)
                        .accessibilityHidden(true)
                    Text(OceanContainerChangeLogic.sendHint)
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            else if model.step == 2 || model.step == 3 {
                changeStatusHeader
            }

            if target.kind == .recipient {
                recipientDiffCard(rows: rows)
            }
            else {
                codDiffCard(rows: rows)
            }

            if model.step == 3 {
                Text(successHintText)
                    .font(AppTypography.secondary.weight(.medium))
                    .foregroundStyle(AppColor.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel(successHintText)
            }
        }
    }

    private var changeStatusHeader: some View {
        let isSuccess = model.step == 3
        let title: String = if isSuccess {
            model.isCancellation
                ? OceanContainerChangeLogic.cancelSavedMessage
                : OceanContainerChangeLogic.savedMessage
        }
        else {
            OceanContainerChangeLogic.confirmSentTitle
        }
        let hint = isSuccess
            ? OceanContainerChangeLogic.savedSummaryMessage
            : OceanContainerChangeLogic.confirmSentHint
        return HStack(alignment: .top, spacing: AppSpacing.md) {
            Image(systemName: isSuccess ? "checkmark" : "paperplane.fill")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(AppColor.brand)
                .frame(width: 36, height: 36)
                .background(AppColor.brandWash, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(AppTypography.secondary.weight(.semibold))
                    .foregroundStyle(AppColor.ink)
                Text(hint)
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var successHintText: String {
        if let countdown = model.countdown {
            return "\(OceanContainerChangeLogic.successHintPrefix)\(countdown)\(OceanContainerChangeLogic.successHintSuffix)"
        }
        return OceanContainerChangeLogic.undoPausedHint
    }

    private func displayDiff(_ line: OceanContainerLine) -> [OceanContainerChangeDiffRow] {
        var rows: [OceanContainerChangeDiffRow]
        if model.isCancellation, model.step < 2 {
            rows = [OceanContainerChangeDiffRow(
                key: .codAmountTwd,
                title: OceanContainerChangeDiffKey.codAmountTwd.title,
                before: line.codAmountTwd,
                after: "0.00"
            )]
        }
        else {
            rows = model.diff
        }
        guard model.step == 3, let result = model.result else {
            return rows
        }
        return rows.map { row in
            let after: String? = switch row.key {
            case .recipientName: result.line.recipientName
            case .recipientPhone: result.line.recipientPhone
            case .recipientAddress: result.line.recipientAddress
            case .remark: result.line.remark
            case .codAmountTwd: result.line.codAmountTwd
            }
            return OceanContainerChangeDiffRow(
                key: row.key,
                title: row.title,
                before: row.before,
                after: after
            )
        }
    }

    private func recipientDiffCard(rows: [OceanContainerChangeDiffRow]) -> some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        return VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                if index > 0 {
                    Rectangle()
                        .fill(AppColor.hair)
                        .frame(height: 0.5)
                }
                VStack(alignment: .leading, spacing: AppSpacing.sm) {
                    Text(row.title)
                        .font(AppTypography.fieldLabel)
                        .foregroundStyle(AppColor.ink)
                    if model.step != 3 {
                        diffValueBlock(
                            label: "修改前",
                            value: row.before ?? "—",
                            emphasized: false
                        )
                    }
                    diffValueBlock(
                        label: "修改后",
                        value: row.after ?? OceanContainerChangeLogic.clearedText,
                        emphasized: true
                    )
                }
                .padding(.horizontal, AppSpacing.md)
                .padding(.vertical, AppSpacing.md)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(index % 2 == 1 ? AppColor.brandWash.opacity(0.45) : Color.clear)
            }
        }
        .background(AppColor.surface, in: shape)
        .overlay {
            shape.strokeBorder(AppColor.hair, lineWidth: 0.75)
        }
    }

    private func codDiffCard(rows: [OceanContainerChangeDiffRow]) -> some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            ForEach(rows) { row in
                if model.step != 3 {
                    codDiffBox(
                        label: "修改前",
                        value: codDisplayValue(row.before, emptyText: OceanContainerChangeLogic.noCodText),
                        highlighted: false
                    )
                    Image(systemName: "arrow.down")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(AppColor.titanium2Text)
                        .frame(maxWidth: .infinity)
                        .accessibilityHidden(true)
                }
                codDiffBox(
                    label: "修改后",
                    value: codAfterDisplay(row.after),
                    highlighted: true
                )
            }
        }
    }

    private func codAfterDisplay(_ value: String?) -> String {
        if model.isCancellation, value == "0.00" {
            return OceanContainerChangeLogic.cancelledAmountText
        }
        if let value {
            return OceanContainerLogic.displayAmount(value, currencyCode: "TWD")
        }
        return "取消代收"
    }

    private func codDisplayValue(_ value: String?, emptyText: String) -> String {
        guard let value else { return emptyText }
        return OceanContainerLogic.displayAmount(value, currencyCode: "TWD")
    }

    private func codDiffBox(label: String, value: String, highlighted: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
        return VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(AppTypography.captionSmall)
                .foregroundStyle(AppColor.titanium2Text)
            Text(value)
                .font(AppTypography.secondary.weight(highlighted ? .semibold : .regular).monospacedDigit())
                .foregroundStyle(highlighted ? AppColor.brand : AppColor.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, AppSpacing.md)
        .padding(.vertical, AppSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(highlighted ? AppColor.brandWash : AppColor.tile, in: shape)
        .overlay {
            shape.strokeBorder(highlighted ? AppColor.brandBorder : AppColor.hair, lineWidth: 0.75)
        }
    }

    private func diffValueBlock(label: String, value: String, emphasized: Bool) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(AppTypography.captionSmall)
                .foregroundStyle(AppColor.titanium2Text)
            Text(value)
                .font(emphasized ? AppTypography.secondary.weight(.medium) : AppTypography.secondary)
                .foregroundStyle(emphasized ? AppColor.ink : AppColor.titanium)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var errorSection: some View {
        if let error = model.errorMessage {
            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                SalesOrderFormNotice(style: .danger, message: error)
                if model.needsReload {
                    QsSecondaryButton("重新读取", isLoading: model.isLoading, isDisabled: model.isBusy) {
                        Task { await model.loadLatest() }
                    }
                    .accessibilityLabel("重新读取最新明细")
                }
            }
        }
    }

    // MARK: - 底部操作

    @ViewBuilder
    private var footer: some View {
        if model.line == nil || model.isLoading {
            QsSheetFooterBar {
                QsSecondaryButton("关闭", isDisabled: !model.canClose) {
                    model.close()
                }
                .padding(.horizontal, AppSpacing.pageHorizontal)
                .padding(.top, AppSpacing.md)
                .padding(.bottom, AppSpacing.sm)
            }
        }
        else if model.step == 3 {
            QsSheetFooter(leadingFraction: 0.5) {
                QsDestructiveButton(
                    "撤销更改",
                    isLoading: model.isUndoing,
                    isDisabled: !model.canUndo
                ) {
                    Task { await model.undo() }
                }
            } trailing: {
                QsSecondaryButton(
                    closeButtonTitle,
                    isDisabled: model.isBusy || model.isUndoPending
                ) {
                    model.close()
                }
            }
        }
        else if model.step == 2 {
            QsSheetFooter(leadingFraction: 0.5) {
                QsSecondaryButton(
                    "未发送，取消更改",
                    isDisabled: model.isBusy || model.isPending
                ) {
                    model.close()
                }
            } trailing: {
                QsPrimaryButton(
                    "已发送，确认更改",
                    isLoading: model.isSaving,
                    isDisabled: !model.canSave
                ) {
                    Task { await model.save() }
                }
            }
        }
        else if model.isCancellation {
            QsSheetFooter {
                QsSecondaryButton("关闭", isDisabled: !model.canClose) {
                    model.close()
                }
            } trailing: {
                QsPrimaryButton(
                    OceanContainerChangeLogic.cancelConfirmCopyButton,
                    systemImage: "doc.on.doc",
                    isDisabled: model.isLocked
                ) {
                    copyCancellation()
                }
            }
        }
        else if model.step == 1 {
            QsSheetFooterBar {
                HStack(spacing: AppSpacing.sm) {
                    QsSecondaryButton("关闭", isDisabled: !model.canClose) {
                        model.close()
                    }
                    .frame(width: 76)
                    QsSecondaryButton("返回修改", isDisabled: model.isLocked) {
                        model.edit()
                    }
                    QsPrimaryButton(
                        "复制修改",
                        systemImage: "doc.on.doc",
                        isDisabled: model.isLocked
                    ) {
                        copyNotice()
                    }
                }
                .padding(.horizontal, AppSpacing.pageHorizontal)
                .padding(.top, AppSpacing.md)
                .padding(.bottom, AppSpacing.sm)
            }
        }
        else {
            QsSheetFooter {
                QsSecondaryButton("关闭", isDisabled: !model.canClose) {
                    model.close()
                }
            } trailing: {
                QsPrimaryButton("核对修改", isDisabled: model.isLocked) {
                    model.review()
                }
            }
        }
    }

    private var closeButtonTitle: String {
        if let countdown = model.countdown {
            return "关闭（\(countdown)秒）"
        }
        return "关闭"
    }

    // MARK: - 操作

    private func copyNotice() {
        guard model.copyNotice() else { return }
        showToast(OceanContainerChangeLogic.copiedMessage)
    }

    private func copyCancellation() {
        guard model.copyCancellation() else { return }
        showToast(OceanContainerChangeLogic.copiedMessage)
    }

    private func showToast(_ message: String) {
        toastTask?.cancel()
        toastMessage = message
        toastTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled else { return }
            if toastMessage == message {
                toastMessage = nil
            }
        }
    }
}

/// 修改流程步骤指示器：完成/当前/未开始三态，成功页全部显示完成勾选。
private struct OceanChangeStepIndicator: View {
    let titles: [String]
    let currentIndex: Int
    let isFinished: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(Array(titles.enumerated()), id: \.offset) { index, title in
                VStack(spacing: 5) {
                    circle(at: index)
                    Text(title)
                        .font(AppTypography.captionSmall.weight(index == currentIndex && !isFinished ? .semibold : .regular))
                        .foregroundStyle(labelColor(at: index))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                .frame(maxWidth: .infinity)
                if index < titles.count - 1 {
                    Rectangle()
                        .fill(index < currentIndex || isFinished ? AppColor.brand : AppColor.hair)
                        .frame(height: 2)
                        .padding(.top, 10)
                        .frame(maxWidth: 28)
                        .accessibilityHidden(true)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("当前步骤：第 \(min(currentIndex + 1, titles.count)) 步，共 \(titles.count) 步，\(titles[min(currentIndex, titles.count - 1)])")
    }

    private func circle(at index: Int) -> some View {
        let isCompleted = isFinished || index < currentIndex
        let isCurrent = !isFinished && index == currentIndex
        return ZStack {
            Circle()
                .fill(isCurrent ? AppColor.brand : (isCompleted ? AppColor.brandWash : AppColor.tile))
                .overlay {
                    Circle()
                        .strokeBorder(
                            isCurrent ? Color.clear : (isCompleted ? AppColor.brandBorder : AppColor.hair),
                            lineWidth: 1
                        )
                }
            if isCompleted {
                Image(systemName: "checkmark")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(AppColor.brand)
            }
            else {
                Text("\(index + 1)")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(isCurrent ? AppColor.onBrand : AppColor.titanium2Text)
            }
        }
        .frame(width: 22, height: 22)
        .accessibilityHidden(true)
    }

    private func labelColor(at index: Int) -> Color {
        if isFinished || index <= currentIndex {
            return index == currentIndex || isFinished ? AppColor.ink : AppColor.titanium
        }
        return AppColor.titanium2Text
    }
}

/// 修改收件人字段：标签 + 已修改标记 + 单行/多行输入。
private struct OceanChangeFieldView: View {
    let title: String
    let isModified: Bool
    let isLocked: Bool
    @Binding var text: String
    var placeholder: String = ""
    var keyboardType: UIKeyboardType = .default
    var multiline = false
    let maxLength: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
                Text(title)
                    .font(AppTypography.fieldLabel)
                    .foregroundStyle(AppColor.ink)
                if isModified {
                    Text("已修改")
                        .font(AppTypography.captionSmall.weight(.medium))
                        .foregroundStyle(AppColor.brand)
                }
                Spacer(minLength: 0)
            }
            if multiline {
                SalesOrderActionTextArea(
                    placeholder: placeholder,
                    text: $text,
                    maxLength: maxLength,
                    minHeight: 76,
                    isDisabled: isLocked
                )
            }
            else {
                TextField(placeholder, text: $text)
                    .font(AppTypography.body)
                    .foregroundStyle(AppColor.ink)
                    .keyboardType(keyboardType)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .disabled(isLocked)
                    .padding(.horizontal, AppSpacing.sm)
                    .frame(maxWidth: .infinity, minHeight: AppControlSize.inputHeight, alignment: .leading)
                    .background(
                        AppColor.tile,
                        in: RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
                    )
                    .overlay {
                        RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
                            .strokeBorder(AppColor.hair, lineWidth: 1)
                    }
                    .opacity(isLocked ? 0.55 : 1)
                    .accessibilityLabel(title)
            }
        }
    }
}
