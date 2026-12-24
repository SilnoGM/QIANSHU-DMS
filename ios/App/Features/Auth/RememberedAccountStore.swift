import Foundation

/// 「记住账号」的本地存储值：仅包含用户名与勾选状态，绝不保存密码或 token。
struct RememberedAccount: Equatable {
    let username: String
    let remembersAccount: Bool
}

/// 记住账号存储协议，供登录页 Model 读写并在测试中替换为内存实现。
protocol RememberedAccountStoring {
    func load() -> RememberedAccount
    func save(_ account: RememberedAccount)
}

/// 基于 `UserDefaults` 的记住账号实现。
///
/// 只持久化用户名与布尔开关；取消勾选时移除已保存用户名，绝不保存密码或 token。
struct UserDefaultsRememberedAccountStore: RememberedAccountStoring {
    static let usernameKey = "login.rememberedUsername"
    static let remembersAccountKey = "login.remembersAccount"

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func load() -> RememberedAccount {
        let username = defaults.string(forKey: Self.usernameKey) ?? ""
        let remembersAccount = defaults.object(forKey: Self.remembersAccountKey) as? Bool ?? true
        return RememberedAccount(username: username, remembersAccount: remembersAccount)
    }

    func save(_ account: RememberedAccount) {
        defaults.set(account.remembersAccount, forKey: Self.remembersAccountKey)
        if account.remembersAccount, !account.username.isEmpty {
            defaults.set(account.username, forKey: Self.usernameKey)
        }
        else {
            defaults.removeObject(forKey: Self.usernameKey)
        }
    }
}
