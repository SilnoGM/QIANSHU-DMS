import Auth
import Community
import CoreKit
import Foundation
import Home
import InvoiceRequests
import MachineViewing
import NetworkAds
import Observation
import OceanContainers
import PersonalFinance
import ProductCatalog
import PurchaseOrders
import PurchaseShipments
import SalesOrders
import ShipmentStorage

/// App 层登录状态与鉴权动作协调器。
///
/// View 只观察 `state` 并调用这里的方法；token 读写由 `Auth` 包负责，UI 不接触 token。
@MainActor
@Observable
final class AppSession {
    enum State: Equatable {
        case loading
        case unauthenticated
        case mustChangePassword(AuthContext)
        case authenticated(AuthContext)
        case restoreFailed(String)
        case configurationError(String)
    }

    let configuration: AppConfiguration
    private(set) var state: State
    private(set) var loginNotice: String?
    private let authService: (any AuthServing)?
    private let profileService: (any ProfileServing)?
    private let communityService: (any CommunityServing)?
    private let homeService: (any HomeServing)?
    private let productCatalogService: (any ProductCatalogServing)?
    private let machineViewingService: (any MachineViewingServing)?
    private let salesOrderService: (any SalesOrdersServing)?
    private let salesOrderPhase4Service: (any SalesOrdersPhase4Serving)?
    private let purchaseOrderService: (any PurchaseOrdersServing)?
    private let purchaseOrderReviewService: (any PurchaseOrdersReviewServing)?
    private let purchaseOrderReviewExtrasService: (any PurchaseOrdersReviewExtrasServing)?
    private let purchaseOrderPaymentService: (any PurchaseOrderPaymentsServing)?
    private let purchaseShipmentService: (any PurchaseShipmentsServing)?
    private let packagingCostService: (any PackagingCostsServing)?
    private let packagingPaymentService: (any PackagingPaymentsServing)?
    private let seaExpressDispatchService: (any SeaExpressDispatchServing)?
    private let oceanContainerService: (any OceanContainersServing)?
    private let shipmentStorageService: (any ShipmentStorageServing)?
    private let invoiceRequestService: (any InvoiceRequestsServing)?
    private let personalFinanceService: (any PersonalFinanceServing)?
    private let networkAdsService: (any NetworkAdsServing)?
    let communityImages: CommunityImageStore
    let productImages: ProductImageStore
    let machineViewingPhotos: MachineViewingPhotoStore
    let salesOrderImages: SalesOrderImageStore
    let purchaseOrderImages: PurchaseOrderImageStore
    let packagingCostImages: PackagingCostImageStore
    let shipmentStorageImages: ShipmentStorageImageStore
    let invoiceDocumentImages: InvoiceDocumentImageStore
    let fundWithdrawalProofImages: FundWithdrawalProofImageStore
    let networkAdsImages: NetworkAdsImageStore
    private var hasBootstrapped = false

    /// 当前受限会话对应的用户上下文；仅强制改密与已登录状态有值，供页面展示当前账号。
    var currentContext: AuthContext? {
        switch state {
        case .mustChangePassword(let context), .authenticated(let context):
            return context
        case .loading, .unauthenticated, .restoreFailed, .configurationError:
            return nil
        }
    }

