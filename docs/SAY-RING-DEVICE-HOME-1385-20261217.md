# Say Ring 1.0.21（1385）· 手表睡眠与商城入口

2026-12-17，中国标准时间。基线 `541bac9256ad55a5f458d057d8a3f607d8dcb084`，分支 `codex/say-ring-experience-20261217`。开工时已核对分支、远端和工作区，基线与对应远端一致。仅本地 QA，未动主分支、平台后台、H5、App Store 和 TestFlight。

## 行为变更

- `lib/services/app_controller.dart` 移除 W8、W9 首页排除规则。已连接手表在能力就绪且该版本允许展示睡眠时，按其睡眠能力显示概览。识别名称、仅有型号的设备及 U19 仅用于区分手表，不据此授予能力。戒指原历史入口保留。首页与全部数据的睡眠摘要按选中设备过滤，切换不会清除历史。未改蓝牙、同步、测量权限和睡眠计算。
- `lib/ui/pages/dashboard.dart` 将赛电商城从更多移到健康首页常用操作，与运动和远程关爱并列。图标与文字一起突出。睡眠卡以日期搭配时长，保留读屏的“最近一次”提示。没有记录不显示虚构时长。
- `lib/ui/pages/devices.dart` 优先列出当前设备可操作的快捷功能。恰有三项且商城模块开放时，第四格直达商城。已有四项时全部保留。沿用商城原路由和开关，未改变交易条件。
- `test/ui_shell_test.dart`、`test/module_visibility_test.dart`、`test/qa_user_flows_test.dart` 覆盖手表和戒指、切换、商城开关与导航。字段和手表能力组合为受控输入。离线样例 `test/support/ios_inner_page_capture.dart` 增加支持睡眠的 W8、W9 及仅活动场景；按正式宿主载入语言。逐页索引更新 A04、A06、B09、D01。

## 调试与回归

| 时间 | 观察及处理 | 结果 |
|---|---|---|
| 23:28–23:29 | 商城定向回归首次有 2 项失败，测试下线后模块可见性定时器未释放。增加卸载与释放。 | 格式化后重跑，359 项通过。 |
| 23:34–23:35 | 先改预期回放 W8，两端均找不到概览。修改判断后测试夹具未声明手测能力，旧版缺省逻辑将睡眠当成可手测。按原生接口显式传空手测集合，无新授权。 | 两端概览及详情均通过。 |
| 23:35–23:40 | 新增切换手表的回归，4 项通过。首轮静态分析、双时区各 2753 项、八组布局、四项构建与开发签名通过。独立设备恢复测试 46 项通过。 | 窄屏存在日期落单换行，预览宿主未加载应用语言，英文时长和单位混用中文。缩短日期并修复预览语言。 |
| 23:39–23:40 | 加入上一台手表的内存缓存后，概览已正确清空，下方睡眠摘要仍带旧值。两端均复现，增加同设备过滤。 | 覆盖概览与历史的定向 29 项通过。 |
| 23:40–23:45 | 最终源码重新完整执行下列检查。 | 静态分析无问题。上海、UTC 各 2753 项全部通过。4 个构建、签名检查、8 组布局全部通过。 |
| 23:42–23:44 | 最终 Android QA Release 在独立只读模拟器安装启动，确认 1385。英文登录页进入演示、打开睡眠详情、返回并退出，读回登录页。 | 已关闭本次模拟器。没有操作其他项目模拟器或覆盖签名不同的华为原包。 |
| 23:45 | 离线预览检查首个命令的 here-document 结束后缺少换行，Shell 解析失败。补换行后在无头 Chrome 验证 375、1230 两种宽度下中英、iOS 和 Android 切换与图片加载。 | 8 组检查通过，无水平溢出。 |
| 23:49 | 最终 7 个 Dart 文件执行 `dart format --output=none --set-exit-if-changed`，以及 `git diff --check`。 | 无格式差异。Git HTTPS dry run 无本机用户名，交付使用已授权的 GitHub 连接器并核对 Git 树。 |

## 15 Pro Max 实机确认

