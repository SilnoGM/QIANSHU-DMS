import DesignSystem
import Home
import SwiftUI

/// 普通「设置目标」Sheet：由目标卡右上角入口打开，可下滑关闭。
struct SalesTargetEditorSheet: View {
    let gate: SalesTargetGateModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                AirBackground()

                ScrollView {
                    VStack(alignment: .leading, spacing: AppSpacing.xl) {
                        Text("设置目标")
                            .font(AppTypography.largeTitle)
                            .foregroundStyle(AppColor.ink)
                            .accessibilityAddTraits(.isHeader)

                        if let targets = gate.targets {
                            SalesTargetEditorForm(
                                targets: targets,
                                mandatory: false,
                                isSubmitting: gate.isSubmitting,
                                serverErrorMessage: gate.submitErrorMessage,
                                onSave: { payload in
                                    Task {
                                        _ = await gate.saveSelfTargets(payload: payload)
                                    }
                                },
                                onNoChanges: {
                                    gate.dismissSelfEditor()
                                    dismiss()
                                },
                                onCancel: {
                                    gate.dismissSelfEditor()
                                    dismiss()
                                },
                                onLogout: nil
                            )
                        }
                        else {
                            QsContentCard(padding: AppSpacing.cardPaddingHero) {
                                HomeCardStateView(
                                    systemImage: "exclamationmark.triangle",
                                    title: "目标尚未加载，请关闭后重试"
                                )
                            }
                        }
                    }
                    .padding(.horizontal, AppSpacing.pageHorizontal)
                    .padding(.top, AppSpacing.lg)
                    .padding(.bottom, AppSpacing.xxl)
                }
                .scrollIndicators(.hidden)
                .scrollDismissesKeyboard(.interactively)
                .scrollEdgeEffectStyle(.soft, for: .top)
            }
            .toolbar(.hidden, for: .navigationBar)
            .safeAreaBar(edge: .top, spacing: 0) {
                VStack(spacing: 0) {
                    QsSheetGrabber()

                    HStack(spacing: AppSpacing.sm) {
                        QsGlassIconButton(
                            systemImage: "xmark",
                            accessibilityLabel: "取消",
                            isDisabled: gate.isSubmitting
                        ) {
                            gate.dismissSelfEditor()
                            dismiss()
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, AppSpacing.pageHorizontal)
                    .padding(.vertical, AppSpacing.sm)
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.hidden)
        .interactiveDismissDisabled(gate.isSubmitting)
    }
}

/// 月初强制目标弹窗：不可关闭，运营必须保存本月目标或退出登录。
struct SalesTargetMonthlyPromptView: View {
    let session: AppSession
    let gate: SalesTargetGateModel

