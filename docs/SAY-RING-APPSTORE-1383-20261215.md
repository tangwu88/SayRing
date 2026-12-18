# Say Ring 1.0.20（1383）App Store 送审

2026-12-15，北京时间。用户要求将包含 QRing 压力历史修复的最新版提交苹果审核，沿用审核通过后手动发布。目标应用为 Mpcms Beijing 团队的 Say Ring，Apple ID 6816549943，包名 `cn.saydian.ring`，签名团队 `W7SXQ4A226`。

## 代码与验收范围

- 17:41 核查分支 `codex/say-ring-w8-w9-20261205`。工作树干净，执行 `git -c http.version=HTTP/1.1 fetch --prune origin` 和 `git -c http.version=HTTP/1.1 pull --ff-only`，本地领先 18 个提交。归档源代码为 `a29b0b787a0339b092af3106078266f7f8b3069e`。本轮没有修改运行源码。
- 对照 1380 的 iOS 运行代码，改动为 QRing 原生桥、历史同步校验和首页健康卡片布局。原生桥文件哈希与 1382 Profile 真机验证时一致。已复核 2,746 项 Flutter 测试、64 项原生及通道测试和静态分析的通过日志，详见 [1382 真机与构建记录](SAY-RING-QRING-R8-1381-20261215.md) 与 [1381 通道与大字号测试](SAY-RING-QRING-HRV-STRESS-1381-20261214.md)。
- 在 iPhone 15 Pro Max 上实测的是 1382 开发签名包。历史补读、重复同步、重启后数据及两处入口已通过。该枚 R8 手动 HRV 仍返回未正确佩戴，离盒充电标记也待复核。未把这两项列为已修复。没有在手机上安装 1383 商店包。
- 17:42–17:43 Chrome 所登录的香港团队无目标应用，未改动该团队。使用已登录北京团队的内置浏览器核对已可分发的 1.0.19（1380）和最新上传记录，新建 1.0.20。使用独立构建号 1383 区分本机调试包。

## 正式归档及元数据

构建和证据目录为 `build/ios-appstore-1383-20261215/`，下称 `$release`。延续 1380 的生产构建和分发选项，关闭内部测试专用和构建号自动改写。生产配置、签名、审核账号及设备截图不入库。

- 17:43:50–17:45:07 执行 `python3 "$release/build-ios.py"`，使用 `lib/main.dart`、Release、arm64、最低 iOS 15.0，完成构建和归档签名校验。与 1380 对比，支付回跳、设备权限等 21 个配置项一致，未新增权限说明或改变框架清单。
- 17:45:07 执行 `zsh "$release/upload.zsh" "$release"`，内部使用 `xcodebuild -exportArchive -archivePath "$release/SayRing-1.0.20-1383.xcarchive" -exportOptionsPlist "$release/Export-AppStore-upload.plist" -exportPath "$release/upload" -allowProvisioningUpdates`。通过 `capture-upload.py` 和 `check-distribution.py` 核对同一次上传的 IPA，41,460,186 字节，SHA-256 为 `51b8f7d4edb98c88a1406992d4a34e2e4563cd9d152c626b3c0dd9914a22b15a`。分发签名、无调试权限、生产推送环境、支付回跳和二进制 UUID 校验通过，确认包含压力补读，未包含临时查包代码。
- 17:45–17:46 保存简体中文更新说明和英文审核路径，重新载入 1.0.20 确认两栏一致、保留原有联系信息与登录资料、保留评分、手动发布。只读核查 174 个可供应地区，法国仍未供应。相较 1380 未更换加密依赖，保留现有 SQLCipher 等标准算法。
- 17:47 只读访问 `GET https://app.saydian.cn/global/api/saydian-app/v2/support/app-display?product=say-ring&platform=ios`，返回匹配的产品及平台，HRV 与压力的只读开关均为 true。未修改后台配置。
- 17:49:18 Xcode 上传返回 0，`verify-upload.py` 确认 `Uploaded Runner` 及 `EXPORT SUCCEEDED`，内部测试专用为 false。15 个供应商框架未提供 dSYM，清单与 1380 相同，可能影响相应框架的崩溃符号化，无其他上传警告。苹果后台同一应用上传记录出现 1.0.20（1383），状态为「正在处理」。

## App Review 回执

- 17:54 左右，在构建版本上传列表核实 1.0.20（1383）状态为「完成」。正式版本的选择面板显示缺少出口合规证明。依照沿用的加密方式和已核实的地区范围，选标准加密算法、法国分发否。未更改地区或签署新协议。合规提示消失后保存 [构建 1383](https://appstoreconnect.apple.com/apps/6816549943/testflight/ios/c845ed7f-6da5-4102-b75e-adeda6dc8389/metadata)。
- 17:56 核对 1.0.20 已选中 1383、手动发布、保留现有评分，点击「添加以供审核」。提交草稿只含这一项 iOS 版本。
- 17:57 确认「提交以供审核」后，Apple 返回「已提交 1 个项目」。打开 [App Review 提交详情](https://appstoreconnect.apple.com/apps/6816549943/distribution/reviewsubmissions/details/9da29707-d944-4941-9572-d22ce94bd728)，回读 iOS App 1.0.20、1.0.20（1383）、已提交项目 (1)、等待审核，提交日期为 2026 年 12 月 15 日下午 5:57。已在本地 submission-proof.json 记下回执摘要，与上传证据逐项比对。
- 当前为等待审核。未发布，未更换公开下载清单，未更改 TestFlight 内测组。审核通过后仍需手动发布。
