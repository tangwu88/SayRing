# 心血管健康报告精简与授权复用

2026 年 12 月 12 日 22:06–22:25，北京时间。Say Ring 1.0.19（1371），开发分支 `codex/say-ring-w8-w9-20261205`，基线 `59098f4`。修改前检查工作树及远端，执行 `git fetch --prune origin`、`git pull --ff-only`，基线与远端一致。

## 用户体验

- `lib/ui/cardiovascular_health_page.dart` 和 `lib/ui/cardiovascular_health_panels.dart` 将 AI 结果移至评估卡和周期选择器下方。默认显示一条观察、一条建议，更多结果折叠。移除主页面的评估依据、模型介绍和空趋势卡。保留评估资料、参考来源入口、历史血压、分享、撤回授权和过期结果日期。
- `lib/domain/cardiovascular_health.dart` 从中英文报告提取结论和建议并去重。对旧报告按整句过滤已知模型说明，避免改写原始结论。混有方法说明的同一句可能被整体隐藏。服务器记录、计算和分享快照不变。
- `lib/ui/cardiovascular_health_forms.dart` 与页面只在用户主动发起、具备资格且缺少有效授权时请求当前审核通过的文档，单独显示一次授权操作。已授权时直接生成，另一端已授权时刷新后复用。查看、切换周期、取消和资料变化均不触发生成。不改服务端权限、余额或计费规则。

## 自动回归和修正

1. 在旧实现运行 `flutter test --no-pub --reporter expanded test/ring_experience_test.dart --name 'cardiovascular (first use|authorized members|input change|results precede|old result|failed result)|shared cardio report'`，10 项新增或更新断言失败，复现进入页面时提前请求说明及旧布局行为。
2. 第一次实现运行 `flutter test --no-pub --reporter expanded test/ring_experience_test.dart`，50 项通过、2 项等待授权时 `pumpAndSettle` 超时。将防重复点击和生成进度分开，提交生成时才显示进度。定向复测 90 项通过。初次预览发现 320 逻辑像素、双倍字号下次数换行，改为操作和次数分行，补充中英文取消与换账号场景。
3. `dart format --output=none --set-exit-if-changed lib/domain/cardiovascular_health.dart lib/ui/cardiovascular_health*.dart test/ring_experience_test.dart` 无变化，`flutter analyze --no-pub` 无问题。`flutter test --no-pub --reporter expanded test/ring_experience_test.dart test/cardiovascular_model_test.dart test/cardiovascular_trend_summary_test.dart test/global_localized_pages_test.dart` 最终 93 项通过。覆盖已有结果、连续点击、其他设备授权、首次授权取消、说明版本不符、额度耗尽、更新、失败及分享。
4. `TZ=Asia/Shanghai flutter test --no-pub --reporter expanded --concurrency=3` 与 `TZ=UTC flutter test --no-pub --reporter expanded --concurrency=3` 各 2629 项通过。`node --test harmony-native/tests/*.test.mjs` 549 项通过。鸿蒙未改动。
5. 本机临时预览脚本 `flutter test --no-pub --reporter expanded build/cardio-1371-20261212/cardio_preview_test.dart --name 'cardio synthetic preview'` 生成 5 张合成数据图，复核中英文新建和结果状态、窄屏及大字号。

## 构建与复测

