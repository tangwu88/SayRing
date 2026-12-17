# iPhone 连接 R22 后反复提示靠近

2026-12-13，北京时间。Say Ring 1.0.19 本地验证构建 1378，起点为 `159fd76`。用户确认是 iPhone 和 R22，未提供出错时的设备日志。本轮用合成事件复现了会产生同一提示的代码路径。

## 改动与判断依据

- iOS 的 `QRingWearableBridge.m` 原先对已连接的缓存外设也发出等待通知。现在系统已连接时跳过该通知。由当前外设开始注册时通知 App 结束距离提示，仍需完成原厂注册、功能表和初始化流程后才发布连接成功事件。取消、断开、其他外设回调都不能提前报成功。
- `lib/services/wearable_routing.dart` 在 iOS QRing 详情为空或标识冲突时，仅复核一次本次连接的原生快照。快照要求已完成握手、蓝牙仍连接且外设标识相同。复核沿用原有通道和精确设备校验，不采用上次保存的电量推断在线，不增加蓝牙读取指令。正常详情不触发复核。
- `lib/services/app_controller.dart` 将查询开始时的路由连接代次与返回时比对。再次收到同一设备的重连完成事件后，旧轮询的空值、数据和异常都不能把当前连接退回等待状态。真实断开立即清除连接并开始原有恢复流程。
- iOS QRing 自动和手动恢复时，首次等待满 3 秒才提示靠近。重复等待沿用同一次计时。进入原厂握手、完成连接、收到明确蓝牙状态或更换会话后，旧提示失效。`lib/ui/pages/devices.dart` 在短暂恢复时保留重连操作，隐藏重复的搜索和靠近说明。
- 未更改账号归属、设备绑定、健康记录、固件范围、同步周期或首次绑定清理流程。共用路由的其他设备也会拒绝连接代次已经变化的详情回包。

## 验证记录

日志、脚本和本机构建保存在 `build/connection-status-1378-20261213/`。测试通过的数量包含交叉覆盖的用例，不能累加成独立用例数。

| 时间 | 操作与结果 |
| --- | --- |
| 19:06–19:14 | 核对分支、远端与工作区，执行 `git -c http.version=HTTP/1.1 fetch --prune origin` 和 `git -c http.version=HTTP/1.1 pull --ff-only`，本地无需快进。核对设备页、每 15 秒详情刷新、前后台恢复、原生注册及断开回调。 |
| 19:15 | 扩充 `tool/qring_recovery_state.test.mjs` 和 `tool/fixtures/qring_recovery_state.m`。用 `node --test --test-name-pattern=r22 tool/qring_recovery_state.test.mjs` 编译运行生产方法。旧实现两个场景均失败，已连接时仍提示靠近，外设到位后也未切换状态。详见 `native-red-1.log`。 |
| 19:16 | 新增 `test/wearable_exact_recovery_test.dart` 中的 R22 场景。执行 `TZ=Asia/Shanghai flutter test --no-pub --reporter expanded test/wearable_exact_recovery_test.dart --plain-name R22`。首轮额外遇到初始运动记录零延时任务未执行和匹配到常驻说明的问题。推进测试时钟并精确匹配提示后，旧代码 1 项通过、3 项失败，复现空详情反复切换状态、同一标识重连后多启动一次恢复、短暂掉线立即提示。保留 `flutter-red-1.log` 和 `flutter-red-2.log`。 |
| 19:17–19:18 | 修改原生和 Flutter 层后，原生恢复、快照和功能握手 28 项通过。Flutter 同一命令 3 项通过，另一项因新加的 3 秒提示计时器尚未走完而失败。测试改为推进到提示边界并核对结果。详见 `native-1.log`、`flutter-fix-1.log`。 |
| 19:20–19:21 | 补齐手动重连、正常读取、迟到快照、持续缺失、不同标识、蓝牙关闭和设备页检查。对下列 4 个文件执行两次 `dart format`，均仅修改测试文件。第一次定向运行 204 项通过。`flutter analyze --no-pub` 首次提示测试中的空值语法和条件语句括号，修正后无问题。第二次定向运行 206 项全部通过。 |
| 19:21–19:22 | 以 `xcrun clang` 编译的连接取消策略 16 种组合、名称和固件策略 64 项通过。再次运行 iOS 原生回归，包含 CoolWear 及 QRing，43 项全部通过。 |
| 19:21–19:24 | 上海和 UTC 先后运行完整 Flutter 测试，每轮 2,740 项全部通过。见 `full-1.log`、`full-Shanghai-1.log` 和 `full-UTC-1.log`。 |
| 19:24–19:25 | Android Debug 和 QA Release 构建成功，两包的包名均为 `cn.saydian.ring`，版本均为 1.0.19 (1378)。`apksigner verify` 和 `zipalign -c -P 16 4` 校验通过。Gradle 保留现有 Kotlin、SDK XML 和已弃用接口提示。 |
| 19:25–19:26 | 串行完成 iOS Debug 未签名和 Profile 开发签名构建。两者最低 iOS 版本 15.0。复查 Profile 的包名、版本、签名、描述文件和支付回跳配置通过。配置工具保留现有插件的 Swift Package Manager 和微信 SDK 模拟器架构警告。 |
| 19:26 | 单独执行 `codesign --verify --strict --deep` 并复核两个 APK。签名、对齐和版本均通过。摘要保存在 `verify-1.log`，iOS Profile 的 Runner SHA-256 为 `2b14ec7a847e2102835cd7d868cc0e97346ee931d2ccad77764c039c61544f65`。 |

