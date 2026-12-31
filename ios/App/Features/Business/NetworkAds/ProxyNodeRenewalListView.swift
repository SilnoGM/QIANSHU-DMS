import Auth
import DesignSystem
import NetworkAds
import SwiftUI

/// 运营工作台「网络与广告 > 静态续费」页：本人续费记录、状态页签、搜索分页、详情与新增。
struct ProxyNodeRenewalListView: View {
    let session: AppSession
    let context: AuthContext
    let initialNodeID: String?
    let onInitialNodeConsumed: (() -> Void)?

    @Environment(\.dismiss) private var dismiss
    @State private var model: ProxyNodeRenewalListModel
    @State private var detailTarget: ProxyNodeRenewal?
    @State private var previewTarget: NetworkAdsMediaPreviewTarget?
    @State private var createTarget: ProxyNodeRenewalCreateTarget?
    @State private var didConsumeInitialNode = false

    init(
        session: AppSession,
        context: AuthContext,
        initialNodeID: String? = nil,
        onInitialNodeConsumed: (() -> Void)? = nil
    ) {
        self.session = session
        self.context = context
        self.initialNodeID = initialNodeID
        self.onInitialNodeConsumed = onInitialNodeConsumed
        _model = State(initialValue: ProxyNodeRenewalListModel(
            service: session.networkAds,
            permissions: context.permissions,
            webBaseURL: session.configuration.webBaseURL,
            onUnauthorized: { @MainActor in
                session.handleSessionExpiry()
            }
        ))
    }

