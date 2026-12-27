import Auth
import DesignSystem
import ProductCatalog
import SwiftUI

/// 产品详情页：产品身份/别名、图片、价格资料、基础资料与折叠审计信息。
///
/// 按产品 ID 调 `products_get_by_id` 拉取最新资料；图片仅在有 `product-media:read`
/// 时加载，别名仅在有 `product-aliases:manage` 时显示编辑入口。
struct ProductDetailView: View {
    let session: AppSession
    let context: AuthContext
    let aliasStore: ProductAliasStore
    let productID: String

    @Environment(\.dismiss) private var dismiss
    @State private var model: ProductDetailModel
    @State private var aliasTarget: Product?
    @State private var fullscreenImage: ProductFullscreenImage?
    @State private var isAuditExpanded = false

    init(
        session: AppSession,
        context: AuthContext,
        aliasStore: ProductAliasStore,
        productID: String
    ) {
        self.session = session
        self.context = context
        self.aliasStore = aliasStore
        self.productID = productID
        _model = State(initialValue: ProductDetailModel(
            productID: productID,
            service: session.productCatalog,
            aliasStore: aliasStore,
            onUnauthorized: { @MainActor in
                session.handleSessionExpiry()
            }
        ))
    }

    private var canReadMedia: Bool {
        context.permissions.contains("product-media:read")
    }

    private var canManageAlias: Bool {
        context.permissions.contains("product-aliases:manage")
    }