- 23:44–23:46 设备有过锁屏，恢复解锁后核对原版本 1384。首次只读检查没有匹配到前台。使用 `xcrun devicectl device install app` 保留数据覆盖，`device info apps` 读回 cn.saydian.ring 1.0.21（1385），`device process launch` 启动，原登录可用。
- 23:46–23:48 用独立 XCUITest 检查页面标签和跳转。首轮初始页尚无概览，连接就绪后出现；点击首页商城能看到搜索、购物车、商品并返回。一次前台检查未命中，激活后复测，一次全部数据的返回按钮未命中。后续再次确认首页、进入设备页并返回。确认 W8 已连接，首组功能为查找手表和相机遥控，两格已满，无额外商城格。三项和四项布局由模拟能力覆盖。未建单或付款。
- 23:49 在这块 W8 上点了一次同步数据，观察到正在同步再回到可用按钮。健康页可见今日活动、睡眠概览、心血管健康、赛电商城，以及步数、距离、血压、心电入口。概览进入最近一次睡眠，仍为暂无睡眠记录，返回首页。未取得可供核对的睡眠，不能确定表端是否有记录，也未证实有新数据入库或云同步成功。没有改绑定或启动测量。只移除临时 UI 测试程序，保留 Say Ring 1385。过滤标签后清理本轮临时设备元数据和原始测试包。

## 可复查命令与范围

```sh
dart format lib/services/app_controller.dart lib/ui/pages/{dashboard,devices}.dart test/{module_visibility,qa_user_flows,ui_shell}_test.dart test/support/ios_inner_page_capture.dart
flutter test --no-pub -r expanded test/{ui_shell,qa_user_flows,module_visibility,qring_dashboard_visual,qring_device_profile_visual,app_display_config}_test.dart
flutter test --no-pub -r expanded test/ui_shell_test.dart --name 'switching watches|sleep overview|home sleep'
flutter analyze --no-pub
TZ=Asia/Shanghai flutter test --no-pub -r expanded
TZ=UTC flutter test --no-pub -r expanded
node --test tool/*recovery*.test.mjs
```

使用 JDK 17 和会话级构建配置。Android Debug 与本地 QA Release 通过 apksigner、zipalign 16 KiB 和 aapt 版本检查。最终 QA APK 的 SHA-256 为 `ea85d733b752c36238d5532e3357c9a2168101777c6e041932f06b4fb09b0484`。iOS 真机 Debug、Profile 串行构建，针对本机 Xcode 使用命令行 15.0 目标，源码最低版本未改。Profile 开发签名验证通过。已有插件的 Kotlin、SwiftPM 和模拟器架构警告仍在。

```zsh
flags=(--no-pub --build-name=1.0.21 --build-number=1385 --dart-define=SAYDIAN_API_BASE_URL=https://app.saydian.cn --dart-define=JPUSH_APP_KEY=)
for phase in debug release; do
  SAIDIAN_ALLOW_QA_RELEASE=true flutter build apk --$phase --target-platform android-arm64,android-arm "${flags[@]}"
  apk="build/app/outputs/flutter-apk/app-$phase.apk"
  for tool in apksigner zipalign aapt; do test -x "$ANDROID_SDK_ROOT/build-tools/36.0.0/$tool"; done
  "$ANDROID_SDK_ROOT/build-tools/36.0.0/apksigner" verify "$apk"
  "$ANDROID_SDK_ROOT/build-tools/36.0.0/zipalign" -c -P 16 4 "$apk"
  "$ANDROID_SDK_ROOT/build-tools/36.0.0/aapt" dump badging "$apk" | head -1
done
xc=(-quiet -workspace ios/Runner.xcworkspace -scheme Runner -sdk iphoneos -destination generic/platform=iOS -derivedDataPath "$PWD/build/experience/Derived" IPHONEOS_DEPLOYMENT_TARGET=15.0)
for phase in debug profile; do
  flutter build ios --$phase --config-only --no-codesign --target=lib/main.dart "${flags[@]}"
  xcodebuild "${xc[@]}" -configuration ${(C)phase} CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO build
done
xcodebuild "${xc[@]}" -configuration Profile build
codesign --verify --deep --strict build/experience/Derived/Build/Products/Profile-iphoneos/Runner.app
```

离线首屏按 414 中文 iOS、430 英文 iOS、360 中英 Android、320 两倍字号中英双平台渲染。每组中文 122、英文 114，共 944 次页面渲染。预览中有占位配图，日志包含一条图像请求返回 400，不能据此认定实际商品图片服务异常。首页样例不依赖该图片。页面渲染次数不等同于真机逐页功能验收。

```sh
flutter test --no-pub -r expanded --dart-define=IOS_REFERENCE_OUTPUT="$PWD/build/mall-slot/final/ios" --dart-define=IOS_REFERENCE_WIDTH=414 --dart-define=IOS_REFERENCE_SCALE=1 --dart-define=IOS_REFERENCE_TEXT_SCALE=1 --dart-define=IOS_REFERENCE_CAPTURE=true --dart-define=REFERENCE_LANGUAGE=zh --dart-define=REFERENCE_PLATFORM=iOS test/support/ios_inner_page_capture.dart
```

待验：有实际记录的 W8 跨夜日期、时长和分期，以及 W9、U19 和 Android 实物。此轮仅验证显示、切换和入口。
