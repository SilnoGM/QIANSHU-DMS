interface IAppOption {
  globalData: {
    /** 自定义 tabBar 切页前记录的目标索引，供新页面实例首帧就位。 */
    pendingTabIndex?: number | null
  }
}
