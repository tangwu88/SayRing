# QRing 戒指的 HRV 与压力 · 2026-12-14

## 完成内容

本轮处理 Android 和 iOS 健康首页、全部健康数据、卡片编辑及两项趋势的入口。用户确认暂无戒指，先做自动验证，后续指定 iPhone 15 Pro Max。真机复测见文末。基线 `c67bf3f4101829697935ba601ec14bd654f38fd1`，工作分支 `codex/say-ring-w8-w9-20261205`。修改前执行了 `git status --short --branch`、`git remote -v`、`git fetch --prune origin`、`git pull --ff-only`。原分支比远端 `eff777c` 多 14 个提交。已核对交接、上轮安卓 1379 记录、回归清单及缺陷复盘。

| 代码位置 | 发现与处理 |
| --- | --- |
| Android 的 QRingBridge、QRingMonitoringSetting、QRingTrendReadback | 原来依赖校时回包的单项标记。标记缺失时，每次连接在首日基础项目后分别读一次未确认的开关。只接受同一连接、设备和账号下类型正确、状态成功的读回。关闭也表明开关存在。超时、写入应答、其他指标和迟到回调不能确认。用户主动重新读取设置时可再查。 |
| Android 的 QRingRecordMapper | 压力的 offset 是日期索引，旧实现会把三天前的数据多移三分钟。用请求日和真实采样间隔还原时间。HRV 使用 SDK 已展开的五分钟格，起始偏移只加一次。缺项保留空格，不将越过当天的补位写到次日。错日有效数据或无效间隔不能标为完整。保留原记录。 |
| iOS 的 QRingWearableBridge.m | 保留厂商功能表和读权限校验。缺项时在原活动、睡眠优先流程之后独立读取监测开关。前一项失败不再终止后续读取。失效连接、切换账号或设备、超时和重复回调不能补开能力。 |
| lib/services/app_controller.dart | QRing 历史同步签名升级。开启增量同步的设备在七天完整读取中途确认新项目时，将本次已完整读取的项目纳入签名。后续符合条件时只读两天。失败或未读全的历史不能成为完整检查点。 |
| lib/ui/pages/health.dart | 保留原布局和用户的卡片排序、隐藏选择。窄屏大字号下将数值与单位放在名称下，允许完整展示最近测量时间。 |

未使用型号、旧账号记录或另一枚戒指推断能力。开关读回不会触发手动测量、修改开关或重置设备。手动测量仍取决于单独的原厂能力和产品策略。

## 页面检查

- 使用模拟 QRing 设备和记录运行真实 Flutter 页面。Android、iOS 两种策略分别从首页和「全部数据」打开 HRV 与压力趋势，含无数据、仅单项、两项都有、编辑、无手动能力、权限失效和切换设备的场景。
- 中英文、常规和两倍字号共生成 16 张本地预览。Android 为 360 和 320 逻辑像素，iOS 为 430 和 390 逻辑像素。预览不代表实机回包。
- 本机日志和预览根目录为 `build/qring-hrv-stress-1381-20261214`，下文记作 `$out`。测试素材、编译包及设备日志不入库。

## 功能检查与修正过程

| 检查 | 结果 |
| --- | --- |
| Android 定向 `zsh "$out/unit.sh" --tests '*QRing*'` | 首轮 57 项有 2 项失败，复现 HRV 关闭状态无法识别和压力时间偏移。补齐测试的 assertNull 导入，再把超出协议字节范围的模拟起点换成 30 分钟偏移和真实格数，后两轮定向通过。 |
| Android 全量 `zsh "$out/unit.sh"` | 首轮 150 项有 1 项失败，压力测试包没有按协议结束。改成头包加两段数据，复核普通包和大数据包。最后两轮通过，最终 XML 共 150 项，无失败、错误或跳过。脚本在 android 目录用 JDK 17 和 SAIDIAN_ALLOW_QA_RELEASE=true 执行 `./gradlew :app:testDebugUnitTest`。 |
| `node --test tool/qring_history.test.mjs` | 3 项通过。在 macOS 上用模拟 SDK 回调编译执行实际 Objective-C 方法，历史读完判断 62 个断言，新增开关读取 32 个断言，含超时、单项失败、旧回调和无授权。 |
| `node --test --test-concurrency=1 tool/qring*.test.mjs tool/test_qring_*.mjs tool/test_ios_activity_sleep_policy.mjs` | 63 项全部通过，无跳过，含连接、能力、初始化边界和历史回归。 |
| Flutter 定向 | 测试记录的 origin 初稿类型错误，修为 MeasurementOrigin.watchHistory，首轮修正后 37 项通过。补充同步中途发现两项的用例，复现第二次未走两天增量，修正后 40 项通过。首页及全部数据点击回归 16 项通过。 |
| Flutter 展示 | 预览脚本首次缺少 feature_models.dart，第二版测试字体缺失，补齐字体后发现英文大字号截断时间。以 full reading time 用例复现 didExceedMaxLines 为 true，修正布局后定向合计 247 项通过，重新渲染 16 张。 |
| 格式与全量 | 首轮静态检查通过，新增测试后检查发现一处 if 缺大括号，修正后再次通过。早期上海时区回归 2743 项通过。最终上海及 UTC 两轮各 2746 项全部通过，Dart 格式验证 4 个文件无变化，git diff --check 通过。 |