    init(
        authService: (any AuthServing)?,
        profileService: (any ProfileServing)? = nil,
        communityService: (any CommunityServing)? = nil,
        homeService: (any HomeServing)? = nil,
        productCatalogService: (any ProductCatalogServing)? = nil,
        machineViewingService: (any MachineViewingServing)? = nil,
        salesOrderService: (any SalesOrdersServing)? = nil,
        salesOrderPhase4Service: (any SalesOrdersPhase4Serving)? = nil,
        purchaseOrderService: (any PurchaseOrdersServing)? = nil,
        purchaseOrderReviewService: (any PurchaseOrdersReviewServing)? = nil,
        purchaseOrderReviewExtrasService: (any PurchaseOrdersReviewExtrasServing)? = nil,
        purchaseOrderPaymentService: (any PurchaseOrderPaymentsServing)? = nil,
        purchaseShipmentService: (any PurchaseShipmentsServing)? = nil,
        packagingCostService: (any PackagingCostsServing)? = nil,
        packagingPaymentService: (any PackagingPaymentsServing)? = nil,
        seaExpressDispatchService: (any SeaExpressDispatchServing)? = nil,
        oceanContainerService: (any OceanContainersServing)? = nil,
        shipmentStorageService: (any ShipmentStorageServing)? = nil,
        invoiceRequestService: (any InvoiceRequestsServing)? = nil,
        personalFinanceService: (any PersonalFinanceServing)? = nil,
        networkAdsService: (any NetworkAdsServing)? = nil,
        configuration: AppConfiguration
    ) {
        self.authService = authService
        self.profileService = profileService
        self.communityService = communityService
        self.homeService = homeService
        self.productCatalogService = productCatalogService
        self.machineViewingService = machineViewingService
        self.salesOrderService = salesOrderService
        self.salesOrderPhase4Service = salesOrderPhase4Service
        self.purchaseOrderService = purchaseOrderService
        self.purchaseOrderReviewService = purchaseOrderReviewService
        self.purchaseOrderReviewExtrasService = purchaseOrderReviewExtrasService
        self.purchaseOrderPaymentService = purchaseOrderPaymentService
        self.purchaseShipmentService = purchaseShipmentService
        self.packagingCostService = packagingCostService
        self.packagingPaymentService = packagingPaymentService
        self.seaExpressDispatchService = seaExpressDispatchService
        self.oceanContainerService = oceanContainerService
        self.shipmentStorageService = shipmentStorageService
        self.invoiceRequestService = invoiceRequestService
        self.personalFinanceService = personalFinanceService
        self.networkAdsService = networkAdsService
        self.configuration = configuration
        let imageStore = CommunityImageStore()
        if let profileService {
            imageStore.configureAvatarLoader { [profileService] avatarURL in
                try await profileService.fetchAvatarData(avatarURL: avatarURL)
            }
        }
        if let communityService {
            imageStore.configureImageLoader { [communityService] assetID in
                try await communityService.imageData(assetID: assetID)
            }
        }
        self.communityImages = imageStore
        let productImageStore = ProductImageStore()
        if let productCatalogService {
            productImageStore.configure { [productCatalogService] productID, mediaID, variant in
                try await productCatalogService.mediaData(
                    productID: productID,
                    mediaID: mediaID,
                    variant: variant
                )
            }
        }
        self.productImages = productImageStore
        let viewingPhotoStore = MachineViewingPhotoStore()
        if let machineViewingService {
            viewingPhotoStore.configure { [machineViewingService] assetID in
                try await machineViewingService.photoData(assetID: assetID)
            }
        }
        self.machineViewingPhotos = viewingPhotoStore
        let salesOrderImageStore = SalesOrderImageStore()
        if let salesOrderService {
            salesOrderImageStore.configure { [salesOrderService] orderID, lineID, mediaID in
                try await salesOrderService.linePreviewImageData(
                    orderID: orderID,
                    lineID: lineID,
                    productMediaID: mediaID
                )
            }
            salesOrderImageStore.configureOptionLoaders(
                create: { [salesOrderService] productID, mediaID, currency in
                    try await salesOrderService.productOptionImageData(
                        productID: productID,
                        mediaID: mediaID,
                        currency: currency
                    )
                },
                edit: { [salesOrderService] orderID, productID, mediaID in
                    try await salesOrderService.productEditOptionImageData(
                        orderID: orderID,
                        productID: productID,
                        mediaID: mediaID
                    )
                }
            )
        }
        self.salesOrderImages = salesOrderImageStore
        let purchaseOrderImageStore = PurchaseOrderImageStore()
        if let purchaseOrderService {
            purchaseOrderImageStore.configure { [purchaseOrderService] orderID, lineID, mediaID in
                try await purchaseOrderService.linePreviewImageData(
                    orderID: orderID,
                    lineID: lineID,
                    mediaID: mediaID
                )
            }
        }
        self.purchaseOrderImages = purchaseOrderImageStore
        let packagingCostImageStore = PackagingCostImageStore()
        if let packagingPaymentService {
            packagingCostImageStore.configure { [packagingPaymentService] requestID, kind in
                try await packagingPaymentService.requestImageData(requestID: requestID, kind: kind)
            }
        }
        self.packagingCostImages = packagingCostImageStore
        let shipmentStorageImageStore = ShipmentStorageImageStore()
        if let shipmentStorageService {
            shipmentStorageImageStore.configure { [shipmentStorageService] recordID, lineID, mediaID in
                try await shipmentStorageService.productImageData(
                    storageRecordID: recordID,
                    lineID: lineID,
                    productMediaID: mediaID
                )
            }
        }
        self.shipmentStorageImages = shipmentStorageImageStore
        let invoiceDocumentImageStore = InvoiceDocumentImageStore()
        if let invoiceRequestService {
            invoiceDocumentImageStore.configure { [invoiceRequestService] requestID, variant in
                try await invoiceRequestService.documentData(id: requestID, variant: variant)
            }
        }
        self.invoiceDocumentImages = invoiceDocumentImageStore
        let fundWithdrawalProofImageStore = FundWithdrawalProofImageStore()
        if let personalFinanceService {
            fundWithdrawalProofImageStore.configure { [personalFinanceService] withdrawalID in
                try await personalFinanceService.withdrawalProofData(id: withdrawalID)
            }
        }
        self.fundWithdrawalProofImages = fundWithdrawalProofImageStore
        let networkAdsImageStore = NetworkAdsImageStore()
        if let networkAdsService {
            networkAdsImageStore.configure { [networkAdsService] kind, requestID in
                switch kind {
                case .proxyNodeRenewalQR:
                    try await networkAdsService.proxyNodeRenewalQRData(id: requestID)
                case .proxyNodeRenewalProof:
                    try await networkAdsService.proxyNodeRenewalProofData(id: requestID)
                case .advertisingRechargeQR:
                    try await networkAdsService.advertisingRechargeQRData(id: requestID)
                case .advertisingRechargeProof:
                    try await networkAdsService.advertisingRechargeProofData(id: requestID)
                }
            }
        }
        self.networkAdsImages = networkAdsImageStore
        if authService == nil {
            self.state = .configurationError("API 地址未配置，请检查当前环境的 API_BASE_URL")
        }
        else {
            self.state = .loading
        }
    }

