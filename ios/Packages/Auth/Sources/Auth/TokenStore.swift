import Foundation
import Security

/// Keychain 存取错误；只暴露状态码，不携带 token 内容。
public enum TokenStoreError: Error, Sendable, Equatable {
    case keychain(status: Int32)
    case invalidData
}

/// 令牌存储抽象；生产使用 Keychain，测试可注入内存实现。
public protocol TokenStoring: Sendable {
    func read() throws -> String?
    func save(_ token: String) throws
    func delete() throws
}

/// 使用系统 Keychain 保存移动端 Bearer token。
///
/// 只保存不透明 token，不保存密码或用户资料；使用 `AfterFirstUnlockThisDeviceOnly`
/// 使应用在锁屏后的后台恢复中仍可读取，同时不进入 iCloud 备份。
public struct KeychainTokenStore: TokenStoring, Sendable {
    private let service: String
    private let account: String

    public init(
        service: String = "com.liguangda.qsdms.auth",
        account: String = "mobile-access-token"
    ) {
        self.service = service
        self.account = account
    }

    public func read() throws -> String? {
        var query = baseQuery
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound {
            return nil
        }
        guard status == errSecSuccess else {
            throw TokenStoreError.keychain(status: status)
        }
        guard
            let data = result as? Data,
            let token = String(data: data, encoding: .utf8)
        else {
            throw TokenStoreError.invalidData
        }
        return token
    }

    public func save(_ token: String) throws {
        guard let data = token.data(using: .utf8) else {
            throw TokenStoreError.invalidData
        }

        let attributes: [String: Any] = [
            kSecValueData as String: data,
        ]
        let updateStatus = SecItemUpdate(baseQuery as CFDictionary, attributes as CFDictionary)
        if updateStatus == errSecItemNotFound {
            var addQuery = baseQuery
            addQuery[kSecValueData as String] = data
            addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            let addStatus = SecItemAdd(addQuery as CFDictionary, nil)
            guard addStatus == errSecSuccess else {
                throw TokenStoreError.keychain(status: addStatus)
            }
            return
        }
        guard updateStatus == errSecSuccess else {
            throw TokenStoreError.keychain(status: updateStatus)
        }
    }

    public func delete() throws {
        let status = SecItemDelete(baseQuery as CFDictionary)
        if status == errSecSuccess || status == errSecItemNotFound {
            return
        }
        throw TokenStoreError.keychain(status: status)
    }

    private var baseQuery: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
    }
}