### 复测命令

```sh
dart format lib/services/wearable_routing.dart lib/services/app_controller.dart lib/ui/pages/devices.dart test/wearable_exact_recovery_test.dart
flutter analyze --no-pub
TZ=Asia/Shanghai flutter test --no-pub --reporter expanded test/wearable_exact_recovery_test.dart test/wearable_connection_event_isolation_test.dart test/qring_connection_snapshot_test.dart test/qring_session_queue_test.dart test/app_controller_exact_recovery_test.dart test/say_ring_recovery_sleep_support_ui_test.dart test/device_prompt_wording_test.dart
node --test tool/qring_recovery_state.test.mjs tool/qring_connection_snapshot.test.mjs tool/qring_capability_handshake.test.mjs
node --test --test-concurrency=1 tool/qring_recovery_state.test.mjs tool/qring_connection_snapshot.test.mjs tool/qring_capability_handshake.test.mjs tool/coolwear_ios_recovery_session.test.mjs
d=build/connection-status-1378-20261213
for name in qring_connection_policy qring_name_policy; do
  xcrun clang -fobjc-arc -Wall -Wextra -Werror -framework Foundation "test/native/${name}_test.m" -o "$d/$name" && "$d/$name"
done
TZ=Asia/Shanghai flutter test --no-pub --reporter expanded --concurrency=3
TZ=UTC flutter test --no-pub --reporter expanded --concurrency=3
zsh "$d/build-all.sh"
zsh "$d/check-artifacts.sh"
```

## 设备与版本边界

通过 `xcrun devicectl list devices` 复查，iPhone 15 Pro Max 和 XR 均不可用，`adb devices` 无在线设备。未安装真机，未向用户的 R22 发送命令。19:26 完成本机验证，后续 TestFlight 进度单独记录。

取得同一枚 R22 后，建议在保留原绑定的 iPhone 上验证下列情况。

1. 在设备页停留至少 90 秒，核对 6 个电量轮询周期。蓝牙保持连接时，不出现等待靠近提示，电量和同步入口都不消失。
2. 切换前后台、锁屏再解锁，确认恢复蓝牙后等待提示消失。App 完成原厂握手才可显示已连接或同步。
3. 将戒指移出范围，确认状态及时更新，持续等待才提示靠近。拿回后只恢复原设备，再验证手动同步。另测蓝牙关闭和开启，不要解除绑定。

