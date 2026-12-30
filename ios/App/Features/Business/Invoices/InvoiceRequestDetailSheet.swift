import DesignSystem
import InvoiceRequests
import SalesOrders
import SwiftUI
import UIKit

/// 开票申请详情抽屉：基础/发票/收件/照片/结算/流程信息，以及关联/清空销售单写操作。
struct InvoiceRequestDetailSheet: View {
    let imageStore: InvoiceDocumentImageStore
    let avatarImageStore: CommunityImageStore
    let salesOrderService: (any SalesOrdersServing)?
    private let onUnauthorized: @MainActor () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var model: InvoiceRequestDetailModel
    @State private var linkPickerPresented = false
    @State private var clearConfirmPresented = false
    @State private var previewImage: ProductFullscreenImage?
    @State private var isRetryingDocument = false

    init(
        record: InvoiceRequestRecord,
        service: (any InvoiceRequestsServing)?,
        salesOrderService: (any SalesOrdersServing)?,
        permissions: [String],
        imageStore: InvoiceDocumentImageStore,
        avatarImageStore: CommunityImageStore,
        onUnauthorized: @escaping @MainActor () -> Void,
        onUpdated: @escaping @MainActor () -> Void
    ) {
        self.imageStore = imageStore
        self.avatarImageStore = avatarImageStore
        self.salesOrderService = salesOrderService
        self.onUnauthorized = onUnauthorized
        _model = State(initialValue: InvoiceRequestDetailModel(
            record: record,
            service: service,
            permissions: permissions,
            onUnauthorized: onUnauthorized,
            onUpdated: onUpdated
        ))
    }

    var body: some View {
        SalesOrderActionSheetScaffold(
            title: "开票申请详情",
            subtitle: "\(model.displayRecord.invoiceNo) · \(model.displayRecord.buyerName)",
            isCloseDisabled: model.isLinking,
            maxContentHeight: 700,
            maxSheetHeight: 900
        ) {
            if !model.isLinking {
                dismiss()
            }
        } content: {
            content
        } footer: {
            QsSheetFooterBar {
                QsSecondaryButton("关闭", isDisabled: model.isLinking) {
                    dismiss()
                }
                .padding(.horizontal, AppSpacing.pageHorizontal)
                .padding(.top, AppSpacing.md)
                .padding(.bottom, AppSpacing.sm)
            }
        }
        .task {
            await model.load()
        }
        .task(id: model.displayRecord.id) {
            guard model.displayRecord.hasDocument else { return }
            await imageStore.loadImage(requestID: model.displayRecord.id, variant: .original)
        }
        .sheet(isPresented: $linkPickerPresented) {
            InvoiceSalesOrderPickerSheet(
                service: salesOrderService,
                ownerUserID: model.displayRecord.creatorUserID,
                selectedOrderID: model.displayRecord.salesOrderID,
                onUnauthorized: onUnauthorized,
                onConfirm: { item in
                    Task { await model.updateSalesOrder(item.id) }
                }
            )
        }
        .confirmationDialog(
            "确认清空当前关联的销售单？",
            isPresented: $clearConfirmPresented,
            titleVisibility: .visible
        ) {
            Button("清空关联", role: .destructive) {
                Task { await model.updateSalesOrder(nil) }
            }
            Button("取消", role: .cancel) {}
        }
        .fullScreenCover(item: $previewImage) { item in
            ProductImageViewer(image: item.image, accessibilityLabel: "发票照片")
        }
    }

