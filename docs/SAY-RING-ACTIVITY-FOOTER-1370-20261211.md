# Say Ring 运动与步数趋势页底部提示

2026 年 12 月 11 日，北京时间。基线 `bd67ee4`。

用户要求移除运动和步数界面底部的医疗提示。运动页与首页通过共用趋势页打开步数和距离。`health_trend_page.dart` 让步数、距离和运动热量趋势直接结束于现有活动内容或空态。鸿蒙 `WearableMetricContent` 按 `activity` 入口同步移除对应卡片。改动范围为页脚渲染。

## 验证

- 新增页面回归从运动页进入已有步数的趋势，覆盖中英文、332 dp、两倍字号、活动空态和心率页提示。未改源码时三项活动用例复现底部卡片；修改后四项均通过。运动、步数、运动记录和睡眠相关定向 Flutter 共 79 项通过。`dart format` 与 `flutter analyze --no-pub` 通过。
- `node --test harmony-native/tests/*.test.mjs` 共 549 项通过，包含鸿蒙活动趋势页脚的源码校验。
- `flutter test --no-pub --reporter expanded --concurrency=3` 在 Asia/Shanghai 与 UTC 各 2,620 项通过。
- Android 1.0.18（1370）的 Debug 和 QA Release APK 均通过构建、包名版本检查、签名与 16 KB 对齐检查。
- iOS 1.0.18（1370）的 Debug 和开发签名 Profile 构建通过，已核对 `cn.saydian.ring` 与签名。当前 iPhone XR、15 Pro Max 和 Android 手机均未连接，真机装机复核待补。鸿蒙本轮完成源码回归。

## 12 月 12 日 TestFlight 内测

苹果商店已发布 1.0.18。本轮从已通过自动回归的提交 `511253b7f8bee665f9ce46d9ee3058b8de83ff2f` 归档为 1.0.19（1370），沿用正式包 `cn.saydian.ring`、发行团队 `W7SXQ4A226` 和最低 iOS 15.0。

北京时间 10:46，`xcodebuild -exportArchive -allowProvisioningUpdates` 返回上传成功，导出选项为 `app-store-connect` 和 `testFlightInternalTestingOnly=true`。实际上传 IPA 为 40,690,218 字节，SHA-256 为 `ba1adcf8f2b85fe27f9e72d00811ed57c5fd04334903ed3f3d30cbc7b183e17f`。发行签名通过严格校验，Runner 和 Flutter AOT 的 UUID 均与归档一致。苹果报告 15 个第三方框架缺少 dSYM，可能影响这些框架的崩溃栈解析。

App Store Connect 处理后要求补填出口合规。核对与商店版相同的加密依赖和当前法国商店供应，按既有标准加密声明保存，构建进入「准备测试」。简体中文和英语（美国）的测试说明均保存通过。

北京时间 10:54，原「Say Ring 真机验证」内部组显示 1.0.19（1370）「正在测试」，组内有 4 位测试员。构建有效期显示剩余 90 天。真机通过 TestFlight 安装待复核。上传回执、IPA 校验和组内读回留在本机 `build/ios-testflight-1370-20261212`。[苹果构建页](https://appstoreconnect.apple.com/teams/69a6de89-863e-47e3-e053-5b8c7c11a4d1/apps/6816549943/testflight/ios/d134e9d8-e8de-40e8-b044-01304ff80b63) · [原内测组](https://appstoreconnect.apple.com/teams/69a6de89-863e-47e3-e053-5b8c7c11a4d1/apps/6816549943/testflight/groups/d46bbf49-2fc9-44f6-a313-b018f88b37dc/builds)
