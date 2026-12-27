import Auth
import DesignSystem
import ProductCatalog
import SwiftUI
import UIKit

/// 产品详情页：一体化媒体画廊、产品身份与别名高亮块、价格资料、
/// 核心属性/基础资料与就地展开审计信息。
///
/// 按产品 ID 调 `products_get_by_id` 拉取最新资料；图片/视频仅在有
/// `product-media:read` 时加载，别名编辑仅在有 `product-aliases:manage` 时展示入口。
/// 顶部导航滚动后浮现产品名称，右上菜单与编号徽标均可快捷复制产品编号；
/// 采购成本支持本地隐藏/显示（不持久化，关闭页面即恢复默认显示）。
struct ProductDetailView: View {
    let session: AppSession
    let context: AuthContext
    let aliasStore: ProductAliasStore
    let productID: String

    @Environment(\.dismiss) private var dismiss
    @State private var model: ProductDetailModel
    @State private var aliasTarget: Product?
    @State private var overlay: ProductDetailOverlay?
    @State private var selectedImageIndex = 0
    @State private var isCostHidden = false
    @State private var isAuditExpanded = false
    @State private var showsCompactTitle = false
    @State private var copiedProductNo = false
    @State private var copyFeedbackTask: Task<Void, Never>?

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

    private var compactTitle: String {
        if showsCompactTitle, let product = model.product {
            return product.name
        }
        return "产品详情"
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
            .onScrollGeometryChange(for: CGFloat.self) { geometry in
                geometry.contentOffset.y + geometry.contentInsets.top
            } action: { _, offset in
                let shouldShow = offset > 160
                guard shouldShow != showsCompactTitle else {
                    return
                }
                withAnimation(.easeInOut(duration: 0.18)) {
                    showsCompactTitle = shouldShow
                }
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
        }
        .onChange(of: model.product?.id) { _, _ in
            resetGallerySelection()
            showsCompactTitle = false
        }
        .onDisappear {
            copyFeedbackTask?.cancel()
        }
        .sheet(item: $aliasTarget) { product in
            ProductAliasEditorView(product: product, aliasStore: aliasStore)
        }
        .fullScreenCover(item: $overlay) { item in
            switch item {
            case .image(let imageItem):
                ProductImageViewer(image: imageItem.image)
            case .video(let target):
                ProductVideoPlayerView(
                    productID: target.productID,
                    video: target.video,
                    service: session.productCatalog,
                    onUnauthorized: {
                        session.handleSessionExpiry()
                    }
                )
            }
        }
    }

    // MARK: - 顶部导航