相关回归文件为 `QRingMonitoringSettingTest.kt`、`QRingRecordMapperTest.kt`、`QRingTrendReadbackTest.kt`、`test/home_health_cards_test.dart`、`test/app_controller_account_wearable_test.dart`、`tool/qring_history.test.mjs` 及其两个 Objective-C 测试夹具。

```sh
out=build/qring-hrv-stress-1381-20261214
dart format --output=none --set-exit-if-changed lib/services/app_controller.dart lib/ui/pages/health.dart test/home_health_cards_test.dart test/app_controller_account_wearable_test.dart
flutter analyze --no-pub
flutter test --no-pub --reporter expanded test/home_health_cards_test.dart --plain-name 'full reading time'
flutter test --no-pub --reporter expanded test/home_health_cards_test.dart test/ui_shell_test.dart test/device_history_sync_test.dart test/app_controller_account_wearable_test.dart
flutter test --no-pub --reporter expanded --dart-define=CARD_OUTPUT="$PWD/$out/screens" "$out/qr_capture_test.dart"
TZ=Asia/Shanghai flutter test --no-pub --reporter expanded --concurrency=3
TZ=UTC flutter test --no-pub --reporter expanded --concurrency=3
```

## 接口检查

- 用 javap 核对随包 `android/app/libs/qring_sdk_1.0.0.86.aar` 的 BleOperateManager、指令回调、LargeDataHandler、HRVRsp 和 PressureRsp。握手缺标记时高层 getHrv 和 getPressure 可直接返回空对象。仅在独立开关已读回且握手缺标记时改走 SDK 队列，压力按设备读回选普通包或大数据，检查响应结束标记。已声明支持的走原接口。未针对某一型号硬编码。
- 只读核对中国站 `GET /global/api/saydian-app/v2/support/app-display?product=say-ring&platform=ios`，当时 HRV 与压力只读项均已开启，有效期 300 秒。没有改后台或新增上传字段。原 HRV 同步规则不变，压力仍留在本机。

## 构建验证

本地 QA 版本 1.0.19（1381），包名 `cn.saydian.ring`。19:50、19:59 和 20:12 三轮 `zsh "$out/build-all.sh"` 均串行通过。最后一轮包含大字号修正，20:15 完成。使用原有构建配置，未改变发行版本设置。

- Android 的 `flutter build apk` 分别用 `--debug`、`--release`，共用 `--no-pub --target-platform android-arm64,android-arm --build-name=1.0.19 --build-number=1381 --dart-define=SAYDIAN_API_BASE_URL=https://app.saydian.cn --dart-define=JPUSH_APP_KEY=`。启用 SAIDIAN_ALLOW_QA_RELEASE=true。两个 APK 均通过 `apksigner verify`、`zipalign -c -P 16 4`、`aapt dump badging`。仅为测试签名，未用于覆盖发行签名的安装。
- iOS 依次以 `flutter build ios --debug` 和 `--profile` 配合 `--no-codesign --no-pub --config-only --target=lib/main.dart` 及相同版本、站点参数生成配置。用 `xcodebuild -workspace ios/Runner.xcworkspace -scheme Runner -sdk iphoneos -destination generic/platform=iOS` 分别构建 Debug（无签名）和 Profile（Apple Development）。最低 iOS 15.0。核对版本与包名、开发签名、描述文件及支付宝回跳配置，`codesign --verify --deep --strict` 通过。
- `shasum -a 256 "$out"/SayRing-*.apk` 最终结果如下。

| APK | SHA-256 |
| --- | --- |
| Debug | `baa1c7665f084931451288df432fda5710f5e25a9b8cf9d897ca421d86ce5db1` |
| QA Release | `e014c96d7b93f31367e75200e225555b06761cf308407a7affb2032271018dcb` |

## 首轮自动验证结束时的状态

