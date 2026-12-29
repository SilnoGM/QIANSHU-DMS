import Auth
import DesignSystem
import PurchaseOrders
import SwiftUI
import UIKit

/// 采购单审核流程页：读取最新详情与审核上下文、生成/核对图片草稿、审核通过或驳回。
///
/// 审核通过前必须存在与当前订单版本匹配的图片草稿 PNG 预览；驳回单独弹窗填写必填原因。
/// 失败或版本冲突会重载最新状态并保留错误提示，结果未知时禁止盲目重复提交。
struct PurchaseOrderReviewView: View {
    let orderID: String
    let session: AppSession
    let context: AuthContext
    let onCompleted: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var model: PurchaseOrderReviewModel
    @State private var approveReason = ""
    @State private var isRejectPresented = false
    @State private var isCopyInfoPresented = false
    @State private var isImageViewerPresented = false
    @State private var isApproveSubmitting = false
    @State private var didComplete = false
    @State private var copiedOrderNo = false
    @State private var copyTask: Task<Void, Never>?

    private static let cardCornerRadius: CGFloat = 16

    init(
        orderID: String,
        session: AppSession,
        context: AuthContext,
        onCompleted: @escaping (String) -> Void
    ) {
        self.orderID = orderID
        self.session = session
        self.context = context
        self.onCompleted = onCompleted
        _model = State(initialValue: PurchaseOrderReviewModel(
            orderID: orderID,
            service: session.purchaseOrderReviews,
            permissions: context.permissions,
            onUnauthorized: { @MainActor in
                session.handleSessionExpiry()
            }
        ))
    }