    /// 居中标题导航栏：未滚动显示「产品详情」，滚动后浮现产品名称；左侧返回、右侧更多菜单。
    private var topBar: some View {
        ZStack {
            Text(compactTitle)
                .font(AppTypography.accountName)
                .foregroundStyle(AppColor.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .padding(.horizontal, 56)
                .contentTransition(.opacity)
                .animation(.easeInOut(duration: 0.18), value: showsCompactTitle)
                .accessibilityAddTraits(.isHeader)

            HStack(spacing: AppSpacing.sm) {
                QsGlassIconButton(
                    systemImage: "chevron.left",
                    accessibilityLabel: "返回"
                ) {
                    dismiss()
                }

                Spacer(minLength: 0)

                Menu {
                    Button {
                        copyProductNo()
                    } label: {
                        Label("复制产品编号", systemImage: "doc.on.doc")
                    }
                    .disabled(model.product == nil)

                    if canManageAlias {
                        Button {
                            aliasTarget = model.product
                        } label: {
                            Label("设置个人别名", systemImage: "tag")
                        }
                        .disabled(model.product == nil)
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
        .padding(.horizontal, AppSpacing.pageHorizontal)
        .padding(.vertical, AppSpacing.sm)
        .frame(maxWidth: .infinity)
    }

    // MARK: - 顶部身份与媒体卡

    private func identityCard(_ product: Product) -> some View {
        let images = ProductMediaLogic.galleryImages(for: product)
        let hasMediaStrip = canReadMedia && (!images.isEmpty || !product.media.videos.isEmpty)
        return QsContentCard(padding: AppSpacing.cardPaddingCompact) {
            VStack(alignment: .leading, spacing: AppSpacing.md) {
                gallery(product, images: images)

                if hasMediaStrip {
                    mediaStrip(product, images: images)
                    hairline
                }

                identityHeader(product)
                aliasBlock(product)
            }
        }
    }

    /// 媒体画廊：柔和渐变背景 + 左右分页图片 + 状态胶囊 + 页码角标 + 缩略图/视频条。
    private func gallery(_ product: Product, images: [ProductMediaItem]) -> some View {
        let currentIndex = clampedImageIndex(count: images.count)
        return ZStack {
            LinearGradient(
                colors: [AppColor.airIce, AppColor.surface, AppColor.tile],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            if !canReadMedia {
                galleryPlaceholder(systemImage: "eye.slash", text: "无图片权限")
            }
            else if images.isEmpty {
                galleryPlaceholder(systemImage: "photo", text: "暂无图片")
            }
            else {
                TabView(selection: $selectedImageIndex) {
                    ForEach(Array(images.enumerated()), id: \.element.id) { index, item in
                        galleryPage(product: product, item: item, index: index)
                            .tag(index)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
            }
        }
        .frame(maxWidth: .infinity)
        .aspectRatio(1, contentMode: .fit)
        .task(id: galleryLoadKey(productID: product.id, images: images)) {
            guard canReadMedia else {
                return
            }
            for item in images {
                guard !Task.isCancelled else {
                    return
                }
                _ = await session.productImages.loadImage(
                    productID: product.id,
                    mediaID: item.id,
                    variant: nil
                )
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: AppRadius.innerTileLarge, style: .continuous))
        .overlay(alignment: .topLeading) {
            statusPill(product.status)
                .padding(AppSpacing.sm)
        }
        .overlay(alignment: .bottomTrailing) {
            if canReadMedia, images.count > 1 {
                Text("\(currentIndex + 1) / \(images.count)")
                    .font(AppTypography.caption.weight(.medium).monospacedDigit())
                    .foregroundStyle(Color.white)
                    .padding(.horizontal, AppSpacing.sm)
                    .frame(height: 28)
                    .background(Color.black.opacity(0.55), in: Capsule())
                    .padding(AppSpacing.sm)
                    .accessibilityLabel("第 \(currentIndex + 1) 张，共 \(images.count) 张图片")
            }
        }
    }

    /// 画廊单页：优先读取会话缓存图片；加载中显示进度，失败显示占位。
    @ViewBuilder
    private func galleryPage(product: Product, item: ProductMediaItem, index: Int) -> some View {
        if let image = session.productImages.image(
            productID: product.id,
            mediaID: item.id,
            variant: nil
        ) {
            Button {
                overlay = .image(ProductFullscreenImage(id: item.id, image: image))
            } label: {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(AppSpacing.sm)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("查看 \(product.name) 图片 \(index + 1)")
        }
        else if session.productImages.didFail(
            productID: product.id,
            mediaID: item.id,
            variant: nil
        ) {
            galleryPlaceholder(systemImage: "photo", text: "图片加载失败")
        }
        else {
            ProgressView()
                .controlSize(.small)
                .tint(AppColor.titanium)
                .accessibilityLabel("正在加载图片")
        }
    }

    private func galleryLoadKey(productID: String, images: [ProductMediaItem]) -> String {
        "\(productID)-" + images.map(\.id).joined(separator: ",")
    }

    private func galleryPlaceholder(systemImage: String, text: String) -> some View {
        VStack(spacing: AppSpacing.sm) {
            Image(systemName: systemImage)
                .font(.system(size: 30, weight: .regular))
                .foregroundStyle(AppColor.titanium2)
                .accessibilityHidden(true)

            Text(text)
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium)
        }
        .accessibilityElement(children: .combine)
    }

    private func statusPill(_ status: ProductStatus) -> some View {
        HStack(spacing: AppSpacing.xs) {
            Circle()
                .fill(status == .active ? AppColor.success : AppColor.destructive)
                .frame(width: 8, height: 8)
                .accessibilityHidden(true)

            Text(status.title)
                .font(AppTypography.caption.weight(.semibold))
                .foregroundStyle(AppColor.ink)
        }
        .padding(.horizontal, AppSpacing.sm)
        .frame(height: 30)
        .background(AppColor.surface, in: Capsule())
        .overlay {
            Capsule()
                .strokeBorder(AppColor.hair, lineWidth: 0.5)
        }
        .shadow(color: AppColor.cardShadow, radius: 6, x: 0, y: 2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("产品状态：\(status.title)")
    }

    /// 缩略图与视频入口条：缩略图快速切换主图，深色视频卡点击进入全屏播放。
    private func mediaStrip(_ product: Product, images: [ProductMediaItem]) -> some View {
        let videos = product.media.videos
        let currentIndex = clampedImageIndex(count: images.count)
        return ScrollView(.horizontal) {
            HStack(spacing: AppSpacing.sm) {
                ForEach(Array(images.enumerated()), id: \.element.id) { index, item in
                    let isSelected = index == currentIndex
                    Button {
                        withAnimation(.easeInOut(duration: 0.18)) {
                            selectedImageIndex = index
                        }
                    } label: {
                        ProductImageView(
                            productID: product.id,
                            mediaID: item.id,
                            imageStore: session.productImages,
                            preferredVariant: .thumb,
                            canReadMedia: canReadMedia,
                            accessibilityLabel: "切换到第 \(index + 1) 张图片"
                        )
                        .frame(width: 56, height: 56)
                        .clipShape(RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
                                .strokeBorder(
                                    isSelected ? AppColor.brand : AppColor.hair,
                                    lineWidth: isSelected ? 2 : 0.5
                                )
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }

                ForEach(videos) { video in
                    Button {
                        overlay = .video(ProductVideoTarget(productID: product.id, video: video))
                    } label: {
                        videoCard(video)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("播放产品视频 \(video.originalFilename)")
                }
            }
            .padding(.vertical, 2)
        }
        .scrollIndicators(.hidden)
    }

    /// 可点击的视频条目卡：深色底 + 播放图标 + 产品视频标签 + 文件名。
    private func videoCard(_ video: ProductMediaItem) -> some View {
        HStack(spacing: AppSpacing.sm) {
            ZStack {
                Circle()
                    .fill(AppColor.air.opacity(0.18))
                    .frame(width: 32, height: 32)
                Image(systemName: "play.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(AppColor.air)
                    .offset(x: 1)
            }

            VStack(alignment: .leading, spacing: 1) {
                Text("产品视频")
                    .font(AppTypography.captionSmall)
                    .foregroundStyle(AppColor.air.opacity(0.72))
                Text(video.originalFilename)
                    .font(AppTypography.caption.weight(.medium))
                    .foregroundStyle(AppColor.air)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, AppSpacing.sm)
        .frame(width: 196, height: 56)
        .background(AppColor.ink, in: RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous))
        .accessibilityElement(children: .ignore)
    }

    private func identityHeader(_ product: Product) -> some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            Text(product.name)
                .font(AppTypography.pageTitle)
                .foregroundStyle(AppColor.ink)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)

            HStack(spacing: AppSpacing.sm) {
                productNoChip(product)
                categoryChip(product.categoryDisplayName)
                Spacer(minLength: 0)
            }
        }
    }

    /// 产品编号徽标：等宽编号 + 复制图标，点击复制并短暂变为勾选反馈。
    private func productNoChip(_ product: Product) -> some View {
        Button {
            copyProductNo()
        } label: {
            HStack(spacing: AppSpacing.xs) {
                Text(product.productNo)
                    .font(AppTypography.captionData)
                    .foregroundStyle(AppColor.titanium)
                    .lineLimit(1)

                Image(systemName: copiedProductNo ? "checkmark" : "doc.on.doc")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(copiedProductNo ? AppColor.brand : AppColor.titanium)
            }
            .padding(.horizontal, AppSpacing.sm)
            .frame(height: 34)
            .background(
                AppColor.tile,
                in: RoundedRectangle(cornerRadius: AppRadius.small, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: AppRadius.small, style: .continuous)
                    .strokeBorder(AppColor.hair, lineWidth: 0.5)
            }
            .padding(.vertical, 5)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(
            copiedProductNo
                ? "已复制产品编号 \(product.productNo)"
                : "复制产品编号 \(product.productNo)"
        )
    }

    private func categoryChip(_ categoryName: String) -> some View {
        Text("分类：\(categoryName)")
            .font(AppTypography.caption.weight(.medium))
            .foregroundStyle(AppColor.accentViolet)
            .lineLimit(1)
            .padding(.horizontal, AppSpacing.sm)
            .frame(height: 34)
            .background(
                AppColor.accentVioletWash,
                in: RoundedRectangle(cornerRadius: AppRadius.small, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: AppRadius.small, style: .continuous)
                    .strokeBorder(AppColor.accentVioletBorder, lineWidth: 0.75)
            }
            .padding(.vertical, 5)
            .accessibilityLabel("分类 \(categoryName)")
    }

    /// 唛头高亮块：名称 + 来源徽标 + 修改入口；底部一行双标签展示唛头/报表参与状态。
    private func aliasBlock(_ product: Product) -> some View {
        let display = ProductAliasLogic.display(
            personalAlias: aliasStore.alias(for: product.id),
            defaultAlias: product.defaultAlias
        )
        let isPersonal = display.source == .personal
        return VStack(alignment: .leading, spacing: AppSpacing.md) {
            HStack(alignment: .center, spacing: AppSpacing.sm) {
                HStack(spacing: AppSpacing.xs) {
                    Text("唛头名称")
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium)

                    Text(aliasSourceLabel(display.source))
                        .font(AppTypography.captionSmall.weight(.medium))
                        .foregroundStyle(isPersonal ? AppColor.brand : AppColor.titanium)
                        .padding(.horizontal, AppSpacing.sm)
                        .frame(height: 24)
                        .background(
                            isPersonal ? AppColor.brandWash : AppColor.titanium2.opacity(0.16),
                            in: Capsule()
                        )
                        .overlay {
                            if isPersonal {
                                Capsule()
                                    .strokeBorder(AppColor.brandBorder, lineWidth: 0.75)
                            }
                        }
                }

                Spacer(minLength: 0)

                if canManageAlias {
                    Button {
                        aliasTarget = product
                    } label: {
                        HStack(spacing: AppSpacing.xs) {
                            Image(systemName: "tag")
                                .font(.system(size: 12, weight: .semibold))
                            Text("设置个人别名")
                                .font(AppTypography.caption.weight(.medium))
                        }
                        .foregroundStyle(AppColor.brand)
                        .padding(.horizontal, AppSpacing.md)
                        .frame(height: 36)
                        .background(
                            AppColor.surface,
                            in: RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
                        )
                        .overlay {
                            RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
                                .strokeBorder(AppColor.brandBorder, lineWidth: 1)
                        }
                        .padding(.vertical, 4)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("设置 \(product.name) 的个人别名")
                }
            }

            Text(display.name)
                .font(AppTypography.sectionTitle)
                .foregroundStyle(AppColor.ink)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityLabel("唛头名称：\(display.name)")

            Rectangle()
                .fill(AppColor.brandBorder.opacity(0.6))
                .frame(height: 0.5)

            HStack(spacing: AppSpacing.md) {
                markStatusItem(
                    label: "唛头",
                    participating: !product.excludeFromShippingMark,
                    text: product.shippingMarkText
                )
                markStatusItem(
                    label: "报表",
                    participating: !product.excludeFromSalesReport,
                    text: product.reportStatisticsText
                )
                Spacer(minLength: 0)
            }
        }
        .padding(AppSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            AppColor.brandWash,
            in: RoundedRectangle(cornerRadius: AppRadius.innerTileLarge, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: AppRadius.innerTileLarge, style: .continuous)
                .strokeBorder(AppColor.brandBorder, lineWidth: 1)
        }
    }

    private func aliasSourceLabel(_ source: ProductAliasSource) -> String {
        switch source {
        case .personal:
            "个人别名"
        case .defaultValue:
            "默认别名"
        case .product:
            "产品名"
        }
    }

    private func markStatusItem(label: String, participating: Bool, text: String) -> some View {
        HStack(spacing: AppSpacing.xs) {
            Image(systemName: participating ? "checkmark.circle.fill" : "xmark.circle.fill")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(participating ? AppColor.brand : AppColor.titanium2)
                .accessibilityHidden(true)

            Text("\(label)：\(text)")
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label)：\(text)")
    }

    // MARK: - 价格资料

    /// 价格卡片：台币/马币售价并排高对比突出，采购成本弱化为虚线独立行并支持隐藏。
    private func priceCard(_ product: Product) -> some View {
        QsContentCard(padding: AppSpacing.lg) {
            VStack(alignment: .leading, spacing: AppSpacing.md) {
                HStack(alignment: .center, spacing: AppSpacing.sm) {
                    cardTitle("价格资料")
                    Spacer(minLength: 0)

                    Button {
                        withAnimation(.easeInOut(duration: 0.18)) {
                            isCostHidden.toggle()
                        }
                    } label: {
                        HStack(spacing: AppSpacing.xs) {
                            Image(systemName: isCostHidden ? "eye.slash" : "eye")
                                .font(.system(size: 13, weight: .semibold))
                            Text(isCostHidden ? "显示成本" : "隐藏成本")
                                .font(AppTypography.caption.weight(.medium))
                        }
                        .foregroundStyle(AppColor.titanium)
                        .padding(.horizontal, AppSpacing.md)
                        .frame(height: 32)
                        .background(AppColor.tile, in: Capsule())
                        .padding(.vertical, 6)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(isCostHidden ? "显示采购成本价" : "隐藏采购成本价")
                }

                HStack(spacing: AppSpacing.md) {
                    salePriceTile("台币销售价", money: product.twdSalePrice)
                    salePriceTile("马币销售价", money: product.myrSalePrice)
                }

                costRow(product.purchaseCost)
            }
        }
    }

    private func salePriceTile(_ title: String, money: ProductMoney) -> some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            Text(title)
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium2Text)
                .lineLimit(1)

            HStack(alignment: .firstTextBaseline, spacing: AppSpacing.xs) {
                if let currency = currencyText(money) {
                    Text(currency)
                        .font(AppTypography.captionSmall.weight(.medium))
                        .foregroundStyle(AppColor.titanium)
                        .lineLimit(1)
                }

                Text(amountText(money))
                    .font(AppTypography.sectionTitle.monospacedDigit())
                    .foregroundStyle(AppColor.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
        }
        .padding(AppSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            AppColor.tile,
            in: RoundedRectangle(cornerRadius: AppRadius.innerTileLarge, style: .continuous)
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title) \(ProductFormatting.formatMoney(money))")
    }

    private func costRow(_ money: ProductMoney) -> some View {
        HStack(spacing: AppSpacing.sm) {
            Text("采购成本价")
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium)

            Spacer(minLength: 0)

            if isCostHidden {
                Text("••••••")
                    .font(AppTypography.secondary.weight(.semibold).monospacedDigit())
                    .foregroundStyle(AppColor.titanium2)
                    .accessibilityHidden(true)
            }
            else {
                HStack(alignment: .firstTextBaseline, spacing: AppSpacing.xs) {
                    if let currency = currencyText(money) {
                        Text(currency)
                            .font(AppTypography.captionSmall.weight(.medium))
                            .foregroundStyle(AppColor.titanium2Text)
                    }

                    Text(amountText(money))
                        .font(AppTypography.secondary.weight(.semibold).monospacedDigit())
                        .foregroundStyle(AppColor.titanium)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
            }
        }
        .padding(.horizontal, AppSpacing.md)
        .frame(minHeight: 52)
        .background(
            AppColor.tile.opacity(0.5),
            in: RoundedRectangle(cornerRadius: AppRadius.innerTileLarge, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: AppRadius.innerTileLarge, style: .continuous)
                .strokeBorder(
                    AppColor.titanium2.opacity(0.5),
                    style: StrokeStyle(lineWidth: 1, dash: [5, 4])
                )
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            isCostHidden
                ? "采购成本价 已隐藏"
                : "采购成本价 \(ProductFormatting.formatMoney(money))"
        )
    }

    private func currencyText(_ money: ProductMoney) -> String? {
        guard let amount = money.amount, !amount.isNaN else {
            return nil
        }
        let currency = money.currency.trimmingCharacters(in: .whitespacesAndNewlines)
        return currency.isEmpty ? nil : currency
    }

    private func amountText(_ money: ProductMoney) -> String {
        guard let amount = money.amount, !amount.isNaN else {
            return "—"
        }
        return ProductFormatting.formatDecimal(amount)
    }

    // MARK: - 核心属性与基础资料

    /// 核心属性卡：规格芯片 3 列网格 + 右对齐键值基础字段 + 浅色便签备注。
    private func basicInfoCard(_ product: Product) -> some View {
        QsContentCard(padding: AppSpacing.lg) {
            VStack(alignment: .leading, spacing: AppSpacing.md) {
                cardTitle("核心属性")

                if !product.attributes.isEmpty {
                    attributeGrid(product.attributes)
                    hairline
                }

                VStack(spacing: 0) {
                    alignedRow("分类", product.categoryDisplayName)
                    alignedRow("产品头", product.productHeadDisplayName)
                    alignedRow(
                        "供应商",
                        product.supplierDisplayName,
                        badge: supplierBadge(product.supplier?.state)
                    )
                    alignedRow(
                        "产品状态",
                        product.status.title,
                        valueColor: product.status == .active ? AppColor.brand : AppColor.destructive,
                        showsHairline: false
                    )
                }

                if let remark = normalizedRemark(product.remark) {
                    remarkNote(remark)
                }
            }
        }
    }

    private func attributeGrid(_ attributes: [ProductAttribute]) -> some View {
        let columns = Array(
            repeating: GridItem(.flexible(), spacing: AppSpacing.sm),
            count: min(max(attributes.count, 1), 3)
        )
        return LazyVGrid(columns: columns, spacing: AppSpacing.sm) {
            ForEach(Array(attributes.enumerated()), id: \.offset) { _, attribute in
                VStack(spacing: AppSpacing.xs) {
                    Text(attribute.title)
                        .font(AppTypography.captionSmall)
                        .foregroundStyle(AppColor.titanium2Text)
                        .lineLimit(1)

                    Text(attribute.value)
                        .font(AppTypography.secondary.weight(.semibold))
                        .foregroundStyle(AppColor.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.65)
                }
                .padding(.horizontal, AppSpacing.xs)
                .frame(maxWidth: .infinity, minHeight: 58)
                .background(
                    AppColor.tile,
                    in: RoundedRectangle(cornerRadius: AppRadius.innerTileLarge, style: .continuous)
                )
                .accessibilityElement(children: .combine)
            }
        }
    }

    private func remarkNote(_ remark: String) -> some View {
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            Text("产品备注")
                .font(AppTypography.caption.weight(.semibold))
                .foregroundStyle(AppColor.warning)

            Text(remark)
                .font(AppTypography.secondary)
                .foregroundStyle(AppColor.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(AppSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            AppColor.warningWash,
            in: RoundedRectangle(cornerRadius: AppRadius.innerTileLarge, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: AppRadius.innerTileLarge, style: .continuous)
                .strokeBorder(AppColor.warningBorder, lineWidth: 1)
        }
        .accessibilityElement(children: .combine)
    }

    private func normalizedRemark(_ remark: String?) -> String? {
        guard let remark else {
            return nil
        }
        let trimmed = remark.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private func supplierBadge(_ state: ProductSupplierState?) -> DetailBadge? {
        guard let state else {
            return nil
        }
        switch state {
        case .effective:
            return DetailBadge(
                text: state.title,
                foreground: AppColor.brand,
                background: AppColor.brandWash,
                border: AppColor.brandBorder
            )
        case .disabled:
            return DetailBadge(
                text: state.title,
                foreground: AppColor.destructive,
                background: AppColor.destructiveWash,
                border: AppColor.destructiveBorder
            )
        case .unknown:
            return DetailBadge(
                text: state.title,
                foreground: AppColor.titanium,
                background: AppColor.titanium2.opacity(0.16),
                border: nil
            )
        }
    }

    private func alignedRow(
        _ title: String,
        _ value: String,
        badge: DetailBadge? = nil,
        valueColor: Color = AppColor.ink,
        showsHairline: Bool = true
    ) -> some View {
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: AppSpacing.sm) {
                Text(title)
                    .font(AppTypography.secondary)
                    .foregroundStyle(AppColor.titanium)

                Spacer(minLength: AppSpacing.md)

                if let badge {
                    Text(badge.text)
                        .font(AppTypography.captionSmall.weight(.medium))
                        .foregroundStyle(badge.foreground)
                        .padding(.horizontal, AppSpacing.sm)
                        .frame(height: 24)
                        .background(badge.background, in: Capsule())
                        .overlay {
                            if let border = badge.border {
                                Capsule()
                                    .strokeBorder(border, lineWidth: 0.75)
                            }
                        }
                }

                Text(value)
                    .font(AppTypography.secondary.weight(.medium))
                    .foregroundStyle(valueColor)
                    .multilineTextAlignment(.trailing)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(minHeight: 44)
            .accessibilityElement(children: .combine)

            if showsHairline {
                hairline
            }
        }
    }

    // MARK: - 审计信息

    /// 审计信息卡：整行点击就地展开/收起，展开后右对齐键值展示审计字段。
    private func auditCard(_ product: Product) -> some View {
        QsContentCard(padding: AppSpacing.lg) {
            VStack(alignment: .leading, spacing: 0) {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        isAuditExpanded.toggle()
                    }
                } label: {
                    HStack(spacing: AppSpacing.sm) {
                        Image(systemName: "clock")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundStyle(AppColor.titanium)
                            .accessibilityHidden(true)

                        Text("审计信息")
                            .font(AppTypography.sectionTitle)
                            .foregroundStyle(AppColor.ink)

                        Spacer(minLength: 0)

                        Image(systemName: "chevron.right")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(AppColor.titanium2Text)
                            .rotationEffect(.degrees(isAuditExpanded ? 90 : 0))
                            .accessibilityHidden(true)
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("审计信息")
                .accessibilityValue(isAuditExpanded ? "已展开" : "已收起")
                .accessibilityHint(isAuditExpanded ? "双击收起审计信息" : "双击展开审计信息")

                if isAuditExpanded {
                    VStack(spacing: 0) {
                        hairline
                        alignedRow("创建人", product.createdBy?.displayName ?? "—")
                        alignedRow("创建时间", ProductFormatting.formatDateTime(product.createdAt))
                        alignedRow("更新人", product.updatedBy?.displayName ?? "—")
                        alignedRow("更新时间", ProductFormatting.formatDateTime(product.updatedAt))
                        alignedRow("数据版本", "v\(product.version)", showsHairline: false)
                    }
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
        }
    }

    // MARK: - 辅助逻辑

    private func clampedImageIndex(count: Int) -> Int {
        guard count > 0 else {
            return 0
        }
        return min(max(selectedImageIndex, 0), count - 1)
    }

    private func resetGallerySelection() {
        guard let product = model.product else {
            selectedImageIndex = 0
            return
        }
        let images = ProductMediaLogic.galleryImages(for: product)
        if let mainID = product.media.mainImage?.id,
           let index = images.firstIndex(where: { $0.id == mainID }) {
            selectedImageIndex = index
        }
        else {
            selectedImageIndex = 0
        }
    }

    /// 复制产品编号到剪贴板，编号徽标短暂变为勾选并发送无障碍播报。
    private func copyProductNo() {
        guard let product = model.product else {
            return
        }
        UIPasteboard.general.string = product.productNo
        UIAccessibility.post(notification: .announcement, argument: "已复制产品编号")
        withAnimation(.easeInOut(duration: 0.15)) {
            copiedProductNo = true
        }
        copyFeedbackTask?.cancel()
        copyFeedbackTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(1500))
            guard !Task.isCancelled else {
                return
            }
            withAnimation(.easeInOut(duration: 0.15)) {
                copiedProductNo = false
            }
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
}

/// 详情页全屏覆盖目标：图片查看或视频播放二选一。
private enum ProductDetailOverlay: Identifiable {
    case image(ProductFullscreenImage)
    case video(ProductVideoTarget)

    var id: String {
        switch self {
        case .image(let item):
            "image-\(item.id)"
        case .video(let target):
            "video-\(target.id)"
        }
    }
}

/// 基础资料行尾部的轻量状态徽标。
private struct DetailBadge {
    let text: String
    let foreground: Color
    let background: Color
    let border: Color?
}
