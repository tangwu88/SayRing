# 我的订单卡片增加商城入口

2026-12-13，上海时间。20:00 在干净工作树上执行 `git fetch --prune` 和 `git pull --ff-only`。未引入新提交，起点为 `d4507ab6be4167630aa51ffb3a7e9f010393be27`。本机验证和 TestFlight 内测使用 1.0.19（1379）。

## 页面和入口

- 按用户截图调整 `lib/ui/pages/profile.dart` 的「我的订单」卡片。右上角保留「全部」，在它右边增加购物袋和「商城」，图标与文字共享一个按钮。简繁中文均显示「商城」，其他语言沿用当前商店译名。
- 去掉原卡片的「售后」一列。待支付、待发货、待收货等宽排列，继续传递 0、1、2，全部订单传递空筛选。字号较大且列宽不足时改为三行。订单列表内仍能筛选售后，订单详情仍可处理售后。
- `lib/ui/pages/commerce.dart` 统一了三个入口到 `shop-home` 的路由。`dashboard.dart` 和 `devices.dart` 复用同一入口，设备搜索仍先停止扫描。保留原有商城开关、购买权限、登录态和商城内的订单导航，未改接口或支付逻辑。
- 在 `test/module_visibility_test.dart` 验证点击「商城」文字、返回和远端关闭。在 `test/qa_user_flows_test.dart` 验证点图标、商城回到订单、三列间距、各状态跳转和订单页内的售后。使用本地模拟响应，无真实订单或交易。

## 验证

原始日志和预览均位于本机 `build/my-orders-1379-20261213/`。

| 时间 | 检查与结果 |
| --- | --- |
| 20:02 | `xcrun devicectl list devices` 显示 XR 和 15 Pro Max 均离线，`adb devices` 无在线安卓手机。未执行真机安装。 |
| 20:03–20:04 | 初次执行新增的两个测试，旧版缺少商城入口且仍显示售后，两项均按预期失败。添加图标并调整列宽后两项通过，首轮相关测试 431 项通过。见 `red-1.log`、`green-1.log`、`target-1.log`。 |
| 20:04–20:06 | 首次离线截图测试末尾未及时还原调试平台，Flutter 检查失败，测试字体也有方框。改在回调结束前还原平台并加载本机字体后通过，窄屏两倍字号下发现英文标签断词。保留 `preview-1.log` 和 `preview-2.log`。 |
| 20:07–20:09 | 用户追加图标后显示「商城」文字。先改测试，原纯图标版通过 1 项、失败 1 项。改用图文按钮后 2 项均通过。进一步调整大字号排列。三次 `dart format` 均完成，仅涉及上述源码与测试。见 `red-2.log`、`green-2.log` 和 `format-*.log`。 |
| 20:08–20:09 | 第三轮截图布局通过，大字列表仍使用测试占位字体。补全截图工具的列表字体后第四轮通过，检查 iOS 与 Android 的中英文 8 组渲染，宽度 320、360、390、430，常规及 2 倍字号。图标在文字左侧，点击区不小于 48×48。预览在 `screens-4/`。 |
| 20:09 | `flutter analyze --no-pub` 未发现问题。最终版个人页、模块可见性、设备页、商城与订单定向测试 431 项通过。 |
| 20:09–20:12 | 上海时区、UTC 各跑一次完整 Flutter 测试，每轮 2,742 项全部通过。见 `full-Shanghai-2.log`、`full-UTC-2.log`。 |
| 20:09–20:11 | Android Debug 和 QA Release 构建成功，`apksigner verify`、`zipalign -c -P 16 4`、包名和版本核验通过。现有插件有 Kotlin 迁移和弃用接口警告。 |
| 20:11–20:12 | 串行完成 iOS Debug 未签名和 Profile 开发签名构建，最低版本 iOS 15.0。Profile 严格签名和支付宝回跳配置通过，复查双端包名为 `cn.saydian.ring`，版本均为 1.0.19（1379）。构建与摘要见 `build-1.log` 和 `verify-1.log`。测试与提交前的 6 个源码和测试文件 SHA-256 一致。 |

## 复测命令

```sh
dart format lib/ui/pages/{profile,commerce,dashboard,devices}.dart test/{module_visibility,qa_user_flows}_test.dart
TZ=Asia/Shanghai flutter test --no-pub --reporter expanded test/module_visibility_test.dart test/qa_user_flows_test.dart --plain-name "profile orders"
flutter analyze --no-pub
TZ=Asia/Shanghai flutter test --no-pub --reporter expanded --concurrency=3 test/module_visibility_test.dart test/qa_user_flows_test.dart test/ui_shell_test.dart test/qring_device_profile_visual_test.dart test/*shop*test.dart test/*commerce*test.dart
TZ=Asia/Shanghai flutter test --no-pub --reporter expanded --concurrency=3
TZ=UTC flutter test --no-pub --reporter expanded --concurrency=3
o=build/my-orders-1379-20261213
flutter test --no-pub --reporter expanded --dart-define=CARD_OUTPUT="$PWD/$o/screens-4" "$o/profile_capture_test.dart"
zsh "$o/build-all.sh"
zsh "$o/check-artifacts.sh"
```

## TestFlight 内测

- 20:49–20:50，更新 Git 后核对本机测试记录涉及的 6 个文件摘要和源码提交 `97292b5b634daf0e44a56e0cc0500dedb260a661`。使用正式配置和 `lib/main.dart` 串行归档，应用标识 `cn.saydian.ring`，版本 1.0.19（1379），最低 iOS 15.0。严格签名校验通过。
- 20:51–20:54，执行 `xcodebuild -exportArchive`，分发范围仅 TestFlight 内测，构建号为 1379。实际上传的 IPA 共 41,449,193 字节，SHA-256 为 `efe0ddc453e62795ca7f3acfbec914b1b9101d69ff3b5c3433a0b30f64031217`。检查分发签名、生产推送环境、禁用调试和归档 UUID 通过。
- 20:54:23，Xcode 确认上传成功。Chrome 中核对 Mpcms Beijing 团队的 Say Ring（6816549943）显示 1379 正在处理。15 个厂商框架缺少 dSYM，影响对应崩溃日志的符号解析，与 1378 相同。上传记录和中英文测试说明保存在本机 `build/ios-testflight-1379-20261213/`。
- 21:01，处理完成后按现有 SQLCipher 依赖和销售范围，填写标准加密与法国未分发。网页定位「下一步」首次超时，重新读页面后通过页面按钮继续，保存后状态为「准备测试」。
- 21:02，简体中文与英语（美国）的测试说明均已保存并刷新读回。[1379 构建](https://appstoreconnect.apple.com/teams/69a6de89-863e-47e3-e053-5b8c7c11a4d1/apps/6816549943/testflight/ios/e67430ef-affb-478e-acde-df30578a9118) 分配给 [Say Ring 真机验证](https://appstoreconnect.apple.com/teams/69a6de89-863e-47e3-e053-5b8c7c11a4d1/apps/6816549943/testflight/groups/d46bbf49-2fc9-44f6-a313-b018f88b37dc/builds)，详情显示 1 个内部组、4 名测试员。刷新组页面后共 41 个构建，1379 正在测试，90 天后过期。分组证据见 `group-proof.json`，真机安装待测。

## Git 交付

20:10，`GIT_TERMINAL_PROMPT=0 git -c http.version=HTTP/1.1 push --dry-run origin "HEAD:refs/heads/$(git branch --show-current)"` 因缺少 GitHub HTTPS 认证退出 128，见 `push-check.log`。保留本地提交，远端跟踪点为 `eff777c5da6969070970af82dbd9d83bb4fb3b42`。
