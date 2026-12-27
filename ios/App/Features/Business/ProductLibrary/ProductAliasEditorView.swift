import DesignSystem
import ProductCatalog
import SwiftUI

/// 个人产品别名编辑 Sheet：紧凑自适应高度底部抽屉，支持保存与清除个人别名。
///
/// 校验与归一化沿用 `ProductAliasLogic`（与 Web 一致：≤36 码点、禁止控制字符/×、
/// 空白折叠）；表单展示「唛头将显示为」实时预览（自定义 > 默认 > 产品名），
/// 高风险影响提示独立为琥珀警告条；保存/清除成功后更新共享 `ProductAliasStore`，
/// 列表与详情同步刷新。高度由内容测量，键盘唤起时内容区可滚动、底部按钮保持可见。
struct ProductAliasEditorView: View {
    let product: Product
    let aliasStore: ProductAliasStore

    @Environment(\.dismiss) private var dismiss
    @State private var draft: String
    @State private var isSaving = false
    @State private var isClearing = false
    @State private var errorMessage: String?
    @State private var contentHeight: CGFloat = 360
    @State private var footerHeight: CGFloat = 80
    @FocusState private var isFieldFocused: Bool

    /// Sheet 总高度上限；超出后内容区独立滚动，标题/表单/底部按钮仍保持紧凑。
    private static let maxSheetHeight: CGFloat = 640

    init(product: Product, aliasStore: ProductAliasStore) {
        self.product = product
        self.aliasStore = aliasStore
        _draft = State(initialValue: aliasStore.alias(for: product.id) ?? "")
    }

    private var currentAlias: String? {
        aliasStore.alias(for: product.id)
    }

    private var hasPersonalAlias: Bool {
        ProductAliasLogic.normalizedNonEmpty(currentAlias) != nil
    }

    private var defaultAlias: String? {
        ProductAliasLogic.normalizedNonEmpty(product.defaultAlias)
    }

    private var validationError: String? {
        guard ProductAliasLogic.normalize(draft) != "" else {
            return nil
        }
        return ProductAliasLogic.validationMessage(for: draft)
    }

    private var canSave: Bool {
        ProductAliasLogic.canSave(draft: draft, currentAlias: currentAlias)
    }

    private var isSubmitting: Bool {
        isSaving || isClearing
    }

    private var placeholder: String {
        if defaultAlias != nil {
            return "输入自定义别名，留空则使用默认名称"
        }
        return "输入自定义别名，留空则使用产品名称"
    }

    private var preview: ProductAliasDraftPreview {
        ProductAliasLogic.draftPreview(
            draft: draft,
            defaultAlias: defaultAlias,
            productName: product.name
        )
    }

    private var characterCount: Int {
        draft.unicodeScalars.count
    }

    /// 字符计数颜色：接近上限（最后 4 个码点内）转琥珀，超出转危险红。
    private var countColor: Color {
        if characterCount > ProductAliasLogic.maxLength {
            return AppColor.destructive
        }
        if characterCount >= ProductAliasLogic.maxLength - 4 {
            return AppColor.warning
        }
        return AppColor.titanium2Text
    }

    private var inputBorderColor: Color {
        if validationError != nil {
            return AppColor.destructive
        }
        return isFieldFocused ? AppColor.brand : AppColor.hair
    }

