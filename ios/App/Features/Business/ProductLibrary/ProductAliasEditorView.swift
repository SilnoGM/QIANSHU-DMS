import DesignSystem
import ProductCatalog
import SwiftUI

/// 个人产品别名编辑 Sheet：支持保存与清除个人别名。
///
/// 校验与归一化沿用 `ProductAliasLogic`（与 Web 一致：≤36 码点、禁止控制字符/×、
/// 空白折叠）；保存/清除成功后更新共享 `ProductAliasStore`，列表与详情同步刷新。
struct ProductAliasEditorView: View {
    let product: Product
    let aliasStore: ProductAliasStore

    @Environment(\.dismiss) private var dismiss
    @State private var draft: String
    @State private var isSaving = false
    @State private var isClearing = false
    @State private var errorMessage: String?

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

    private var placeholder: String {
        if let defaultAlias {
            return "留空则使用默认别名：\(defaultAlias)"
        }
        return "留空则使用产品名称"
    }

    private var fallbackText: String {
        if let defaultAlias {
            return "默认别名「\(defaultAlias)」"
        }
        return "产品名称"
    }

    private var isSubmitting: Bool {
        isSaving || isClearing
    }

    var body: some View {
        ZStack {
            AirBackground()

            ScrollView {
                VStack(alignment: .leading, spacing: AppSpacing.lg) {
                    header

                    QsContentCard(padding: AppSpacing.cardPaddingCompact) {
                        VStack(alignment: .leading, spacing: AppSpacing.md) {
                            QsTextField(
                                "个人别名",
                                text: $draft,
                                placeholder: placeholder,
                                helperText: "留空时唛头使用\(fallbackText)。",
                                errorMessage: validationError
                            )
                            .disabled(isSubmitting)

                            HStack {
                                Spacer(minLength: 0)
                                Text("\(draft.unicodeScalars.count)/\(ProductAliasLogic.maxLength)")
                                    .font(AppTypography.caption)
                                    .foregroundStyle(AppColor.titanium2Text)
                                    .monospacedDigit()
                                    .accessibilityLabel("已输入 \(draft.unicodeScalars.count) 个字符，最多 \(ProductAliasLogic.maxLength) 个")
                            }

                            if let defaultAlias {
                                Text("默认别名：\(defaultAlias)（由管理员维护；个人别名优先）。")
                                    .font(AppTypography.caption)
                                    .foregroundStyle(AppColor.titanium)
                                    .fixedSize(horizontal: false, vertical: true)
                            }

                            Text("修改后会影响之后生成/查看的所有唛头，包括历史单据。")
                                .font(AppTypography.caption)
                                .foregroundStyle(AppColor.titanium2Text)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }

                    if let errorMessage {
                        QsErrorBanner(errorMessage, onDismiss: {
                            self.errorMessage = nil
                        })
                    }

                    VStack(spacing: AppSpacing.sm) {
                        QsPrimaryButton(
                            "保存",
                            isLoading: isSaving,
                            isDisabled: !canSave || isSubmitting
                        ) {
                            Task {
                                await save()
                            }
                        }

                        if hasPersonalAlias {
                            QsDestructiveButton(
                                "清除个人别名",
                                isLoading: isClearing,
                                isDisabled: isSubmitting
                            ) {
                                Task {
                                    await clear()
                                }
                            }
                        }

                        QsSecondaryButton("取消", isDisabled: isSubmitting) {
                            dismiss()
                        }
                    }
                }
                .padding(.horizontal, AppSpacing.pageHorizontal)
                .padding(.top, AppSpacing.lg)
                .padding(.bottom, AppSpacing.xxl)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            Text("设置自定义别名")
                .font(AppTypography.pageTitle)
                .foregroundStyle(AppColor.ink)
                .accessibilityAddTraits(.isHeader)

            Text("\(product.name) · \(product.productNo)")
                .font(AppTypography.secondary)
                .foregroundStyle(AppColor.titanium)
                .lineLimit(2)
        }
    }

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