## TestFlight 内测

- 19:35–19:36，按要求将 R22 修复交给原内部测试组。更新远端后核对干净工作树 `82c826ccc53509286047ea621f637eb290801588`。运行 `python3 build/ios-testflight-1378-20261213/build-ios.py`，以正式配置和 `lib/main.dart` 串行生成 Release 归档。校验通过，包名 `cn.saydian.ring`，版本 1.0.19（1378），团队 `W7SXQ4A226`，最低 iOS 15.0。此次交付仅修改本文与记录索引，未修改应用或 SDK。
- 19:37–19:40，执行 `xcodebuild -exportArchive`，使用与 1377 相同的 `Export-Internal-upload.plist`，仅限内部测试，禁止自动更改版本号。用 `capture-upload.py` 和 `check-distribution.py` 复核实际上传的 IPA，分发签名、生产推送环境、禁用调试和归档 UUID 校验通过。共 41,464,323 字节，SHA-256 为 `347470c4b6343286a3fccf044fd0c165e717c7311dbbd4d268526bbb41822e41`。
- 19:40:01，Xcode 确认苹果接收并开始处理，退出码 0。`verify-upload.py` 复核通过。与 1377 相同的 15 个供应商框架缺少 dSYM，可能影响相应崩溃日志的符号解析，无其他上传警告。归档、上传日志、校验报告和中英文测试说明保存在本机 `build/ios-testflight-1378-20261213/`。
- Chrome 原登录一度失效，恢复后核对 Mpcms Beijing 的 Say Ring（6816549943）及「Say Ring 真机验证」。只读查看供应范围，174 个地区可供应，法国是唯一未供应地区。
- 19:41–19:46，苹果后台由「正在处理」进入「缺少出口合规证明」。与 1377 的发布源码比对，只有 QRing 连接恢复和 Flutter 状态展示变化，SQLCipher 和其他加密依赖未变。沿用标准加密、不在法国分发的选项，保存后显示「准备测试」。未修改销售地区。
- 19:46–19:48，保存简体中文及英语（美国）的 R22 测试说明，刷新后两份均与原文一致。仅向 [1.0.19（1378）](https://appstoreconnect.apple.com/teams/69a6de89-863e-47e3-e053-5b8c7c11a4d1/apps/6816549943/testflight/ios/d1b8d898-5def-44a5-8ed6-e52f308ddd32) 添加原 [Say Ring 真机验证](https://appstoreconnect.apple.com/teams/69a6de89-863e-47e3-e053-5b8c7c11a4d1/apps/6816549943/testflight/groups/d46bbf49-2fc9-44f6-a313-b018f88b37dc/builds) 内部群组。详情回读群组数 1、类型内部、测试员 4 人。刷新群组列表后构建版本由 39 个增至 40 个，1378 显示「正在测试」，90 天后过期。核验摘要见 `build/ios-testflight-1378-20261213/group-proof.json`。未新增测试员、未开启外测、未提交上架审核。尚未验证真机安装及 R22 实测。

## Git 交付

19:21 在分支 `codex/say-ring-w8-w9-20261205` 执行 `GIT_TERMINAL_PROMPT=0 git -c http.version=HTTP/1.1 push --dry-run origin "HEAD:refs/heads/$(git branch --show-current)"`。HTTPS 缺少 GitHub 用户凭据，预检退出 128。远端跟踪点为 `eff777c5da6969070970af82dbd9d83bb4fb3b42`，本轮前已有 8 个尚未推送的本地提交。保留原提交历史，增量包以该远端提交为基线，另在本机验证。

19:40 同一推送预检仍因 GitHub HTTPS 凭据不可用退出 128，日志保留在 `build/ios-testflight-1378-20261213/push-check.log`。苹果上传使用独立的 Xcode 签名账号。