- 通过 ADB 核对华为 PPA-LX3 已安装 1379，R21 原绑定处于等待靠近。通过 devicectl 核对 iPhone 15 Pro Max 的 1379。没有换绑、清除数据、安装 1381、上传 TestFlight 或发布。用户要求本轮只做自动验证，尚无本次真实戒指的开关及测量回包。
- 后续在原绑定的 R21 上观察首次同步，逐项核对 HRV、压力的数值和时间。确认重新连接、再次同步没有重复记录，换设备不沿用能力。只读核对监测开关，保持原有设置。
- 远端只读查询成功，`GIT_TERMINAL_PROMPT=0 git -c http.version=HTTP/1.1 push --dry-run origin "HEAD:refs/heads/$(git branch --show-current)"` 缺 GitHub 写入凭据。远端同步以推送后实际比对为准。

## 21:10–21:17 iPhone 15 Pro Max 追加复测

本轮按用户要求在 15 Pro Max 实测。代码基线 `8c18803`，安装的程序与前文通过检查的 Profile 包一致，未再修改 App 或 SDK。仅在本机忽略目录 `$out/pm15` 内准备独立的 XCTest 驱动。复核了 Git 状态、远端及本轮记录，`git fetch --prune origin` 和 `git pull --ff-only` 成功。

### 安装与页面

- `xcrun devicectl list devices` 确认 15 Pro Max 可用。原 Say Ring 为 1.0.19（1379）。检查开发签名、描述文件设备覆盖、有效期与应用标识后原位安装，未卸载、换号、换绑或操作监测开关。通过 devicectl 确认 1.0.19（1381）已启动，测试结束后再次读回 1381。
- 设备页在导航开始与返回时均显示 SD-Watch-W9S 已连接。首页与全部健康数据均找到 HRV，从两个入口分别打开 HRV 分析页，核对日、周、月入口和返回。当天视图为「该时间段暂无数据」。首页显示已有历史记录，详情默认以当天为日期。未切换过去日期，未将这条旧记录归于当前设备。
- 两处均未见压力卡片。检查 `ios/Runner/AppDelegate.swift` 的 W9 通道，HRV 由 hrvType 判定，该通道的指标清单未上报 stress。保留当前手表和原能力边界，不能据此判断 QRing 实物能否回传压力。

### 复现过程与证据

| 轮次 | 结果 |
| --- | --- |
| pm01 | 初次进入设备页后未识别到底部健康标签。尝试对测试录屏提取限定界面词，首轮无结果，重试时 Vision 报错 9，未据此判断 App 故障。保留失败日志和摘要，清除可能包含切出 App 后画面的临时录屏与副本。后续改用前台判断和限定的页面截图。 |
| pm02 | 识别到 HRV，首次点击后的截图仍在首页。等待滚动结束，在点击前重新定位，进入详情后再校验标题。 |
| pm03 | 确认 W9S 已连接。页面测试中途应用退到后台，测试立即停止。用户随后将 App 保持在前台。 |
| pm04 | 使用相同的 1381 重跑 `XRPairing/testQR1381`，真机页面 1 项通过，0 跳过，耗时 55.647 秒。 |
| pm05 | 从 `QRingWearableBridge.m` 抽取实际方法，按 `tool/qring_history.test.mjs` 的方法清单与两个模拟夹具组装独立 XCTest，在同一 iPhone 执行。历史状态及调度 62 个断言，开关读取与能力识别 32 个断言。2 项通过，0 跳过。未向 App 注入模拟数据，未与实体戒指通信。 |

设备标识与签名文件仅在本机使用。关键命令如下，`$pm` 为本次 15 Pro Max，`$u` 为既有 UI 测试工程模板目录。

```sh
qa="$PWD/$out/pm15"
ut="$qa/ui"
app="$PWD/$out/SayRing-1.0.19-1381-Profile.app"
xcrun devicectl device info lockState --device "$pm" --timeout 8
xcrun devicectl device info apps -d "$pm" --bundle-id cn.saydian.ring --timeout 15
codesign --verify --deep --strict "$app"
xcrun devicectl device install app --device "$pm" "$app" --timeout 120
xcrun devicectl device process launch --device "$pm" cn.saydian.ring --timeout 15
xcrun devicectl device info apps -d "$pm" --bundle-id cn.saydian.ring --timeout 15
# pm01、pm02、pm03 各在调整测试驱动后用 build.sh 构建，pm04 复用 pm03。
python3 "$ut/run.py" "$qa" pm04 testQR1381 "$pm"
python3 "$qa/add-fixtures.py" "$ut" "$u"
zsh "$ut/build.sh" pm05
python3 "$ut/fixture.py" "$qa" pm05 sim "$pm"
for id in pm04 pm05; do
  xcrun xcresulttool get test-results summary --path "$ut/WatchDiscovery-$id.xcresult"
done
```

使用 `xcodebuild build-for-testing` 和 `test-without-building`，限定测试目标和单台设备。没有在本轮上传 TestFlight、提交审核或更换服务器配置。实物 QRing 的能力确认、蓝牙回包、时间和保存结果仍需后续佩戴联测。
