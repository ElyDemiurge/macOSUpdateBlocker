# macOS UpdateBlocker

简体中文 | [English](README.en.md)

原生 macOS 26+ SwiftUI 工具，用于关闭系统自动更新并拦截更新域名，无后台常驻进程。

## 功能

- **按需运行、无联网**：无后台守护进程，无内置更新器，不发起任何外连请求；关闭窗口即退出。所有修改先暂存在本地，点击「应用」统一请求一次管理员授权。
- **更新偏好控制**：管理 `/Library/Preferences/com.apple.SoftwareUpdate.plist`（`AutomaticCheckEnabled`、`AutomaticDownload`、`AutomaticallyInstallMacOSUpdates`、`ConfigDataInstall`、`CriticalUpdateInstall`）与 `/Library/Preferences/com.apple.commerce.plist`（`AutoUpdate`），经 `cfprefsd` 实时回读并标注受 MDM 强制锁定的键。默认保留 XProtect 与安全响应更新。
- **`/etc/hosts` 拦截**：提供更新目录/CDN、Pallas/GDMF 版本探测、可选 MobileAsset 三组预设及自定义域名校验。所有规则写入独立注释块（`0.0.0.0` 与 `::0`），不修改原有条目；首次写入前自动备份，生效后自动刷新 DNS 缓存（`dscacheutil` / `mDNSResponder`）。
- **红点与缓存**：
  - 清理系统设置 Dock 红点（`AttentionPrefBundleIDs`）并重启 Dock（优先使用原生 `CFPreferences`，受 TCC 保护时按需请求一次管理员授权）；
  - 清除已缓存的 `RecommendedUpdates` 记录并重启 `softwareupdated`；
  - 只读查看受 SIP（`restricted`）保护的系统级缓存（`/System/Library/AssetsV2/com_apple_MobileAsset_MacSoftwareUpdate` 与 `/Library/Updates`）；
  - 扫描 `/Applications` 下已下载的 macOS 安装器，支持在访达中显示或移到废纸篓。
- **延迟更新描述文件（`.mobileconfig`）**：检测 MDM 托管状态，导出 `com.apple.applicationaccess`（0–90 天大/小版本延迟）及可选 `com.apple.SoftwareUpdate` 限制配置。
- **语言支持**：简体中文（`zh-Hans`）与英文（`en`）。

## 系统要求

- macOS 26.0 及以上
- Xcode 26+（Swift 6）

## 编译与测试

```bash
# Debug 编译与单元测试
xcodebuild -project macOSUpdateBlocker.xcodeproj -scheme macOSUpdateBlocker -configuration Debug build-for-testing
xcodebuild -project macOSUpdateBlocker.xcodeproj -scheme macOSUpdateBlocker -configuration Debug test-without-building

# Universal Release 编译（Apple Silicon + Intel）
xcodebuild -project macOSUpdateBlocker.xcodeproj -scheme macOSUpdateBlocker -configuration Release -destination 'generic/platform=macOS' ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO build
```

## 签名说明

工程默认配置为本地 Ad-hoc 签名（`-`）并关闭 App Sandbox（`com.apple.security.app-sandbox = false`），克隆后可直接编译运行。如需公证或对外分发，请在 Xcode 的 **Signing & Capabilities** 中配置自己的 Apple Developer Team。

## 许可证

[MIT License](LICENSE)
