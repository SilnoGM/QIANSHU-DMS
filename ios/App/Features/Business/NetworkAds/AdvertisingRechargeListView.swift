import Auth
import DesignSystem
import NetworkAds
import SwiftUI

/// 运营工作台「网络与广告 > 广告户充值」页：本人申请记录、状态页签、搜索分页、详情与新增。
struct AdvertisingRechargeListView: View {
    let session: AppSession
    let context: AuthContext
    let initialPasteText: String?
    let onInitialPasteConsumed: (() -> Void)?

    @Environment(\.dismiss) private var dismiss
    @State private var model: AdvertisingRechargeListModel
    @State private var detailTarget: AdvertisingRecharge?
    @State private var previewTarget: NetworkAdsMediaPreviewTarget?
    @State private var createTarget: AdvertisingRechargeCreateTarget?
    @State private var didConsumeInitialPaste = false

    init(
        session: AppSession,
        context: AuthContext,
        initialPasteText: String? = nil,
        onInitialPasteConsumed: (() -> Void)? = nil
    ) {
        self.session = session
        self.context = context
        self.initialPasteText = initialPasteText
        self.onInitialPasteConsumed = onInitialPasteConsumed
        _model = State(initialValue: AdvertisingRechargeListModel(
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
            consumeInitialPasteIfNeeded()
        }
        .onDisappear {
            model.cancelNoticeTimer()
        }
        .sheet(item: $detailTarget) { record in
            AdvertisingRechargeDetailSheet(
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
            AdvertisingRechargeCreateSheet(
                service: session.networkAds,
                initialPasteText: target.initialPasteText,
                onUnauthorized: { @MainActor in
                    session.handleSessionExpiry()
                },
                onSubmitted: { message in
                    Task { await model.handleSubmitted(message: message) }
                }
            )
        }
    }

    private func consumeInitialPasteIfNeeded() {
        guard !didConsumeInitialPaste else { return }
        didConsumeInitialPaste = true
        if let initialPasteText, !initialPasteText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, model.canCreate {
            createTarget = AdvertisingRechargeCreateTarget(initialPasteText: initialPasteText)
        }
        onInitialPasteConsumed?()
    }

    private var topBar: some View {
        HStack(spacing: AppSpacing.sm) {
            QsGlassIconButton(systemImage: "chevron.left", accessibilityLabel: "返回") {
                dismiss()
            }
            Spacer(minLength: 0)
            if model.canCreate {
                QsGlassIconButton(systemImage: "plus", accessibilityLabel: "新增充值申请") {
                    createTarget = AdvertisingRechargeCreateTarget(initialPasteText: nil)
                }
            }
        }
        .padding(.horizontal, AppSpacing.pageHorizontal)
        .padding(.vertical, AppSpacing.sm)
    }

    private var titleSection: some View {
        HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
            Text("广告户充值")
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
            options: AdvertisingRechargeFilter.allCases.map { filter in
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
            "搜索单号、广告账户名称或编号",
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
            QsLoadingView("正在加载广告充值申请…")
                .frame(maxWidth: .infinity)
                .padding(.top, AppSpacing.xxl)
        }
        else if model.items.isEmpty, let error = model.errorMessage {
            QsEmptyState(
                title: "加载广告充值申请失败",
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
                title: "还没有广告充值申请",
                message: "点击右上角「新增申请」提交第一条充值申请",
                systemImage: "wallet.bifold"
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
                    AdvertisingRechargeCard(
                        record: record,
                        imageStore: session.networkAdsImages,
                        onCopyInfo: { _ = model.copyInfo(record) },
                        onOpenDetail: { detailTarget = record },
                        onPreviewMedia: { kind, media in
                            previewTarget = NetworkAdsMediaPreviewTarget(
                                kind: kind,
                                requestID: record.id,
                                mediaAssetID: media.mediaAssetID,
                                subtitle: record.rechargeNo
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
            Text("已经加载全部充值申请")
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium2Text)
                .frame(maxWidth: .infinity)
                .padding(.vertical, AppSpacing.md)
        }
    }
}

/// 广告充值卡片。
private struct AdvertisingRechargeCard: View {
    let record: AdvertisingRecharge
    let imageStore: NetworkAdsImageStore
    let onCopyInfo: () -> Void
    let onOpenDetail: () -> Void
    let onPreviewMedia: (NetworkAdsImageKind, NetworkAdsMedia) -> Void

    var body: some View {
        QsContentCard(padding: AppSpacing.cardPaddingCompact) {
            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                header
                accountLine
                if let payment = record.payment {
                    Text("实付 \(NetworkAdsLogic.formatCodeAmount(payment.amountCNY, currency: "CNY"))")
                        .font(AppTypography.caption.weight(.semibold).monospacedDigit())
                        .foregroundStyle(AppColor.ink)
                }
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
                Text(NetworkAdsLogic.formatRechargeAmount(record.rechargeAmount, currency: record.rechargeCurrency))
                    .font(AppTypography.sectionTitle.weight(.semibold).monospacedDigit())
                    .foregroundStyle(AppColor.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            Text(record.rechargeNo)
                .font(AppTypography.captionData.weight(.semibold))
                .foregroundStyle(AppColor.ink)
                .lineLimit(1)
        }
    }

    private var accountLine: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(record.adAccountName)
                .font(AppTypography.captionData.weight(.semibold))
                .foregroundStyle(AppColor.ink)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: AppSpacing.xs) {
                Text(record.adAccountNo)
                    .font(AppTypography.captionSmall.monospacedDigit())
                    .foregroundStyle(AppColor.titanium2Text)
                    .lineLimit(1)
                    .truncationMode(.middle)
                SalesOrderFormBadge(
                    title: record.accountType.title,
                    style: SalesOrderTagStyle(
                        foreground: record.accountType == .personal ? AppColor.info : AppColor.titanium,
                        background: record.accountType == .personal ? AppColor.infoWash : AppColor.titanium2.opacity(0.16),
                        border: record.accountType == .personal ? AppColor.infoBorder : AppColor.hair
                    )
                )
                Spacer(minLength: 0)
            }
        }
    }

    private var mediaRow: some View {
        HStack(spacing: AppSpacing.lg) {
            if let qr = record.paymentQr {
                mediaButton(title: "收款码", kind: .advertisingRechargeQR, media: qr)
            }
            if let proof = record.payment?.proof {
                mediaButton(title: "付款凭证", kind: .advertisingRechargeProof, media: proof)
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
        .accessibilityLabel("查看\(record.rechargeNo)的\(title)")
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
            .accessibilityLabel("\(record.rechargeNo) 复制信息")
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
            .accessibilityLabel("\(record.rechargeNo)：详情")
        }
    }
}

/// 新增广告充值弹窗目标。
struct AdvertisingRechargeCreateTarget: Identifiable {
    let id = UUID()
    let initialPasteText: String?
}