    @ViewBuilder
    private var content: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            if model.isLoading, model.detail == nil {
                QsLoadingView("正在加载开票申请详情…")
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, AppSpacing.xl)
            }
            else if let error = model.errorMessage, model.detail == nil {
                QsErrorBanner(error, retryTitle: "重试", onRetry: {
                    Task { await model.load() }
                })
            }
            else if let detail = model.detail {
                statusRow(detail)
                if let notice = model.actionNotice {
                    SalesOrderFormNotice(style: .success, message: notice)
                }
                if let linkError = model.linkErrorMessage {
                    SalesOrderFormNotice(style: .danger, message: linkError)
                }
                if detail.duplicateSuspected {
                    duplicateWarning(detail)
                }
                basicInfoSection(detail)
                invoiceInfoSection(detail)
                recipientSection(detail)
                documentSection(detail)
                settleSection(detail)
                flowSection(detail)
            }
        }
        .padding(.horizontal, AppSpacing.pageHorizontal)
        .padding(.top, AppSpacing.sm)
        .padding(.bottom, AppSpacing.xl)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func statusRow(_ detail: InvoiceRequestDetail) -> some View {
        HStack(spacing: AppSpacing.sm) {
            SalesOrderFormBadge(title: detail.record.status.title, style: detail.record.status.tagStyle)
            Spacer(minLength: 0)
        }
    }

    private func duplicateWarning(_ detail: InvoiceRequestDetail) -> some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        return VStack(alignment: .leading, spacing: AppSpacing.xs) {
            HStack(spacing: AppSpacing.xs) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(AppColor.warning)
                Text("全库存在疑似重复申请")
                    .font(AppTypography.caption.weight(.semibold))
                    .foregroundStyle(AppColor.ink)
            }
            Text("以下申请与本单抬头、统编、营业税与总计完全一致；不会阻断操作，请人工核对。")
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(detail.duplicateSuspects) { suspect in
                Text("\(suspect.invoiceNo) · \(suspect.status.title) · \(Self.dateOnly(suspect.createdAt))")
                    .font(AppTypography.caption.monospacedDigit())
                    .foregroundStyle(AppColor.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(AppSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppColor.warningWash, in: shape)
        .overlay {
            shape.strokeBorder(AppColor.warningBorder, lineWidth: 1)
        }
    }

    // MARK: - 基础信息

    private func basicInfoSection(_ detail: InvoiceRequestDetail) -> some View {
        let notifier = detail.latestActor(action: "NOTIFY")
        let uploader = detail.latestActor(action: "UPLOAD_DOCUMENT")
        let settler = detail.latestActor(action: "SETTLE")
        return SalesOrderFormSection(title: "基础信息") {
            LazyVGrid(
                columns: [
                    GridItem(.flexible(), alignment: .topLeading),
                    GridItem(.flexible(), alignment: .topLeading),
                ],
                alignment: .leading,
                spacing: AppSpacing.md
            ) {
                nodeField(
                    title: "申请人",
                    person: (detail.record.creatorName, detail.record.creatorAvatarURL),
                    time: detail.record.submittedAt
                )
                nodeField(title: "通知人", person: notifier, time: detail.record.notifiedAt)
                nodeField(title: "上传人", person: uploader, time: detail.record.documentUploadedAt)
                nodeField(title: "结算人", person: settler, time: detail.record.settledAt)
            }
        }
    }

    private func nodeField(
        title: String,
        person: (name: String, avatarURL: String?)?,
        time: String?
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(AppTypography.captionSmall)
                .foregroundStyle(AppColor.titanium2Text)
            if let person {
                SalesOrderPersonLabel(
                    name: person.name,
                    avatarURL: person.avatarURL ?? "",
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
            Text(InvoiceRequestLogic.formatDateTime(time))
                .font(AppTypography.captionSmall.monospacedDigit())
                .foregroundStyle(AppColor.titanium2Text)
        }
    }

    // MARK: - 发票信息

    private func invoiceInfoSection(_ detail: InvoiceRequestDetail) -> some View {
        let record = detail.record
        return SalesOrderFormSection(title: "发票信息") {
            buyerFields(record)
            if let url = InvoiceRequestLogic.companyLookupURL(taxID: record.buyerTaxID) {
                Button {
                    openURL(url)
                } label: {
                    Label("工商信息", systemImage: "arrow.up.right.square")
                        .font(AppTypography.caption.weight(.medium))
                        .foregroundStyle(AppColor.brand)
                        .frame(minHeight: AppControlSize.minimumTouchTarget, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("打开工商信息查询")
            }
            salesOrderCard(detail)
            linesSection(detail.lines)
            totalsSection(record)
            remarkBlocks(record)
        }
    }

    private func buyerFields(_ record: InvoiceRequestRecord) -> some View {
        VStack(alignment: .leading, spacing: AppSpacing.md) {
            copyableField(title: "抬头名称", value: record.buyerName)
            copyableField(title: "统一编号", value: record.buyerTaxID, monospaced: true)
        }
    }

    private func copyableField(
        title: String,
        value: String,
        monospaced: Bool = false
    ) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(AppTypography.captionSmall)
                .foregroundStyle(AppColor.titanium2Text)
            HStack(spacing: 2) {
                Text(value)
                    .font(monospaced ? AppTypography.secondary.weight(.semibold).monospacedDigit() : AppTypography.secondary.weight(.semibold))
                    .foregroundStyle(AppColor.ink)
                    .fixedSize(horizontal: false, vertical: true)
                WarehouseArrivalCopyButton(text: value, accessibilityLabel: title)
                Spacer(minLength: 0)
            }
        }
    }

    private func salesOrderCard(_ detail: InvoiceRequestDetail) -> some View {
        let record = detail.record
        let shape = RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
        return VStack(alignment: .leading, spacing: AppSpacing.sm) {
            HStack(alignment: .top, spacing: AppSpacing.sm) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("关联销售单")
                        .font(AppTypography.captionSmall)
                        .foregroundStyle(AppColor.titanium2Text)
                    if let orderNo = record.salesOrderNo, !orderNo.isEmpty {
                        HStack(spacing: 2) {
                            Text(orderNo)
                                .font(AppTypography.captionData.weight(.semibold))
                                .foregroundStyle(AppColor.ink)
                                .lineLimit(1)
                            WarehouseArrivalCopyButton(text: orderNo, accessibilityLabel: "关联销售单号")
                        }
                        HStack(spacing: 4) {
                            Text(InvoiceRequestLogic.displayText(record.salesOrderCustomerName))
                                .font(AppTypography.caption)
                                .foregroundStyle(AppColor.titanium)
                                .lineLimit(1)
                            if let status = InvoiceRequestLogic.salesOrderStatusTitle(record.salesOrderStatus) {
                                Text("· \(status)")
                                    .font(AppTypography.caption)
                                    .foregroundStyle(AppColor.titanium)
                                    .lineLimit(1)
                            }
                        }
                    }
                    else {
                        Text("未关联销售单")
                            .font(AppTypography.caption)
                            .foregroundStyle(AppColor.titanium)
                    }
                }
                Spacer(minLength: 0)
            }
            if model.canLinkSalesOrder {
                HStack(spacing: AppSpacing.sm) {
                    QsSecondaryButton(
                        record.salesOrderID == nil ? "选择销售单" : "修改关联",
                        systemImage: "link",
                        isLoading: model.isLinking,
                        isDisabled: model.isLinking
                    ) {
                        model.clearLinkError()
                        linkPickerPresented = true
                    }
                    if model.canClearSalesOrder {
                        QsSecondaryButton("清空关联", isDisabled: model.isLinking) {
                            model.clearLinkError()
                            clearConfirmPresented = true
                        }
                    }
                }
            }
        }
        .padding(AppSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppColor.tile, in: shape)
        .overlay {
            shape.strokeBorder(AppColor.hair, lineWidth: 0.75)
        }
    }

    private func linesSection(_ lines: [InvoiceRequestLine]) -> some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            Text("明细")
                .font(AppTypography.captionSmall)
                .foregroundStyle(AppColor.titanium2Text)
            ForEach(Array(lines.enumerated()), id: \.element.id) { index, line in
                if index > 0 {
                    Rectangle()
                        .fill(AppColor.hair)
                        .frame(height: 0.5)
                }
                HStack(alignment: .top, spacing: AppSpacing.sm) {
                    Text("\(line.lineNo)")
                        .font(AppTypography.captionSmall.monospacedDigit())
                        .foregroundStyle(AppColor.titanium2Text)
                        .frame(width: 18, alignment: .leading)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(line.productName)
                            .font(AppTypography.caption.weight(.medium))
                            .foregroundStyle(AppColor.ink)
                            .fixedSize(horizontal: false, vertical: true)
                        Text("数量 \(line.quantity) · 单价 \(InvoiceRequestLogic.formatTWD(line.unitPrice))")
                            .font(AppTypography.captionSmall.monospacedDigit())
                            .foregroundStyle(AppColor.titanium2Text)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                    Text(InvoiceRequestLogic.formatTWD(line.amount))
                        .font(AppTypography.caption.weight(.semibold).monospacedDigit())
                        .foregroundStyle(AppColor.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
        }
    }

    private func totalsSection(_ record: InvoiceRequestRecord) -> some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            amountRow(title: "销售额合计", value: record.salesAmount)
            amountRow(title: "营业税应税", value: record.taxAmount)
            let shape = RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
            HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
                Text("总计")
                    .font(AppTypography.caption.weight(.medium))
                    .foregroundStyle(AppColor.titanium)
                Spacer(minLength: 0)
                Text(InvoiceRequestLogic.formatTWD(record.totalAmount))
                    .font(AppTypography.sectionTitle.monospacedDigit())
                    .foregroundStyle(AppColor.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .padding(AppSpacing.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(AppColor.brandWash, in: shape)
            .overlay {
                shape.strokeBorder(AppColor.brandBorder, lineWidth: 0.75)
            }
        }
    }

    private func amountRow(title: String, value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
            Text(title)
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium2Text)
            Spacer(minLength: 0)
            Text(InvoiceRequestLogic.formatTWD(value))
                .font(AppTypography.caption.weight(.medium).monospacedDigit())
                .foregroundStyle(AppColor.ink)
        }
    }

    private func remarkBlocks(_ record: InvoiceRequestRecord) -> some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            let invoiceShape = RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: AppSpacing.xs) {
                    Text("发票备注")
                        .font(AppTypography.captionSmall)
                        .foregroundStyle(AppColor.titanium2Text)
                    Spacer(minLength: 0)
                    SalesOrderFormBadge(title: "会随申请通知发送", style: .brand)
                }
                Text(InvoiceRequestLogic.displayText(record.invoiceRemark))
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(AppSpacing.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(AppColor.tile, in: invoiceShape)
            .overlay {
                invoiceShape.strokeBorder(AppColor.hair, lineWidth: 0.75)
            }

            let internalShape = RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: AppSpacing.xs) {
                    Text("申请单备注")
                        .font(AppTypography.captionSmall.weight(.medium))
                        .foregroundStyle(AppColor.warning)
                    Spacer(minLength: 0)
                    SalesOrderFormBadge(title: "仅内部可见 · 勿印上发票", style: .warning)
                }
                Text(InvoiceRequestLogic.displayText(record.internalRemark))
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(AppSpacing.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(AppColor.warningWash, in: internalShape)
            .overlay {
                internalShape.strokeBorder(AppColor.warningBorder, lineWidth: 0.75)
            }
        }
    }

    // MARK: - 收件信息

    private func recipientSection(_ detail: InvoiceRequestDetail) -> some View {
        let record = detail.record
        return SalesOrderFormSection(title: "收件信息") {
            field(title: "寄送姓名", value: record.recipientName)
            field(title: "寄送电话", value: record.recipientPhone, monospaced: true)
            field(title: "寄送地址", value: record.recipientAddress)
        }
    }

    private func field(title: String, value: String, monospaced: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(AppTypography.captionSmall)
                .foregroundStyle(AppColor.titanium2Text)
            Text(InvoiceRequestLogic.displayText(value))
                .font(monospaced ? AppTypography.caption.monospacedDigit() : AppTypography.caption)
                .foregroundStyle(AppColor.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - 发票照片

    private func documentSection(_ detail: InvoiceRequestDetail) -> some View {
        let hasDocument = detail.document != nil || detail.record.hasDocument
        let image = imageStore.image(requestID: detail.record.id, variant: .original)
        let failed = imageStore.didFail(requestID: detail.record.id, variant: .original)
        return SalesOrderFormSection(title: "发票照片") {
            if hasDocument {
                if let image {
                    Button {
                        previewImage = ProductFullscreenImage(id: "invoice-\(detail.record.id)", image: image)
                    } label: {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFit()
                            .frame(maxWidth: .infinity)
                            .clipShape(RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous))
                            .overlay {
                                RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
                                    .strokeBorder(AppColor.hair, lineWidth: 0.75)
                            }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("查看发票照片大图")
                }
                else if failed {
                    QsErrorBanner("发票照片加载失败，请重试", onRetry: {
                        Task { await retryDocument(detail.record.id) }
                    })
                }
                else {
                    QsLoadingView("正在加载发票照片…")
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, AppSpacing.xl)
                }
            }
            else {
                VStack(spacing: AppSpacing.xs) {
                    Image(systemName: "camera")
                        .font(.system(size: 20, weight: .medium))
                        .foregroundStyle(AppColor.titanium2)
                    Text("暂未上传发票照片")
                        .font(AppTypography.caption.weight(.medium))
                        .foregroundStyle(AppColor.titanium)
                    Text("开具纸本发票后上传定稿")
                        .font(AppTypography.captionSmall)
                        .foregroundStyle(AppColor.titanium2Text)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, AppSpacing.xl)
                .background(
                    AppColor.tile,
                    in: RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
                )
            }
        }
    }

    private func retryDocument(_ requestID: String) async {
        guard !isRetryingDocument else { return }
        isRetryingDocument = true
        _ = await imageStore.retryLoadImage(requestID: requestID, variant: .original)
        isRetryingDocument = false
    }

    // MARK: - 结算信息

    private func settleSection(_ detail: InvoiceRequestDetail) -> some View {
        let record = detail.record
        return SalesOrderFormSection(title: "结算信息") {
            if let settleAmount = record.settleAmountCNY {
                field(
                    title: "当前汇率（1 人民币 = 台币）",
                    value: InvoiceRequestLogic.formatExchangeRate(detail.foreignUnitsPerCNYSnapshot) ?? "—",
                    monospaced: true
                )
                field(
                    title: "入账成本（人民币）",
                    value: InvoiceRequestLogic.formatCNY(settleAmount),
                    monospaced: true
                )
                field(
                    title: "结算日期",
                    value: InvoiceRequestLogic.formatDateTime(record.settledAt),
                    monospaced: true
                )
            }
            else {
                VStack(spacing: AppSpacing.xs) {
                    Image(systemName: "building.columns")
                        .font(.system(size: 20, weight: .medium))
                        .foregroundStyle(AppColor.titanium2)
                    Text("暂未结算入账")
                        .font(AppTypography.caption.weight(.medium))
                        .foregroundStyle(AppColor.titanium)
                    Text("结算入账后在此查看汇率与入账成本")
                        .font(AppTypography.captionSmall)
                        .foregroundStyle(AppColor.titanium2Text)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, AppSpacing.xl)
                .background(
                    AppColor.tile,
                    in: RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
                )
            }
        }
    }

    // MARK: - 流程信息

    private func flowSection(_ detail: InvoiceRequestDetail) -> some View {
        SalesOrderFormSection(title: "流程信息") {
            if detail.history.isEmpty {
                Text("暂无流程记录")
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium2Text)
            }
            else {
                ForEach(Array(detail.history.enumerated()), id: \.element.id) { index, entry in
                    if index > 0 {
                        Rectangle()
                            .fill(AppColor.hair)
                            .frame(height: 0.5)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(alignment: .center, spacing: AppSpacing.xs) {
                            SalesOrderPersonLabel(
                                name: entry.actorName,
                                avatarURL: entry.actorAvatarURL ?? "",
                                imageStore: avatarImageStore,
                                avatarSize: 18,
                                font: AppTypography.caption,
                                foregroundStyle: AppColor.ink
                            )
                            Spacer(minLength: 0)
                            Text(InvoiceRequestLogic.formatDateTime(entry.occurredAt))
                                .font(AppTypography.captionSmall.monospacedDigit())
                                .foregroundStyle(AppColor.titanium2Text)
                        }
                        HStack(alignment: .center, spacing: AppSpacing.xs) {
                            Text("执行了【\(entry.actionTitle)】")
                                .font(AppTypography.caption.weight(.medium))
                                .foregroundStyle(AppColor.ink)
                            SalesOrderFormBadge(
                                title: entry.transitionText,
                                style: SalesOrderTagStyle(
                                    foreground: AppColor.titanium,
                                    background: AppColor.tile,
                                    border: AppColor.hair
                                )
                            )
                            Spacer(minLength: 0)
                        }
                        if let reason = entry.reason, !reason.isEmpty {
                            Text("原因：\(reason)")
                                .font(AppTypography.caption)
                                .foregroundStyle(AppColor.titanium)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
            if detail.record.documentUploadedAt != nil {
                Rectangle()
                    .fill(AppColor.hair)
                    .frame(height: 0.5)
                field(
                    title: "可结算时间",
                    value: InvoiceRequestLogic.formatDateTime(detail.record.settleableAt),
                    monospaced: true
                )
            }
        }
    }

    private static func dateOnly(_ raw: String) -> String {
        let formatted = InvoiceRequestLogic.formatDateTime(raw)
        return formatted.count >= 10 ? String(formatted.prefix(10)) : formatted
    }
}

