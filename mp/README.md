# 千树数管系统小助理（小程序）

原生小程序 + TypeScript + TDesign MiniProgram。首阶段只做页面基础壳与登录认证。

## 本地运行

1. `pnpm -C mp install --frozen-lockfile --ignore-scripts`
2. 用微信开发者工具导入 `mp/` 目录
3. 工具 → 构建 npm
4. 编译

`mp/pnpm-workspace.yaml` 显式拒绝所有安装脚本；上传工具链使用已发布的预构建产物。

接口基址按 `envVersion` 切换：`develop` 指向 `http://127.0.0.1:3100/api`，其余指向 `https://dms.qianshu.ltd/api`。

本地开发需要在「详情 → 本地设置」勾选「不校验合法域名」，或使用 gitignored 的 `project.private.config.json`（`urlCheck: false`）。

## 页面与路由

- tabBar：自定义标准白底底栏（`src/custom-tab-bar/`），业务 / 待办 / 我的；选中项品牌绿 + 底部短横线，图标使用自绘 PNG（`src/assets/tabbar/`，浅色/深色、未选中/选中四态）；深色跟随系统切为深灰底；
- 登录页 `pages/login` 是启动入口，不在 tabBar；登录成功后进入「业务」tab；
- 业务 tab 内是开票、采购、销售、财务快捷入口网格；
- 待办是中间 tab，首阶段为空态 + 状态筛选；
- 「我的」是个人资料主页：个人信息、微信绑定、账号安全、关于与帮助四个二级页；头像通过 Bearer 下载并本地缓存，无头像回退姓名首字；
- 占位页统一复用 `components/ui/page-shell` 与 `components/ui/status-view`；
- 路由常量集中在 `src/lib/routes.ts`：tabBar 页面走 `wx.switchTab`，普通页面走 `wx.navigateTo`，调用方统一用 `openRoute()`；
- 受保护页面统一调用 `guardAuthenticatedPage()`（`src/lib/session.ts`），登录失效时回到登录页；
- 自定义 tabBar 的选中态由 `src/lib/tab-bar.ts` 的 `selectTabBar()` 在各 tab 页 `onShow` 同步。

UI 与样式规范见 [`docs/前端文档/小程序UI与样式规范.md`](../docs/前端文档/小程序UI与样式规范.md)，基础组件在 `src/components/ui/`。

TDesign 图标依赖 `tdesign.gtimg.com` 的远程字体；正式环境需要把该域名加入微信公众平台的 downloadFile 合法域名，否则图标会显示为空白。

## 检查

```bash
pnpm -C mp check
```

执行 TypeScript 类型检查、页面结构校验，以及样式检查（禁止在 WXSS/WXML 中硬编码颜色与 `font-size: <n>rpx`，只允许 `src/styles/tokens.wxss` 定义具体值）。

## 上传

版本号由上传时手动指定，且必须存在 `release-notes/<version>.md`：

```bash
MP_UPLOAD_PRIVATE_KEY_PATH=/path/to/private.key \
MP_UPLOAD_VERSION=0.0.1 \
MP_UPLOAD_SUMMARY='认证：登录与多微信绑定' \
pnpm -C mp upload
```

CI 使用 `Mini Program Upload` workflow（`workflow_dispatch`）：

- 输入 `version` 与可选 `summary`；
- 绑定 GitHub Environment `mp-upload`（需人工审批）；
- 密钥放在该 Environment 的 `MP_UPLOAD_PRIVATE_KEY` secret；
- 上传前校验 `release-notes/<version>.md`，随后 `packNpm` 并上传开发版。

上传只产生开发版；体验版设置与提审仍在微信后台人工完成。首阶段不提交审核。

设计文档见 `../specs/wechat-miniprogram/`。
