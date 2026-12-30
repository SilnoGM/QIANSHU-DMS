import Foundation
import HTTPTypes
import Networking
import OpenAPIRuntime
import Testing

@Suite("OceanContainersAPIClient")
struct OceanContainerAPIClientTests {
    private let baseURL = URL(string: "https://test.invalid")!
    private let metadata = ClientMetadata(clientVersion: "0.2.0", contractVersion: "2.2.15")

    @Test
    func personalAndAllListsEncodeQueryAndDecodePage() async throws {
        let transport = OceanContainerStubTransport(body: Data(Self.pageJSON.utf8))
        let client = MobileAuthAPIClient(baseURL: baseURL, metadata: metadata, transport: transport)
        let page = try await client.listOceanContainers(
            token: "token-1",
            search: "C-1",
            page: 2,
            pageSize: 20
        )
        #expect(page.dataScope == ._self)
        #expect(page.total == 2)
        #expect(page.items.first?.id == "c1")
        #expect(page.items.first?.containerBatchName == "柜次 1")
        let path = transport.lastRequest?.path ?? ""
        #expect(path.contains("/api/operations/ocean-containers"))
        #expect(!path.contains("/all"))
        #expect(path.contains("search=C-1"))
        #expect(path.contains("page=2"))
        #expect(path.contains("pageSize=20"))
        #expect(transport.lastRequest?.headerFields[.authorization] == "Bearer token-1")

        transport.reset(body: Data(Self.pageJSON.utf8))
        let all = try await client.listAllOceanContainers(
            token: "token-1",
            search: nil,
            page: 1,
            pageSize: 20
        )
        #expect(all.total == 2)
        let allPath = transport.lastRequest?.path ?? ""
        #expect(allPath.contains("/api/operations/ocean-containers/all"))
        #expect(allPath.contains("page=1"))
        #expect(allPath.contains("pageSize=20"))
        #expect(!allPath.contains("search="))
    }

    @Test
    func itemsReadPersonalAndAllPaths() async throws {
        let transport = OceanContainerStubTransport(body: Data(Self.linePageJSON.utf8))
        let client = MobileAuthAPIClient(baseURL: baseURL, metadata: metadata, transport: transport)
        let personal = try await client.oceanContainerItems(
            token: "token-1",
            containerID: "c1",
            page: 2,
            pageSize: 20
        )
        #expect(personal.total == 1)
        #expect(personal.items.first?.id == "i1")
        let personalPath = transport.lastRequest?.path ?? ""
        #expect(personalPath.contains("/api/operations/ocean-containers/c1/items"))
        #expect(!personalPath.contains("/all/"))
        #expect(personalPath.contains("page=2"))
        #expect(personalPath.contains("pageSize=20"))

        transport.reset(body: Data(Self.allLinePageJSON.utf8))
        let all = try await client.oceanContainerAllItems(
            token: "token-1",
            containerID: "c1",
            page: 1,
            pageSize: 20
        )
        #expect(all.total == 1)
        #expect(all.items.first?.mine == true)
        let allPath = transport.lastRequest?.path ?? ""
        #expect(allPath.contains("/api/operations/ocean-containers/all/c1/items"))
        #expect(allPath.contains("page=1"))
        #expect(allPath.contains("pageSize=20"))
    }