    var body: some View {
        ZStack {
            AirBackground()

            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if model.isInitialLoading, model.detail == nil {
                        QsLoadingView("正在加载采购审核详情…")
                            .frame(maxWidth: .infinity)
                            .padding(.top, AppSpacing.xxl)
                    }
                    else if let detail = model.detail {
                        noticesSection
                        if let error = model.errorMessage {
                            QsErrorBanner(error, onRetry: {
                                Task { await model.refresh() }
                            })
                        }
                        overviewCard(detail)
                        reviewResultCard(detail)
                        amountCard(detail)
                        if !detail.lines.isEmpty {
                            linesSection(detail)
                        }
                        if !detail.parts.isEmpty {
                            partsSection(detail)
                        }
                        if model.terminalNotice == nil {
                            reviewImageSection(detail)
                            reviewReasonSection
                        }
                    }
                    else if let error = model.loadErrorMessage {
                        QsEmptyState(
                            title: "采购单详情加载失败",
                            message: error,
                            systemImage: "exclamationmark.triangle",
                            actionTitle: "重试",
                            action: {
                                Task { await model.refresh() }
                            }
                        )
                        .padding(.top, AppSpacing.xl)
                    }
                    else {
                        QsLoadingView("正在加载采购审核详情…")
                            .frame(maxWidth: .infinity)
                            .padding(.top, AppSpacing.xxl)
                    }
                }
                .padding(.horizontal, AppSpacing.pageHorizontal)
                .padding(.top, AppSpacing.sm)
                .padding(.bottom, AppSpacing.xxl)
            }
            .scrollIndicators(.hidden)
            .scrollEdgeEffectStyle(.soft, for: .top)
            .refreshable {
                await model.refresh()
            }
        }
        .safeAreaBar(edge: .top, spacing: 0) {
            topBar
        }
        .safeAreaBar(edge: .bottom, spacing: 0) {
            bottomActionBar
        }
        .toolbar(.hidden, for: .navigationBar)
        .navigationBarBackButtonHidden(true)
        .qsEnablesInteractivePopGesture()
        .task {
            await model.loadInitialIfNeeded()
        }
        .sheet(isPresented: $isRejectPresented, onDismiss: {
            if let message = model.completionMessage {
                finishCompletion(message)
            }
        }) {
            PurchaseOrderReviewRejectSheet(
                orderNo: model.detail?.orderNo ?? ""
            ) { reason in
                await model.reject(reason: reason)
            }
        }
        .sheet(isPresented: $isCopyInfoPresented) {
            if let detail = model.detail {
                PurchaseOrderCopyInfoSheet(
                    detail: detail,
                    previewImage: model.previewImage,
                    draft: model.imageDraft,
                    isPendingReview: model.isPendingReview,
                    imageError: model.imageErrorMessage
                )
            }
        }
        .fullScreenCover(isPresented: $isImageViewerPresented) {
            if let image = model.previewImage {
                PurchaseOrderReviewImageViewer(image: image)
            }
        }
        .onChange(of: model.completionMessage) { _, message in
            guard let message else { return }
            // 驳回成功时弹窗仍在展示，由 onDismiss 在弹窗关闭后再返回列表，避免同时 dismiss 冲突。
            if !isRejectPresented {
                finishCompletion(message)
            }
        }
        .onDisappear {
            copyTask?.cancel()
        }
    }

    // MARK: - 顶部与底部

    private var topBar: some View {
        ZStack {
            Text("采购审核")
                .font(AppTypography.sectionTitle.weight(.medium))
                .foregroundStyle(AppColor.ink)
                .accessibilityAddTraits(.isHeader)

            HStack {
                QsGlassIconButton(systemImage: "chevron.left", accessibilityLabel: "返回") {
                    dismiss()
                }
                Spacer(minLength: 0)
                if model.detail != nil {
                    QsGlassIconButton(
                        systemImage: "doc.on.doc",
                        accessibilityLabel: "复制采购信息",
                        isDisabled: model.isBusy || model.isLoading
                    ) {
                        isCopyInfoPresented = true
                    }
                }
            }
        }
        .padding(.horizontal, AppSpacing.pageHorizontal)
        .padding(.vertical, AppSpacing.sm)
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private var bottomActionBar: some View {
        if let detail = model.detail, detail.orderStatus == .pendingReview {
            QsSheetFooter {
                QsDestructiveButton(
                    "驳回",
                    systemImage: "xmark.circle",
                    isDisabled: !model.canReject || isApproveSubmitting
                ) {
                    isRejectPresented = true
                }
            } trailing: {
                QsPrimaryButton(
                    "审核通过",
                    systemImage: "checkmark.seal",
                    isLoading: isApproveSubmitting,
                    isDisabled: !model.canApprove || isApproveSubmitting
                ) {
                    Task {
                        isApproveSubmitting = true
                        await model.approve(reason: approveReason)
                        isApproveSubmitting = false
                    }
                }
            }
        }
    }

    private func finishCompletion(_ message: String) {
        guard !didComplete else { return }
        didComplete = true
        onCompleted(message)
        dismiss()
    }

    // MARK: - 顶部提示

    @ViewBuilder
    private var noticesSection: some View {
        if let notice = model.terminalNotice {
            SalesOrderFormNotice(
                style: model.detail?.isRejected == true || model.detail?.orderStatus == .cancelled
                    ? .warning
                    : .success,
                message: notice
            )
        }
        if let reviewContext = model.reviewContext, !reviewContext.available, model.isPendingReview {
            SalesOrderFormNotice(style: .warning, message: reviewContext.blockedMessage)
        }
    }

    // MARK: - 概览与审核结果

    private func overviewCard(_ detail: PurchaseOrderDetail) -> some View {
        let status = PurchaseOrdersPresentation.orderStatus(
            detail.orderStatus,
            isRejected: detail.isRejected
        )
        let fulfillment = PurchaseOrdersPresentation.fulfillmentStatus(detail.fulfillmentStatus)
        let payment = PurchaseOrdersPresentation.paymentStatus(detail.paymentStatus)
        return QsContentCard(
            padding: AppSpacing.cardPaddingCompact,
            cornerRadius: Self.cardCornerRadius
        ) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .center, spacing: AppSpacing.sm) {
                    Button {
                        copyOrderNo(detail.orderNo)
                    } label: {
                        HStack(spacing: 6) {
                            Text(detail.orderNo)
                                .font(AppTypography.sectionTitle)
                                .foregroundStyle(AppColor.ink)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                            Image(systemName: copiedOrderNo ? "checkmark" : "square.on.square")
                                .font(.system(size: 14, weight: copiedOrderNo ? .semibold : .medium))
                                .foregroundStyle(copiedOrderNo ? AppColor.brand : AppColor.titanium)
                        }
                        .frame(minHeight: AppControlSize.minimumTouchTarget)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(copiedOrderNo ? "已复制采购单号" : "复制采购单号")

                    Spacer(minLength: 0)

                    PurchaseOrderStatusBadge(title: status.title, tone: status.tone)
                }

                HStack(spacing: 6) {
                    PurchaseOrderMicroTag(
                        title: detail.purchaseType.title,
                        style: detail.purchaseType == .salesLinked ? .brand : .info
                    )
                    PurchaseOrderMicroTag(title: fulfillment.title, style: fulfillmentStyle(detail.fulfillmentStatus))
                    PurchaseOrderMicroTag(title: payment.title, style: paymentStyle(detail.paymentStatus))
                }

                Rectangle()
                    .fill(AppColor.hair)
                    .frame(height: 0.5)

                VStack(alignment: .leading, spacing: 8) {
                    detailInfoRow("供应商", detail.supplier.label)
                    detailInfoRow("来源销售单", detail.sourceSalesOrderDisplayNo, monospaced: true)
                    detailInfoRow("客户", detail.customerDisplayName)
                    detailInfoRow("下单日期", PurchaseOrdersFormatting.formatOrderDate(detail.orderDate), monospaced: true)
                    detailInfoRow("采购人", detail.createdBy.displayName)
                    if !detail.shippingMarksDisplay.isEmpty {
                        detailInfoRow("唛头", detail.shippingMarksDisplay.joined(separator: " / "), monospaced: true)
                    }
                    if let remark = trimmed(detail.remark) {
                        detailInfoRow("备注", remark)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func reviewResultCard(_ detail: PurchaseOrderDetail) -> some View {
        if let rejection = detail.rejection {
            reviewResultContent(
                title: "审核驳回",
                systemImage: "xmark.circle.fill",
                color: AppColor.destructive,
                actor: rejection.rejectedBy,
                timestamp: rejection.rejectedAt,
                reason: rejection.reason
            )
        }
        else if let summary = detail.reviewSummary {
            let approved = summary.decision == .approved
            reviewResultContent(
                title: summary.decision.title,
                systemImage: approved ? "checkmark.seal.fill" : "xmark.circle.fill",
                color: approved ? AppColor.brand : AppColor.destructive,
                actor: summary.reviewedBy,
                timestamp: summary.reviewedAt,
                reason: summary.reason
            )
        }
    }

    private func reviewResultContent(
        title: String,
        systemImage: String,
        color: Color,
        actor: PurchaseOrderActor,
        timestamp: Date,
        reason: String?
    ) -> some View {
        QsContentCard(
            padding: AppSpacing.cardPaddingCompact,
            cornerRadius: Self.cardCornerRadius
        ) {
            HStack(alignment: .top, spacing: AppSpacing.sm) {
                Image(systemName: systemImage)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(color)
                    .frame(width: 30, height: 30)
                    .background(color.opacity(0.12), in: Circle())
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 5) {
                    HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
                        Text(title)
                            .font(AppTypography.secondary.weight(.semibold))
                            .foregroundStyle(AppColor.ink)
                        Spacer(minLength: 0)
                        Text(PurchaseOrdersFormatting.formatDateTime(timestamp))
                            .font(AppTypography.caption.monospacedDigit())
                            .foregroundStyle(AppColor.titanium2Text)
                            .lineLimit(1)
                    }
                    Text("审核人：\(actor.displayName)")
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium)
                    if let reasonText = trimmed(reason) {
                        Text("原因：\(reasonText)")
                            .font(AppTypography.caption)
                            .foregroundStyle(AppColor.titanium)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }

    // MARK: - 金额

    private func amountCard(_ detail: PurchaseOrderDetail) -> some View {
        QsContentCard(
            padding: AppSpacing.cardPaddingCompact,
            cornerRadius: Self.cardCornerRadius
        ) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("金额")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(AppColor.titanium)
                    Spacer(minLength: 0)
                    Text(detail.currencyCode)
                        .font(AppTypography.caption.weight(.semibold))
                        .foregroundStyle(AppColor.titanium2)
                }

                amountMetric(
                    title: "采购总价",
                    value: "\(detail.currencyCode) \(PurchaseOrdersFormatting.formatAmount(detail.amounts.purchaseTotalAmount))",
                    emphasized: true
                )

                HStack(alignment: .top, spacing: AppSpacing.sm) {
                    amountMetric(title: "已付", value: PurchaseOrdersFormatting.formatAmount(detail.amounts.paidAmount))
                    amountMetric(title: "未付", value: PurchaseOrdersFormatting.formatAmount(detail.amounts.outstandingAmount))
                }

                HStack(alignment: .top, spacing: AppSpacing.sm) {
                    amountMetric(title: "约定定金", value: PurchaseOrdersFormatting.formatAmount(detail.amounts.depositDueAmount))
                    amountMetric(title: "约定尾款", value: PurchaseOrdersFormatting.formatAmount(detail.amounts.balanceDueAmount))
                }
            }
        }
    }

    private func amountMetric(title: String, value: String, emphasized: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(AppTypography.captionSmall)
                .foregroundStyle(AppColor.titanium2Text)
            Text(value)
                .font(
                    (emphasized ? AppTypography.sectionTitle.weight(.bold) : AppTypography.secondary.weight(.semibold))
                        .monospacedDigit()
                )
                .foregroundStyle(AppColor.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title) \(value)")
    }

    // MARK: - 商品明细与货件

    private func linesSection(_ detail: PurchaseOrderDetail) -> some View {
        SalesOrderFormSection(
            title: "商品明细（\(detail.lines.count)）",
            subtitle: "实际采购价与参考价不一致时同时展示参考价。"
        ) {
            ForEach(detail.lines) { line in
                SalesOrderPhase4Tile {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(alignment: .top, spacing: AppSpacing.sm) {
                            PurchaseOrderMicroTag(title: "第\(line.lineNumber)行", style: .neutral)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(line.productName)
                                    .font(AppTypography.secondary.weight(.medium))
                                    .foregroundStyle(AppColor.ink)
                                    .multilineTextAlignment(.leading)
                                    .fixedSize(horizontal: false, vertical: true)
                                if let productNo = trimmed(line.productNo) {
                                    Text("产品编号 \(productNo)")
                                        .font(AppTypography.caption.monospacedDigit())
                                        .foregroundStyle(AppColor.titanium)
                                }
                            }
                            Spacer(minLength: 4)
                            Text("\(detail.currencyCode) \(PurchaseOrdersFormatting.formatAmount(line.lineTotalAmount))")
                                .font(AppTypography.secondary.weight(.semibold).monospacedDigit())
                                .foregroundStyle(AppColor.ink)
                                .lineLimit(1)
                                .fixedSize()
                        }

                        HStack(spacing: AppSpacing.sm) {
                            Text("数量 \(line.quantity)")
                                .font(AppTypography.caption)
                                .foregroundStyle(AppColor.titanium)
                            Text("×")
                                .font(AppTypography.caption)
                                .foregroundStyle(AppColor.titanium2Text)
                                .accessibilityHidden(true)
                            Text("采购单价 \(PurchaseOrdersFormatting.formatReferenceAmount(line.actualPurchaseUnitPriceAmount))")
                                .font(AppTypography.caption.monospacedDigit())
                                .foregroundStyle(AppColor.titanium)
                        }

                        if line.hasReferencePriceDifference {
                            Text("参考价 \(PurchaseOrdersFormatting.formatReferenceAmount(line.referencePurchaseUnitPriceAmount))")
                                .font(AppTypography.caption.monospacedDigit())
                                .foregroundStyle(AppColor.titanium2Text)
                        }

                        if !line.attributes.isEmpty {
                            Text(line.attributes.map { "\($0.title)：\($0.value)" }.joined(separator: " · "))
                                .font(AppTypography.caption)
                                .foregroundStyle(AppColor.titanium)
                                .lineLimit(3)
                        }

                        if let description = trimmed(line.description) {
                            Text(description)
                                .font(AppTypography.caption)
                                .foregroundStyle(AppColor.titanium)
                                .lineLimit(3)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
        }
    }

    private func partsSection(_ detail: PurchaseOrderDetail) -> some View {
        SalesOrderFormSection(title: "货件（\(detail.parts.count)）") {
            ForEach(detail.parts) { part in
                SalesOrderPhase4Tile {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(alignment: .center, spacing: AppSpacing.sm) {
                            Text(part.displayNo)
                                .font(AppTypography.secondary.weight(.semibold).monospacedDigit())
                                .foregroundStyle(AppColor.ink)
                            PurchaseOrderMicroTag(title: part.status.title, style: partTagStyle(part.status))
                            Spacer(minLength: 0)
                        }
                        if !part.itemsSummary.isEmpty {
                            Text(part.itemsSummary)
                                .font(AppTypography.caption)
                                .foregroundStyle(AppColor.titanium)
                        }
                        if let mark = trimmed(part.shippingMarkText) {
                            Text("唛头 \(mark)")
                                .font(AppTypography.caption.monospacedDigit())
                                .foregroundStyle(AppColor.titanium)
                        }
                        if let tracking = trimmed(part.trackingNo) {
                            Text("物流单号 \(tracking)")
                                .font(AppTypography.caption.monospacedDigit())
                                .foregroundStyle(AppColor.titanium)
                        }
                        if let warehouse = trimmed(part.destinationWarehouseValue) {
                            Text("目的仓 \(warehouse)")
                                .font(AppTypography.caption)
                                .foregroundStyle(AppColor.titanium)
                        }
                    }
                }
            }
        }
    }

    // MARK: - 审核图片与审核意见

    private func reviewImageSection(_ detail: PurchaseOrderDetail) -> some View {
        SalesOrderFormSection(
            title: "审核图片",
            subtitle: "审核通过前需生成并核对当前订单版本的采购单图片。"
        ) {
            if let image = model.previewImage {
                Button {
                    isImageViewerPresented = true
                } label: {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: .infinity)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(AppColor.hair, lineWidth: 0.75)
                        }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("查看采购单审核图片大图")
                .accessibilityHint("点击全屏并支持双指缩放")
            }
            else if model.isGeneratingImage {
                imagePlaceholder {
                    ProgressView()
                        .controlSize(.regular)
                        .tint(AppColor.titanium)
                    Text("正在准备唛头并生成审核图片…")
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium)
                }
            }
            else if let draft = model.imageDraft {
                if model.hasStaleImageDraft {
                    SalesOrderFormNotice(
                        style: .warning,
                        message: "图片草稿已过期（生成于订单版本 v\(draft.orderVersion)，当前 v\(detail.version)），请重新生成后再审核通过。"
                    )
                }
                else if let imageError = model.imageErrorMessage {
                    SalesOrderFormNotice(style: .danger, message: imageError)
                }
                else {
                    imagePlaceholder {
                        ProgressView()
                            .controlSize(.small)
                            .tint(AppColor.titanium)
                        Text("正在加载审核图片草稿…")
                            .font(AppTypography.caption)
                            .foregroundStyle(AppColor.titanium)
                    }
                }
            }
            else {
                imagePlaceholder {
                    Image(systemName: "photo.on.rectangle.angled")
                        .font(.system(size: 28, weight: .regular))
                        .foregroundStyle(AppColor.titanium2)
                    Text("尚未生成审核图片")
                        .font(AppTypography.secondary.weight(.medium))
                        .foregroundStyle(AppColor.ink)
                    Text("生成后将自动准备发运唛头并展示图片预览")
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium)
                        .multilineTextAlignment(.center)
                }
            }

            if let draft = model.imageDraft, model.isImageDraftUsable {
                HStack(spacing: AppSpacing.xs) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(AppColor.brand)
                        .accessibilityHidden(true)
                    Text("当前版本 v\(draft.orderVersion) · \(PurchaseOrdersFormatting.formatShortDateTime(draft.generatedAt))")
                        .font(AppTypography.caption.monospacedDigit())
                        .foregroundStyle(AppColor.titanium)
                    Spacer(minLength: 0)
                }
                Text("生成人 \(draft.generatedBy.displayName) · 模板 \(draft.templateVersion)")
                    .font(AppTypography.captionSmall)
                    .foregroundStyle(AppColor.titanium2Text)
            }

            if let imageError = model.imageErrorMessage,
               model.imageDraft != nil,
               model.isImageDraftUsable,
               model.previewImage != nil
            {
                SalesOrderFormNotice(style: .warning, message: imageError)
            }

            HStack(spacing: AppSpacing.sm) {
                if model.imageDraft == nil {
                    Text("审核通过前必须先生成图片")
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium2Text)
                }
                Spacer(minLength: 0)
                QsSecondaryButton(
                    model.imageDraft == nil ? "生成审核图片" : "重新生成图片",
                    systemImage: "wand.and.stars",
                    isLoading: model.isGeneratingImage,
                    isDisabled: !model.canGenerateImage || isApproveSubmitting
                ) {
                    Task {
                        await model.generateImage()
                    }
                }
            }
        }
    }

    private func imagePlaceholder<Content: View>(
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(spacing: AppSpacing.sm) {
            content()
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, AppSpacing.xl)
        .padding(.horizontal, AppSpacing.md)
        .background(
            AppColor.tile,
            in: RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
        )
    }

    private var reviewReasonSection: some View {
        SalesOrderFormSection(title: "审核意见（选填）") {
            SalesOrderActionFieldHeader(
                title: "审核意见",
                count: approveReason.unicodeScalars.count,
                maxLength: PurchaseOrderReviewLogic.maxReasonLength
            )
            SalesOrderActionTextArea(
                placeholder: "填写审核通过说明（选填，最多 500 字）",
                text: $approveReason,
                maxLength: PurchaseOrderReviewLogic.maxReasonLength,
                minHeight: 76,
                isDisabled: model.isBusy
            )
        }
    }

    // MARK: - 辅助

    private func detailInfoRow(
        _ label: String,
        _ value: String,
        monospaced: Bool = false
    ) -> some View {
        HStack(alignment: .top, spacing: AppSpacing.sm) {
            Text(label)
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium2Text)
                .frame(width: 72, alignment: .leading)
            Text(value)
                .font(monospaced ? AppTypography.caption.monospacedDigit() : AppTypography.caption)
                .foregroundStyle(AppColor.ink)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func fulfillmentStyle(_ status: PurchaseOrderFulfillmentStatus) -> PurchaseOrderTagStyle {
        switch status {
        case .ordered, .shipped: .info
        case .preparing, .partiallyShipped: .warning
        case .signed: .brand
        }
    }

    private func paymentStyle(_ status: PurchaseOrderPaymentStatus) -> PurchaseOrderTagStyle {
        switch status {
        case .unpaid: .danger
        case .partiallyPaid: .warning
        case .paid: .brand
        }
    }

    private func partTagStyle(_ status: PurchaseOrderPartStatus) -> PurchaseOrderTagStyle {
        switch status {
        case .pendingReview: .warning
        case .active: .brand
        case .cancelled: .neutral
        }
    }

    private func trimmed(_ value: String?) -> String? {
        let text = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return text.isEmpty ? nil : text
    }

    private func copyOrderNo(_ orderNo: String) {
        UIPasteboard.general.string = orderNo
        copiedOrderNo = true
        UIAccessibility.post(notification: .announcement, argument: "已复制采购单号")
        copyTask?.cancel()
        copyTask = Task {
            try? await Task.sleep(for: .milliseconds(1500))
            guard !Task.isCancelled else { return }
            copiedOrderNo = false
        }
    }
}

