const DEVELOPMENT_API_BASE_URL = 'http://127.0.0.1:3100/api'
const PRODUCTION_API_BASE_URL = 'https://dms.qianshu.ltd/api'

/**
 * 小程序没有同源概念，接口基址必须是绝对地址。
 * 开发者工具与真机调试指向本机服务，体验版与正式版固定生产域名。
 * 真机 develop 模式下 127.0.0.1 指向手机本身，联调需改成开发机局域网地址。
 */
export function resolveApiBaseUrl(): string {
  const { miniProgram } = wx.getAccountInfoSync()
  return miniProgram.envVersion === 'develop'
    ? DEVELOPMENT_API_BASE_URL
    : PRODUCTION_API_BASE_URL
}
