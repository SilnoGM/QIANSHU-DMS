import Auth
import Foundation
import Networking
import Testing
@testable import OceanContainers

@Suite("OceanContainerService")
struct OceanContainerServiceTests {
    private let tokenStore = OceanContainerTestTokenStore(token: "token-1")

    private func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
        try JSONDecoder().decode(type, from: Data(json.utf8))
    }

    @Test
    func listMapsModeEndpointsQueryAndOverview() async throws {
        let api = FakeOceanContainersAPI()
        api.listResult = try decode(OceanContainerPageResponse.self, OceanContainerAPIClientTests.pageJSON)
        let service = OceanContainerService(api: api, tokenStore: tokenStore)
        let page = try await service.list(
            mode: .personal,
            query: OceanContainerQuery(page: 2, pageSize: 20, search: "  C-1  ")
        )
        #expect(api.lastList?.token == "token-1")
        #expect(api.lastList?.search == "C-1")
        #expect(api.lastList?.page == 2)
        #expect(api.lastList?.pageSize == 20)
        #expect(page.dataScope == .selfOnly)
        #expect(page.total == 2)
        let container = try #require(page.items.first)
        #expect(container.id == "c1")
        #expect(container.containerBatchNo == "C-1")
        #expect(container.containerBatchName == "柜次 1")
        #expect(container.loadingDate == "2026-12-30")
        #expect(container.warehouseValue == "WH-1")
        #expect(container.warehouseName == "仓库 1")
        #expect(container.itemCount == 3)
        #expect(container.myItemCount == 1)
        #expect(container.grossWeightKgTotal == "12.50")
        #expect(container.volumeCaiTotal == "1.00")

        api.listAllResult = try decode(
            OceanContainerPageResponse.self,
            OceanContainerAPIClientTests.pageJSON.replacingOccurrences(
                of: "\"dataScope\": \"SELF\"",
                with: "\"dataScope\": \"ALL\""
            )
        )
        let allPage = try await service.list(
            mode: .all,
            query: OceanContainerQuery(page: 1, pageSize: 20, search: "   ")
        )
        #expect(api.lastListAll?.token == "token-1")
        #expect(api.lastListAll?.search == nil)
        #expect(api.lastListAll?.page == 1)
        #expect(allPage.dataScope == .all)
    }

    @Test
    func itemsAndDetailSelectScopeEndpointsAndMapLines() async throws {
        let api = FakeOceanContainersAPI()
        api.itemsResult = try decode(OceanContainerLinePageResponse.self, OceanContainerAPIClientTests.linePageJSON)
        api.allItemsResult = try decode(
            OceanContainerAllLinePageResponse.self,
            OceanContainerAPIClientTests.allLinePageJSON
        )
        api.itemResult = try decode(OceanContainerLineResponse.self, OceanContainerAPIClientTests.lineJSON)
        api.allItemResult = try decode(
            OceanContainerAllLineResponse.self,
            OceanContainerAPIClientTests.allLineJSON
        )
        let service = OceanContainerService(api: api, tokenStore: tokenStore)

        let personal = try await service.items(
            containerID: "c1",
            page: 2,
            pageSize: 20,
            scope: .selfOnly
        )
        #expect(api.lastItems?.containerID == "c1")
        #expect(api.lastItems?.page == 2)
        #expect(api.lastItems?.pageSize == 20)
        #expect(personal.total == 1)
        let line = try #require(personal.items.first)
        #expect(line.id == "i1")
        #expect(line.containerBatchID == "c1")
        #expect(line.lineNumber == 1)
        #expect(line.oceanShippingMarkText == "MK-1")
        #expect(line.goodsName == "货物")
        #expect(line.shippingMark == "SM-1")
        #expect(line.shipmentNo == "SH/1")
        #expect(line.salesOrderID == "so-1")
        #expect(line.salesOrderNo == "SO/1")
        #expect(line.purchaseOrderID == "po-1")
        #expect(line.purchaseOrderNo == "PO/1")
        #expect(line.recipientName == "张三")
        #expect(line.recipientPhone == "0983")
        #expect(line.recipientAddress == "中国台湾 台北市")
        #expect(line.codAmountTwd == "100.00")
        #expect(line.warehouseReceiptReference == "W1")
        #expect(line.packageCount == 2)
        #expect(line.packageUnit == "箱")
        #expect(line.remark == "备注")
        #expect(line.version == 1)
        #expect(line.grossWeightKg == "10.00")
        #expect(line.lengthCm == "10")
        #expect(line.widthCm == "20")
        #expect(line.heightCm == "30")
        #expect(line.volumeCai == "1.06")
        #expect(line.shipmentID == "ship-1")
        #expect(line.isMine)

        let allPage = try await service.items(
            containerID: "c1",
            page: 1,
            pageSize: 20,
            scope: .all
        )
        #expect(api.lastAllItems?.containerID == "c1")
        #expect(allPage.items.first?.isMine == true)

        let personalDetail = try await service.lineDetail(
            containerID: "c1",
            lineID: "i1",
            scope: .selfOnly
        )
        #expect(api.lastItem?.containerID == "c1")
        #expect(api.lastItem?.itemID == "i1")
        #expect(personalDetail.isMine)
        #expect(personalDetail.shipmentID == "ship-1")

        let allDetail = try await service.lineDetail(
            containerID: "c1",
            lineID: "i2",
            scope: .all
        )
        #expect(api.lastAllItem?.containerID == "c1")
        #expect(api.lastAllItem?.itemID == "i2")
        #expect(!allDetail.isMine)
        #expect(allDetail.shipmentID == nil)
    }

    @Test
    func changeAndUndoMapOnlyPersonalFieldsAndReturnResult() async throws {
        let api = FakeOceanContainersAPI()
        let resultJSON = "{\"line\": \(OceanContainerAPIClientTests.lineJSON), \"changeId\": \"change-1\"}"
        api.changeResult = try decode(OceanContainerChangeResultResponse.self, resultJSON)
        api.undoResult = try decode(OceanContainerChangeResultResponse.self, resultJSON)
        let service = OceanContainerService(api: api, tokenStore: tokenStore)

        let recipientResult = try await service.changeLine(
            containerID: "c1",
            lineID: "i1",
            requestKey: "key-1",
            expectedVersion: 3,
            intent: .recipient(
                recipientName: "张三",
                recipientPhone: nil,
                recipientAddress: "新地址",
                remark: "备注"
            )
        )
        let recipientCall = try #require(api.lastChange)
        #expect(recipientCall.token == "token-1")
        #expect(recipientCall.containerID == "c1")
        #expect(recipientCall.itemID == "i1")
        #expect(recipientCall.input.requestKey == "key-1")
        #expect(recipientCall.input.expectedVersion == 3)
        #expect(recipientCall.input.kind == .recipient)
        #expect(recipientCall.input.recipientName == "张三")
        #expect(recipientCall.input.recipientPhone == nil)
        #expect(recipientCall.input.recipientAddress == "新地址")
        #expect(recipientCall.input.remark == "备注")
        #expect(recipientCall.input.codAmountTwd == nil)
        #expect(recipientResult.changeID == "change-1")
        #expect(recipientResult.line.id == "i1")
        #expect(recipientResult.line.isMine)

        _ = try await service.changeLine(
            containerID: "c1",
            lineID: "i1",
            requestKey: "key-2",
            expectedVersion: 4,
            intent: .cod(codAmountTwd: nil)
        )
        let codCall = try #require(api.lastChange)
        #expect(codCall.input.kind == .cod)
        #expect(codCall.input.codAmountTwd == nil)
        #expect(codCall.input.recipientName == nil)
        #expect(codCall.input.recipientPhone == nil)
        #expect(codCall.input.recipientAddress == nil)
        #expect(codCall.input.remark == nil)

        let undoResult = try await service.undoLineChange(
            containerID: "c1",
            lineID: "i1",
            changeID: "change-1",
            requestKey: "key-3",
            expectedVersion: 5
        )
        let undoCall = try #require(api.lastUndo)
        #expect(undoCall.token == "token-1")
        #expect(undoCall.containerID == "c1")
        #expect(undoCall.itemID == "i1")
        #expect(undoCall.changeID == "change-1")
        #expect(undoCall.input.requestKey == "key-3")
        #expect(undoCall.input.expectedVersion == 5)
        #expect(undoResult.changeID == "change-1")
        #expect(undoResult.line.isMine)
    }

    @Test
    func writeErrorClassificationMatchesConflictUnknownAndForbidden() async throws {
        let api = FakeOceanContainersAPI()
        api.changeError = .api(APIErrorResponse(
            statusCode: 409,
            code: "CONTAINER_STATE_CHANGED",
            message: "明细已发生变化",
            fieldErrors: [:],
            requestId: nil
        ))
        let service = OceanContainerService(api: api, tokenStore: tokenStore)
        do {
            _ = try await service.changeLine(
                containerID: "c1",
                lineID: "i1",
                requestKey: "key-1",
                expectedVersion: 3,
                intent: .cod(codAmountTwd: "1.00")
            )
            Issue.record("应抛出 409")
        }
        catch let error as OceanContainerError {
            #expect(error.isConflict)
            #expect(!error.isOutcomeUnknown)
            #expect(error.userMessage == "明细已发生变化")
        }

        api.undoError = .transport
        do {
            _ = try await service.undoLineChange(
                containerID: "c1",
                lineID: "i1",
                changeID: "ch1",
                requestKey: "key-2",
                expectedVersion: 4
            )
            Issue.record("应抛出传输错误")
        }
        catch let error as OceanContainerError {
            #expect(error.isOutcomeUnknown)
            #expect(!error.isConflict)
        }

        api.undoError = .api(APIErrorResponse(
            statusCode: 503,
            code: "SERVICE_UNAVAILABLE",
            message: "服务暂不可用",
            fieldErrors: [:],
            requestId: nil
        ))
        do {
            _ = try await service.undoLineChange(
                containerID: "c1",
                lineID: "i1",
                changeID: "ch1",
                requestKey: "key-2",
                expectedVersion: 4
            )
            Issue.record("应抛出 503")
        }
        catch let error as OceanContainerError {
            #expect(error.isOutcomeUnknown)
            #expect(error.userMessage == "服务暂不可用")
        }

        api.undoError = .api(APIErrorResponse(
            statusCode: 403,
            code: "FORBIDDEN",
            message: "权限不足",
            fieldErrors: [:],
            requestId: nil
        ))
        do {
            _ = try await service.undoLineChange(
                containerID: "c1",
                lineID: "i1",
                changeID: "ch1",
                requestKey: "key-2",
                expectedVersion: 4
            )
            Issue.record("应抛出 403")
        }
        catch let error as OceanContainerError {
            #expect(error.isForbidden)
            #expect(!error.isOutcomeUnknown)
        }

        let decoding = OceanContainerError.network(.decoding)
        #expect(decoding.isOutcomeUnknown)
        let notFound = OceanContainerError.network(.api(APIErrorResponse(
            statusCode: 404,
            code: "CONTAINER_LOADING_ITEM_NOT_FOUND",
            message: "不存在",
            fieldErrors: [:],
            requestId: nil
        )))
        #expect(notFound.isNotFound)
        #expect(!notFound.isOutcomeUnknown)
    }

    @Test
    func errorsNormalizeAndMissingTokenReported() async throws {
        let api = FakeOceanContainersAPI()
        api.listError = .transport
        let service = OceanContainerService(api: api, tokenStore: tokenStore)
        do {
            _ = try await service.list(
                mode: .personal,
                query: OceanContainerQuery(page: 1, pageSize: 20, search: nil)
            )
            Issue.record("应抛出传输错误")
        }
        catch let error as OceanContainerError {
            #expect(error.userMessage == NetworkError.transport.userMessage)
        }

        api.itemError = .api(APIErrorResponse(
            statusCode: 404,
            code: "CONTAINER_LOADING_ITEM_NOT_FOUND",
            message: "装柜明细不存在或无权查看",
            fieldErrors: [:],
            requestId: nil
        ))
        do {
            _ = try await service.lineDetail(containerID: "c1", lineID: "i1", scope: .selfOnly)
            Issue.record("应抛出 404")
        }
        catch let error as OceanContainerError {
            #expect(error.isNotFound)
            #expect(error.userMessage == "装柜明细不存在或无权查看")
        }

        api.listError = .api(APIErrorResponse(
            statusCode: 403,
            code: "FORBIDDEN",
            message: "权限不足",
            fieldErrors: [:],
            requestId: nil
        ))
        do {
            _ = try await service.list(
                mode: .all,
                query: OceanContainerQuery(page: 1, pageSize: 20, search: nil)
            )
            Issue.record("应抛出 403")
        }
        catch let error as OceanContainerError {
            #expect(error.userMessage == "当前账号没有查看海运柜次的权限")
        }

        let missingTokenService = OceanContainerService(
            api: api,
            tokenStore: OceanContainerTestTokenStore(token: nil)
        )
        do {
            _ = try await missingTokenService.lineDetail(containerID: "c1", lineID: "i1", scope: .all)
            Issue.record("应抛出缺少 token")
        }
        catch let error as OceanContainerError {
            #expect(error == .missingToken)
            #expect(error.isUnauthorized)
        }
    }
}