// MARK: - 驳回弹窗

/// 驳回采购单弹窗：必填原因（1–500 字），提交失败时按结果留在弹窗或关闭回页面展示错误。
private struct PurchaseOrderReviewRejectSheet: View {
    let orderNo: String
    let onConfirm: @MainActor (String) async -> PurchaseOrderRejectResult

    @Environment(\.dismiss) private var dismiss
    @State private var reason = ""
    @State private var errorMessage: String?
    @State private var isSubmitting = false

    private var normalizedReason: String {
        PurchaseOrderReviewLogic.normalizedReason(reason)
    }

    private var isReasonTooLong: Bool {
        normalizedReason.count > PurchaseOrderReviewLogic.maxReasonLength
    }

    var body: some View {
        SalesOrderActionSheetScaffold(
            title: "驳回采购单",
            subtitle: orderNo,
            isCloseDisabled: isSubmitting,
            maxContentHeight: 420,
            maxSheetHeight: 620
        ) {
            if !isSubmitting { dismiss() }
        } content: {
            VStack(alignment: .leading, spacing: AppSpacing.md) {
                if let errorMessage {
                    QsErrorBanner(errorMessage)
                }
                SalesOrderFormNotice(
                    style: .warning,
                    message: "驳回后采购单进入已驳回状态，请填写清晰的驳回原因供采购人处理。"
                )
                SalesOrderFormSection(title: "驳回原因（必填）") {
                    SalesOrderActionFieldHeader(
                        title: "驳回原因",
                        count: reason.unicodeScalars.count,
                        maxLength: PurchaseOrderReviewLogic.maxReasonLength,
                        isRequired: true
                    )
                    SalesOrderActionTextArea(
                        placeholder: "请填写驳回原因，最多 500 字",
                        text: $reason,
                        maxLength: PurchaseOrderReviewLogic.maxReasonLength,
                        minHeight: 96,
                        isDisabled: isSubmitting
                    )
                }
            }
            .padding(.horizontal, AppSpacing.pageHorizontal)
            .padding(.top, AppSpacing.md)
            .padding(.bottom, AppSpacing.xl)
            .frame(maxWidth: .infinity, alignment: .leading)
            .onChange(of: reason) { _, _ in
                errorMessage = nil
            }
        } footer: {
            QsSheetFooter {
                QsSecondaryButton("取消", isDisabled: isSubmitting) {
                    dismiss()
                }
            } trailing: {
                QsDestructiveButton(
                    "确认驳回",
                    isLoading: isSubmitting,
                    isDisabled: isSubmitting || normalizedReason.isEmpty || isReasonTooLong
                ) {
                    Task {
                        errorMessage = nil
                        isSubmitting = true
                        let result = await onConfirm(reason)
                        isSubmitting = false
                        switch result {
                        case .completed, .failed:
                            dismiss()
                        case .validation(let message):
                            errorMessage = message
                        }
                    }
                }
            }
        }
    }
}

// MARK: - 审核图片大图

/// 审核图片全屏查看器：黑底展示草稿原图，支持双指缩放与关闭。
private struct PurchaseOrderReviewImageViewer: View {
    let image: UIImage

    @Environment(\.dismiss) private var dismiss
    @State private var zoomScale: CGFloat = 1
    @State private var baseZoomScale: CGFloat = 1

    var body: some View {
        ZStack {
            Color.black
                .ignoresSafeArea()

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
                .accessibilityLabel("采购单审核图片")
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            HStack(spacing: AppSpacing.sm) {
                Text("审核图片")
                    .font(AppTypography.secondary.weight(.semibold))
                    .foregroundStyle(.white)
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
                .accessibilityLabel("关闭审核图片")
            }
            .padding(.horizontal, AppSpacing.pageHorizontal)
            .padding(.vertical, AppSpacing.sm)
        }
    }
}