    var body: some View {
        ZStack {
            AirBackground()
            ScrollView {
                LazyVStack(alignment: .leading, spacing: AppSpacing.md) {
                    titleSection
                    if let notice = model.noticeMessage {
                        SalesOrderFormNotice(style: .success, message: notice)
                    }
                    statusTabsRow
                    searchField
                    contentSection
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
        .toolbar(.hidden, for: .navigationBar)
        .navigationBarBackButtonHidden(true)
        .qsEnablesInteractivePopGesture()
        .task {
            await model.loadInitialIfNeeded()
            consumeInitialNodeIfNeeded()
        }
        .onDisappear {
            model.cancelNoticeTimer()
        }
        .sheet(item: $detailTarget) { record in
            ProxyNodeRenewalDetailSheet(
                record: record,
                service: session.networkAds,
                permissions: context.permissions,
                imageStore: session.networkAdsImages,
                avatarImageStore: session.communityImages,
                onUnauthorized: { @MainActor in
                    session.handleSessionExpiry()
                },
                onUpdated: {
                    Task { await model.reloadAfterMutation() }
                }
            )
        }
        .sheet(item: $previewTarget) { target in
            NetworkAdsProofPreviewSheet(
                kind: target.kind,
                requestID: target.requestID,
                mediaAssetID: target.mediaAssetID,
                subtitle: target.subtitle,
                imageStore: session.networkAdsImages
            )
        }
        .sheet(item: $createTarget) { target in
            ProxyNodeRenewalCreateSheet(
                service: session.networkAds,
                initialNodeID: target.initialNodeID,
                onUnauthorized: { @MainActor in
                    session.handleSessionExpiry()
                },
                onSubmitted: { message in
                    Task { await model.handleSubmitted(message: message) }
                }
            )
        }
    }

    private func consumeInitialNodeIfNeeded() {
        guard !didConsumeInitialNode else { return }
        didConsumeInitialNode = true
        if let initialNodeID, model.canCreate {
            createTarget = ProxyNodeRenewalCreateTarget(initialNodeID: initialNodeID)
        }
        onInitialNodeConsumed?()
    }

    private var topBar: some View {
        HStack(spacing: AppSpacing.sm) {
            QsGlassIconButton(systemImage: "chevron.left", accessibilityLabel: "返回") {
                dismiss()
            }
            Spacer(minLength: 0)
            if model.canCreate {
                QsGlassIconButton(systemImage: "plus", accessibilityLabel: "新增续费申请") {
                    createTarget = ProxyNodeRenewalCreateTarget(initialNodeID: nil)
                }
            }
        }
        .padding(.horizontal, AppSpacing.pageHorizontal)
        .padding(.vertical, AppSpacing.sm)
    }

    private var titleSection: some View {
        HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
            Text("静态续费")
                .font(AppTypography.largeTitle)
                .foregroundStyle(AppColor.ink)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            if model.hasLoaded {
                Text("共 \(model.total) 条")
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium)
                    .monospacedDigit()
            }
        }
    }

    private var statusTabsRow: some View {
        QsSegmentedTabs(
            options: ProxyNodeRenewalFilter.allCases.map { filter in
                QsSegmentedTabOption(title: model.tabTitle(for: filter), value: filter)
            },
            selection: Binding(
                get: { model.selectedFilter },
                set: { filter in
                    guard model.selectedFilter != filter else { return }
                    Task { await model.selectFilter(filter) }
                }
            ),
            layout: .scrollable,
            style: .brand
        )
    }

    private var searchField: some View {
        QsSearchField(
            "搜索单号、节点地址或地区",
            text: Binding(
                get: { model.draftKeyword },
                set: { model.updateKeyword($0) }
            ),
            onSubmit: {
                Task { await model.submitKeyword() }
            }
        )
    }

    @ViewBuilder
    private var contentSection: some View {
        if !model.hasLoaded || (model.isLoading && model.items.isEmpty) {
            QsLoadingView("正在加载静态续费申请…")
                .frame(maxWidth: .infinity)
                .padding(.top, AppSpacing.xxl)
        }
        else if model.items.isEmpty, let error = model.errorMessage {
            QsEmptyState(
                title: "加载静态续费申请失败",
                message: error,
                systemImage: "exclamationmark.triangle",
                actionTitle: "重试",
                action: {
                    Task { await model.retryInitial() }
                }
            )
            .padding(.top, AppSpacing.xl)
        }
        else if model.items.isEmpty {
            QsEmptyState(
                title: "还没有静态续费申请",
                message: "点击右上角「新增申请」或在静态代理卡片点击「续费」提交",
                systemImage: "arrow.clockwise.circle"
            )
            .padding(.top, AppSpacing.xl)
        }
        else {
            if let error = model.errorMessage {
                QsErrorBanner(error, onRetry: {
                    Task { await model.retryInitial() }
                })
            }
            LazyVStack(spacing: AppSpacing.sm) {
                ForEach(model.items) { record in
                    ProxyNodeRenewalCard(
                        record: record,
                        imageStore: session.networkAdsImages,
                        onCopyInfo: { _ = model.copyInfo(record) },
                        onOpenDetail: { detailTarget = record },
                        onPreviewMedia: { kind, media in
                            previewTarget = NetworkAdsMediaPreviewTarget(
                                kind: kind,
                                requestID: record.id,
                                mediaAssetID: media.mediaAssetID,
                                subtitle: record.renewalNo
                            )
                        }
                    )
                    .task {
                        await model.loadMoreIfNeeded(currentItem: record)
                    }
                }
                listFooter
            }
        }
    }

    @ViewBuilder
    private var listFooter: some View {
        if model.isLoadingMore {
            HStack(spacing: AppSpacing.sm) {
                ProgressView().controlSize(.small).tint(AppColor.titanium)
                Text("加载更多…")
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, AppSpacing.md)
        }
        else if let message = model.loadMoreErrorMessage {
            QsErrorBanner(message, onRetry: {
                Task { await model.retryLoadMore() }
            })
        }
        else if !model.hasMore, !model.items.isEmpty {
            Text("已经加载全部续费申请")
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium2Text)
                .frame(maxWidth: .infinity)
                .padding(.vertical, AppSpacing.md)
        }
    }
}

/// 静态续费卡片。
private struct ProxyNodeRenewalCard: View {
    let record: ProxyNodeRenewal
    let imageStore: NetworkAdsImageStore
    let onCopyInfo: () -> Void
    let onOpenDetail: () -> Void
    let onPreviewMedia: (NetworkAdsImageKind, NetworkAdsMedia) -> Void

