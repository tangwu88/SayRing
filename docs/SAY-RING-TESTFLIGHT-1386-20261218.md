# Say Ring 1.0.21（1386）TestFlight 内部测试

2026-12-18，北京时间。Mpcms Beijing 团队的 Say Ring（Apple ID 6816549943，包名 `cn.saydian.ring`）。归档来源为 `ec164420d5ae2da6ec1054e26ccce8b34eb0b152`，与 [1386 的 W8 真机复测](SAY-RING-WATCH-HOME-1386-20261218.md)使用同一份源码。

- 00:08–00:10 使用 `lib/main.dart` 和 Release 配置构建归档，保留 1.0.21（1386）、arm64、最低 iOS 15.0 和签名团队 `W7SXQ4A226`。归档和分发 IPA 均通过 `codesign --verify --deep --strict`。IPA 的 Runner 与 App.framework UUID 和归档一致，使用 Apple Distribution 签名，调试权限关闭。
- 00:11–00:18 执行下列内部专用导出与上传命令。导出配置关闭苹果自动改写构建号。上传回执为 `Uploaded Runner` 和 `EXPORT SUCCEEDED`。IPA 为 29,123,861 字节，长度与 MD5 均能在上传日志中核对，SHA-256 为 `ae2670dcce6baa27b0596dcab586ccd290c8d0c07e564b3cc95128742369b1f5`。
- 00:19–00:25 回查 App Store Connect，从「正在处理」更新为「完成」。Chrome 的苹果会话已过期，使用内置浏览器中仍登录的 Mpcms Beijing 会话继续。1386 与 1383 的 iOS 和加密依赖一致。页面确认 174 个市场可供应，法国未供应，沿用上一版标准加密及法国分发选「否」，保存后合规提示消失。
- 00:27 前后在 1386 测试详情选择原内部组「Say Ring 真机验证」。重新打开组内构建页，看到 1.0.21（1386）标记「内部」「正在测试」，剩余 90 天。页面显示 4 名测试员和 42 个构建。 [TestFlight 构建回执](https://appstoreconnect.apple.com/apps/6816549943/testflight/ios/f1ed836e-6c28-4a76-bfe2-8435b9f987c0) · [原测试组](https://appstoreconnect.apple.com/teams/69a6de89-863e-47e3-e053-5b8c7c11a4d1/apps/6816549943/testflight/groups/d46bbf49-2fc9-44f6-a313-b018f88b37dc/builds)
- 上传发出 16 条框架缺少 dSYM 的提示，其中 15 个为已有供应商框架，本次另有 Flutter.framework。崩溃堆栈中这些框架的符号可能无法还原。分发验证以苹果后台的群组和构建状态为准。

归档、IPA 和上传证据保存在本机 `build/ios-testflight-1386-20261218/`。

```zsh
release_dir="$PWD/build/ios-testflight-1386-20261218"
python3 "$release_dir/build-ios.py"
xcodebuild -exportArchive -archivePath "$release_dir/SayRing-1.0.21-1386.xcarchive" \
  -exportOptionsPlist "$release_dir/Export-Internal-upload.plist" \
  -exportPath "$release_dir/upload" -allowProvisioningUpdates
```
