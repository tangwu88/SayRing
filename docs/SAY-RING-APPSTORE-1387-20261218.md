# Say Ring 1.0.21（1387）App Store 送审

2026-12-18，北京时间。目标为 Mpcms Beijing 团队的 Say Ring，Apple ID 6816549943，包名 `cn.saydian.ring`。

- 20:29 核对同名开发分支和远端一致。1386 对应的运行源码是 `ec164420d5ae2da6ec1054e26ccce8b34eb0b152`。本次归档从 `d5c92eedb147ce26614a6af5c9082b58ec4ec0dc` 构建，两次提交间的文件差异只有 TestFlight 记录和记录索引。沿用 1386 的双时区自动化及 iPhone 上的 W8 验收。 [1386 验证记录](SAY-RING-WATCH-HOME-1386-20261218.md)
- 20:31–20:32 构建 Release 归档 1.0.21（1387）。1386 已在 TestFlight 标记为内部专用，并在 App Store 构建选择窗口中禁用。1387 使用 `lib/main.dart`、arm64、最低 iOS 15.0，以及与 1386 相同的生产配置、签名团队和原生框架。现有 1386 仍由其内测组分发。 [1386 内测记录](SAY-RING-TESTFLIGHT-1386-20261218.md)
- 20:32–20:33 在 1.0.20 已可分发的应用下建立 1.0.21 草稿。保存简体中文更新内容和英文审核路径，使用草稿已有的登录与联系人资料。重新加载草稿核对「手动发布此版本」。检查销售范围为 174 个可供应地区，法国为唯一未供应地区。
- 20:33–20:40 使用正式分发配置导出并上传，关闭构建号自动改写。Apple Distribution 签名校验通过，IPA 的 Runner 与 Dart AOT UUID 均与归档一致。IPA 大小 29,123,781 字节，长度和 MD5 与上传日志一致，SHA-256 为 `d324075d6b3b97f6e19ab465cdd6cafa1a2697f4bf7ca02ced5f7fccb9f3aac9`。Xcode 返回 `Uploaded Runner` 和 `EXPORT SUCCEEDED`。16 个框架缺少 dSYM，清单与 1386 一致，可能影响崩溃日志的符号解析。
- 20:40–20:47 等苹果处理完成。1387 沿用标准加密类型和法国分发选「否」，保存后缺少出口合规证明的提示消失。为版本 1.0.21 选定 1387，保存后复查版本、构建和手动发布设置。 [构建详情](https://appstoreconnect.apple.com/teams/69a6de89-863e-47e3-e053-5b8c7c11a4d1/apps/6816549943/testflight/ios/66466c33-d5b8-4382-b5ff-41ff52f0ffc2)
- 20:47 审核草稿仅含 iOS App 1.0.21。点击「提交以供审核」后，界面回执显示「已提交 1 个项目」。审核详情回读 `1.0.21 (1387)`、已提交项目 (1) 和「等待审核」。 [App Review 回执](https://appstoreconnect.apple.com/apps/6816549943/distribution/reviewsubmissions/details/2ce72d3f-a725-4b14-a0ce-e18f4411e5b1)

构建、签名与提交回执位于本机 `build/ios-appstore-1387-20261218/`。设备验收证据来自同源码的 1386。审核通过后，这个版本将等待手动发布。

```zsh
release_dir="$PWD/build/ios-appstore-1387-20261218"
python3 "$release_dir/build-ios.py"
xcodebuild -exportArchive -archivePath "$release_dir/SayRing-1.0.21-1387.xcarchive" \
  -exportOptionsPlist "$release_dir/Export-AppStore-upload.plist" \
  -exportPath "$release_dir/upload" -allowProvisioningUpdates
```
