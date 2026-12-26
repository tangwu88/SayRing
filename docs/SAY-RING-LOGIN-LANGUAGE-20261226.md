# Say Ring 登录页语言切换

2026-12-26，中国标准时间。开发基线为 `6ca27def9278e58d85475ec31fdbaf48cf708ece`，开发分支为 `codex/say-ring-experience-20261217`。编辑前执行 `git fetch --prune origin`，本地与同名远端分支差异为 0/0。

## 实现

- `lib/ui/global_code_login_page.dart` 在登录页右上角显示地球图标与当前语言。可切换简体中文和 English，标准和大字号共用可换行的布局。
- `lib/l10n/global_locale_controller.dart` 用现有安全存储保存手动选择。使用独立键，以免旧版固定中文偏好覆盖系统语言。没有手动选择时按系统语言显示。登录后和下次打开 App 都读取同一项偏好。
- 切换时保留联系方式、密码、验证码、重发倒计时及年龄确认。重新查询相应语言的登录能力和已发布协议，按所选语言提交登录请求。
- `test/global_code_login_page_test.dart` 与 `test/global_l10n_test.dart` 覆盖双平台两倍字号、双向切换、重开还原、旧版语言偏好迁移边界，以及同一验证码在切换后完成登录的行为。

## 验证

| 时间 | 结果 |
|---|---|
| 12:31–12:33 | 定向测试首轮发现页头在特定尺寸下溢出，且滚动后测试过早点击懒加载控件。给操作区分配独立可换行空间，测试等待目标控件可见后重跑。最终 83 项通过，静态分析无问题。 |
| 12:33–12:36 | 全量 Flutter 测试在 Asia/Shanghai 和 UTC 均为 2756 项通过。鉴权只读脚本测试 47 项通过。 |
| 12:34 | 中国站本人登录能力接口分别返回 `en` 和 `zh-Hans` 的已发布协议与政策引用，`product=say-ring`、`realm=global`。仅执行匿名查询。 |
| 12:36–12:40 | 范围调整前完成 Android Debug 1388 的本地启动验证。模拟器切换两个语言，各完全退出并重新启动一次，登录页和协议入口均采用已保存的语言。切到本轮 JDK 17 后签名和对齐校验通过。QA Release 首次因磁盘空间不足中断。 |
| 12:47–12:49 | 用户要求本轮只生成苹果版，终止 Android QA Release 重试与原双端构建进程。原脚本读到缓存的 Android 1386 并短暂进入 iOS 构建，新 iOS 构建因此遇到 Xcode 数据库锁。保留中断日志，确认旧进程退出后串行重跑 iOS。 |
| 12:49–12:52 | iOS Debug、Profile 串行编译通过，均读回 1388。使用现有生产配置及开发签名归档 Release，Xcode 返回 `ARCHIVE SUCCEEDED`。 |
| 12:52–12:54 | 手动导出配置与 Xcode 管理的描述文件不匹配。改用归档对应的自动签名，使用 `debugging` 和 `destination=export` 重新导出成功。核对包内版本、架构、两个主二进制 UUID、开发签名和两台登记设备。 |

```sh
dart format lib/l10n/global_locale_controller.dart lib/ui/global_code_login_page.dart test/global_l10n_test.dart test/global_code_login_page_test.dart
flutter test --no-pub -r expanded test/global_l10n_test.dart test/global_code_login_page_test.dart test/global_auth_page_test.dart test/app_update_gate_test.dart
flutter analyze --no-pub
TZ=Asia/Shanghai flutter test --no-pub -r expanded
TZ=UTC flutter test --no-pub -r expanded
node --test tool/global_auth_smoke.test.mjs
```

## iOS 本地交付

Say Ring `1.0.21 (1388)`，包名 `cn.saydian.ring`，适用 iOS 15.0 及以上的 arm64 iPhone。IPA 大小为 22,421,589 字节，SHA-256 为 `93636fb6ab5a0c5d44b13cf9f10b430b176d931ea89fa7e879eb2b13600d6610`。开发描述文件覆盖已登记的 iPhone 15 Pro Max 和 iPhone XR，有效期至 2027-10-13。本轮完成打包及签名检查，验收范围截至本地导出。

下列构建使用 `lib/main.dart`、Xcode 27.3 以及 1387 归档时使用的生产配置。`IPHONEOS_DEPLOYMENT_TARGET=15.0` 仅用于本机命令行。本机复查脚本和原始日志位于 `build/login-language-20261226/`，成品位于其 `ios/` 目录。

```zsh
qa_dir="$PWD/build/login-language-20261226"
flags=(--no-pub --no-codesign --config-only --target=lib/main.dart --build-name=1.0.21 --build-number=1388 --dart-define=SAYDIAN_API_BASE_URL=https://app.saydian.cn --dart-define=JPUSH_APP_KEY=)
xc=(-workspace ios/Runner.xcworkspace -scheme Runner -sdk iphoneos -destination generic/platform=iOS -jobs 4 IPHONEOS_DEPLOYMENT_TARGET=15.0 COMPILER_INDEX_STORE_ENABLE=NO)
for phase in debug profile; do
  flutter build ios --$phase "${flags[@]}"
  xcodebuild -quiet "${xc[@]}" -configuration ${(C)phase} -derivedDataPath "$PWD/build/experience/Derived" CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO build
done
flutter build ios --release "${flags[@]}"
xcodebuild "${xc[@]}" -configuration Release -derivedDataPath "$PWD/build/w9pro-1348-20261208/DerivedData" -archivePath "$qa_dir/ios/SayRing-1.0.21-1388.xcarchive" -xcconfig "$PWD/build/ios-appstore-1387-20261218/Production.xcconfig" FLUTTER_BUILD_MODE=release DEVELOPMENT_TEAM=W7SXQ4A226 CODE_SIGN_STYLE=Automatic 'CODE_SIGN_IDENTITY=Apple Development' PROVISIONING_PROFILE_SPECIFIER= archive
xcodebuild -exportArchive -archivePath "$qa_dir/ios/SayRing-1.0.21-1388.xcarchive" -exportOptionsPlist "$qa_dir/ios/Export-Development.plist" -exportPath "$qa_dir/ios/export"
ipas=("$qa_dir"/ios/export/*.ipa)
mv "${ipas[1]}" "$qa_dir/ios/SayRing-1.0.21-1388-iOS.ipa"
python3 "$qa_dir/verify-ios-local.py"
```

提交使用 `[skip ci]`，避免触发会生成 Android 包的双端工作流。验证结果以本机记录为准。 [GitHub Actions 说明](https://docs.github.com/en/actions/how-tos/manage-workflow-runs/skip-workflow-runs)