    var body: some View {
        ZStack {
            AirBackground()

            VStack(spacing: 0) {
                QsSheetGrabber()

                ScrollView {
                    content
                        .onGeometryChange(for: CGFloat.self) { proxy in
                            proxy.size.height
                        } action: { newValue in
                            if abs(newValue - contentHeight) > 0.5 {
                                contentHeight = newValue
                            }
                        }
                }
                .scrollIndicators(.hidden)
                .scrollDismissesKeyboard(.interactively)

                footerSection
            }
        }
        .presentationDetents([.height(min(contentHeight + footerHeight + QsSheetGrabber.occupiedHeight, Self.maxSheetHeight))])
        .presentationDragIndicator(.hidden)
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: AppSpacing.md) {
            header
            productChip
            formCard
            warningCallout

            if let errorMessage {
                QsErrorBanner(errorMessage, onDismiss: {
                    self.errorMessage = nil
                })
            }
        }
        .padding(.horizontal, AppSpacing.pageHorizontal)
        .padding(.top, AppSpacing.md)
        .padding(.bottom, AppSpacing.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - 头部与产品标识

    private var header: some View {
        HStack(alignment: .center, spacing: AppSpacing.md) {
            Text("设置自定义别名")
                .font(AppTypography.pageTitle)
                .foregroundStyle(AppColor.ink)
                .accessibilityAddTraits(.isHeader)

            Spacer(minLength: 0)

            QsGlassIconButton(systemImage: "xmark", accessibilityLabel: "关闭别名编辑") {
                dismiss()
            }
        }
    }

    /// 产品标识胶囊：状态圆点 + 产品名 + 等宽编号。
    private var productChip: some View {
        HStack(spacing: AppSpacing.sm) {
            Circle()
                .fill(product.status == .active ? AppColor.success : AppColor.destructive)
                .frame(width: 8, height: 8)
                .accessibilityHidden(true)

            Text(product.name)
                .font(AppTypography.secondary.weight(.semibold))
                .foregroundStyle(AppColor.ink)
                .lineLimit(1)

            Text("·")
                .font(AppTypography.secondary)
                .foregroundStyle(AppColor.titanium2Text)
                .accessibilityHidden(true)

            Text(product.productNo)
                .font(AppTypography.captionData)
                .foregroundStyle(AppColor.titanium)
                .lineLimit(1)
        }
        .padding(.horizontal, AppSpacing.md)
        .padding(.vertical, AppSpacing.sm)
        .background(
            AppColor.surface,
            in: RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
                .strokeBorder(AppColor.hair, lineWidth: 0.75)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(product.name)，编号 \(product.productNo)，状态 \(product.status.title)")
    }

    // MARK: - 表单卡片

    private var formCard: some View {
        QsContentCard(padding: AppSpacing.cardPaddingCompact) {
            VStack(alignment: .leading, spacing: AppSpacing.md) {
                labelRow
                aliasInput
                Divider().overlay(AppColor.hair)
                previewRow

                if hasPersonalAlias {
                    Divider().overlay(AppColor.hair)
                    clearAliasRow
                }
            }
        }
    }

    /// 字段标题行：左侧「个人别名」，右侧字数统计随上限变色。
    private var labelRow: some View {
        HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
            Text("个人别名")
                .font(AppTypography.accountName)
                .foregroundStyle(AppColor.ink)

            Spacer(minLength: 0)

            Text("\(characterCount)/\(ProductAliasLogic.maxLength)")
                .font(AppTypography.caption.monospacedDigit())
                .foregroundStyle(countColor)
                .contentTransition(.numericText())
                .accessibilityLabel("已输入 \(characterCount) 个字符，最多 \(ProductAliasLogic.maxLength) 个")
        }
    }

    /// 别名输入框：聚焦品牌绿描边、错误危险红描边，有内容时内嵌一键清空按钮。
    private var aliasInput: some View {
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            HStack(spacing: AppSpacing.xs) {
                TextField(placeholder, text: $draft)
                    .font(AppTypography.body)
                    .foregroundStyle(AppColor.ink)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.done)
                    .focused($isFieldFocused)
                    .disabled(isSubmitting)
                    .onSubmit {
                        if canSave {
                            Task {
                                await save()
                            }
                        }
                    }
                    .accessibilityLabel("个人别名")
                    .accessibilityValue(draft)

                if !draft.isEmpty {
                    Button {
                        draft = ""
                        errorMessage = nil
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 18))
                            .foregroundStyle(AppColor.titanium2)
                            .frame(
                                width: AppControlSize.minimumTouchTarget,
                                height: AppControlSize.minimumTouchTarget
                            )
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(isSubmitting)
                    .accessibilityLabel("清空个人别名")
                }
            }
            .padding(.leading, AppSpacing.md)
            .padding(.trailing, draft.isEmpty ? AppSpacing.md : 0)
            .frame(minHeight: AppControlSize.inputHeight)
            .background(
                AppColor.tile,
                in: RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
                    .strokeBorder(
                        inputBorderColor,
                        lineWidth: (isFieldFocused || validationError != nil) ? 1.5 : 1
                    )
            }
            .opacity(isSubmitting ? 0.55 : 1)

