import Foundation
import Networking

extension SalesOrderService {
    // MARK: - 币种、地区与供应商字典

    public func currencyCatalog() async throws -> [SalesOrderCurrencyCatalogItem] {
        try await perform { token in
            let response = try await api.currencyCatalog(token: token)
            return response.map { item in
                SalesOrderCurrencyCatalogItem(
                    code: item.code,
                    name: item.name,
                    symbol: item.symbol ?? "",
                    minorUnit: item.minorUnit,
                    isEnabled: item.enabled,
                    sortOrder: item.sortOrder
                )
            }
        }
    }

    public func regionOptions(parentID: String?) async throws -> [SalesOrderRegionOption] {
        try await perform { token in
            let response = try await api.regionSelectionOptions(token: token, parentID: parentID)
            return response.map(Self.mapRegionOption)
        }
    }

    public func regionSearch(query: String, limit: Int) async throws -> SalesOrderRegionSearchPage {
        try await perform { token in
            let response = try await api.regionSelectionSearch(token: token, query: query, limit: limit)
            return SalesOrderRegionSearchPage(
                items: response.items.map { item in
                    SalesOrderRegionSearchItem(
                        cityID: item.cityId,
                        path: item.path.map { node in
                            SalesOrderRegionPathNode(
                                id: node.id,
                                name: node.name,
                                level: SalesOrderRegionLevel(rawValue: node.level.rawValue) ?? .city
                            )
                        }
                    )
                },
                limit: response.limit,
                hasMore: response.hasMore
            )
        }
    }

    public func supplierOptions() async throws -> [SalesOrderSupplierOption] {
        try await perform { token in
            let response = try await api.dictionaryCatalog(
                token: token,
                code: "service_provider.supplier"
            )
            return response.items.map { item in
                SalesOrderSupplierOption(
                    value: item.value,
                    label: item.label,
                    isEnabled: item.effectiveEnabled
                )
            }
        }
    }

    // MARK: - 产品选项

    public func productOptions(
        query: SalesOrderProductOptionsQuery
    ) async throws -> SalesOrderProductOptionPage {
        guard let currency = query.currency else {
            throw SalesOrderError.network(.invalidResponse(statusCode: 422))
        }
        let currencyValue = SalesOrderCurrencyValue(rawValue: currency.rawValue) ?? .twd
        return try await perform { token in
            let response = try await api.salesOrderProductOptions(
                token: token,
                currency: currencyValue,
                query: query
            )
            return Self.mapProductOptionPage(response)
        }
    }

    public func productOptionImageData(
        productID: String,
        mediaID: String,
        currency: SalesOrderCurrency
    ) async throws -> Data {
        let currencyValue = SalesOrderCurrencyValue(rawValue: currency.rawValue) ?? .twd
        return try await perform { token in
            try await api.salesOrderProductOptionImageData(
                token: token,
                productID: productID,
                mediaID: mediaID,
                currency: currencyValue
            )
        }
    }

    // MARK: - 开单

    public func createOrder(
        idempotencyKey: String,
        input: SalesOrderCreateInput
    ) async throws -> SalesOrderDetail {
        try await perform { token in
            let response = try await api.createSalesOrder(
                token: token,
                idempotencyKey: idempotencyKey,
                input: input
            )
            return Self.mapDetail(response)
        }
    }

    // MARK: - 改单

    public func editContext(orderID: String) async throws -> SalesOrderEditContext {
        try await perform { token in
            let response = try await api.salesOrderEditContext(token: token, orderID: orderID)
            return Self.mapEditContext(response)
        }
    }

    public func updateInfo(
        orderID: String,
        input: SalesOrderInfoUpdateInput
    ) async throws -> SalesOrderEditContext {
        try await perform { token in
            let response = try await api.updateSalesOrderInfo(
                token: token,
                orderID: orderID,
                input: input
            )
            return Self.mapEditContext(response)
        }
    }