    /// 启动时只执行一次会话恢复；重试时调用 `bootstrap()`。
    func bootstrapIfNeeded() async {
        guard !hasBootstrapped else {
            return
        }
        hasBootstrapped = true
        await bootstrap()
    }

    /// 读取本地 token 并通过 `/api/mobile/auth/me` 恢复会话。
    func bootstrap() async {
        guard let authService else {
            state = .configurationError("API 地址未配置，请检查当前环境的 API_BASE_URL")
            return
        }
        state = .loading
        do {
            if let context = try await authService.restoreSession() {
                apply(context)
            }
            else {
                state = .unauthenticated
            }
        }
        catch is CancellationError {
            return
        }
        catch let error as AuthError {
            state = .restoreFailed(error.userMessage)
        }
        catch {
            state = .restoreFailed("无法恢复登录状态，请重试")
        }
    }

    /// 登录；成功后根据 `mustChangePassword` 进入强制改密或已登录状态。
    func login(username: String, password: String) async throws {
        guard let authService else {
            throw AppSessionError.notConfigured
        }
        let context = try await authService.login(username: username, password: password)
        apply(context)
    }

    /// 修改密码；401/409 时回到未登录状态并留下登录页提示，其他错误交由调用方展示。
    ///
    /// 服务端在改密成功时会吊销全部旧会话并签发新 token；401 表示当前受限会话已失效，
    /// 409 表示账号认证状态已被其他操作改变，两者都不能继续停留在改密页。
    func changePassword(currentPassword: String?, newPassword: String) async throws {
        guard let authService else {
            throw AppSessionError.notConfigured
        }
        do {
            let context = try await authService.changePassword(
                currentPassword: currentPassword,
                newPassword: newPassword
            )
            apply(context)
        }
        catch let error as AuthError {
            switch error.apiError?.statusCode {
            case 401?:
                clearSessionCaches()
                state = .unauthenticated
                loginNotice = "登录已失效，请重新登录"
            case 409?:
                clearSessionCaches()
                state = .unauthenticated
                loginNotice = "登录状态已变化，请重新登录"
            default:
                break
            }
            throw error
        }
    }