    var body: some View {
        QsContentCard(padding: AppSpacing.cardPaddingCompact) {
            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                header
                nodeLine
                if record.paymentQr != nil || record.payment?.proof != nil {
                    mediaRow
                }
                Text("提交时间 \(NetworkAdsLogic.formatDateTime(record.submittedAt))")
                    .font(AppTypography.captionSmall.monospacedDigit())
                    .foregroundStyle(AppColor.titanium2Text)
                Rectangle().fill(AppColor.hair).frame(height: 0.5)
                actions
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            HStack(alignment: .center, spacing: AppSpacing.xs) {
                SalesOrderFormBadge(title: record.status.title, style: record.status.tagStyle)
                Spacer(minLength: 0)
                if let payment = record.payment {
                    Text(NetworkAdsLogic.formatRenewalCostCNY(payment.renewalCostCNY))
                        .font(AppTypography.sectionTitle.weight(.semibold).monospacedDigit())
                        .foregroundStyle(AppColor.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
            }
            Text(record.renewalNo)
                .font(AppTypography.captionData.weight(.semibold))
                .foregroundStyle(AppColor.ink)
                .lineLimit(1)
        }
    }

    private var nodeLine: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(NetworkAdsLogic.proxyNodeRenewalNodeAddress(record.node))
                .font(AppTypography.captionData.weight(.semibold).monospacedDigit())
                .foregroundStyle(AppColor.ink)
                .fixedSize(horizontal: false, vertical: true)
            Text("\(record.node.source.title) · \(NetworkAdsLogic.proxyNodeRenewalCountryLabel(record.node))")
                .font(AppTypography.captionSmall)
                .foregroundStyle(AppColor.titanium2Text)
        }
    }

    private var mediaRow: some View {
        HStack(spacing: AppSpacing.lg) {
            if let qr = record.paymentQr {
                mediaButton(title: "收款码", kind: .proxyNodeRenewalQR, media: qr)
            }
            if let proof = record.payment?.proof {
                mediaButton(title: "付款凭证", kind: .proxyNodeRenewalProof, media: proof)
            }
            Spacer(minLength: 0)
        }
    }

    private func mediaButton(title: String, kind: NetworkAdsImageKind, media: NetworkAdsMedia) -> some View {
        Button {
            onPreviewMedia(kind, media)
        } label: {
            HStack(spacing: AppSpacing.xs) {
                NetworkAdsMediaThumbnailView(
                    kind: kind,
                    requestID: record.id,
                    mediaAssetID: media.mediaAssetID,
                    imageStore: imageStore,
                    size: 44
                )
                Text(title)
                    .font(AppTypography.captionSmall.weight(.medium))
                    .foregroundStyle(AppColor.ink)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("查看\(record.renewalNo)的\(title)")
    }

    private var actions: some View {
        HStack(spacing: AppSpacing.sm) {
            Button(action: onCopyInfo) {
                Text("复制信息")
                    .font(AppTypography.caption.weight(.semibold))
                    .foregroundStyle(AppColor.brand)
                    .padding(.horizontal, 14)
                    .frame(height: 30)
                    .background(AppColor.surface, in: Capsule())
                    .overlay { Capsule().strokeBorder(AppColor.hair, lineWidth: 0.75) }
                    .padding(.vertical, 7)
                    .contentShape(Rectangle())
                    .padding(.vertical, -7)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(record.renewalNo) 复制信息")
            Spacer(minLength: 0)
            Button(action: onOpenDetail) {
                Text("详情")
                    .font(AppTypography.caption.weight(.semibold))
                    .foregroundStyle(AppColor.brand)
                    .padding(.horizontal, 16)
                    .frame(height: 30)
                    .background(AppColor.surface, in: Capsule())
                    .overlay { Capsule().strokeBorder(AppColor.hair, lineWidth: 0.75) }
                    .padding(.vertical, 7)
                    .contentShape(Rectangle())
                    .padding(.vertical, -7)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(record.renewalNo)：详情")
        }
    }
}

/// 新增静态续费弹窗目标（区分点击时与外部带入）。
struct ProxyNodeRenewalCreateTarget: Identifiable {
    let id = UUID()
    let initialNodeID: String?
}

/// 续费/充值私有图片预览目标。
struct NetworkAdsMediaPreviewTarget: Identifiable {
    let id = UUID()
    let kind: NetworkAdsImageKind
    let requestID: String
    let mediaAssetID: String
    let subtitle: String?
}