    public func productEditContext(orderID: String) async throws -> SalesOrderProductEditContext {
        try await perform { token in
            let response = try await api.salesOrderProductEditContext(token: token, orderID: orderID)
            return Self.mapProductEditContext(response)
        }
    }

    public func productEditOptions(
        orderID: String,
        query: SalesOrderProductOptionsQuery
    ) async throws -> SalesOrderProductOptionPage {
        try await perform { token in
            let response = try await api.salesOrderProductEditOptions(
                token: token,
                orderID: orderID,
                query: query
            )
            return Self.mapProductOptionPage(response)
        }
    }

    public func productEditOptionImageData(
        orderID: String,
        productID: String,
        mediaID: String
    ) async throws -> Data {
        try await perform { token in
            try await api.salesOrderProductEditOptionImageData(
                token: token,
                orderID: orderID,
                productID: productID,
                mediaID: mediaID
            )
        }
    }

    public func updateProducts(
        orderID: String,
        input: SalesOrderProductsUpdateInput
    ) async throws -> SalesOrderProductsUpdateResult {
        try await perform { token in
            let response = try await api.updateSalesOrderProducts(
                token: token,
                orderID: orderID,
                input: input
            )
            return SalesOrderProductsUpdateResult(
                salesOrderID: response.salesOrderId,
                previousVersion: response.previousVersion,
                version: response.version,
                addedLineIDs: response.addedLineIds,
                updatedLineIDs: response.updatedLineIds,
                removedLineIDs: response.removedLineIds,
                amountDelta: response.amountDelta,
                fulfillmentStatus: SalesOrderFulfillmentStatus(
                    rawValue: response.fulfillmentStatus.rawValue
                ) ?? .pending,
                paymentStatus: SalesOrderPaymentStatus(
                    rawValue: response.paymentStatus.rawValue
                ) ?? .unpaid,
                depositReduced: response.depositReduced,
                amounts: Self.mapProductEditAmounts(response.amounts)
            )
        }
    }

    // MARK: - DTO 映射

    private static func mapRegionOption(
        _ dto: SalesOrderRegionOptionResponse
    ) -> SalesOrderRegionOption {
        SalesOrderRegionOption(
            id: dto.id,
            parentID: dto.parentId,
            code: dto.code,
            name: dto.name,
            englishName: dto.englishName ?? "",
            level: SalesOrderRegionLevel(rawValue: dto.level.rawValue) ?? .countryRegion,
            isEnabled: dto.enabled,
            isEffectiveEnabled: dto.effectiveEnabled,
            hasChildren: dto.hasChildren
        )
    }

    private static func mapProductOptionPage(
        _ dto: SalesOrderProductOptionsResponse
    ) -> SalesOrderProductOptionPage {
        SalesOrderProductOptionPage(
            items: dto.items.map { item in
                SalesOrderProductOption(
                    id: item.id,
                    productNo: item.productNo,
                    name: item.name,
                    categoryName: item.categoryName,
                    productHeadName: item.productHeadName,
                    supplierValue: item.supplierValue,
                    standardUnitPriceAmount: item.standardUnitPriceAmount,
                    currency: SalesOrderCurrency(rawValue: item.currencyCode.rawValue) ?? .twd,
                    mainImage: item.mainImage.map { image in
                        SalesOrderProductOptionImage(
                            mediaID: image.id,
                            contentURL: image.contentUrl
                        )
                    }
                )
            },
            categories: dto.categories.map { category in
                SalesOrderProductOptionCategory(
                    name: category.name,
                    count: category.count,
                    productHeads: category.productHeads.map { head in
                        SalesOrderProductOptionHead(name: head.name, count: head.count)
                    }
                )
            },
            unclassifiedCount: dto.unclassifiedCount,
            page: dto.page,
            pageSize: dto.pageSize,
            total: dto.total
        )
    }