    /// 读取当前用户资料；未注入资料服务（预览或测试替身）时返回 nil。
    func loadProfile() async throws -> UserProfileSummary? {
        guard let profileService else {
            return nil
        }
        return try await profileService.fetchProfile()
    }

    /// 读取当前用户头像内容；未注入资料服务时返回 nil。
    func loadAvatarData(avatarURL: String) async throws -> Data? {
        guard let profileService else {
            return nil
        }
        return try await profileService.fetchAvatarData(avatarURL: avatarURL)
    }

    /// 社群服务入口；未注入时返回 nil，由社群页面展示配置错误。
    var community: (any CommunityServing)? {
        communityService
    }

    /// 首页服务入口；未注入时返回 nil，由首页卡片展示配置错误。
    var home: (any HomeServing)? {
        homeService
    }

    /// 产品库服务入口；未注入时返回 nil，由产品库页面展示配置错误。
    var productCatalog: (any ProductCatalogServing)? {
        productCatalogService
    }

    /// 看机预约服务入口；未注入时返回 nil，由页面展示配置错误。
    var machineViewing: (any MachineViewingServing)? {
        machineViewingService
    }

    /// 销售订单服务入口（Phase 1–3 查询、开单与改单）；未注入时返回 nil，由页面展示配置错误。
    var salesOrders: (any SalesOrdersServing)? {
        salesOrderService
    }

    /// 销售订单 Phase 4 服务入口（终止/冲正、结单、发货、入仓、采购与纠正）。
    var salesOrdersPhase4: (any SalesOrdersPhase4Serving)? {
        salesOrderPhase4Service
    }

    /// 采购订单只读服务入口（待办采购 / 全部采购列表与详情）。
    var purchaseOrders: (any PurchaseOrdersServing)? {
        purchaseOrderService
    }

    /// 采购审核服务入口（审核工作台、图片草稿、审核通过与驳回）。
    var purchaseOrderReviews: (any PurchaseOrdersReviewServing)? {
        purchaseOrderReviewService
    }

    /// 采购审核 Phase 3B 服务入口（自动托管设置、采购金额修订）。
    var purchaseOrderReviewExtras: (any PurchaseOrdersReviewExtrasServing)? {
        purchaseOrderReviewExtrasService
    }

    /// 采购付款只读服务入口（按订单读取定金/尾款应付明细，供复制付款信息）。
    var purchaseOrderPayments: (any PurchaseOrderPaymentsServing)? {
        purchaseOrderPaymentService
    }

    /// 到仓货件只读服务入口（货件列表、计数、详情与目的地仓库字典）。
    var purchaseShipments: (any PurchaseShipmentsServing)? {
        purchaseShipmentService
    }

    /// 木架提报服务入口（货件上下文、字典/收款资料、截图上传、创建与金额修改）。
    var packagingCosts: (any PackagingCostsServing)? {
        packagingCostService
    }

