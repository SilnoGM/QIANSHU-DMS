import Foundation
import Networking
import Testing

@Suite("看机预约照片上传请求")
struct MachineViewingUploadRequestTests {
    /// multipart 字段顺序与头：mediaType=IMAGE 在 file 之前，携带 CSRF 与真实 MIME。
    @Test
    func multipartRequestFollowsContract() throws {
        let data = Data("jpeg-bytes".utf8)
        let request = try MachineViewingPhotoUploadRequest.make(
            baseURL: URL(string: "https://test.invalid")!,
            metadata: ClientMetadata(clientVersion: "0.3.0", contractVersion: "2.2.13"),
            token: "mobile-token",
            data: data,
            fileName: "photo\".jpg",
            mimeType: "image/jpeg",
            boundary: "TestBoundary"
        )
        #expect(request.httpMethod == "POST")
        #expect(request.url?.absoluteString == "https://test.invalid/api/machine-viewings/photos")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer mobile-token")
        #expect(request.value(forHTTPHeaderField: "X-Qianshu-CSRF") == "1")
        #expect(request.value(forHTTPHeaderField: "Content-Type") == "multipart/form-data; boundary=TestBoundary")
        let body = String(data: try #require(request.httpBody), encoding: .utf8) ?? ""
        let mediaIndex = try #require(body.range(of: "name=\"mediaType\""))
        let fileIndex = try #require(body.range(of: "name=\"file\""))
        #expect(mediaIndex.lowerBound < fileIndex.lowerBound)
        #expect(body.contains("IMAGE\r\n"))
        #expect(body.contains("Content-Type: image/jpeg"))
        #expect(body.contains("filename=\"photo.jpg\""))
        #expect(body.hasSuffix("\r\n--TestBoundary--\r\n"))
    }

    /// 超过 10 MiB 或非白名单 MIME 在构造阶段直接拒绝。
    @Test
    func rejectsOversizeAndInvalidMime() {
        let baseURL = URL(string: "https://test.invalid")!
        let metadata = ClientMetadata(clientVersion: "0.3.0", contractVersion: "2.2.13")
        let oversize = Data(count: MachineViewingPhotoUploadRequest.maxUploadBytes + 1)
        #expect(throws: NetworkError.invalidResponse(statusCode: 422)) {
            _ = try MachineViewingPhotoUploadRequest.make(
                baseURL: baseURL,
                metadata: metadata,
                token: "token",
                data: oversize,
                fileName: "big.jpg",
                mimeType: "image/jpeg"
            )
        }
        #expect(throws: NetworkError.invalidResponse(statusCode: 422)) {
            _ = try MachineViewingPhotoUploadRequest.make(
                baseURL: baseURL,
                metadata: metadata,
                token: "token",
                data: Data([1, 2, 3]),
                fileName: "a.heic",
                mimeType: "image/heic"
            )
        }
    }
}
