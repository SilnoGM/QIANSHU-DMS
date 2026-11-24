# 千树数管系统小助理（小程序）

原生小程序 + TypeScript + TDesign MiniProgram。首阶段只做页面基础壳与登录认证。

## 本地运行

1. `pnpm -C mp install`
2. 用微信开发者工具导入 `mp/` 目录
3. 工具 → 构建 npm
4. 编译

接口基址按 `envVersion` 切换：`develop` 指向 `http://127.0.0.1:3100/api`，其余指向 `https://dms.qianshu.ltd/api`。

设计文档见 `../specs/wechat-miniprogram/`。