    /// 木架付款只读服务入口（分页列表与状态计数、凭证图片读取）。
    var packagingPayments: (any PackagingPaymentsServing)? {
        packagingPaymentService
    }

    /// 发海快服务入口（按目的地仓库渠道提交发海快）。
    var seaExpressDispatch: (any SeaExpressDispatchServing)? {
        seaExpressDispatchService
    }

    /// 海运柜次只读服务入口（个人/全部柜次列表、装柜明细列表与详情）。
    var oceanContainers: (any OceanContainersServing)? {
        oceanContainerService
    }

    /// 货物寄仓只读服务入口（列表、状态计数、详情、仓库词典与产品主图）。
    var shipmentStorage: (any ShipmentStorageServing)? {
        shipmentStorageService
    }

    /// 开票申请服务入口（记录查询、详情、照片、新建/重提与关联销售单）。
    var invoiceRequests: (any InvoiceRequestsServing)? {
        invoiceRequestService
    }

    /// 个人财务服务入口（本人账户、流水、提款申请列表/详情/截图与创建）。
    var personalFinance: (any PersonalFinanceServing)? {
        personalFinanceService
    }

    /// 网络与广告服务入口（静态节点、猎豹广告户、静态续费、广告充值）。
    var networkAds: (any NetworkAdsServing)? {
        networkAdsService
    }

    /// 处理任意业务请求的登录失效：清空会话相关缓存并回到登录页。
    func handleSessionExpiry() {
        // 401 表示当前会话已失效：先清除 Keychain 中的旧 token，避免下次启动继续携带。
        try? authService?.clearLocalSession()
        clearSessionCaches()
        loginNotice = "登录已失效，请重新登录"
        state = .unauthenticated
    }

    /// 清空与当前登录用户绑定的内存缓存；退出登录、切换账号或会话失效时统一调用。
    private func clearSessionCaches() {
        communityImages.clear()
        productImages.clear()
        machineViewingPhotos.clear()
        salesOrderImages.clear()
        purchaseOrderImages.clear()
        packagingCostImages.clear()
        shipmentStorageImages.clear()
        invoiceDocumentImages.clear()
        fundWithdrawalProofImages.clear()
        networkAdsImages.clear()
    }

    /// 清除一次性登录页提示。
    func dismissLoginNotice() {
        loginNotice = nil
    }

    /// 退出当前登录；本地 token 已由 AuthService 清理，无论服务端结果如何都回到登录页。
    func logout() async {
        if let authService {
            try? await authService.logout()
        }
        clearSessionCaches()
        loginNotice = nil
        state = .unauthenticated
    }

    /// 退出全部登录；401/409 视为会话已失效或状态变化并回到登录页，其他错误保留当前页面展示。
    func logoutAll() async throws {
        guard let authService else {
            throw AppSessionError.notConfigured
        }
        do {
            try await authService.logoutAll()
            clearSessionCaches()
            loginNotice = nil
            state = .unauthenticated
        }
        catch let error as AuthError {
            switch error.apiError?.statusCode {
            case 401?:
                clearSessionCaches()
                state = .unauthenticated
                loginNotice = "登录已失效，请重新登录"
                return
            case 409?:
                clearSessionCaches()
                state = .unauthenticated
                loginNotice = "登录状态已变化，请重新登录"
                return
            default:
                throw error
            }
        }
    }

    private func apply(_ context: AuthContext) {
        // 成功建立新会话后，旧会话失效等一次性提示不再适用。
        loginNotice = nil
        state = context.user.mustChangePassword
            ? .mustChangePassword(context)
            : .authenticated(context)
    }
}

/// App 组合根在 API 地址缺失时抛出的错误；不携带敏感配置。
enum AppSessionError: Error, Sendable {
    case notConfigured

    var userMessage: String {
        switch self {
        case .notConfigured:
            return "登录服务尚未配置"
        }
    }
}