            if let validationError {
                QsInlineError(validationError)
            }
        }
    }

    /// 唛头实时预览：空输入回退默认别名/产品名，输入后实时切换为自定义别名。
    private var previewRow: some View {
        HStack(alignment: .center, spacing: AppSpacing.sm) {
            Text("唛头将显示为")
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium2Text)

            Spacer(minLength: 0)

            previewBadge

            Text(preview.name)
                .font(AppTypography.secondary.weight(.semibold))
                .foregroundStyle(AppColor.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .contentTransition(.opacity)
        }
        .animation(.easeInOut(duration: 0.16), value: preview)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("唛头将显示为 \(preview.badgeLabel)：\(preview.name)")
    }

    private var previewBadge: some View {
        let isCustom = preview.source == .personal
        return Text(preview.badgeLabel)
            .font(AppTypography.captionSmall.weight(.medium))
            .foregroundStyle(isCustom ? AppColor.brand : AppColor.titanium)
            .padding(.horizontal, AppSpacing.sm)
            .padding(.vertical, AppSpacing.xs)
            .background(
                isCustom ? AppColor.brandWash : AppColor.titanium2.opacity(0.16),
                in: RoundedRectangle(cornerRadius: AppRadius.small, style: .continuous)
            )
            .overlay {
                if isCustom {
                    RoundedRectangle(cornerRadius: AppRadius.small, style: .continuous)
                        .strokeBorder(AppColor.brandBorder, lineWidth: 0.75)
                }
            }
    }

    /// 仅当已存在个人别名时展示清除入口，保留原有清除能力且不占用底部按钮区。
    private var clearAliasRow: some View {
        HStack {
            Spacer(minLength: 0)

            Button {
                Task {
                    await clear()
                }
            } label: {
                HStack(spacing: AppSpacing.xs) {
                    if isClearing {
                        ProgressView()
                            .controlSize(.small)
                            .tint(AppColor.destructive)
                    }
                    else {
                        Image(systemName: "trash")
                            .font(.system(size: 12, weight: .semibold))
                    }
                    Text("清除个人别名")
                        .font(AppTypography.caption.weight(.medium))
                }
                .foregroundStyle(AppColor.destructive)
                .frame(minHeight: AppControlSize.minimumTouchTarget)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(isSubmitting)
            .opacity(isSubmitting ? 0.55 : 1)
            .accessibilityLabel("清除个人别名")
        }
    }

    // MARK: - 风险提示与底部操作栏

    /// 高影响副作用提示：独立浅琥珀警告条 + 三角图标，避免普通灰字被忽略。
    private var warningCallout: some View {
        HStack(alignment: .top, spacing: AppSpacing.sm) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(AppColor.warning)
                .accessibilityHidden(true)

            Text("修改后会同步影响之后生成与查看的所有唛头（含历史单据）。")
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.ink)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 0)
        }
        .padding(AppSpacing.md)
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

    /// 吸底操作栏：左 35% 取消 + 右 65% 保存别名；未改动时保存为中性浅灰禁用态。
    private var footerSection: some View {
        VStack(spacing: 0) {
            Divider()
                .overlay(AppColor.hair)

            GeometryReader { proxy in
                let cancelWidth = max((proxy.size.width - AppSpacing.sm) * 0.35, 0)
                HStack(spacing: AppSpacing.sm) {
                    QsSecondaryButton("取消", isDisabled: isSubmitting) {
                        dismiss()
                    }
                    .frame(width: cancelWidth)

                    QsPrimaryButton(
                        "保存别名",
                        isLoading: isSaving,
                        isDisabled: !canSave || isSubmitting
                    ) {
                        Task {
                            await save()
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .frame(height: AppControlSize.primaryButtonHeight)
            .padding(.horizontal, AppSpacing.pageHorizontal)
            .padding(.top, AppSpacing.md)
            .padding(.bottom, AppSpacing.sm)
        }
        .background(AppColor.surface.ignoresSafeArea(edges: .bottom))
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.height
        } action: { newValue in
            if abs(newValue - footerHeight) > 0.5 {
                footerHeight = newValue
            }
        }
    }

    // MARK: - 动作

    private func save() async {
        guard canSave, !isSubmitting else {
            return
        }
        isSaving = true
        errorMessage = nil
        do {
            _ = try await aliasStore.saveAlias(
                productID: product.id,
                alias: ProductAliasLogic.normalize(draft)
            )
            isSaving = false
            dismiss()
        }
        catch {
            isSaving = false
            errorMessage = (error as? ProductCatalogError)?.userMessage ?? "别名保存失败，请重试"
        }
    }

    private func clear() async {
        guard !isSubmitting else {
            return
        }
        isClearing = true
        errorMessage = nil
        do {
            try await aliasStore.clearAlias(productID: product.id)
            isClearing = false
            dismiss()
        }
        catch {
            isClearing = false
            errorMessage = (error as? ProductCatalogError)?.userMessage ?? "别名清除失败，请重试"
        }
    }
}