private final class OceanContainerTestTokenStore: TokenStoring, @unchecked Sendable {
    let token: String?

    init(token: String?) {
        self.token = token
    }

    func read() throws -> String? { token }
    func save(_ token: String) throws {}
    func delete() throws {}
}

private final class FakeOceanContainersAPI: OceanContainersAPI, @unchecked Sendable {
    var listResult: OceanContainerPageResponse?
    var listAllResult: OceanContainerPageResponse?
    var itemsResult: OceanContainerLinePageResponse?
    var allItemsResult: OceanContainerAllLinePageResponse?
    var itemResult: OceanContainerLineResponse?
    var allItemResult: OceanContainerAllLineResponse?
    var changeResult: OceanContainerChangeResultResponse?
    var undoResult: OceanContainerChangeResultResponse?
    var listError: NetworkError?
    var itemsError: NetworkError?
    var itemError: NetworkError?
    var changeError: NetworkError?
    var undoError: NetworkError?

    private(set) var lastList: (token: String, search: String?, page: Int, pageSize: Int)?
    private(set) var lastListAll: (token: String, search: String?, page: Int, pageSize: Int)?
    private(set) var lastItems: (token: String, containerID: String, page: Int, pageSize: Int)?
    private(set) var lastAllItems: (token: String, containerID: String, page: Int, pageSize: Int)?
    private(set) var lastItem: (token: String, containerID: String, itemID: String)?
    private(set) var lastAllItem: (token: String, containerID: String, itemID: String)?
    private(set) var lastChange: (
        token: String,
        containerID: String,
        itemID: String,
        input: OceanContainerChangeRequestInput
    )?
    private(set) var lastUndo: (
        token: String,
        containerID: String,
        itemID: String,
        changeID: String,
        input: OceanContainerUndoRequestInput
    )?