    private static func mapEditContext(
        _ dto: SalesOrderEditContextResponse
    ) -> SalesOrderEditContext {
        SalesOrderEditContext(
            salesOrderID: dto.salesOrderId,
            orderNo: dto.orderNo,
            version: dto.version,
            orderStatus: SalesOrderStatus(rawValue: dto.orderStatus.rawValue) ?? .confirmed,
            fulfillmentStatus: SalesOrderFulfillmentStatus(
                rawValue: dto.fulfillmentStatus.rawValue
            ) ?? .pending,
            paymentStatus: SalesOrderPaymentStatus(rawValue: dto.paymentStatus.rawValue) ?? .unpaid,
            customer: SalesOrderEditCustomer(
                name: dto.customer.name,
                phone: dto.customer.phone,
                fbName: dto.customer.fbName ?? "",
                lineName: dto.customer.lineName ?? "",
                countryRegion: SalesOrderEditRegionSnapshot(
                    id: dto.customer.countryRegion.id,
                    code: dto.customer.countryRegion.code,
                    name: dto.customer.countryRegion.name
                ),
                provinceState: SalesOrderEditRegionSnapshot(
                    id: dto.customer.provinceState.id,
                    code: dto.customer.provinceState.code,
                    name: dto.customer.provinceState.name
                ),
                city: SalesOrderEditRegionSnapshot(
                    id: dto.customer.city.id,
                    code: dto.customer.city.code,
                    name: dto.customer.city.name
                ),
                addressDetail: dto.customer.addressDetail,
                fullAddress: dto.customer.fullAddress
            ),
            orderDate: dto.salesInfo.orderDate,
            remark: dto.salesInfo.remark ?? ""
        )
    }

    private static func mapProductEditContext(
        _ dto: SalesOrderProductEditContextResponse
    ) -> SalesOrderProductEditContext {
        let order = dto.salesOrder
        return SalesOrderProductEditContext(
            order: SalesOrderProductEditOrder(
                id: order.id,
                orderNo: order.orderNo,
                customerName: order.customerName,
                currency: SalesOrderCurrency(rawValue: order.currencyCode.rawValue) ?? .twd,
                orderStatus: SalesOrderStatus(rawValue: order.orderStatus.rawValue) ?? .confirmed,
                fulfillmentStatus: SalesOrderFulfillmentStatus(
                    rawValue: order.fulfillmentStatus.rawValue
                ) ?? .pending,
                paymentStatus: SalesOrderPaymentStatus(
                    rawValue: order.paymentStatus.rawValue
                ) ?? .unpaid,
                version: order.version
            ),
            amounts: mapProductEditAmounts(dto.amounts),
            existingLines: dto.existingLines.map { line in
                SalesOrderProductEditLine(
                    id: line.id,
                    lineNumber: line.lineNumber,
                    lineType: line.lineType.rawValue == "CATALOG" ? .catalog : .custom,
                    productID: line.productId,
                    productNo: line.productNo,
                    productName: line.productName,
                    supplierValue: line.supplierValue,
                    description: line.description,
                    standardUnitPriceAmount: line.standardUnitPriceAmount,
                    actualUnitPriceAmount: line.actualUnitPriceAmount,
                    quantity: line.quantity,
                    lineTotalAmount: line.lineTotalAmount,
                    activePurchasedQuantity: line.activePurchasedQuantity,
                    canDecrease: line.canDecrease,
                    mainImage: line.mainImage.map { image in
                        SalesOrderLineImage(
                            mediaID: image.value1.id,
                            contentURL: image.value1.contentUrl
                        )
                    }
                )
            },
            availableLineCapacity: dto.availableLineCapacity
        )
    }

    private static func mapProductEditAmounts(
        _ dto: Components.Schemas.SalesOrderProductEditAmountsDto
    ) -> SalesOrderProductEditAmounts {
        SalesOrderProductEditAmounts(
            lineSubtotalAmount: dto.lineSubtotalAmount,
            agreedTotalAmount: dto.agreedTotalAmount,
            depositDueAmount: dto.depositDueAmount,
            balanceDueAmount: dto.balanceDueAmount,
            paidAmount: dto.paidAmount,
            outstandingAmount: dto.outstandingAmount
        )
    }
}
