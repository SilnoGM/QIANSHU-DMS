import Auth
import DesignSystem
import PurchaseOrders
import SalesOrders
import SwiftUI

/// 业务 Tab 根视图：持有独立 NavigationStack，根页面为业务目录（常用业务 + 工作台 Tabs + 分组宫格）。
///
/// 目录入口首批统一进入空页面；压栈后隐藏底部主导航，返回根页面恢复当前工作台与滚动位置。
/// 进入任意入口时通过 `BusinessTabModel.open` 统一记录打开次数并刷新常用区。
struct BusinessTabView: View {
    let session: AppSession
    let context: AuthContext
    @Binding var isBottomBarHidden: Bool
    @State private var model: BusinessTabModel
    @State private var aliasStore: ProductAliasStore
    @State private var path: [BusinessRoute] = []
    @State private var isSearchPresented = false
    @State private var pendingInvoiceNotice: String?
    @State private var pendingNetworkAdsRenewalNodeID: String?
    @State private var pendingNetworkAdsRechargePasteText: String?

    init(session: AppSession, context: AuthContext, isBottomBarHidden: Binding<Bool>) {
        self.session = session
        self.context = context
        self._isBottomBarHidden = isBottomBarHidden
        _model = State(initialValue: BusinessTabModel(context: context))
        _aliasStore = State(initialValue: ProductAliasStore(
            service: session.productCatalog,
            canManageAlias: context.permissions.contains("product-aliases:manage"),
            onUnauthorized: { @MainActor in
                session.handleSessionExpiry()
            }
        ))
    }

    var body: some View {
        NavigationStack(path: $path) {
            ZStack {
                AirBackground()

                BusinessHomeView(model: model) { destination in
                    open(destination)
                }
            }
            .safeAreaBar(edge: .top, spacing: 0) {
                GlassPageHeader(title: "业务") {
                    searchEntryButton
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: BusinessRoute.self) { route in
                destination(for: route)
            }
        }
        .sheet(isPresented: $isSearchPresented) {
            BusinessSearchView(model: model) { destination in
                isSearchPresented = false
                open(destination)
            }
        }
        .onChange(of: path.isEmpty) { _, isEmpty in
            isBottomBarHidden = !isEmpty
        }
        .onAppear {
            isBottomBarHidden = !path.isEmpty
        }
    }

    /// 顶栏右侧搜索入口：固定宽度 120pt、44pt 命中区的常规玻璃胶囊，点击打开搜索弹窗。
    private var searchEntryButton: some View {
        Button {
            isSearchPresented = true
        } label: {
            HStack(spacing: AppSpacing.xs) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(AppColor.titanium)
                    .accessibilityHidden(true)

                Text("业务搜索")
                    .font(AppTypography.secondary.weight(.medium))
                    .foregroundStyle(AppColor.titanium)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)

                Spacer(minLength: 0)
            }
            .padding(.horizontal, AppSpacing.md)
            // 总长度固定不变，不随字数或状态伸缩；高度直接取 44pt 最小触控高度。
            .frame(width: 120, height: AppControlSize.minimumTouchTarget)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .qsGlassCapsule(interactive: true)
        .accessibilityLabel("业务搜索")
        .accessibilityHint("打开业务搜索")
    }

    /// 进入业务入口：先计数并切换所属工作台，再压栈到对应页面。
    private func open(_ destination: BusinessDestination) {
        model.open(destination)
        path.append(.destination(destination.id))
    }

