import Auth
import DesignSystem
import SalesOrders
import SwiftUI
import UIKit

/// 销售订单详情页（压栈整页，Phase 2 待办轻动作）。
///
/// 信息按业务域拆卡：订单概览、客户信息、金额与收款进度、商品明细、收款记录与收款申请、
/// 单据附件、变更记录；主详情与收款申请独立失败，单据/凭证点击进入全屏查看器。
/// 写操作按权限与状态展示：底部「货物签收 / 表外收款」、收款申请行内取消、全部订单更多菜单取消订单。
struct SalesOrderDetailView: View {
    let orderID: String
    let session: AppSession
    let context: AuthContext
    let entryMode: SalesOrderViewMode
    let onOrderChanged: (() -> Void)?

    @Environment(\.dismiss) private var dismiss
    @State private var model: SalesOrderDetailModel
    @State private var viewerTarget: SalesOrderFileTarget?
    @State private var actionSheet: SalesOrderActionSheet?
    @State private var cancelOrderCompleted = false
    @State private var isEditPresented = false
    @State private var isCloseoutPresented = false
    @State private var actionNotice: String?
    @State private var noticeDismissTask: Task<Void, Never>?
    @State private var copiedOrderNo = false
    @State private var copyTask: Task<Void, Never>?
    @State private var copiedAddress = false
    @State private var addressCopyTask: Task<Void, Never>?
    @State private var isChangesExpanded = true
    @State private var changeTab: SalesOrderChangeTab = .status
    @State private var isLinesExpanded = false
    @State private var isDetachedExpanded = false

    /// 详情页白卡统一使用 16pt 圆角，避免单行卡片在高度较矮时接近药丸形。
    private static let cardCornerRadius: CGFloat = 16

    init(
        orderID: String,
        session: AppSession,
        context: AuthContext,
        entryMode: SalesOrderViewMode,
        onOrderChanged: (() -> Void)? = nil
    ) {
        self.orderID = orderID
        self.session = session
        self.context = context
        self.entryMode = entryMode
        self.onOrderChanged = onOrderChanged
        _model = State(initialValue: SalesOrderDetailModel(
            orderID: orderID,
            service: session.salesOrders,
            onUnauthorized: { @MainActor in
                session.handleSessionExpiry()
            }
        ))
    }

