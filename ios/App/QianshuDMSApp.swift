import Auth
import Community
import CoreKit
import Home
import InvoiceRequests
import MachineViewing
import NetworkAds
import Networking
import OceanContainers
import PersonalFinance
import ProductCatalog
import PurchaseOrders
import PurchaseShipments
import SalesOrders
import ShipmentStorage
import SwiftUI

/// 千树DMS iOS 应用入口与依赖组合根。
@main
struct QianshuDMSApp: App {
    @State private var session: AppSession

    init() {
        let configuration = AppConfiguration()
        let authService: (any AuthServing)?
        let profileService: (any ProfileServing)?
        let communityService: (any CommunityServing)?
        let homeService: (any HomeServing)?
        let productCatalogService: (any ProductCatalogServing)?
        let machineViewingService: (any MachineViewingServing)?
        let salesOrderService: (any SalesOrdersServing)?
        let salesOrderPhase4Service: (any SalesOrdersPhase4Serving)?
        let purchaseOrderService: (any PurchaseOrdersServing)?
        let purchaseOrderReviewService: (any PurchaseOrdersReviewServing)?
        let purchaseOrderReviewExtrasService: (any PurchaseOrdersReviewExtrasServing)?
        let purchaseOrderPaymentService: (any PurchaseOrderPaymentsServing)?
        let purchaseShipmentService: (any PurchaseShipmentsServing)?
        let packagingCostService: (any PackagingCostsServing)?
        let packagingPaymentService: (any PackagingPaymentsServing)?
        let seaExpressDispatchService: (any SeaExpressDispatchServing)?
        let oceanContainerService: (any OceanContainersServing)?
        let shipmentStorageService: (any ShipmentStorageServing)?
        let invoiceRequestService: (any InvoiceRequestsServing)?
        let personalFinanceService: (any PersonalFinanceServing)?
        let networkAdsService: (any NetworkAdsServing)?
        if let baseURL = configuration.apiBaseURL {
            let metadata = ClientMetadata(
                clientVersion: configuration.appVersion,
                contractVersion: configuration.contractVersion
            )
            let api = MobileAuthAPIClient(baseURL: baseURL, metadata: metadata)
            let tokenStore = KeychainTokenStore()
            authService = AuthService(api: api, tokenStore: tokenStore)
            profileService = ProfileService(api: api, tokenStore: tokenStore)
            communityService = CommunityService(api: api, tokenStore: tokenStore)
            homeService = HomeService(api: api, tokenStore: tokenStore)
            productCatalogService = ProductCatalogService(api: api, tokenStore: tokenStore)
            machineViewingService = MachineViewingService(api: api, tokenStore: tokenStore)
            salesOrderService = SalesOrderService(api: api, tokenStore: tokenStore)
            salesOrderPhase4Service = SalesOrderPhase4Service(api: api, tokenStore: tokenStore)
            purchaseOrderService = PurchaseOrderService(api: api, tokenStore: tokenStore)
            purchaseOrderReviewService = PurchaseOrderReviewService(api: api, tokenStore: tokenStore)
            purchaseOrderReviewExtrasService = PurchaseOrderReviewExtrasService(api: api, tokenStore: tokenStore)
            purchaseOrderPaymentService = PurchaseOrderPaymentService(api: api, tokenStore: tokenStore)
            purchaseShipmentService = PurchaseShipmentService(api: api, tokenStore: tokenStore)
            packagingCostService = PackagingCostService(api: api, tokenStore: tokenStore)
            packagingPaymentService = PackagingPaymentService(api: api, tokenStore: tokenStore)
            seaExpressDispatchService = SeaExpressDispatchService(api: api, tokenStore: tokenStore)
            oceanContainerService = OceanContainerService(api: api, tokenStore: tokenStore)
            shipmentStorageService = ShipmentStorageService(api: api, tokenStore: tokenStore)
            invoiceRequestService = InvoiceRequestService(api: api, tokenStore: tokenStore)
            personalFinanceService = PersonalFinanceService(api: api, tokenStore: tokenStore)
            networkAdsService = NetworkAdsService(api: api, tokenStore: tokenStore)
        }
        else {
            authService = nil
            profileService = nil
            communityService = nil
            homeService = nil
            productCatalogService = nil
            machineViewingService = nil
            salesOrderService = nil
            salesOrderPhase4Service = nil
            purchaseOrderService = nil
            purchaseOrderReviewService = nil
            purchaseOrderReviewExtrasService = nil
            purchaseOrderPaymentService = nil
            purchaseShipmentService = nil
            packagingCostService = nil
            packagingPaymentService = nil
            seaExpressDispatchService = nil
            oceanContainerService = nil
            shipmentStorageService = nil
            invoiceRequestService = nil
            personalFinanceService = nil
            networkAdsService = nil
        }
        _session = State(initialValue: AppSession(
            authService: authService,
            profileService: profileService,
            communityService: communityService,
            homeService: homeService,
            productCatalogService: productCatalogService,
            machineViewingService: machineViewingService,
            salesOrderService: salesOrderService,
            salesOrderPhase4Service: salesOrderPhase4Service,
            purchaseOrderService: purchaseOrderService,
            purchaseOrderReviewService: purchaseOrderReviewService,
            purchaseOrderReviewExtrasService: purchaseOrderReviewExtrasService,
            purchaseOrderPaymentService: purchaseOrderPaymentService,
            purchaseShipmentService: purchaseShipmentService,
            packagingCostService: packagingCostService,
            packagingPaymentService: packagingPaymentService,
            seaExpressDispatchService: seaExpressDispatchService,
            oceanContainerService: oceanContainerService,
            shipmentStorageService: shipmentStorageService,
            invoiceRequestService: invoiceRequestService,
            personalFinanceService: personalFinanceService,
            networkAdsService: networkAdsService,
            configuration: configuration
        ))
    }

    var body: some Scene {
        WindowGroup {
            RootView(session: session)
        }
    }
}