    @ViewBuilder
    private func destination(for route: BusinessRoute) -> some View {
        switch route {
        case .destination(let id):
            if id.rawValue == Self.productLibraryDestinationID {
                ProductLibraryView(
                    session: session,
                    context: context,
                    aliasStore: aliasStore
                ) { productID in
                    path.append(.productDetail(productID))
                }
            }
            else if Self.machineViewingDestinationIDs.contains(id.rawValue) {
                MachineViewingListView(session: session, context: context)
            }
            else if let mode = Self.salesOrderDestinationModes[id.rawValue] {
                SalesOrderListView(mode: mode, session: session, context: context)
            }
            else if let mode = Self.purchaseOrderDestinationModes[id.rawValue] {
                PurchaseOrderListView(mode: mode, session: session, context: context)
            }
            else if id.rawValue == Self.purchaseReviewDestinationID {
                PurchaseOrderReviewListView(session: session, context: context)
            }
            else if id.rawValue == Self.warehouseArrivalsDestinationID {
                WarehouseArrivalsListView(session: session, context: context)
            }
            else if id.rawValue == Self.packagingPaymentsDestinationID {
                PackagingPaymentsListView(session: session, context: context)
            }
            else if id.rawValue == Self.oceanContainersDestinationID {
                OceanContainersListView(mode: .personal, session: session, context: context)
            }
            else if id.rawValue == Self.goodsStorageDestinationID {
                GoodsStorageListView(session: session, context: context)
            }
            else if id.rawValue == Self.invoiceRecordsDestinationID {
                InvoiceRequestsListView(
                    session: session,
                    context: context,
                    initialNotice: pendingInvoiceNotice,
                    onInitialNoticeShown: {
                        pendingInvoiceNotice = nil
                    }
                )
            }
            else if id.rawValue == Self.fundAccountsDestinationID {
                FundAccountView(session: session, context: context)
            }
            else if id.rawValue == Self.fundWithdrawalsDestinationID {
                FundWithdrawalsListView(session: session, context: context)
            }
            else if id.rawValue == Self.staticNodesDestinationID {
                StaticNodesView(session: session, context: context) { nodeID in
                    pendingNetworkAdsRenewalNodeID = nodeID
                    path.append(.destination(BusinessDestinationID(Self.proxyNodeRenewalsDestinationID)))
                }
            }
            else if id.rawValue == Self.proxyNodeRenewalsDestinationID {
                ProxyNodeRenewalListView(
                    session: session,
                    context: context,
                    initialNodeID: pendingNetworkAdsRenewalNodeID,
                    onInitialNodeConsumed: {
                        pendingNetworkAdsRenewalNodeID = nil
                    }
                )
            }
            else if id.rawValue == Self.leopardAdAccountsDestinationID {
                LeopardAdAccountsView(session: session, context: context) { pasteText in
                    pendingNetworkAdsRechargePasteText = pasteText
                    path.append(.destination(BusinessDestinationID(Self.advertisingRechargesDestinationID)))
                }
            }
            else if id.rawValue == Self.advertisingRechargesDestinationID {
                AdvertisingRechargeListView(
                    session: session,
                    context: context,
                    initialPasteText: pendingNetworkAdsRechargePasteText,
                    onInitialPasteConsumed: {
                        pendingNetworkAdsRechargePasteText = nil
                    }
                )
            }
            else if id.rawValue == Self.invoiceCreateDestinationID {
                InvoiceRequestFormView(
                    editingID: nil,
                    session: session,
                    context: context,
                    onCompleted: { message in
                        pendingInvoiceNotice = message
                        Task { @MainActor in
                            try? await Task.sleep(for: .milliseconds(150))
                            path = [.destination(BusinessDestinationID(Self.invoiceRecordsDestinationID))]
                        }
                    }
                )
            }
            else {
                BusinessPlaceholderView(destinationID: id)
            }
        case .productDetail(let productID):
            ProductDetailView(
                session: session,
                context: context,
                aliasStore: aliasStore,
                productID: productID
            )
        }
    }

    /// 产品库入口的目录 ID（与 Web 路由 name 对齐）。
    private static let productLibraryDestinationID = "qsOperationsProducts"

    /// 看机预约入口：运营与采运共用同一页面，数据范围由服务端判定。
    private static let machineViewingDestinationIDs: Set<String> = [
        "qsOperationsMachineViewings",
        "qsPurchaseTransportMachineViewings",
    ]

    /// 销售订单两个入口共用同一列表页，仅视图模式不同。
    private static let salesOrderDestinationModes: [String: SalesOrderViewMode] = [
        "qsOperationsPendingSalesOrders": .pending,
        "qsOperationsSalesOrders": .all,
    ]

    /// 采购订单两个入口共用同一列表页，仅视图模式不同。
    private static let purchaseOrderDestinationModes: [String: PurchaseOrderViewMode] = [
        "qsOperationsPendingPurchaseOrders": .pending,
        "qsOperationsPurchaseOrders": .all,
    ]

    /// 采运工作台「采购审核」入口，独立于待办/全部采购列表。
    private static let purchaseReviewDestinationID = "qsPurchaseTransportReviews"

    /// 运营工作台「到仓货件」入口（仓储运输分组）。
    private static let warehouseArrivalsDestinationID = "qsOperationsWarehouseArrivals"

    /// 运营工作台「木架付款」入口（仓储运输分组）。
    private static let packagingPaymentsDestinationID = "qsOperationsWarehousePackagingPayments"

    /// 运营工作台「海运柜次」入口（仓储运输分组）。
    private static let oceanContainersDestinationID = "qsOperationsOceanContainers"

    /// 运营工作台「货物寄仓」入口（仓储运输分组）。
    private static let goodsStorageDestinationID = "qsOperationsGoodsStorage"

    /// 运营工作台「开票记录」入口（发票管理分组）。
    private static let invoiceRecordsDestinationID = "qsOperationsInvoicesRecords"

    /// 运营工作台「开票申请」入口（发票管理分组）。
    private static let invoiceCreateDestinationID = "qsOperationsInvoicesCreate"

    /// 运营工作台「资金账户」入口（个人财务分组）。
    private static let fundAccountsDestinationID = "qsOperationsPersonalFinanceFundAccounts"

    /// 运营工作台「提款申请」入口（个人财务分组）。
    private static let fundWithdrawalsDestinationID = "qsOperationsPersonalFinanceWithdrawals"

    /// 运营工作台「静态代理」入口（网络与广告分组）。
    private static let staticNodesDestinationID = "qsOperationsNetworkAdsStaticNodes"

    /// 运营工作台「静态续费」入口（网络与广告分组）。
    private static let proxyNodeRenewalsDestinationID = "qsOperationsNetworkAdsProxyNodeRenewals"

    /// 运营工作台「猎豹广告户」入口（网络与广告分组）。
    private static let leopardAdAccountsDestinationID = "qsOperationsNetworkAdsLeopardAdAccounts"

    /// 运营工作台「广告户充值」入口（网络与广告分组）。
    private static let advertisingRechargesDestinationID = "qsOperationsNetworkAdsAdvertisingRecharges"
}

/// 业务 Tab 的压栈路由：目录入口或产品详情。
enum BusinessRoute: Hashable {
    case destination(BusinessDestinationID)
    case productDetail(String)
}