    var body: some View {
        ZStack {
            AirBackground()

            ScrollView {
                VStack(alignment: .leading, spacing: AppSpacing.xl) {
                    VStack(alignment: .leading, spacing: AppSpacing.sm) {
                        Text("设置本月业绩目标")
                            .font(AppTypography.largeTitle)
                            .foregroundStyle(AppColor.ink)
                            .accessibilityAddTraits(.isHeader)

                        Text("月初需要先设定本月台币业绩目标；设定后本月不再自动弹出。")
                            .font(AppTypography.secondary)
                            .foregroundStyle(AppColor.titanium)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    if let targets = gate.targets {
                        SalesTargetEditorForm(
                            targets: targets,
                            mandatory: true,
                            isSubmitting: gate.isSubmitting,
                            serverErrorMessage: gate.submitErrorMessage,
                            onSave: { payload in
                                Task {
                                    _ = await gate.saveSelfTargets(payload: payload)
                                }
                            },
                            onNoChanges: {},
                            onCancel: nil,
                            onLogout: {
                                Task {
                                    await logout()
                                }
                            }
                        )
                    }
                    else {
                        QsLoadingView("正在加载业绩目标…")
                    }
                }
                .padding(.horizontal, AppSpacing.pageHorizontal)
                .padding(.top, AppSpacing.xxl)
                .padding(.bottom, AppSpacing.xxl)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
        }
        .interactiveDismissDisabled(true)
    }

    private func logout() async {
        gate.clearForLogout()
        await session.logout()
    }
}

/// 管理员调整目标后的强制确认弹窗：展示变更前后金额，必须回传版本号确认。
struct SalesTargetNoticeView: View {
    let session: AppSession
    let gate: SalesTargetGateModel
    let notice: SalesTargetNotice

    var body: some View {
        ZStack {
            AirBackground()

            ScrollView {
                VStack(alignment: .leading, spacing: AppSpacing.xl) {
                    VStack(alignment: .leading, spacing: AppSpacing.sm) {
                        Text("业绩目标已调整")
                            .font(AppTypography.largeTitle)
                            .foregroundStyle(AppColor.ink)
                            .accessibilityAddTraits(.isHeader)

                        Text(descriptionText)
                            .font(AppTypography.secondary)
                            .foregroundStyle(AppColor.titanium)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    QsContentCard(padding: AppSpacing.cardPaddingHero) {
                        VStack(alignment: .leading, spacing: AppSpacing.lg) {
                            VStack(spacing: AppSpacing.sm) {
                                ForEach(notice.changes) { change in
                                    changeRow(change)
                                }
                            }

                            Text("请确认以上调整，点击「我已知晓」后关闭。")
                                .font(AppTypography.caption)
                                .foregroundStyle(AppColor.titanium)
                                .fixedSize(horizontal: false, vertical: true)

                            if let error = gate.noticeErrorMessage, !error.isEmpty {
                                QsErrorBanner(error)
                            }

                            QsPrimaryButton(
                                "我已知晓",
                                isLoading: gate.isAcknowledgingNotice
                            ) {
                                Task {
                                    _ = await gate.acknowledgeNotice(version: notice.version)
                                }
                            }
                        }
                    }

                    Button {
                        Task {
                            await logout()
                        }
                    } label: {
                        Text("退出登录")
                            .font(AppTypography.secondary.weight(.medium))
                            .foregroundStyle(AppColor.titanium)
                            .frame(maxWidth: .infinity, minHeight: AppControlSize.minimumTouchTarget)
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .disabled(gate.isAcknowledgingNotice)
                    .opacity(gate.isAcknowledgingNotice ? 0.55 : 1)
                    .accessibilityLabel("退出登录")
                }
                .padding(.horizontal, AppSpacing.pageHorizontal)
                .padding(.top, AppSpacing.xxl)
                .padding(.bottom, AppSpacing.xxl)
            }
            .scrollIndicators(.hidden)
        }
        .interactiveDismissDisabled(true)
    }

    private var descriptionText: String {
        "管理员 \(notice.changedByName) 于 \(HomeFormatting.formatShanghaiDateTime(notice.changedAt)) 调整了你的业绩目标。"
    }

    private func changeRow(_ change: SalesTargetNoticeChange) -> some View {
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            Text(HomeTargetLogic.noticePeriodLabel(
                periodType: change.periodType,
                periodStart: change.periodStart
            ))
            .font(AppTypography.caption.weight(.semibold))
            .foregroundStyle(AppColor.titanium)

            HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
                Text(change.previousAmount.map { HomeFormatting.formatTwdFull($0) } ?? "未设置")
                    .font(AppTypography.body)
                    .foregroundStyle(AppColor.titanium)
                    .strikethrough(true)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)

                Image(systemName: "arrow.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(AppColor.titanium2Text)
                    .accessibilityHidden(true)

                Text(change.newAmount.map { HomeFormatting.formatTwdFull($0) } ?? "已清除")
                    .font(AppTypography.body.weight(.semibold))
                    .foregroundStyle(AppColor.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
        }
        .padding(AppSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .qsInnerTile(cornerRadius: AppRadius.innerTile)
        .accessibilityElement(children: .combine)
    }

    private func logout() async {
        gate.clearForLogout()
        await session.logout()
    }
}
