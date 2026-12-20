import CoreKit
import DesignSystem
import SwiftUI

/// 骨架期根视图：只展示当前环境与 API 地址，不包含真实登录或业务入口。
struct RootView: View {
    private let configuration = AppConfiguration()

    var body: some View {
        VStack(spacing: 16) {
            Text("千树DMS")
                .font(.largeTitle.bold())
                .foregroundStyle(AppTheme.brand)
            Text(configuration.environment.displayName)
                .font(.headline)
            if let apiBaseURL = configuration.apiBaseURL {
                Text(apiBaseURL.absoluteString)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            else {
                Text("API 地址未配置")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Text("登录与鉴权开发中")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding()
    }
}