    @Test
    func itemDetailReadsPersonalAndAllAndMapsErrors() async throws {
        let transport = OceanContainerStubTransport(body: Data(Self.lineJSON.utf8))
        let client = MobileAuthAPIClient(baseURL: baseURL, metadata: metadata, transport: transport)
        let line = try await client.oceanContainerItem(token: "token-1", containerID: "c1", itemID: "i1")
        #expect(line.id == "i1")
        #expect(line.shipmentId == "ship-1")
        let personalPath = transport.lastRequest?.path ?? ""
        #expect(personalPath.contains("/api/operations/ocean-containers/c1/items/i1"))
        #expect(!personalPath.contains("/all/"))

        transport.reset(body: Data(Self.allLineJSON.utf8))
        let allLine = try await client.oceanContainerAllItem(token: "token-1", containerID: "c1", itemID: "i2")
        #expect(allLine.id == "i2")
        #expect(allLine.mine == false)
        #expect(allLine.shipmentId == nil)
        let allPath = transport.lastRequest?.path ?? ""
        #expect(allPath.contains("/api/operations/ocean-containers/all/c1/items/i2"))

        transport.reset(
            body: Data(#"{"code":"CONTAINER_LOADING_ITEM_NOT_FOUND","message":"装柜明细不存在或无权查看","requestId":"req-1"}"#.utf8),
            status: .notFound
        )
        do {
            _ = try await client.oceanContainerItem(token: "token-1", containerID: "c1", itemID: "missing")
            Issue.record("应抛出 404 错误")
        }
        catch let error as NetworkError {
            guard case .api(let payload) = error else {
                Issue.record("应为 API 错误：\(error)")
                return
            }
            #expect(payload.statusCode == 404)
            #expect(payload.code == "CONTAINER_LOADING_ITEM_NOT_FOUND")
        }
    }

    // MARK: - 夹具

    static let pageJSON = """
    {
      "dataScope": "SELF",
      "items": [
        {
          "id": "c1",
          "containerBatchNo": "C-1",
          "containerBatchName": "柜次 1",
          "loadingDate": "2026-12-30",
          "warehouseValue": "WH-1",
          "warehouseName": "仓库 1",
          "itemCount": 3,
          "myItemCount": 1,
          "grossWeightKgTotal": "12.50",
          "volumeCaiTotal": "1.00"
        }
      ],
      "total": 2
    }
    """

    static let linePageJSON = """
    {
      "items": [\(lineObject(key: "i1", shipmentId: "ship-1", mine: nil))],
      "total": 1
    }
    """

    static let allLinePageJSON = """
    {
      "items": [\(lineObject(key: "i1", shipmentId: "ship-1", mine: "true"))],
      "total": 1
    }
    """

    static let lineJSON = lineObject(key: "i1", shipmentId: "ship-1", mine: nil)

    static let allLineJSON = lineObject(key: "i2", shipmentId: nil, mine: "false")

    private static func lineObject(key: String, shipmentId: String?, mine: String?) -> String {
        let shipmentField = shipmentId.map { "\"shipmentId\": \"\($0)\"," } ?? "\"shipmentId\": null,"
        let mineField = mine.map { "\"mine\": \($0)," } ?? ""
        return """
        {
          "shipmentNo": "SH/1",
          "shippingMark": "SM-1",
          "purchaseOrderId": "po-1",
          "purchaseOrderNo": "PO/1",
          "salesOrderId": "so-1",
          "salesOrderNo": "SO/1",
          "recipientName": "张三",
          "recipientPhone": "0983",
          "recipientAddress": "中国台湾 台北市",
          "codAmountTwd": "100.00",
          "id": "\(key)",
          "containerBatchId": "c1",
          "lineNumber": 1,
          "oceanShippingMarkText": "MK-1",
          "warehouseReceiptReference": "W1",
          "goodsName": "货物",
          "packageCount": 2,
          "packageUnit": "箱",
          "remark": "备注",
          "grossWeightKg": "10.00",
          "lengthCm": "10",
          "widthCm": "20",
          "heightCm": "30",
          "volumeCai": "1.06",
          \(shipmentField)
          \(mineField)
          "version": 1
        }
        """
    }
}

private final class OceanContainerStubTransport: ClientTransport, @unchecked Sendable {
    private(set) var body: Data
    private(set) var status: HTTPResponse.Status
    private(set) var lastRequest: HTTPRequest?

    init(body: Data, status: HTTPResponse.Status = .ok) {
        self.body = body
        self.status = status
    }

    func reset(body: Data, status: HTTPResponse.Status = .ok) {
        self.body = body
        self.status = status
    }

    func send(
        _ request: HTTPRequest,
        body: HTTPBody?,
        baseURL: URL,
        operationID: String
    ) async throws -> (HTTPResponse, HTTPBody?) {
        lastRequest = request
        if let body {
            _ = try? await Data(collecting: body, upTo: 1_024 * 1_024)
        }
        var headers = HTTPFields()
        headers[.contentType] = "application/json; charset=utf-8"
        headers[HTTPField.Name("Cache-Control")!] = "private, no-store"
        headers[HTTPField.Name("X-Request-Id")!] = "req_test"
        return (HTTPResponse(status: status, headerFields: headers), HTTPBody(self.body))
    }
}
