# Say Ring 1.0.21（1386）· 手表隐藏首页睡眠概览

2026-12-17 开始，时间均为中国标准时间。基线 `19742f1d088284b91feeba88ffc44b08782920ca`，分支 `codex/say-ring-experience-20261217`。23:53 核对当前仓库、分支与工作区，执行 `GIT_TERMINAL_PROMPT=0 git fetch origin --prune`，同名分支差异为 0/0。本次是后续本地 QA，不改变 1385 的历史验收结果。

## 改动范围

- 根据最新要求，W8、W9、U19 系列不显示「健康」首页独立的「睡眠概览」。`lib/services/app_controller.dart` 中的 `showHomeSleepOverview` 优先采用当前设备，断连时使用同账号记住的设备。复用手表识别规则及按 SDK 来源校验的型号判断，能力就绪或收到睡眠记录均不重新开启这张卡。
- 保持戒指原入口、个人卡片排序及隐藏偏好、按设备隔离历史记录、普通睡眠指标与「全部数据 → 睡眠」原有条件。没有更改睡眠统计、设备协议、商城、同步、服务器接口和自有网页。
- `test/ui_shell_test.dart` 覆盖 W8、W8S、W8 Ultra-R、W8 Pro Max、W9、W9S、W9 Pro、U19、U19M、U19S，含仅提供型号、记住设备、切换设备和已有记录。测试同时断言有睡眠能力时保留普通睡眠指标，切换后仍能读回原设备的对应记录。离线预览 `test/support/ios_inner_page_capture.dart` 增加 U19S 首页，更新逐页索引 A04。

## 检查记录

| 时间 | 过程与结果 |
|---|---|
| 23:54 | 更新测试预期。旧逻辑在手表能力就绪后仍展示概览，两端共 4 项按预期失败。修改显示条件并重新格式化，4 项定向全部通过。 |
| 23:55–23:57 | `flutter analyze --no-pub` 无问题。上海时区全量 2753 项通过。UTC 首次启动时未找到构建目录下的 native_assets.json，未开始执行用例。待界面测试结束，再独立执行同一命令，保留首轮日志。 |
| 23:55–23:58 | Android Debug、QA Release 构建通过。两包的 apksigner、zipalign 和 aapt 版本号通过。独立只读模拟器读回 cn.saydian.ring 1.0.21（1386），能从英文登录页进入演示、打开睡眠示例、返回并退出。已关闭该模拟器。未覆盖原签名不同的华为版本。 |
| 23:57 | 本机 Chrome 离线对照页验证 375 和 1230 宽度，切换平台、语言、手表样例共 24 组，图像可加载且无横向溢出。 |
| 23:55–23:58 | 首页离线样例加入 U19S。iOS 414 中文、430 英文，Android 360 中英文，两端 320 两倍字号中英文。共 8 组布局通过，中文每组 123、英文每组 115，计 952 次页面渲染。占位图片请求仍有 400 日志，未作为线上图片验收。 |
| 23:58–23:59 | 界面渲染结束后，UTC 单独重跑全量 2753 项通过。iOS Debug、Profile 和 Profile 开发签名验证通过。最终 3 个 Dart 文件执行 `dart format --output=none --set-exit-if-changed` 和 `git diff --check` 通过。 |
| 23:59–12 月 18 日 00:00 | iPhone 15 Pro Max 上的 1385 仍显示睡眠概览，检测未见测量或同步进行中。使用 `xcrun devicectl device install app` 保留数据覆盖，`device info apps` 读回 1.0.21（1386），`device process launch` 启动成功。 |

## iPhone 15 Pro Max 实机结果

独立 XCUITest 核对 W8 已连接。返回健康后有今日活动、心血管健康、赛电商城和健康数据，未检出「睡眠概览」。点「全部数据」可见睡眠，返回后概览仍隐藏。未切换绑定，未启动测量。已移除独立临时测试程序并清理本轮原始测试包，确认手机保留 Say Ring 1386。W9 和 U19 以两端模拟能力及页面渲染验证，未接实物。Android 在模拟器验证安装和演示，真实手表连接仅在 iPhone 测试。

## 复查方法

与[1385 构建记录](SAY-RING-DEVICE-HOME-1385-20261217.md)相同的 Debug、Profile、QA Release 参数与本地 JDK 17，构建号使用 `--build-number=1386`。按项目要求串行编译 iOS，Profile 通过 Apple Development 开发签名，构建使用命令行部署目标 15.0，未更改项目最低版本。Android QA Release SHA-256 为 `a494c9b46385e64d54f5b2603c9088f42e6bf868bea9994b2ef08c9b174d80cb`。

```sh
dart format lib/services/app_controller.dart test/ui_shell_test.dart test/support/ios_inner_page_capture.dart
flutter test --no-pub -r expanded test/ui_shell_test.dart --name 'W8, W9 and U19|switching watches'
flutter analyze --no-pub
TZ=Asia/Shanghai flutter test --no-pub -r expanded
TZ=UTC flutter test --no-pub -r expanded
flutter test --no-pub -r expanded --dart-define=IOS_REFERENCE_OUTPUT="$PWD/build/watch-home-1386/ios" --dart-define=IOS_REFERENCE_WIDTH=414 --dart-define=IOS_REFERENCE_SCALE=1 --dart-define=IOS_REFERENCE_TEXT_SCALE=1 --dart-define=IOS_REFERENCE_CAPTURE=true --dart-define=REFERENCE_LANGUAGE=zh --dart-define=REFERENCE_PLATFORM=iOS test/support/ios_inner_page_capture.dart
```

本轮没有提交 TestFlight、应用商店或生产部署。历史数据对应的真实测量准确性不属于本轮验收内容。