    var body: some View {
        ZStack {
            AirBackground()

            ScrollView {
                // 分组标题距上一张卡片 20pt；标题与所属卡片之间的 6pt 间距由各分区内部维护。
                VStack(alignment: .leading, spacing: 20) {
                    if model.isInitialLoading, model.detail == nil {
                        QsLoadingView("正在加载订单详情…")
                            .frame(maxWidth: .infinity)
                            .padding(.top, AppSpacing.xxl)
                    }
                    else if let detail = model.detail {
                        if let actionNotice {
                            SalesOrderFormNotice(style: .success, message: actionNotice)
                        }
                        if let error = model.errorMessage {
                            QsErrorBanner(error, onRetry: {
                                Task {
                                    await model.retryInitial()
                                }
                            })
                        }
                        overviewCard(detail)
                        customerCard(detail)
                        amountCard(detail)
                        linesCard(detail)
                        receiptsCard(detail)
                        documentsCard(detail)
                        changesCard(detail)
                    }
                    else if let error = model.errorMessage {
                        QsEmptyState(
                            title: model.isNotFound ? "订单不存在" : "订单详情加载失败",
                            message: error,
                            systemImage: model.isNotFound ? "doc.text" : "exclamationmark.triangle",
                            actionTitle: model.isNotFound ? nil : "重试",
                            action: model.isNotFound ? nil : {
                                Task {
                                    await model.retryInitial()
                                }
                            }
                        )
                        .padding(.top, AppSpacing.xl)
                    }
                    else {
                        QsLoadingView("正在加载订单详情…")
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
        .sheet(item: $actionSheet) { sheet in
            actionSheetView(sheet)
        }
        .navigationDestination(isPresented: $isEditPresented) {
            SalesOrderEditView(
                orderID: orderID,
                session: session,
                context: context,
                onOrderChanged: {
                    Task {
                        await model.reloadForAction()
                        onOrderChanged?()
                    }
                }
            )
        }
        .navigationDestination(isPresented: $isCloseoutPresented) {
            SalesOrderCloseoutView(
                orderID: orderID,
                session: session,
                context: context,
                onOrderChanged: onOrderChanged
            )
        }
        .onChange(of: actionSheet?.id) { _, newValue in
            // 取消订单成功：等 Sheet 完全收起后再返回列表，避免同时 dismiss 导致转场冲突。
            if newValue == nil, cancelOrderCompleted {
                cancelOrderCompleted = false
                dismiss()
            }
        }
        .fullScreenCover(item: $viewerTarget) { target in
            SalesOrderFileViewer(
                target: target,
                service: session.salesOrders,
                onUnauthorized: {
                    session.handleSessionExpiry()
                }
            )
        }
        .onDisappear {
            copyTask?.cancel()
            addressCopyTask?.cancel()
            noticeDismissTask?.cancel()
        }
    }

    private var topBar: some View {
        ZStack {
            Text("订单详情")
                .font(AppTypography.sectionTitle.weight(.medium))
                .foregroundStyle(AppColor.ink)
                .accessibilityAddTraits(.isHeader)

            HStack(spacing: AppSpacing.sm) {
                QsGlassIconButton(
                    systemImage: "chevron.left",
                    accessibilityLabel: "返回"
                ) {
                    dismiss()
                }
                Spacer(minLength: 0)

                if hasTopBarActions {
                    Menu {
                        if canEditOrder {
                            Button {
                                isEditPresented = true
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: "pencil")
                                        .foregroundStyle(AppColor.ink)
                                    Text("编辑订单")
                                        .foregroundStyle(AppColor.ink)
                                }
                            }
                            .tint(AppColor.ink)
                        }
                        if canCorrectPurchase {
                            Button(role: .destructive) {
                                actionSheet = .purchaseCorrection
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: "arrow.uturn.backward.circle")
                                        .foregroundStyle(AppColor.destructive)
                                    Text("退回待采购")
                                        .foregroundStyle(AppColor.destructive)
                                }
                            }
                            .tint(AppColor.destructive)
                        }
                        if canTerminateOrder {
                            Button(role: .destructive) {
                                actionSheet = .termination
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: "nosign")
                                        .foregroundStyle(AppColor.destructive)
                                    Text("终止订单")
                                        .foregroundStyle(AppColor.destructive)
                                }
                            }
                            .tint(AppColor.destructive)
                        }
                        if canCancelOrder {
                            Button(role: .destructive) {
                                actionSheet = .cancelOrder
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: "xmark.circle")
                                        .foregroundStyle(AppColor.destructive)
                                    Text("取消订单")
                                        .foregroundStyle(AppColor.destructive)
                                }
                            }
                            .tint(AppColor.destructive)
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.system(size: 17, weight: .medium))
                            .foregroundStyle(AppColor.ink)
                            .frame(
                                width: AppControlSize.glassCircle,
                                height: AppControlSize.glassCircle
                            )
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .qsGlassCircle(interactive: true)
                    .accessibilityLabel("更多操作")
                }
            }
        }
        .padding(.horizontal, AppSpacing.pageHorizontal)
        .padding(.vertical, AppSpacing.sm)
        .frame(maxWidth: .infinity)
    }

    // MARK: - Phase 2 写操作入口

    private var canSignDeliveryReceipt: Bool {
        guard let detail = model.detail else {
            return false
        }
        return SalesOrderActionLogic.canSubmitDeliveryReceipt(
            detail: detail,
            permissions: context.permissions
        )
    }

    private var canCreateReceiptRequest: Bool {
        guard let detail = model.detail else {
            return false
        }
        return SalesOrderActionLogic.canCreateReceiptRequest(
            detail: detail,
            permissions: context.permissions
        )
    }

    private var canCancelOrder: Bool {
        guard let detail = model.detail else {
            return false
        }
        return SalesOrderActionLogic.canCancelOrder(
            detail: detail,
            entryMode: entryMode,
            permissions: context.permissions
        )
    }

    /// 编辑入口只看更新权限，不受订单状态限制（产品页签另行按状态校验）。
    private var canEditOrder: Bool {
        model.detail != nil
            && SalesOrderEditingSupport.canEditOrder(permissions: context.permissions)
    }

    private var canTerminateOrder: Bool {
        guard let detail = model.detail else { return false }
        return SalesOrderPhase4Logic.canTerminate(detail: detail, permissions: context.permissions)
    }

    private var canReverseTermination: Bool {
        guard let detail = model.detail else { return false }
        return SalesOrderPhase4Logic.canReverseTermination(detail: detail, permissions: context.permissions)
    }

    private var canFactoryShipment: Bool {
        guard let detail = model.detail else { return false }
        return SalesOrderPhase4Logic.canFactoryShipment(detail: detail, permissions: context.permissions)
    }

    private var canWarehouseReceipt: Bool {
        guard let detail = model.detail else { return false }
        return SalesOrderPhase4Logic.canWarehouseReceipt(detail: detail, permissions: context.permissions)
    }

    private var canCreatePurchase: Bool {
        guard let detail = model.detail else { return false }
        return SalesOrderPhase4Logic.canCreatePurchase(detail: detail, permissions: context.permissions)
    }

    private var canCorrectPurchase: Bool {
        guard let detail = model.detail else { return false }
        return SalesOrderPhase4Logic.canCorrectPurchase(detail: detail, permissions: context.permissions)
    }

    private var canViewCloseout: Bool {
        guard let detail = model.detail else { return false }
        return SalesOrderPhase4Logic.canViewCloseout(detail: detail, permissions: context.permissions)
    }

    private var hasTopBarActions: Bool {
        canEditOrder || canCancelOrder || canTerminateOrder || canCorrectPurchase
    }

    /// 底部主操作（履约推进或终态处理），与表外收款共享底部操作栏。
    private var primaryAction: (title: String, systemImage: String, run: () -> Void)? {
        if canFactoryShipment {
            return ("工厂发货", "shippingbox.and.arrow.up", { actionSheet = .factoryShipment })
        }
        if canWarehouseReceipt {
            return ("货物入仓", "building.2", { actionSheet = .warehouseReceipt })
        }
        if canCreatePurchase {
            return ("新增采购", "cart.badge.plus", { actionSheet = .newPurchase })
        }
        if canSignDeliveryReceipt {
            return ("货物签收", "shippingbox", { actionSheet = .deliveryReceipt })
        }
        if canReverseTermination {
            return ("撤销终止", "arrow.uturn.backward", { actionSheet = .terminationReversal })
        }
        if canViewCloseout {
            return ("结单核算", "chart.bar.doc.horizontal", { isCloseoutPresented = true })
        }
        return nil
    }

    @ViewBuilder
    private var bottomActionBar: some View {
        let primary = primaryAction
        if primary != nil || canCreateReceiptRequest {
            QsSheetFooterBar {
                HStack(spacing: AppSpacing.sm) {
                    if let primary {
                        if canCreateReceiptRequest {
                            QsSecondaryButton(primary.title, systemImage: primary.systemImage) {
                                primary.run()
                            }
                            .frame(maxWidth: .infinity)
                        }
                        else {
                            QsPrimaryButton(primary.title, systemImage: primary.systemImage) {
                                primary.run()
                            }
                            .frame(maxWidth: .infinity)
                        }
                    }
                    if canCreateReceiptRequest {
                        QsPrimaryButton("表外收款", systemImage: "banknote") {
                            actionSheet = .receiptRequest
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                .padding(.horizontal, AppSpacing.pageHorizontal)
                .padding(.top, AppSpacing.sm)
                .padding(.bottom, AppSpacing.sm)
            }
        }
    }

    @ViewBuilder
    private func actionSheetView(_ sheet: SalesOrderActionSheet) -> some View {
        switch sheet {
        case .deliveryReceipt:
            if let detail = model.detail {
                SalesOrderSignSheet(
                    detail: detail,
                    service: session.salesOrders,
                    onUnauthorized: { @MainActor in
                        session.handleSessionExpiry()
                    },
                    onUpdated: { updated in
                        model.applyUpdatedDetail(updated)
                        onOrderChanged?()
                    },
                    onRefreshRequested: {
                        await model.reloadForAction()
                    }
                )
            }
        case .receiptRequest:
            if let detail = model.detail {
                SalesOrderReceiptRequestSheet(
                    detail: detail,
                    availableAmount: SalesOrderActionLogic.availableReceiptAmount(
                        detail: detail,
                        pendingAmount: model.receiptPage?.pendingAmount
                    ),
                    service: session.salesOrders,
                    onUnauthorized: { @MainActor in
                        session.handleSessionExpiry()
                    },
                    onSubmitted: { _ in
                        onOrderChanged?()
                        Task {
                            await model.reloadForAction()
                        }
                    }
                )
            }
        case .cancelRequest(let request):
            if let detail = model.detail {
                SalesOrderCancelRequestSheet(
                    orderID: detail.id,
                    orderNo: detail.orderNo,
                    customerName: detail.customer.name,
                    request: request,
                    service: session.salesOrders,
                    onUnauthorized: { @MainActor in
                        session.handleSessionExpiry()
                    },
                    onUpdated: { _ in
                        onOrderChanged?()
                        Task {
                            await model.reloadForAction()
                        }
                    },
                    onRefreshRequested: {
                        await model.reloadForAction()
                    }
                )
            }
        case .cancelOrder:
            if let detail = model.detail {
                SalesOrderCancelOrderSheet(
                    detail: detail,
                    service: session.salesOrders,
                    onUnauthorized: { @MainActor in
                        session.handleSessionExpiry()
                    },
                    onUpdated: { updated in
                        model.applyUpdatedDetail(updated)
                        onOrderChanged?()
                        cancelOrderCompleted = true
                    },
                    onRefreshRequested: {
                        await model.reloadForAction()
                    }
                )
            }
        case .termination:
            if let detail = model.detail {
                SalesOrderTerminationSheet(
                    detail: detail,
                    service: session.salesOrdersPhase4,
                    onUnauthorized: { @MainActor in
                        session.handleSessionExpiry()
                    },
                    onUpdated: { updated in
                        model.applyUpdatedDetail(updated)
                        onOrderChanged?()
                    },
                    onCompleted: { message in
                        handlePhase4Completed(message)
                    },
                    onRefreshRequested: {
                        await model.reloadForAction()
                    }
                )
            }
        case .terminationReversal:
            if let detail = model.detail {
                SalesOrderTerminationReversalSheet(
                    detail: detail,
                    service: session.salesOrdersPhase4,
                    onUnauthorized: { @MainActor in
                        session.handleSessionExpiry()
                    },
                    onCompleted: { message in
                        handlePhase4Completed(message)
                    },
                    onRefreshRequested: {
                        await model.reloadForAction()
                    }
                )
            }
        case .voidPayment(let payment):
            if let detail = model.detail {
                SalesOrderPaymentVoidSheet(
                    detail: detail,
                    payment: payment,
                    service: session.salesOrdersPhase4,
                    onUnauthorized: { @MainActor in
                        session.handleSessionExpiry()
                    },
                    onUpdated: { updated in
                        model.applyUpdatedDetail(updated)
                        onOrderChanged?()
                    },
                    onCompleted: { message in
                        handlePhase4Completed(message)
                    },
                    onRefreshRequested: {
                        await model.reloadForAction()
                    }
                )
            }
        case .factoryShipment:
            if let detail = model.detail {
                SalesOrderFactoryShipmentSheet(
                    detail: detail,
                    service: session.salesOrdersPhase4,
                    onUnauthorized: { @MainActor in
                        session.handleSessionExpiry()
                    },
                    onCompleted: { message in
                        handlePhase4Completed(message)
                    },
                    onRefreshRequested: {
                        await model.reloadForAction()
                    }
                )
            }
        case .warehouseReceipt:
            if let detail = model.detail {
                SalesOrderWarehouseReceiptSheet(
                    detail: detail,
                    service: session.salesOrdersPhase4,
                    onUnauthorized: { @MainActor in
                        session.handleSessionExpiry()
                    },
                    onCompleted: { message in
                        handlePhase4Completed(message)
                    },
                    onRefreshRequested: {
                        await model.reloadForAction()
                    }
                )
            }
        case .newPurchase:
            if let detail = model.detail {
                SalesOrderNewPurchaseView(
                    detail: detail,
                    service: session.salesOrdersPhase4,
                    onUnauthorized: { @MainActor in
                        session.handleSessionExpiry()
                    },
                    onCompleted: { message in
                        handlePhase4Completed(message)
                    },
                    onRefreshRequested: {
                        await model.reloadForAction()
                    }
                )
            }
        case .purchaseCorrection:
            if let detail = model.detail {
                SalesOrderPurchaseCorrectionSheet(
                    detail: detail,
                    service: session.salesOrdersPhase4,
                    onUnauthorized: { @MainActor in
                        session.handleSessionExpiry()
                    },
                    onCompleted: { message in
                        handlePhase4Completed(message)
                    },
                    onRefreshRequested: {
                        await model.reloadForAction()
                    }
                )
            }
        }
    }

    /// Phase 4 操作成功：顶部展示短暂成功提示，并刷新详情与列表。
    private func handlePhase4Completed(_ message: String) {
        showActionNotice(message)
        Task {
            await model.reloadForAction()
            onOrderChanged?()
        }
    }

    private func showActionNotice(_ message: String) {
        noticeDismissTask?.cancel()
        actionNotice = message
        noticeDismissTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(4))
            guard !Task.isCancelled else { return }
            if actionNotice == message {
                actionNotice = nil
            }
        }
    }

    // MARK: - 订单概览

    private func overviewCard(_ detail: SalesOrderDetail) -> some View {
        let orderStatus = SalesOrdersPresentation.orderStatus(detail.orderStatus)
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
                    .accessibilityLabel(copiedOrderNo ? "已复制订单编号" : "复制订单编号")

                    Spacer(minLength: 0)

                    SalesOrderStatusBadge(title: orderStatus.title, tone: orderStatus.tone)
                }

                QsFlowLayout(spacing: 6) {
                    SalesOrderMicroTag(
                        title: detail.fulfillmentStatus.detailTitle,
                        style: detail.fulfillmentStatus.microTagStyle
                    )
                    SalesOrderMicroTag(
                        title: detail.paymentStatus.detailTitle,
                        style: detail.paymentStatus.detailMicroTagStyle
                    )
                    if detail.isReplacementParts {
                        Text("补发配件")
                            .font(AppTypography.caption)
                            .foregroundStyle(AppColor.titanium2Text)
                    }
                }

                if let hold = detail.completionHold {
                    noticeRow(text: hold.message)
                }

                HStack(alignment: .center, spacing: 4) {
                    Text("\(detail.orderDate.isEmpty ? "—" : detail.orderDate) 下单 · 出单人")
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium2Text)
                        .lineLimit(1)
                    SalesOrderPersonLabel(
                        name: SalesOrdersLogic.displayName(detail.issuer),
                        avatarURL: detail.issuer.avatarURL,
                        imageStore: session.communityImages,
                        avatarSize: 18,
                        font: AppTypography.caption,
                        foregroundStyle: AppColor.titanium2Text
                    )
                }
                .accessibilityElement(children: .combine)

                if !detail.remark.isEmpty {
                    HStack(alignment: .top, spacing: AppSpacing.sm) {
                        Image(systemName: "bubble.left")
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(AppColor.titanium)
                            .padding(.top, 1)
                            .accessibilityHidden(true)

                        Text(detail.remark)
                            .font(AppTypography.secondary)
                            .foregroundStyle(AppColor.ink)
                            .fixedSize(horizontal: false, vertical: true)
                            .textSelection(.enabled)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, AppSpacing.md)
                    .padding(.vertical, AppSpacing.sm)
                    .background(
                        AppColor.tile,
                        in: RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
                    )
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: - 客户信息

    private func customerCard(_ detail: SalesOrderDetail) -> some View {
        let customer = detail.customer
        let address = customerAddressLine(customer)
        return detailCard("客户信息") {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .center, spacing: AppSpacing.sm) {
                    Text(customer.name)
                        .font(AppTypography.sectionTitle)
                        .foregroundStyle(AppColor.ink)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    detailPhoneLink(customer.phone)
                        .fixedSize(horizontal: true, vertical: false)
                        .layoutPriority(1)
                }

                // 姓名行与地址区仅保留视觉 12pt 间距，避免 44pt 命中区把分割线上下撑出大空白。
                hairline
                    .padding(.vertical, 12)

                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .center, spacing: AppSpacing.xs) {
                        Text("收货地址")
                            .font(AppTypography.caption)
                            .foregroundStyle(AppColor.titanium2Text)
                        Spacer(minLength: 0)
                        Button {
                            copyAddress(address)
                        } label: {
                            expandedVerticalHitArea(expansion: 13) {
                                HStack(spacing: 4) {
                                    Image(systemName: copiedAddress ? "checkmark" : "square.on.square")
                                        .font(.system(size: 11, weight: copiedAddress ? .semibold : .medium))
                                    Text(copiedAddress ? "已复制" : "复制")
                                        .font(AppTypography.caption.weight(.medium))
                                }
                                .foregroundStyle(copiedAddress ? AppColor.brand : AppColor.titanium)
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(copiedAddress ? "已复制收货地址" : "复制收货地址")
                    }

                    Text(address)
                        .font(AppTypography.body)
                        .foregroundStyle(AppColor.ink)
                        .lineSpacing(2)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                        .padding(.top, AppSpacing.xs)

                    if let socialNames = customer.socialNames {
                        Text(socialNames)
                            .font(AppTypography.caption)
                            .foregroundStyle(AppColor.titanium)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 6)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// 详情页优先展示完整地址原文（不插入省市分隔点），并去掉开头的「中国台湾」地区前缀；空地址回退未填写占位。
    private func customerAddressLine(_ customer: SalesOrderCustomer) -> String {
        let rawFull = customer.fullAddress.trimmingCharacters(in: .whitespacesAndNewlines)
        let full = rawFull.hasPrefix("中国台湾")
            ? String(rawFull.dropFirst("中国台湾".count))
                .trimmingCharacters(in: .whitespacesAndNewlines)
            : rawFull
        if !full.isEmpty {
            return full
        }
        let detail = customer.addressDetail.trimmingCharacters(in: .whitespacesAndNewlines)
        if !detail.isEmpty {
            return detail
        }
        return "未填写地址"
    }

    /// 详情页电话：无底色胶囊的蓝字 + 电话小图标，整行保持 44pt 可点击拨号。
    @ViewBuilder
    private func detailPhoneLink(_ rawPhone: String) -> some View {
        let phone = rawPhone.trimmingCharacters(in: .whitespacesAndNewlines)
        if !phone.isEmpty, let url = telephoneURL(phone) {
            let display = SalesOrdersFormatting.formatPhone(phone)
            Link(destination: url) {
                expandedVerticalHitArea(expansion: 12) {
                    HStack(spacing: 4) {
                        Image(systemName: "phone.fill")
                            .font(.system(size: 11, weight: .semibold))
                        Text(display)
                            .font(AppTypography.secondary.weight(.medium).monospacedDigit())
                            .lineLimit(1)
                    }
                    .foregroundStyle(AppColor.info)
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("拨打电话 \(display)")
        }
        else if !phone.isEmpty {
            Text(phone)
                .font(AppTypography.secondary.monospacedDigit())
                .foregroundStyle(AppColor.titanium)
        }
        else {
            Text("未填电话")
                .font(AppTypography.captionSmall)
                .foregroundStyle(AppColor.titanium2Text)
        }
    }

    // MARK: - 金额与收款进度

    private func amountCard(_ detail: SalesOrderDetail) -> some View {
        let amounts = detail.amounts
        let pendingRaw = pendingAmountRaw
        let segments = SalesOrdersFormatting.progressSegments(
            received: amounts.receivedAmount,
            pending: pendingRaw,
            agreed: amounts.agreedTotalAmount
        )
        let percent = Int((segments.received * 100).rounded())
        let receivedTone = isZero(amounts.receivedAmount) ? AppColor.titanium2Text : AppColor.ink
        let depositTone = isZero(amounts.depositDueAmount) ? AppColor.titanium2Text : AppColor.ink
        let balanceTone = isZero(amounts.balanceDueAmount) ? AppColor.titanium2Text : AppColor.ink
        let hasReceivedLegend = isPositive(amounts.receivedAmount)
        let hasPendingLegend = pendingRaw != nil && segments.pending > 0
        let pendingTitle = pendingLegendTitle

        return detailCard("金额与收款进度", trailing: detail.currency.rawValue) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(detail.currency.rawValue)
                            .font(AppTypography.caption.weight(.medium))
                            .foregroundStyle(AppColor.titanium2Text)
                        Text(SalesOrdersFormatting.formatAmount(amounts.agreedTotalAmount))
                            .font(AppTypography.feedNumber.monospacedDigit())
                            .foregroundStyle(AppColor.ink)
                            .lineLimit(1)
                            .minimumScaleFactor(0.5)
                            .allowsTightening(true)
                    }
                    Spacer(minLength: 4)
                    Text("已收 \(percent)%")
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium2Text)
                        .monospacedDigit()
                        .fixedSize()
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel(
                    "约定合计 \(detail.currency.rawValue) \(SalesOrdersFormatting.formatAmount(amounts.agreedTotalAmount))，已收 \(percent)%"
                )

                // 进度条按比例拼接已入账（品牌绿）与在途申请（琥珀），总比例由 progressSegments 封顶保证不越界。
                GeometryReader { proxy in
                    let totalWidth = proxy.size.width
                    let receivedWidth = segments.received > 0
                        ? max(totalWidth * segments.received, 4)
                        : 0
                    let pendingWidth = segments.pending > 0
                        ? min(
                            max(totalWidth * segments.pending, 4),
                            max(totalWidth - receivedWidth, 0)
                        )
                        : 0
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(AppColor.titanium2.opacity(0.18))
                        HStack(spacing: 0) {
                            if receivedWidth > 0 {
                                Rectangle()
                                    .fill(AppColor.brand)
                                    .frame(width: receivedWidth)
                            }
                            if pendingWidth > 0 {
                                Rectangle()
                                    .fill(AppColor.warningFill)
                                    .frame(width: pendingWidth)
                            }
                        }
                        .clipShape(Capsule())
                    }
                }
                .frame(height: 4)
                .accessibilityHidden(true)

                if hasReceivedLegend || hasPendingLegend {
                    QsFlowLayout(spacing: AppSpacing.md) {
                        if hasReceivedLegend {
                            amountLegendItem(
                                color: AppColor.brand,
                                text: "已入账 \(SalesOrdersFormatting.formatAmount(amounts.receivedAmount))"
                            )
                        }
                        if hasPendingLegend, let pendingRaw {
                            amountLegendItem(
                                color: AppColor.warningFill,
                                text: "\(pendingTitle) \(SalesOrdersFormatting.formatAmount(pendingRaw))"
                            )
                        }
                    }
                }

                hairline

                // 两行两列：每行左列左对齐、右列右对齐，左右边界与顶部 TWD 总额、已收百分比对齐。
                VStack(alignment: .leading, spacing: AppSpacing.md) {
                    HStack(alignment: .top, spacing: AppSpacing.sm) {
                        secondaryAmountColumn(
                            "已收",
                            raw: amounts.receivedAmount,
                            currency: detail.currency,
                            tone: receivedTone,
                            alignment: .leading
                        )
                        secondaryAmountColumn(
                            "未结",
                            raw: amounts.outstandingAmount,
                            currency: detail.currency,
                            tone: isPositive(amounts.outstandingAmount) ? AppColor.warning : AppColor.titanium,
                            alignment: .trailing
                        )
                    }
                    HStack(alignment: .top, spacing: AppSpacing.sm) {
                        secondaryAmountColumn(
                            "约定定金",
                            raw: amounts.depositDueAmount,
                            currency: detail.currency,
                            tone: depositTone,
                            alignment: .leading
                        )
                        secondaryAmountColumn(
                            "约定尾款",
                            raw: amounts.balanceDueAmount,
                            currency: detail.currency,
                            tone: balanceTone,
                            alignment: .trailing
                        )
                    }
                }
            }
        }
    }

    /// 当前在途收款申请金额（仅正数时返回原字符串，供进度条与图例共用）。
    private var pendingAmountRaw: String? {
        guard
            let raw = model.receiptPage?.pendingAmount,
            let value = SalesOrdersFormatting.parseDecimal(raw),
            value > 0
        else {
            return nil
        }
        return raw
    }

    /// 在途图例文案：按当前在途申请状态细分，混合或缺失状态时回落为通用的「在途申请」。
    private var pendingLegendTitle: String {
        guard let items = model.receiptPage?.items else {
            return "在途申请"
        }
        let inFlight = items.filter { $0.status.isInFlight }
        guard let first = inFlight.first, inFlight.allSatisfy({ $0.status == first.status }) else {
            return "在途申请"
        }
        switch first.status {
        case .pendingReview: return "待发群申请"
        case .pendingConfirm: return "待确认申请"
        case .pendingPosting: return "待入账申请"
        case .approved, .rejected, .cancelled: return "在途申请"
        }
    }

    /// 金额进度图例项：6pt 语义色圆点 + 13pt 灰色说明与金额。
    private func amountLegendItem(color: Color, text: String) -> some View {
        HStack(spacing: 5) {
            Circle()
                .fill(color)
                .frame(width: 6, height: 6)
                .accessibilityHidden(true)
            Text(text)
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium2Text)
                .monospacedDigit()
                .lineLimit(1)
        }
        .fixedSize()
        .accessibilityElement(children: .combine)
    }

    private func secondaryAmountColumn(
        _ title: String,
        raw: String,
        currency: SalesOrderCurrency,
        tone: Color = AppColor.titanium,
        alignment: HorizontalAlignment = .leading
    ) -> some View {
        let frameAlignment = Alignment(horizontal: alignment, vertical: .center)
        return VStack(alignment: alignment, spacing: 3) {
            Text(title)
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium2Text)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: frameAlignment)
            Text(SalesOrdersFormatting.formatAmount(raw))
                .font(AppTypography.accountName.weight(.semibold).monospacedDigit())
                .foregroundStyle(tone)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity, alignment: frameAlignment)
        }
        .frame(maxWidth: .infinity, alignment: frameAlignment)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title) \(currency.rawValue) \(raw)")
    }

    // MARK: - 商品明细

    private func linesCard(_ detail: SalesOrderDetail) -> some View {
        let total = detail.lines.count
        let shouldCollapse = total > 5
        let visibleCount = shouldCollapse && !isLinesExpanded ? 4 : total
        let displayedLines = Array(detail.lines.prefix(visibleCount))
        return detailCard("商品明细", trailing: "共 \(total) 项") {
            if detail.lines.isEmpty {
                emptyInline("暂无商品明细")
            }
            else {
                ForEach(Array(displayedLines.enumerated()), id: \.element.id) { index, line in
                    lineRow(line)
                    if index < displayedLines.count - 1 {
                        hairline
                            .padding(.vertical, AppSpacing.sm)
                    }
                }

                if shouldCollapse {
                    Button {
                        withAnimation(.easeInOut(duration: 0.18)) {
                            isLinesExpanded.toggle()
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Text(isLinesExpanded ? "收起商品" : "展开其余 \(total - 4) 项商品")
                                .font(AppTypography.caption.weight(.medium))
                            Image(systemName: isLinesExpanded ? "chevron.up" : "chevron.down")
                                .font(.system(size: 10, weight: .semibold))
                        }
                        .foregroundStyle(AppColor.brand)
                        .frame(maxWidth: .infinity, minHeight: AppControlSize.minimumTouchTarget)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .padding(.top, AppSpacing.xs)
                    .accessibilityLabel(
                        isLinesExpanded ? "收起商品明细" : "展开其余 \(total - 4) 项商品"
                    )
                }
            }
        }
    }

    private func lineRow(_ line: SalesOrderLine) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: AppSpacing.md) {
                lineThumbnail(line)

                VStack(alignment: .leading, spacing: 6) {
                    Text(line.productName)
                        .font(AppTypography.accountName)
                        .foregroundStyle(AppColor.ink)
                        .fixedSize(horizontal: false, vertical: true)

                    HStack(alignment: .center, spacing: AppSpacing.sm) {
                        SalesOrderMicroTag(
                            title: line.lineType.badgeTitle,
                            style: line.lineType == .catalog ? .neutral : .warning
                        )
                        if !line.productNo.isEmpty {
                            Text(line.productNo)
                                .font(AppTypography.secondary)
                                .foregroundStyle(AppColor.titanium)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                        }
                    }

                    if !line.attributes.isEmpty {
                        Text(line.attributes.map { "\($0.title)：\($0.value)" }.joined(separator: " · "))
                            .font(AppTypography.caption)
                            .foregroundStyle(AppColor.titanium2Text)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            priceTile(line)

            if !line.description.isEmpty {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("备注")
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium2Text)
                        .fixedSize()
                    Text(line.description)
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    /// 商品缩略图占位：详情行契约不含产品主图，目录产品使用图片占位图标、自定义产品使用六边形图标。
    private func lineThumbnail(_ line: SalesOrderLine) -> some View {
        Image(systemName: line.lineType == .catalog ? "photo" : "hexagon")
            .font(.system(size: line.lineType == .catalog ? 19 : 22, weight: .regular))
            .foregroundStyle(AppColor.titanium2)
            .frame(width: 48, height: 48)
            .background(
                AppColor.tile,
                in: RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
            )
            .accessibilityHidden(true)
    }

    /// 价格块：左侧实际单价（有差异时附标准价）、中间数量胶囊、右侧行合计。
    private func priceTile(_ line: SalesOrderLine) -> some View {
        HStack(alignment: .center, spacing: AppSpacing.sm) {
            VStack(alignment: .leading, spacing: 2) {
                Text(SalesOrdersFormatting.formatAmount(line.actualUnitPriceAmount))
                    .font(AppTypography.body.weight(.semibold).monospacedDigit())
                    .foregroundStyle(
                        isZero(line.actualUnitPriceAmount) ? AppColor.titanium2Text : AppColor.ink
                    )
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)

                if line.hasPriceDifference {
                    Text("标准价 \(SalesOrdersFormatting.formatAmount(line.standardUnitPriceAmount))")
                        .font(AppTypography.caption.monospacedDigit())
                        .foregroundStyle(AppColor.titanium2Text)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Text("× \(line.quantity)")
                .font(AppTypography.caption.weight(.semibold).monospacedDigit())
                .foregroundStyle(AppColor.ink)
                .lineLimit(1)
                .padding(.horizontal, 10)
                .frame(height: 26)
                .background(AppColor.surface, in: Capsule())
                .overlay {
                    Capsule()
                        .strokeBorder(AppColor.hair, lineWidth: 0.5)
                }
                .fixedSize()

            Text(SalesOrdersFormatting.formatAmount(line.lineTotalAmount))
                .font(AppTypography.accountName.monospacedDigit())
                .foregroundStyle(
                    isZero(line.lineTotalAmount) ? AppColor.titanium2Text : AppColor.ink
                )
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(.horizontal, AppSpacing.md)
        .padding(.vertical, 10)
        .background(
            AppColor.tile,
            in: RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
        )
    }

    // MARK: - 收款记录与申请

    @ViewBuilder
    private func receiptsCard(_ detail: SalesOrderDetail) -> some View {
        if detail.payments.isEmpty, isReceiptRequestsEmpty {
            VStack(alignment: .leading, spacing: 6) {
                sectionHeader("收款与申请")
                QsContentCard(
                    padding: AppSpacing.cardPaddingCompact,
                    cornerRadius: Self.cardCornerRadius
                ) {
                    Text("暂无收款记录与收款申请")
                        .font(AppTypography.secondary)
                        .foregroundStyle(AppColor.titanium2Text)
                        .frame(maxWidth: .infinity, minHeight: 28, alignment: .leading)
                }
            }
        }
        else {
            detailCard("收款与申请", trailing: detail.currency.rawValue) {
                VStack(alignment: .leading, spacing: 12) {
                    paymentsSection(detail)
                    hairline
                    requestsSection()
                }
            }
        }
    }

    /// 收款记录区：列表项复用收款申请灰色卡片结构；收款记录契约无业务编号，以短 ID 作为行标识。
    private func paymentsSection(_ detail: SalesOrderDetail) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
                Text("收款记录")
                    .font(AppTypography.body.weight(.medium))
                    .foregroundStyle(AppColor.ink)
                Spacer(minLength: 0)
                if detail.payments.isEmpty {
                    Text("暂无记录")
                        .font(AppTypography.secondary)
                        .foregroundStyle(AppColor.titanium2Text)
                }
                else {
                    Text("\(detail.payments.count) 笔")
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium2Text)
                        .monospacedDigit()
                }
            }
            if !detail.payments.isEmpty {
                VStack(spacing: 10) {
                    ForEach(detail.payments) { payment in
                        paymentRow(payment)
                    }
                }
            }
        }
    }

    /// 收款申请区：标题行右侧展示在途金额，列表使用与收款记录一致的灰色卡片。
    private func requestsSection() -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
                Text("收款申请")
                    .font(AppTypography.accountName)
                    .foregroundStyle(AppColor.ink)
                Spacer(minLength: 0)
                if isReceiptRequestsEmpty {
                    Text("暂无申请")
                        .font(AppTypography.secondary)
                        .foregroundStyle(AppColor.titanium2Text)
                }
                else if let pendingAmount = model.receiptPage?.pendingAmount,
                        let value = SalesOrdersFormatting.parseDecimal(pendingAmount),
                        value > 0 {
                    Text("在途 \(SalesOrdersFormatting.formatAmount(pendingAmount))")
                        .font(AppTypography.body.weight(.semibold).monospacedDigit())
                        .foregroundStyle(AppColor.info)
                }
            }
            if !isReceiptRequestsEmpty {
                receiptRequestSection()
            }
        }
    }

    /// 收款申请已加载为空且无错误时，与「收款记录」保持同一单行左右对齐空态。
    private var isReceiptRequestsEmpty: Bool {
        model.receiptPage?.items.isEmpty == true
            && model.receiptErrorMessage == nil
            && !model.isReceiptLoading
    }

    private func paymentRow(_ payment: SalesOrderPayment) -> some View {
        let isVoided = payment.isVoided
        let voucherAction: (() -> Void)?
        if let voucher = payment.voucher {
            voucherAction = {
                viewerTarget = SalesOrderFileTarget(
                    id: "doc-\(voucher.id)",
                    orderID: orderID,
                    title: voucher.title.isEmpty ? "收款凭证" : voucher.title,
                    source: .document(
                        documentID: voucher.id,
                        filename: voucher.originalFilename,
                        mimeType: voucher.mimeType
                    )
                )
            }
        }
        else {
            voucherAction = nil
        }
        let voidAction: (() -> Void)? = SalesOrderPhase4Logic.canVoidPayment(
            payment,
            permissions: context.permissions
        )
            ? { actionSheet = .voidPayment(payment) }
            : nil
        return receiptEntryCard(
            badgeTitle: isVoided ? "已作废" : "已入账",
            badgeStyle: receiptTagStyle(isVoided ? .danger : .success),
            number: paymentDisplayNo(payment),
            amount: payment.amount,
            isMuted: isVoided,
            method: payment.paymentMethod,
            paymentType: payment.paymentType.title,
            receivedAt: payment.receivedAt,
            remark: payment.remark,
            extraNote: isVoided && !payment.voidReason.isEmpty ? "作废原因：\(payment.voidReason)" : nil,
            extraNoteIsDestructive: true,
            footerPerson: payment.createdBy,
            footerAt: payment.createdAt,
            footerVerb: "入账",
            voucherAccessibilityLabel: voucherAction == nil ? nil : "查看收款凭证",
            voucherAction: voucherAction,
            voidAction: voidAction
        )
    }

    /// 收款记录契约没有业务编号，回退展示支付记录 UUID 前 8 位大写作为行标识。
    private func paymentDisplayNo(_ payment: SalesOrderPayment) -> String {
        String(payment.id.prefix(8)).uppercased()
    }

    @ViewBuilder
    private func receiptRequestSection() -> some View {
        if model.isReceiptLoading, model.receiptPage == nil {
            HStack(spacing: AppSpacing.xs) {
                ProgressView()
                    .controlSize(.small)
                    .tint(AppColor.titanium)
                Text("正在加载收款申请…")
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium)
            }
        }
        else if let page = model.receiptPage {
            if let error = model.receiptErrorMessage {
                retryRow(error) {
                    Task {
                        await model.retryReceiptRequests()
                    }
                }
            }

            if !page.items.isEmpty {
                VStack(spacing: 10) {
                    ForEach(page.items) { request in
                        receiptRequestRow(request)
                    }
                }
                if page.total > page.items.count {
                    Text("共 \(page.total) 条，显示最近 \(page.items.count) 条")
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium2Text)
                        .padding(.top, 2)
                }
            }
        }
        else if let error = model.receiptErrorMessage {
            retryRow(error) {
                Task {
                    await model.retryReceiptRequests()
                }
            }
        }
        else {
            emptyInline("暂无收款申请")
        }
    }

    private func receiptRequestRow(_ request: SalesReceiptRequest) -> some View {
        let tone = SalesOrdersLogic.receiptStatusTone(request.status)
        let extraNote: String?
        let extraNoteIsDestructive: Bool
        if request.status == .rejected, !request.reviewRemark.isEmpty {
            extraNote = "驳回备注：\(request.reviewRemark)"
            extraNoteIsDestructive = true
        }
        else if request.status == .cancelled, !request.cancelReason.isEmpty {
            extraNote = "取消原因：\(request.cancelReason)"
            extraNoteIsDestructive = false
        }
        else {
            extraNote = nil
            extraNoteIsDestructive = false
        }
        let voucherAction: (() -> Void)?
        if let voucher = request.voucher {
            voucherAction = {
                viewerTarget = SalesOrderFileTarget(
                    id: "voucher-\(request.id)",
                    orderID: orderID,
                    title: voucher.title.isEmpty ? "收款申请凭证" : voucher.title,
                    source: .receiptVoucher(requestID: request.id, mimeType: voucher.mimeType)
                )
            }
        }
        else {
            voucherAction = nil
        }
        let cancelAction: (() -> Void)? = SalesOrderActionLogic.canCancelReceiptRequest(
            request: request,
            permissions: context.permissions
        )
            ? { actionSheet = .cancelRequest(request) }
            : nil
        return receiptEntryCard(
            badgeTitle: request.status.title,
            badgeStyle: receiptTagStyle(tone),
            number: request.displayNo,
            amount: request.amount,
            isMuted: false,
            method: request.paymentMethodName,
            paymentType: request.paymentType.title,
            receivedAt: request.receivedAt,
            remark: request.remark,
            extraNote: extraNote,
            extraNoteIsDestructive: extraNoteIsDestructive,
            footerPerson: request.submittedBy,
            footerAt: request.submittedAt,
            footerVerb: "提交",
            voucherAccessibilityLabel: voucherAction == nil ? nil : "查看收款申请凭证",
            voucherAction: voucherAction,
            cancelAction: cancelAction
        )
    }

    /// 收款记录/收款申请共用的灰色条目卡片：徽标 + 编号 + 金额、方式/类型与收款时间、备注、底部分隔线与提交人/凭证按钮。
    private func receiptEntryCard(
        badgeTitle: String,
        badgeStyle: SalesOrderTagStyle,
        number: String,
        amount: String,
        isMuted: Bool,
        method: String,
        paymentType: String,
        receivedAt: Date,
        remark: String,
        extraNote: String?,
        extraNoteIsDestructive: Bool,
        footerPerson: SalesOrderPerson,
        footerAt: Date,
        footerVerb: String,
        voucherAccessibilityLabel: String?,
        voucherAction: (() -> Void)?,
        cancelAction: (() -> Void)? = nil,
        voidAction: (() -> Void)? = nil
    ) -> some View {
        let methodAndType = metaLine([
            method.isEmpty ? nil : method,
            paymentType.isEmpty ? nil : paymentType,
        ])
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: AppSpacing.sm) {
                SalesOrderMicroTag(title: badgeTitle, style: badgeStyle)
                Text(number)
                    .font(AppTypography.body.weight(.semibold).monospacedDigit())
                    .foregroundStyle(isMuted ? AppColor.titanium : AppColor.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Spacer(minLength: 4)
                Text(SalesOrdersFormatting.formatAmount(amount))
                    .font(AppTypography.accountName.monospacedDigit())
                    .foregroundStyle(isMuted ? AppColor.titanium : AppColor.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }

            HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
                Text(methodAndType)
                    .font(AppTypography.secondary)
                    .foregroundStyle(AppColor.titanium)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                Spacer(minLength: 4)
                Text("收款 \(SalesOrdersFormatting.formatShortDateTime(receivedAt))")
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium2Text)
                    .monospacedDigit()
                    .fixedSize()
            }

            if !remark.isEmpty {
                receiptNoteRow(label: "备注", text: remark)
            }

            if let extraNote, !extraNote.isEmpty {
                Text(extraNote)
                    .font(AppTypography.caption)
                    .foregroundStyle(
                        extraNoteIsDestructive ? AppColor.destructive : AppColor.titanium2Text
                    )
                    .fixedSize(horizontal: false, vertical: true)
            }

            hairline

            HStack(alignment: .center, spacing: AppSpacing.sm) {
                receiptFooterLabel(person: footerPerson, date: footerAt, verb: footerVerb)
                    .layoutPriority(1)
                Spacer(minLength: 4)
                if let cancelAction {
                    receiptCancelButton(action: cancelAction)
                }
                if let voidAction {
                    receiptVoidButton(action: voidAction)
                }
                if let voucherAction, let voucherAccessibilityLabel {
                    receiptVoucherButton(
                        accessibilityLabel: voucherAccessibilityLabel,
                        action: voucherAction
                    )
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(AppSpacing.md)
        .background(
            AppColor.tile,
            in: RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
        )
    }

    private func receiptNoteRow(label: String, text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(label)
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium2Text)
                .fixedSize()
            Text(text)
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// 条目底部信息：头像 + `提交人 · MM-dd HH:mm 动作`，无姓名时仅保留时间与动作。
    @ViewBuilder
    private func receiptFooterLabel(person: SalesOrderPerson, date: Date, verb: String) -> some View {
        let name = person.name.trimmingCharacters(in: .whitespacesAndNewlines)
        let timestamp = "\(SalesOrdersFormatting.formatShortDateTime(date)) \(verb)"
        if name.isEmpty {
            Text(timestamp)
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium2Text)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        else {
            HStack(alignment: .center, spacing: 4) {
                SalesOrderPersonLabel(
                    name: name,
                    avatarURL: person.avatarURL,
                    imageStore: session.communityImages,
                    avatarSize: 18,
                    font: AppTypography.caption,
                    foregroundStyle: AppColor.titanium2Text
                )
                Text("·")
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium2Text)
                Text(timestamp)
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium2Text)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
        }
    }

    private func receiptTagStyle(_ tone: SalesOrderTone) -> SalesOrderTagStyle {
        SalesOrderTagStyle(
            foreground: tone.foreground,
            background: tone.background,
            border: tone.border
        )
    }

    /// 条目取消申请入口：危险红纯文字按钮，热区 44pt 不增加卡片高度。
    private func receiptCancelButton(action: @escaping () -> Void) -> some View {
        Button(action: action) {
            expandedVerticalHitArea(expansion: 13) {
                Text("取消申请")
                    .font(AppTypography.caption.weight(.medium))
                    .foregroundStyle(AppColor.destructive)
                    .lineLimit(1)
            }
        }
        .buttonStyle(.plain)
        .fixedSize()
        .layoutPriority(2)
        .accessibilityLabel("取消收款申请")
    }

    /// 条目作废收款入口：危险红纯文字按钮，热区 44pt 不增加卡片高度。
    private func receiptVoidButton(action: @escaping () -> Void) -> some View {
        Button(action: action) {
            expandedVerticalHitArea(expansion: 13) {
                Text("作废")
                    .font(AppTypography.caption.weight(.medium))
                    .foregroundStyle(AppColor.destructive)
                    .lineLimit(1)
            }
        }
        .buttonStyle(.plain)
        .fixedSize()
        .layoutPriority(2)
        .accessibilityLabel("作废收款")
    }

    /// 条目凭证入口：白色胶囊 + 品牌绿图标/文字，视觉 30pt、热区 44pt。
    private func receiptVoucherButton(accessibilityLabel: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            expandedVerticalHitArea(expansion: 7) {
                HStack(spacing: 5) {
                    Image(systemName: "doc.text.image")
                        .font(.system(size: 12, weight: .medium))
                    Text("查看凭证")
                        .font(AppTypography.caption.weight(.medium))
                }
                .foregroundStyle(AppColor.brand)
                .padding(.horizontal, 12)
                .frame(height: 30)
                .background(AppColor.surface, in: Capsule())
                .overlay {
                    Capsule()
                        .strokeBorder(AppColor.hair, lineWidth: 0.5)
                }
                .shadow(color: AppColor.cardShadow, radius: 2, x: 0, y: 1)
            }
        }
        .buttonStyle(.plain)
        .fixedSize()
        .layoutPriority(2)
        .accessibilityLabel(accessibilityLabel)
    }

    // MARK: - 单据与附件

    private func documentsCard(_ detail: SalesOrderDetail) -> some View {
        let active = detail.activeDocuments
        let detached = detail.detachedDocuments
        return detailCard("单据与附件", trailing: "\(active.count) 份") {
            if active.isEmpty {
                emptyInline("暂无单据")
            }
            else {
                ForEach(Array(active.enumerated()), id: \.element.id) { index, document in
                    documentRow(document)
                    if index < active.count - 1 {
                        hairline
                    }
                }
            }

            if !detached.isEmpty {
                hairline
                    .padding(.vertical, AppSpacing.xs)

                Button {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        isDetachedExpanded.toggle()
                    }
                } label: {
                    HStack(spacing: AppSpacing.xs) {
                        Text("已解除单据 \(detached.count)")
                            .font(AppTypography.caption.weight(.medium))
                            .foregroundStyle(AppColor.titanium)
                        Spacer(minLength: 0)
                        Image(systemName: isDetachedExpanded ? "chevron.up" : "chevron.down")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(AppColor.titanium2)
                    }
                    .frame(minHeight: AppControlSize.minimumTouchTarget)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isDetachedExpanded ? "收起已解除单据" : "展开已解除单据")

                if isDetachedExpanded {
                    ForEach(Array(detached.enumerated()), id: \.element.id) { index, document in
                        documentRow(document)
                            .opacity(0.72)
                        if index < detached.count - 1 {
                            hairline
                        }
                    }
                }
            }
        }
    }

    private func documentRow(_ document: SalesOrderDocument) -> some View {
        let title = documentDisplayTitle(document)
        let uploader = document.createdBy.name.trimmingCharacters(in: .whitespacesAndNewlines)
        return Button {
            openDocument(document)
        } label: {
            HStack(alignment: .center, spacing: AppSpacing.sm) {
                Image(systemName: document.documentType.systemImage)
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(AppColor.titanium)
                    .frame(width: 40, height: 40)
                    .background(
                        AppColor.tile,
                        in: RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
                    )
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 5) {
                    Text(title)
                        .font(AppTypography.body.weight(.medium))
                        .foregroundStyle(AppColor.ink)
                        .lineLimit(2)
                        .truncationMode(.tail)

                    HStack(alignment: .center, spacing: 5) {
                        SalesOrderMicroTag(
                            title: document.documentType.title,
                            style: document.documentType.tagStyle
                        )
                        if !uploader.isEmpty {
                            SalesOrderPersonLabel(
                                name: uploader,
                                avatarURL: document.createdBy.avatarURL,
                                imageStore: session.communityImages,
                                avatarSize: 20,
                                font: AppTypography.secondary,
                                foregroundStyle: AppColor.titanium
                            )
                            Text("·")
                                .font(AppTypography.caption)
                                .foregroundStyle(AppColor.titanium2Text)
                        }
                        Text(SalesOrdersFormatting.formatShortDateTime(document.createdAt))
                            .font(AppTypography.caption)
                            .foregroundStyle(AppColor.titanium2Text)
                            .monospacedDigit()
                            .lineLimit(1)
                            .fixedSize()
                    }
                }

                Spacer(minLength: 0)

                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(AppColor.titanium2)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 56)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("查看单据 \(title)")
    }

    private func documentDisplayTitle(_ document: SalesOrderDocument) -> String {
        let title = document.title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !title.isEmpty {
            return title
        }
        let filename = document.originalFilename.trimmingCharacters(in: .whitespacesAndNewlines)
        return filename.isEmpty ? "未填写" : filename
    }

    private func openDocument(_ document: SalesOrderDocument) {
        viewerTarget = SalesOrderFileTarget(
            id: "doc-\(document.id)",
            orderID: orderID,
            title: documentDisplayTitle(document),
            source: .document(
                documentID: document.id,
                filename: document.originalFilename,
                mimeType: document.mimeType
            )
        )
    }

    // MARK: - 变更记录

    private func changesCard(_ detail: SalesOrderDetail) -> some View {
        let total = detail.statusHistory.count + detail.amountRevisions.count
        return VStack(alignment: .leading, spacing: 6) {
            Button {
                withAnimation(.easeInOut(duration: 0.18)) {
                    isChangesExpanded.toggle()
                }
            } label: {
                // 视觉保持 13pt 标题紧贴卡片，纵向热区通过负 padding 扩展到 44pt，不撑开间距。
                expandedVerticalHitArea(expansion: 13) {
                    sectionHeader(
                        "变更记录",
                        trailing: "\(total) 条",
                        trailingChevron: isChangesExpanded ? "chevron.up" : "chevron.down"
                    )
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isChangesExpanded ? "收起变更记录" : "展开变更记录")

            if isChangesExpanded {
                QsContentCard(
                    padding: AppSpacing.cardPaddingCompact,
                    cornerRadius: Self.cardCornerRadius
                ) {
                    // 轻量分段器与下方正文保持 14pt 呼吸间距。
                    VStack(alignment: .leading, spacing: 14) {
                        SalesOrderCompactSegmentedTabs(
                            options: [
                                QsSegmentedTabOption(title: "状态变更 \(detail.statusHistory.count)", value: SalesOrderChangeTab.status),
                                QsSegmentedTabOption(title: "金额变更 \(detail.amountRevisions.count)", value: SalesOrderChangeTab.amount),
                            ],
                            selection: $changeTab
                        )

                        switch changeTab {
                        case .status:
                            statusHistoryContent(detail.statusHistory)
                        case .amount:
                            amountRevisionContent(detail.amountRevisions)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    @ViewBuilder
    private func statusHistoryContent(_ items: [SalesOrderStatusHistory]) -> some View {
        if items.isEmpty {
            emptyInline("暂无状态变更")
        }
        else {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    statusHistoryRow(
                        item,
                        isFirst: index == 0,
                        isLast: index == items.count - 1
                    )
                }
            }
        }
    }

    private func statusHistoryRow(
        _ item: SalesOrderStatusHistory,
        isFirst: Bool,
        isLast: Bool
    ) -> some View {
        let transition = SalesOrdersLogic.historyTransition(
            from: item.fromStatus,
            to: item.toStatus,
            dimension: item.dimension
        )
        let isValueDimension = item.dimension == .customer || item.dimension == .salesInfo
        let title = statusHistoryTitle(item, transition: transition)
        return HStack(alignment: .top, spacing: AppSpacing.sm) {
            ZStack(alignment: .top) {
                if !isLast {
                    Rectangle()
                        .fill(AppColor.hair)
                        .frame(width: 1)
                        .padding(.top, 16)
                        .frame(maxHeight: .infinity, alignment: .top)
                }
                Circle()
                    .fill(isFirst ? AppColor.brand : AppColor.titanium2)
                    .frame(width: 8, height: 8)
                    .padding(.top, 6)
            }
            .frame(width: 8)

            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(item.dimension.title)
                        .font(AppTypography.caption.weight(.medium))
                        .foregroundStyle(AppColor.titanium2Text)
                        .fixedSize()
                    Text("·")
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium2Text)
                    Text(title)
                        .font(AppTypography.body.weight(.medium))
                        .foregroundStyle(AppColor.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if isValueDimension {
                    ForEach(valueHistoryLines(item, transition: transition), id: \.self) { line in
                        Text(line)
                            .font(AppTypography.secondary)
                            .foregroundStyle(AppColor.ink)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                else if !item.reason.isEmpty {
                    Text(item.reason)
                        .font(AppTypography.secondary)
                        .foregroundStyle(AppColor.titanium)
                        .fixedSize(horizontal: false, vertical: true)
                }

                personTimestampRow(
                    person: item.changedBy,
                    timestamp: SalesOrdersFormatting.formatDateTime(item.changedAt)
                )
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.bottom, isLast ? 0 : AppSpacing.md)
        }
    }

    private func statusHistoryTitle(
        _ item: SalesOrderStatusHistory,
        transition: String
    ) -> String {
        switch item.dimension {
        case .salesInfo:
            return item.reason.contains("出单日期") ? "出单日期变更" : "销售信息变更"
        case .customer:
            return "客户信息变更"
        case .order, .fulfillment, .payment:
            return transition.isEmpty ? "\(item.dimension.title)变更" : transition
        }
    }

    /// 客户/销售信息编辑历史的变更内容在 reason 中（分号分隔）；出单日期去掉字段前缀直接展示日期变化。
    private func valueHistoryLines(
        _ item: SalesOrderStatusHistory,
        transition: String
    ) -> [String] {
        var lines: [String] = []
        if !transition.isEmpty, transition != "—" {
            lines.append(transition)
        }
        let segments = item.reason
            .split(separator: "；")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        if item.dimension == .salesInfo {
            for segment in segments {
                let text = segment.hasPrefix("出单日期：")
                    ? String(segment.dropFirst("出单日期：".count))
                    : segment
                let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty, trimmed != transition, !lines.contains(trimmed) {
                    lines.append(trimmed)
                }
            }
        }
        else if !item.reason.isEmpty, item.reason != transition, !lines.contains(item.reason) {
            lines.append(item.reason)
        }
        return lines
    }

    @ViewBuilder
    private func amountRevisionContent(_ items: [SalesOrderAmountRevision]) -> some View {
        if items.isEmpty {
            emptyInline("暂无金额变更")
        }
        else {
            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                ForEach(items) { item in
                    VStack(alignment: .leading, spacing: 4) {
                        revisionLine("约定合计", old: item.oldAgreedTotalAmount, new: item.newAgreedTotalAmount)
                        revisionLine("定金", old: item.oldDepositDueAmount, new: item.newDepositDueAmount)
                        revisionLine("尾款", old: item.oldBalanceDueAmount, new: item.newBalanceDueAmount)
                        revisionLine("行小计", old: item.oldLineSubtotalAmount, new: item.newLineSubtotalAmount)

                        if !item.reason.isEmpty {
                            Text("原因：\(item.reason)")
                                .font(AppTypography.caption)
                                .foregroundStyle(AppColor.titanium)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        personTimestampRow(
                            person: item.changedBy,
                            timestamp: SalesOrdersFormatting.formatDateTime(item.changedAt)
                        )
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    private func revisionLine(_ title: String, old: String, new: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
            Text(title)
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium)
            Spacer(minLength: 0)
            Text("\(SalesOrdersFormatting.formatAmount(old)) → \(SalesOrdersFormatting.formatAmount(new))")
                .font(AppTypography.caption.monospacedDigit())
                .foregroundStyle(AppColor.ink)
        }
    }

    // MARK: - 通用组件

    /// iOS 分组风格内容卡：13pt 浅灰分组标题位于白卡上方，卡片内部只承载业务数据。
    private func detailCard<Content: View>(
        _ title: String,
        trailing: String? = nil,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            sectionHeader(title, trailing: trailing)
            QsContentCard(
                padding: AppSpacing.cardPaddingCompact,
                cornerRadius: Self.cardCornerRadius
            ) {
                VStack(alignment: .leading, spacing: AppSpacing.sm) {
                    content()
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    /// 卡片外部分组标题行：左右内缩 12pt，使标题与右侧计数不贴齐卡片外边缘。
    private func sectionHeader(
        _ title: String,
        trailing: String? = nil,
        trailingChevron: String? = nil
    ) -> some View {
        HStack(alignment: .center, spacing: AppSpacing.xs) {
            Text(title)
                .font(AppTypography.caption.weight(.medium))
                .foregroundStyle(AppColor.titanium)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            if let trailing {
                Text(trailing)
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium2Text)
                    .monospacedDigit()
            }
            if let trailingChevron {
                Image(systemName: trailingChevron)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(AppColor.titanium)
            }
        }
        .padding(.horizontal, 12)
    }

    /// 纵向扩展点击热区但不改变视觉行高；用于 13pt 文本按钮同时维持 44pt 触控标准。
    private func expandedVerticalHitArea<Content: View>(
        expansion: CGFloat,
        @ViewBuilder content: () -> Content
    ) -> some View {
        content()
            .padding(.vertical, expansion)
            .contentShape(Rectangle())
            .padding(.vertical, -expansion)
    }

    /// 人员与时间元信息行：姓名左侧展示头像缩略图，姓名为空时仅展示时间。
    @ViewBuilder
    private func personTimestampRow(person: SalesOrderPerson, timestamp: String) -> some View {
        let name = person.name.trimmingCharacters(in: .whitespacesAndNewlines)
        HStack(alignment: .center, spacing: 5) {
            if !name.isEmpty {
                SalesOrderPersonLabel(
                    name: name,
                    avatarURL: person.avatarURL,
                    imageStore: session.communityImages,
                    avatarSize: 18,
                    font: AppTypography.caption,
                    foregroundStyle: AppColor.titanium2Text
                )
                Text("·")
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium2Text)
            }
            Text(timestamp)
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium2Text)
                .monospacedDigit()
                .lineLimit(1)
        }
    }

    private var hairline: some View {
        Rectangle()
            .fill(AppColor.hair)
            .frame(height: 0.5)
    }

    private func emptyInline(_ text: String) -> some View {
        Text(text)
            .font(AppTypography.secondary)
            .foregroundStyle(AppColor.titanium)
            .padding(.vertical, AppSpacing.xs)
    }

    private func noticeRow(text: String) -> some View {
        HStack(spacing: AppSpacing.xs) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(AppColor.warning)
                .accessibilityHidden(true)
            Text(text)
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.warning)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, AppSpacing.sm)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            AppColor.warningWash,
            in: RoundedRectangle(cornerRadius: 10, style: .continuous)
        )
    }

    private func retryRow(_ message: String, onRetry: @escaping () -> Void) -> some View {
        HStack(spacing: AppSpacing.xs) {
            Text(message)
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.destructive)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button("重试", action: onRetry)
                .font(AppTypography.caption.weight(.medium))
                .foregroundStyle(AppColor.brand)
                .frame(minHeight: AppControlSize.minimumTouchTarget)
                .buttonStyle(.plain)
        }
    }

    private func metaLine(_ parts: [String?]) -> String {
        parts
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
    }

    private func copyOrderNo(_ orderNo: String) {
        UIPasteboard.general.string = orderNo
        copiedOrderNo = true
        UIAccessibility.post(notification: .announcement, argument: "已复制订单编号")
        copyTask?.cancel()
        copyTask = Task {
            try? await Task.sleep(for: .milliseconds(1500))
            guard !Task.isCancelled else { return }
            copiedOrderNo = false
        }
    }

    private func copyAddress(_ address: String) {
        UIPasteboard.general.string = address
        copiedAddress = true
        UIAccessibility.post(notification: .announcement, argument: "已复制收货地址")
        addressCopyTask?.cancel()
        addressCopyTask = Task {
            try? await Task.sleep(for: .milliseconds(1500))
            guard !Task.isCancelled else { return }
            copiedAddress = false
        }
    }

    private func isPositive(_ raw: String) -> Bool {
        guard let value = SalesOrdersFormatting.parseDecimal(raw) else {
            return false
        }
        return value > 0
    }

    private func isZero(_ raw: String) -> Bool {
        guard let value = SalesOrdersFormatting.parseDecimal(raw) else {
            return false
        }
        return value == 0
    }

    private func telephoneURL(_ phone: String) -> URL? {
        let digits = phone.filter { $0.isNumber || $0 == "+" }
        guard !digits.isEmpty else { return nil }
        return URL(string: "tel:\(digits)")
    }
}

/// 详情页变更记录专用轻量分段器：32pt 浅灰轨道、13pt 小字号、白色选中胶囊。
///
/// 相比通用 40pt `QsSegmentedTabs` 更紧凑，避免详情页卡片内视觉过重；沿用
/// `matchedGeometryEffect` + 隐式动画保证同步/异步切换都能滑动，Reduce Motion 时直接切换。
private struct SalesOrderCompactSegmentedTabs<Value: Hashable>: View {
    let options: [QsSegmentedTabOption<Value>]
    @Binding var selection: Value

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var selectionNamespace

    private let trackHeight: CGFloat = 32

    var body: some View {
        ZStack {
            Capsule()
                .fill(AppColor.titanium2.opacity(0.18))
                .overlay {
                    Capsule()
                        .strokeBorder(AppColor.hair, lineWidth: 0.5)
                }

            HStack(spacing: 0) {
                ForEach(options) { option in
                    tabButton(option)
                }
            }
            .padding(.horizontal, 3)
        }
        .frame(maxWidth: .infinity)
        .frame(height: trackHeight)
        .animation(reduceMotion ? nil : selectionSpring, value: selection)
    }

    private var selectionSpring: Animation {
        .spring(response: 0.32, dampingFraction: 0.82)
    }

    private func tabButton(_ option: QsSegmentedTabOption<Value>) -> some View {
        let isSelected = option.value == selection
        return Button {
            selection = option.value
        } label: {
            Text(option.title)
                .font(AppTypography.caption.weight(isSelected ? .semibold : .medium))
                .foregroundStyle(isSelected ? AppColor.brand : AppColor.titanium)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, minHeight: trackHeight - 6)
                .background {
                    if isSelected {
                        Capsule()
                            .fill(AppColor.surface)
                            .overlay {
                                Capsule()
                                    .strokeBorder(AppColor.hair, lineWidth: 0.5)
                            }
                            .shadow(color: AppColor.cardShadow, radius: 3, x: 0, y: 1)
                            .matchedGeometryEffect(
                                id: "salesOrderCompactChangeTabSelection",
                                in: selectionNamespace
                            )
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private enum SalesOrderChangeTab: Hashable {
    case status
    case amount
}

/// 详情页写操作 Sheet 路由。
private enum SalesOrderActionSheet: Identifiable {
    case deliveryReceipt
    case receiptRequest
    case cancelRequest(SalesReceiptRequest)
    case cancelOrder
    case termination
    case terminationReversal
    case voidPayment(SalesOrderPayment)
    case factoryShipment
    case warehouseReceipt
    case newPurchase
    case purchaseCorrection

    var id: String {
        switch self {
        case .deliveryReceipt: "deliveryReceipt"
        case .receiptRequest: "receiptRequest"
        case .cancelRequest(let request): "cancelRequest-\(request.id)"
        case .cancelOrder: "cancelOrder"
        case .termination: "termination"
        case .terminationReversal: "terminationReversal"
        case .voidPayment(let payment): "voidPayment-\(payment.id)"
        case .factoryShipment: "factoryShipment"
        case .warehouseReceipt: "warehouseReceipt"
        case .newPurchase: "newPurchase"
        case .purchaseCorrection: "purchaseCorrection"
        }
    }
}

private extension SalesOrderTagStyle {
    /// 商品明细类型徽标的中性配色（目录产品「产品库」）。
    static let neutral = SalesOrderTagStyle(
        foreground: AppColor.titanium,
        background: AppColor.titanium2.opacity(0.16),
        border: AppColor.hair
    )
}

private extension SalesOrderLineType {
    /// 商品明细行类型徽标短文案：设计稿使用「产品库 / 自定义」。
    var badgeTitle: String {
        switch self {
        case .catalog: "产品库"
        case .custom: "自定义"
        }
    }
}

private extension SalesOrderFulfillmentStatus {
    /// 详情概览卡使用 Web 详情口径的实际履约状态名（如 PREPARING → 备货中）。
    var detailTitle: String {
        switch self {
        case .pending: "待采购"
        case .preparing: "备货中"
        case .landTransit: "陆运中"
        case .warehouseArrived: "已到仓"
        case .seaTransit: "海运中"
        case .signed: "已签收"
        }
    }
}

private extension SalesOrderPaymentStatus {
    /// 详情概览卡付款状态文案：设计稿使用「部分收款」。
    var detailTitle: String {
        switch self {
        case .unpaid: "未付款"
        case .partiallyPaid: "部分收款"
        case .paid: "已付清"
        }
    }

    /// 详情概览卡微胶囊配色：部分收款使用琥珀色强调待收尾款。
    var detailMicroTagStyle: SalesOrderTagStyle {
        switch self {
        case .unpaid: .warning
        case .partiallyPaid: .warning
        case .paid: .brand
        }
    }
}
