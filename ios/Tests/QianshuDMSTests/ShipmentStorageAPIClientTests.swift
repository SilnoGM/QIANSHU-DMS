import Foundation
import HTTPTypes
import Networking
import OpenAPIRuntime
import Testing

@Suite("ShipmentStorageAPIClient")
struct ShipmentStorageAPIClientTests {
    private let baseURL = URL(string: "https://test.invalid")!
    private let metadata = ClientMetadata(clientVersion: "0.2.0", contractVersion: "2.2.15")

    @Test
    func listAndStatusCountsEncodeQueryParameters() async throws {
        let transport = ShipmentStorageStubTransport(
            body: Data(#"{"items":[],"page":1,"pageSize":20,"total":0}"#.utf8)
        )
        let client = MobileAuthAPIClient(baseURL: baseURL, metadata: metadata, transport: transport)

        let page = try await client.listShipmentStorage(
            token: "token-1",
            status: .inStorage,
            locationScope: .mainland,
            warehouseValue: "WH-1",
            keyword: "PKG 1",
            page: 2,
            pageSize: 20
        )
        #expect(page.total == 0)
        #expect(transport.lastRequest?.method == .get)
        let path = transport.lastRequest?.path ?? ""
        #expect(path.hasPrefix("/api/shipment-storage?"))
        #expect(path.contains("status=IN_STORAGE"))
        #expect(path.contains("locationScope=MAINLAND"))
        #expect(path.contains("warehouseValue=WH-1"))
        #expect(path.contains("keyword=PKG"))
        #expect(path.contains("page=2"))
        #expect(path.contains("pageSize=20"))
        #expect(transport.lastRequest?.headerFields[.authorization] == "Bearer token-1")

        transport.reset(
            body: Data(#"{"items":[{"value":"ALL","count":2},{"value":"IN_STORAGE","count":1}]}"#.utf8)
        )
        let counts = try await client.shipmentStorageStatusCounts(
            token: "token-1",
            locationScope: .overseas,
            warehouseValue: nil,
            keyword: nil
        )
        #expect(counts.items.count == 2)
        let countsPath = transport.lastRequest?.path ?? ""
        #expect(countsPath.hasPrefix("/api/shipment-storage/status-counts?"))
        #expect(countsPath.contains("locationScope=OVERSEAS"))
        #expect(!countsPath.contains("status="))
        #expect(!countsPath.contains("keyword="))
        #expect(!countsPath.contains("warehouseValue="))
        #expect(!countsPath.contains("page="))
    }

    @Test
    func detailAndProductMainImageReadExpectedPaths() async throws {
        let detailTransport = ShipmentStorageStubTransport(
            body: Data(ShipmentStorageServiceTests.detailJSON.utf8)
        )
        let detailClient = MobileAuthAPIClient(
            baseURL: baseURL,
            metadata: metadata,
            transport: detailTransport
        )
        let detail = try await detailClient.shipmentStorageDetail(
            token: "token-1",
            storageRecordID: "rec-1"
        )
        #expect(detail.id == "rec-1")
        #expect(detail.containerLoadingItems.first?.id == "ci-1")
        let detailPath = detailTransport.lastRequest?.path ?? ""
        #expect(detailPath == "/api/shipment-storage/rec-1")
        #expect(detailTransport.lastRequest?.headerFields[.authorization] == "Bearer token-1")

        let imageBytes = Data([0xFF, 0xD8, 0xFF, 0xE0])
        let imageTransport = ShipmentStorageStubTransport(
            body: imageBytes,
            contentType: "image/jpeg"
        )
        let imageClient = MobileAuthAPIClient(
            baseURL: baseURL,
            metadata: metadata,
            transport: imageTransport
        )
        let data = try await imageClient.shipmentStorageProductMainImageData(
            token: "token-1",
            storageRecordID: "rec-1",
            lineID: "line-1",
            productMediaID: "media-1"
        )
        #expect(data == imageBytes)
        let imagePath = imageTransport.lastRequest?.path ?? ""
        #expect(imagePath.hasPrefix("/api/shipment-storage/rec-1/lines/line-1/main-image/media-1/content?"))
        #expect(imagePath.contains("variant=thumb"))
        #expect(imageTransport.lastRequest?.headerFields[.authorization] == "Bearer token-1")
    }

    @Test
    func dictionaryCatalogReadsWarehouseCode() async throws {
        let transport = ShipmentStorageStubTransport(
            body: Data(ShipmentStorageServiceTests.overseasDictionaryJSON.utf8)
        )
        let client = MobileAuthAPIClient(baseURL: baseURL, metadata: metadata, transport: transport)
        let response = try await client.shipmentStorageDictionaryCatalog(
            token: "token-1",
            code: "overseas.warehouse"
        )
        #expect(response.code == "overseas.warehouse")
        #expect(response.items.first?.value == "RF_LK")
        #expect(transport.lastRequest?.path == "/api/dictionary-catalog/overseas.warehouse")
        #expect(transport.lastRequest?.headerFields[.authorization] == "Bearer token-1")
    }
}

private final class ShipmentStorageStubTransport: ClientTransport, @unchecked Sendable {
    private(set) var body: Data
    private(set) var status: HTTPResponse.Status
    private(set) var contentType: String
    private(set) var lastRequest: HTTPRequest?

    init(
        body: Data,
        status: HTTPResponse.Status = .ok,
        contentType: String = "application/json; charset=utf-8"
    ) {
        self.body = body
        self.status = status
        self.contentType = contentType
    }

    func reset(
        body: Data,
        status: HTTPResponse.Status = .ok,
        contentType: String = "application/json; charset=utf-8"
    ) {
        self.body = body
        self.status = status
        self.contentType = contentType
    }

    func send(
        _ request: HTTPRequest,
        body: HTTPBody?,
        baseURL: URL,
        operationID: String
    ) async throws -> (HTTPResponse, HTTPBody?) {
        lastRequest = request
        var headers = HTTPFields()
        headers[.contentType] = contentType
        headers[HTTPField.Name("Cache-Control")!] = "private, no-store"
        headers[HTTPField.Name("X-Request-Id")!] = "req_test"
        return (HTTPResponse(status: status, headerFields: headers), HTTPBody(self.body))
    }
}