    var body: some View {
        ZStack {
            AirBackground()

            ScrollView {
                VStack(alignment: .leading, spacing: AppSpacing.cardGap) {
                    if model.isLoading && model.product == nil {
                        QsLoadingView("正在加载产品详情…")
                            .frame(maxWidth: .infinity)
                            .padding(.top, AppSpacing.xxl)
                    }
                    else if let product = model.product {
                        identityCard(product)
                        mediaCard(product)
                        priceCard(product)
                        basicInfoCard(product)
                        auditCard(product)
                    }
                    else if let error = model.errorMessage {
                        QsEmptyState(
                            title: model.isNotFound ? "产品不存在" : "产品详情加载失败",
                            message: error,
                            systemImage: model.isNotFound ? "shippingbox" : "exclamationmark.triangle",
                            actionTitle: model.isNotFound ? nil : "重试",
                            action: model.isNotFound ? nil : {
                                Task {
                                    await model.load()
                                }
                            }
                        )
                        .padding(.top, AppSpacing.xl)
                    }
                    else {
                        QsLoadingView("正在加载产品详情…")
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
        }
        .safeAreaBar(edge: .top, spacing: 0) {
            GlassBackBar(backLabel: "返回") {
                dismiss()
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .navigationBarBackButtonHidden(true)
        .qsEnablesInteractivePopGesture()
        .task {
            await model.loadInitialIfNeeded()
        }
        .sheet(item: $aliasTarget) { product in
            ProductAliasEditorView(product: product, aliasStore: aliasStore)
        }
        .fullScreenCover(item: $fullscreenImage) { item in
            ProductImageViewer(image: item.image)
        }
    }

    // MARK: - 卡片

    private func identityCard(_ product: Product) -> some View {
        QsContentCard(padding: AppSpacing.lg) {
            VStack(alignment: .leading, spacing: AppSpacing.md) {
                mainImage(product)

                VStack(alignment: .leading, spacing: AppSpacing.xs) {
                    Text(product.name)
                        .font(AppTypography.sectionTitle)
                        .foregroundStyle(AppColor.ink)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)

                    HStack(spacing: AppSpacing.sm) {
                        Text(product.productNo)
                            .font(AppTypography.dataMonospaced)
                            .foregroundStyle(AppColor.titanium)
                        QsStatusTag(
                            product.status.title,
                            tone: product.status == .active ? .success : .neutral
                        )
                    }
                }

                aliasSection(product)

                VStack(alignment: .leading, spacing: AppSpacing.xs) {
                    detailRow("唛头显示", product.shippingMarkText)
                    detailRow("报表统计", product.reportStatisticsText)
                }
            }
        }
    }

    @ViewBuilder
    private func mainImage(_ product: Product) -> some View {
        if let mainImage = product.media.mainImage, canReadMedia {
            ProductImageView(
                productID: product.id,
                mediaID: mainImage.id,
                imageStore: session.productImages,
                preferredVariant: nil,
                canReadMedia: canReadMedia,
                accessibilityLabel: "查看 \(product.name) 主图",
                onTap: { image in
                    fullscreenImage = ProductFullscreenImage(id: mainImage.id, image: image)
                }
            )
            .frame(maxWidth: .infinity)
            .frame(height: 220)
            .clipShape(RoundedRectangle(cornerRadius: AppRadius.innerTileLarge, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: AppRadius.innerTileLarge, style: .continuous)
                    .strokeBorder(AppColor.hair, lineWidth: 0.5)
            }
        }
    }

    private func aliasSection(_ product: Product) -> some View {
        let display = ProductAliasLogic.display(
            personalAlias: aliasStore.alias(for: product.id),
            defaultAlias: product.defaultAlias
        )
        return VStack(alignment: .leading, spacing: AppSpacing.xs) {
            detailRow("唛头名称", display.name)
            detailRow("来源", display.sourceLabel)

            if canManageAlias {
                QsGlassCapsuleButton(
                    "设置个人别名",
                    systemImage: "tag",
                    style: .secondary
                ) {
                    aliasTarget = product
                }
                .frame(maxWidth: 240, alignment: .leading)
                .padding(.top, AppSpacing.xs)
            }
        }
    }

    @ViewBuilder
    private func mediaCard(_ product: Product) -> some View {
        QsContentCard(padding: AppSpacing.lg) {
            VStack(alignment: .leading, spacing: AppSpacing.md) {
                cardTitle("产品图片")

                if canReadMedia {
                    let galleryImages: [ProductMediaItem] = product.media.images.isEmpty
                        ? (product.media.mainImage.map { [$0] } ?? [])
                        : product.media.images
                    if galleryImages.isEmpty && product.media.videos.isEmpty {
                        Text("暂无产品图片")
                            .font(AppTypography.secondary)
                            .foregroundStyle(AppColor.titanium)
                    }
                    else {
                        if !galleryImages.isEmpty {
                            ScrollView(.horizontal) {
                                HStack(spacing: AppSpacing.sm) {
                                    ForEach(galleryImages) { image in
                                        ProductImageView(
                                            productID: product.id,
                                            mediaID: image.id,
                                            imageStore: session.productImages,
                                            preferredVariant: nil,
                                            canReadMedia: canReadMedia,
                                            accessibilityLabel: "查看 \(product.name) 图片",
                                            onTap: { loaded in
                                                fullscreenImage = ProductFullscreenImage(id: image.id, image: loaded)
                                            }
                                        )
                                        .frame(width: 120, height: 120)
                                        .clipShape(RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous))
                                        .overlay {
                                            RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
                                                .strokeBorder(AppColor.hair, lineWidth: 0.5)
                                        }
                                    }
                                }
                                .padding(.vertical, AppSpacing.xs)
                            }
                            .scrollIndicators(.hidden)
                        }

                        if !product.media.videos.isEmpty {
                            VStack(alignment: .leading, spacing: AppSpacing.xs) {
                                Text("产品视频")
                                    .font(AppTypography.fieldLabel)
                                    .foregroundStyle(AppColor.titanium)
                                ForEach(product.media.videos) { video in
                                    Text(video.originalFilename)
                                        .font(AppTypography.caption)
                                        .foregroundStyle(AppColor.titanium)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }
                    }
                }
                else {
                    Text("当前身份可以查看产品资料，但不能加载图片或视频内容。")
                        .font(AppTypography.secondary)
                        .foregroundStyle(AppColor.titanium)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func priceCard(_ product: Product) -> some View {
        QsContentCard(padding: AppSpacing.lg) {
            VStack(alignment: .leading, spacing: AppSpacing.md) {
                cardTitle("价格资料")
                detailRow("台币销售价", ProductFormatting.formatMoney(product.twdSalePrice))
                hairline
                detailRow("马币销售价", ProductFormatting.formatMoney(product.myrSalePrice))
                hairline
                detailRow("采购成本价", ProductFormatting.formatMoney(product.purchaseCost))
            }
        }
    }

    private func basicInfoCard(_ product: Product) -> some View {
        QsContentCard(padding: AppSpacing.lg) {
            VStack(alignment: .leading, spacing: AppSpacing.md) {
                cardTitle("基础资料")
                detailRow("分类", product.categoryDisplayName)
                detailRow("产品头", product.productHeadDisplayName)
                detailRow(
                    "供应商",
                    product.supplierDisplayName,
                    secondary: product.supplier?.state.title
                )
                detailRow("产品状态", product.status.title)

                if !product.attributes.isEmpty {
                    hairline
                    Text("产品属性")
                        .font(AppTypography.fieldLabel)
                        .foregroundStyle(AppColor.titanium)
                    ForEach(Array(product.attributes.enumerated()), id: \.offset) { _, attribute in
                        detailRow(attribute.title, attribute.value)
                    }
                }

                if let remark = product.remark, !remark.isEmpty {
                    hairline
                    VStack(alignment: .leading, spacing: AppSpacing.xs) {
                        Text("产品备注")
                            .font(AppTypography.fieldLabel)
                            .foregroundStyle(AppColor.titanium)
                        Text(remark)
                            .font(AppTypography.body)
                            .foregroundStyle(AppColor.ink)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }

    private func auditCard(_ product: Product) -> some View {
        QsContentCard(padding: AppSpacing.lg) {
            DisclosureGroup(isExpanded: $isAuditExpanded) {
                VStack(alignment: .leading, spacing: AppSpacing.md) {
                    detailRow("创建人", product.createdBy?.displayName ?? "—")
                    detailRow("创建时间", ProductFormatting.formatDateTime(product.createdAt))
                    detailRow("更新人", product.updatedBy?.displayName ?? "—")
                    detailRow("更新时间", ProductFormatting.formatDateTime(product.updatedAt))
                    detailRow("数据版本", "v\(product.version)")
                }
                .padding(.top, AppSpacing.sm)
            } label: {
                cardTitle("审计信息")
            }
            .tint(AppColor.titanium)
        }
    }

    // MARK: - 通用样式

    private func cardTitle(_ title: String) -> some View {
        Text(title)
            .font(AppTypography.sectionTitle)
            .foregroundStyle(AppColor.ink)
            .accessibilityAddTraits(.isHeader)
    }

    private var hairline: some View {
        Rectangle()
            .fill(AppColor.hair)
            .frame(height: 0.5)
    }

    private func detailRow(
        _ title: String,
        _ value: String,
        secondary: String? = nil
    ) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: AppSpacing.md) {
            Text(title)
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium)
                .frame(minWidth: 88, alignment: .leading)

            VStack(alignment: .leading, spacing: 2) {
                Text(value)
                    .font(AppTypography.secondary)
                    .foregroundStyle(AppColor.ink)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)

                if let secondary, !secondary.isEmpty {
                    Text(secondary)
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium2Text)
                }
            }

            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }
}
