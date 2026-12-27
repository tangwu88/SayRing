# Say Ring 1.0.22（1389）真机复测、苹果送审与上线

2026-12-26，北京时间。目标为 Mpcms Beijing 团队的 Say Ring，Apple ID 6816549943，包名 `cn.saydian.ring`。中国区和美国区公开商店读回 1.0.21，因此这次用 1.0.22 作为送审版本，构建号为 1389。

## 构建与真机

- 14:52 核对开发分支与远端一致。运行源码为 `44fe7ca9275c1be1fff7b34c307b015114f92207`。相对 1387 的运行文件差异只涉及登录页语言选择、语言偏好保存及电量辅助功能翻译，共用 1387 的生产配置和签名团队。上一轮该源码已通过 2757 项 Flutter 全量测试及 iOS Debug、Profile 编译。 [1388 真机与修复记录](SAY-RING-LOGIN-LANGUAGE-20261226.md#15-pro-max-真机复测)
- 14:53–14:56 用 Xcode 27.3 归档 Release `1.0.22 (1389)`，最低 iOS 15.0。首个执行命令在启动前被安全检查拦下，改为完整备份并恢复两份既有 Flutter 生成配置后执行。开发签名导出通过，IPA 为 22,421,656 字节，SHA-256 `902d8b33e3cd673c2d8c050dd7e600627d3d22f0b3820aaab7508bcb3cf8ace1`。安装包的 Runner、Dart AOT UUID 与 Release 归档一致。
- 14:56 用 `xcrun devicectl device install app` 在 iPhone 15 Pro Max 覆盖安装原 1388。手机应用信息读回 1.0.22（1389），系统为 iOS 27.2.1。
- 14:57 首轮 XCUITest 在通知干扰后无法读取主窗口。重新把 Say Ring 放到前台并直接读取辅助功能树，14:59 核对 U19S 为 `Connected`，电量旁白的英文状态为 `Charging status unknown`。该用例通过。
- 14:59–15:00 用 App 的账号设置退出当前真机会话。登录页由 English 切到简体中文，结束进程、冷启动后读回简体中文。再切回 English，结束进程、冷启动后读回 English。两种语言的登录和协议入口均与所选语言一致。最后停在英文登录页。
- 15:01 移除本轮独立 XCUITest 辅助程序，重新读回并启动真机上的 Say Ring 1389。实测、IPA 和签名证据存于本机 `build/ios-appstore-1389-20261226/`。

## 上架流程

真机验证完成后才开始正式上传。生产导出选项使用 `app-store-connect`、`destination=upload`，保留 1389，按可用于 App Store 审核的构建上传。此版沿用手动发布流程。

正式分发 IPA 验证了 Apple Distribution 签名、版本 `1.0.22 (1389)`、两项二进制 UUID 与真机测试归档一致。文件为 29,123,448 字节，SHA-256 为 `da2147826fd80727a07580ef04dbfda55d162ce91b5f60618b17e21966ce185e`。中英文更新文字与审核备注保存在同一构建目录。

15:05:12，Xcode 返回 `Upload succeeded`、`Uploaded Runner` 和 `EXPORT SUCCEEDED`，并显示上传包已开始在 Apple 处理。16 个框架缺少 dSYM，可能影响这些框架的崩溃符号解析。

审核后台的 Chrome 会话登录在 `Hong Kong Saydian Technology Limited`，团队菜单仅显示该组织。打开 Apple ID 6816549943 的分发页返回访问错误。随后按用户指定切换到内置浏览器，核对 `Mpcms Beijing` 团队和 Say Ring 的应用记录，继续送审。

```zsh
release_dir="$PWD/build/ios-appstore-1389-20261226"
python3 "$release_dir/verify-qa-ipa.py"
xcodebuild -exportArchive -archivePath "$release_dir/SayRing-1.0.22-1389.xcarchive" \
  -exportOptionsPlist "$release_dir/Export-AppStore-upload.plist" \
  -exportPath "$release_dir/appstore-upload" -allowProvisioningUpdates
```

## 18:06 苹果上架审核回执

- 在 1.0.21 已可分发的应用记录内创建 iOS 1.0.22 草稿。沿用简体中文商店本地化，保存登录语言和英文电量旁白的更新文字，并在保留的审核资料中补充这两项的复测路径。
- 选中已处理完成的正式构建 1389。核对与 1387 的运行源码差异仅涉及三份语言相关文件，应用仍在 174 个地区供应，法国为唯一未供应地区。按原配置提交标准加密和法国分发选「否」，缺少出口合规证明的提示消失。保存后读回版本、构建及「手动发布此版本」。
- App Store Connect 于 2026-12-26 18:06（北京时间）显示「已提交 1 个项目」。审核详情的唯一项目为 iOS App 1.0.22（1389），状态为「等待审核」。审核通过并显示「等待开发者发布」后再手动发布。[苹果审核回执](https://appstoreconnect.apple.com/apps/6816549943/distribution/reviewsubmissions/details/232c800b-a052-4bc9-a386-341c05f04b4c)

## 12 月 27 日公开上线核验

- App Store Connect 审核详情显示构建 1389「已批准」。分发页读回 iOS 1.0.22「可分发」，版本发布选项为「手动发布此版本」。[分发页](https://appstoreconnect.apple.com/apps/6816549943/distribution/ios/version/deliverable)
- 09:38（北京时间），两区公开商店仍返回 1.0.21。12:36 通过 Apple 公开查询按 `id=6816549943` 分别核对中国区和美国区，两区均返回包名 `cn.saydian.ring`、版本 1.0.22 和发布时间 `2026-12-27T01:34:42Z`（北京时间 09:34:42）。中国区公开页面也显示 1.0.22 及本次更新说明。核验完成后结束定时跟进。[中国区 App Store](https://apps.apple.com/cn/app/say-ring/id6816549943) · [美国区 App Store](https://apps.apple.com/us/app/say-ring/id6816549943)