- 本机 `zsh build/cardio-1371-20261212/build-all.sh` 顺序构建，使用本机签名与构建配置。Android 运行 `flutter build apk` 的 `--debug` 和 `--release`，均带 `--no-pub --target-platform android-arm64,android-arm --build-name=1.0.19 --build-number=1371`。两包通过 `apksigner verify`、`zipalign -c -P 16 4` 及 `aapt dump badging` 检查。QA Release APK SHA-256 为 `e09927cfee4278ec5517c8e3690f905c825e34cf0da5bb75c04db9bfe2032a72`。
- iOS 先分别执行 `flutter build ios` 的 `--debug` 和 `--profile`（`--no-codesign --no-pub --config-only --target=lib/main.dart --build-name=1.0.19 --build-number=1371`），再以 `xcodebuild -workspace ios/Runner.xcworkspace -scheme Runner -sdk iphoneos` 串行构建 Debug 和 Profile。两者通过，Debug 未签名，开发签名 Profile 通过 `codesign --verify --deep --strict`，核对最低 iOS 15.0、双端包名 `cn.saydian.ring` 和版本号。
- Android API 36 ARM64 模拟器核签后运行 `adb -s emulator-5554 install -r`，覆盖 1370 成功，首次安装时间和登录状态保留。安装后立即按包名发起的 MAIN Intent 未解析，使用 `cmd package resolve-activity --brief` 核对后执行 `adb -s emulator-5554 shell am start -W --user 0 -n cn.saydian.ring/cc.saidian.saydian_app.MainActivity` 冷启动成功。通过 `uiautomator dump` 仅核对页面标签。英文、简体中文依次切换 7、30、90、7 天，均显示真实零余额，无说明错误或授权弹层。7 天无趋势时隐藏空卡，30、90 天显示趋势。临时语言设置已恢复。
- `adb devices` 仅列出模拟器，`xcrun devicectl list devices --timeout 8` 显示 XR 和 15 Pro Max 不可用。未进行真机实测、真实模型生成、真实扣次、后台部署或商店分发。已有结果和授权写入仅以隔离测试数据验证。
- 本机 Git HTTPS 非交互推送预检缺少凭据，使用已授权的 GitHub 连接器按暂存树和原分支提交校验后快进同步，不改主分支。

## 22:36 TestFlight 上传

用户要求提交本轮版本。基于 `5ee8d3f` 使用 Xcode 27.2 归档 Say Ring 1.0.19（1371），包名 `cn.saydian.ring`，团队 `W7SXQ4A226`，最低 iOS 15.0。沿用正式构建参数及内测配置，归档无调试载荷。归档的签名、版本号和 Flutter 产物通过校验。

使用 `xcodebuild -exportArchive -archivePath … -exportOptionsPlist … -exportPath … -allowProvisioningUpdates` 上传。导出方式为 `app-store-connect`，`testFlightInternalTestingOnly=true`，保留构建号 1371。北京时间 22:36:40 返回 `Upload succeeded` 和 `EXPORT SUCCEEDED`。实际上传 IPA 为 40,691,559 字节，SHA-256 为 `8f6264b72844d5cbb17259a76cf2622bd99e5306024b76ec3c8df822f844243e`，发行签名和归档 UUID 校验通过。15 个第三方框架缺少 dSYM，相关崩溃栈的符号化可能不完整。

上传后网页会话显示另一支团队，原团队的处理状态与「Say Ring 真机验证」组的安装资格待核。中英文测试说明已准备。归档、校验与上传回执保存在本机 `build/ios-testflight-1371-20261212`。

## TestFlight 内部测试确认

北京时间 12 月 12 日 22:51，在 Chrome 的 Mpcms Beijing 团队查看 Say Ring（App ID `6816549943`）。Apple 已处理 1.0.19（1371），初始状态为「缺少出口合规证明」。对照 1370 的发行配置、加密元数据、依赖锁文件和嵌入框架，按标准加密类别填报。Apple 控制台当时显示法国「未供应」，供应地区选择中法国未勾选，因此法国分发选「否」。公开商店的法国链接跳回中国区，最终以控制台的地区列表和现行选择为准。合规弹窗的可见「保存」控件操作后，缺少合规状态解除。

简体中文和英语（美国）的测试说明均已保存。手动添加原「Say Ring 真机验证」内部组并打开组内构建列表复核，1371 显示「正在测试」，组内 4 位测试员，页面显示 90 天后过期。此记录验证了安装资格，真机安装和健康 AI 回包另行实测。[1371 构建](https://appstoreconnect.apple.com/teams/69a6de89-863e-47e3-e053-5b8c7c11a4d1/apps/6816549943/testflight/ios/8a3b5ce3-40df-4736-a285-9cdd8435963b) · [内部组构建列表](https://appstoreconnect.apple.com/teams/69a6de89-863e-47e3-e053-5b8c7c11a4d1/apps/6816549943/testflight/groups/d46bbf49-2fc9-44f6-a313-b018f88b37dc/builds)