    func listOceanContainers(
        token: String,
        search: String?,
        page: Int,
        pageSize: Int
    ) async throws -> OceanContainerPageResponse {
        lastList = (token, search, page, pageSize)
        if let listError { throw listError }
        return try #require(listResult)
    }

    func listAllOceanContainers(
        token: String,
        search: String?,
        page: Int,
        pageSize: Int
    ) async throws -> OceanContainerPageResponse {
        lastListAll = (token, search, page, pageSize)
        if let listError { throw listError }
        return try #require(listAllResult)
    }

    func oceanContainerItems(
        token: String,
        containerID: String,
        page: Int,
        pageSize: Int
    ) async throws -> OceanContainerLinePageResponse {
        lastItems = (token, containerID, page, pageSize)
        if let itemsError { throw itemsError }
        return try #require(itemsResult)
    }

    func oceanContainerAllItems(
        token: String,
        containerID: String,
        page: Int,
        pageSize: Int
    ) async throws -> OceanContainerAllLinePageResponse {
        lastAllItems = (token, containerID, page, pageSize)
        if let itemsError { throw itemsError }
        return try #require(allItemsResult)
    }

    func oceanContainerItem(
        token: String,
        containerID: String,
        itemID: String
    ) async throws -> OceanContainerLineResponse {
        lastItem = (token, containerID, itemID)
        if let itemError { throw itemError }
        return try #require(itemResult)
    }

    func oceanContainerAllItem(
        token: String,
        containerID: String,
        itemID: String
    ) async throws -> OceanContainerAllLineResponse {
        lastAllItem = (token, containerID, itemID)
        if let itemError { throw itemError }
        return try #require(allItemResult)
    }

    func changeOceanContainerItem(
        token: String,
        containerID: String,
        itemID: String,
        input: OceanContainerChangeRequestInput
    ) async throws -> OceanContainerChangeResultResponse {
        lastChange = (token, containerID, itemID, input)
        if let changeError { throw changeError }
        return try #require(changeResult)
    }

    func undoOceanContainerItemChange(
        token: String,
        containerID: String,
        itemID: String,
        changeID: String,
        input: OceanContainerUndoRequestInput
    ) async throws -> OceanContainerChangeResultResponse {
        lastUndo = (token, containerID, itemID, changeID, input)
        if let undoError { throw undoError }
        return try #require(undoResult)
    }
}
