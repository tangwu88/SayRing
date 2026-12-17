# Say Ring 1.0.21（1384）界面改版与本地验收

2026-12-17 · 北京时间 · 分支 `codex/say-ring-experience-20261217`

本次构建号仅用于本地 QA。App 起点为 `66320db8e1f46592bd36c1c53d5d1d1490b57e4a`，从原 W8/W9 开发分支延续，开始时比对应远端分支多 19 个提交。网页在服务端仓库同名分支独立提交，见该仓库 `docs/implementation-log/2026-12-17-say-ring-experience.md`。不变更商店版本、审核状态、生产开关或线上数据。

[逐页设计与验收索引](SAY-RING-EXPERIENCE-COVERAGE-20261217.md) 保留 37 项健康运动、33 项设备、47 项账号与关爱、33 项购物场景。含现有逻辑回归与限制状态。表内检查为目标，以下记录区分实际通过、样例渲染和待验项目。

## 主要路径和影响

| 入口 | 这次改动与边界 |
| --- | --- |
| 健康 | 保留健康、设备、我的三栏。今日活动、睡眠概览、心血管健康按可用性排列。运动和远程关爱在指标之前，其他入口收到更多。指标成对展示，窄屏与大字号改为单列。仅在可用时显示测量时间，保留原设备能力和历史查看条件。W8、W9 仍只隐藏首页睡眠概览。 |
| 健康 → 全部数据 → 编辑首页 | 两次点按到编辑。iOS 与 Android 支持拖动、辅助排序、显示、隐藏、恢复默认与保存。离开未保存的编辑不改原设置。全隐藏保留添加入口。按本机、账号与环境保存，不提供跨手机同步。Android 兼容既有 schema 1，iOS 使用独立可用目录。临时不可用的指标保留其偏好。隐藏不删数据、不改变采集。 |
| 设备 | 重点呈现连接、电量、上次同步与原位等待状态。完成时间按账号、设备和连接代次校验，只表示设备到手机的读取。不能据此推断新增、持久化或云端确认。保留能力和重新连接限制，解绑显示对象与后果，切换账号或换设备后不能沿用旧操作。修复断连时表盘页过早访问上下文。 |
| 我的与登录 | 资料合并到头像行，摘要直达，提醒、周期、分享更紧凑。按事件去重新回应，消息可查时间。订单保留商城图标、文字和三个状态，售后仍从订单进入。登录、重置、关爱、权限、提醒、运动和报告调整表单、空态、行距与换行，保留必要的协议和授权。 |
| 商品与订单 | 购物车、付款入口和收银台过渡中突出实付。失败保留原订单查询和恢复路径，不在返回时自动重复建单。未改钱包签名、交易确认和账号隔离规则。 |
| 网页 | 自有分享、邀请、下载、协议与商品入口及带来源商城见配套提交。网页样例使用本地编译产物和合成响应。没有真实分享、付款或通知发送。 |

代码涉及 `lib/domain/home_health_cards.dart`、`lib/services/app_controller.dart`、`lib/l10n/legacy_ui_copy.dart`、`lib/ui/` 下主题、三栏、健康与运动、登录演示、亲友、商城和表盘页面。回归涉及 `test/home_health_cards_test.dart`、`test/app_controller_account_wearable_test.dart`、`test/ui_shell_test.dart`、`test/qring_dashboard_visual_test.dart`、权限与流程、收银台和演示测试，及 `test/support/` 的共享入口和离线截图。

## 修改和失败记录

所有修改过的 Dart 文件按批次使用 `dart format`，最终检查通过。保留本机各轮日志在忽略目录 `build/experience/`，不提交本地签名、截图、个人资料或编译产物。

| 时段 | 执行和发现 | 处理与复查 |
| --- | --- | --- |
| 22:10–22:22 | 原定向测试 67 项通过。首轮缺少自定义语义动作导入和括号。随后首页回归有 2 项布局相关失败、1 项旧配色断言。首次完整分析有括号及插值提示，首轮时区测试 2,743 通过、4 失败。 | 修正导入、布局、主题期望与控制器替身，更新旧入口测试，定向 436 项通过，静态检查无问题。 |
| 22:23–22:38 | 登录重复参数和运动页面静态提示导致下一轮加载失败。中文参考首屏发现断连表盘初始化错误，扩展样例时缺少指标名称导入。英文大字亲友行溢出。 | 清除重复参数，表盘读取改到依赖可用后，补齐导入，调整尾部操作换行。中英文标准首屏通过，整套 2,747 项通过。 |
| 22:38–22:49 | 320 宽英文双倍字号先后发现设置尾部宽度断言与商品行不足 1 像素的溢出。样例扩展到中文 119、英文 111。核查 QRing 旧版活动记录时发现汇总与卡片筛选不同。首次扩大过滤导致历史血压用例失败。 | 设置和商品用可换行布局，定向 242 项通过。统一活动、睡眠筛选，同时保留其他历史指标规则。补充可复查的手环连接、订单和权限样例。 |
| 22:49–22:57 | 先后运行第 11 轮全量与第 12、13 轮页面矩阵。默认 JDK 17 缺少模块，恢复测试 4 项失败，复制运行时未解决，Flutter 命中原 JDK 配置。Xcode 工具链与原 iOS 部署目标不兼容，首次构建失败。 | 上海和 UTC 各 2,748 项通过。临时采用校验过的 Corretto 17 和隔离 Flutter 配置，设备恢复 46 项、Android 两种构建通过。iOS 单次构建参数改为 15.0，Debug、Profile 串行通过。第一次签名脚本读取证书详细级别不足，使用 `codesign -dvvv` 和独立严格校验复查。 |
| 22:58–23:03 | 模拟器英文演示列表仍出现中文心率、步数和单位。新增窄屏用例首次点击过早，滚动尚未完成。 | 动态取当前语言，值和单位可折行，测试等滚动完成再打开详情。演示 4 项通过。第 15 轮重新构建双端、检查布局与全量回归，版本和结果如下。 |
| 23:03–23:08 | 生成离线对照时长行内联 JSON 的编码传递失败。 | 改为分段写入输入。桌面与 320 宽的 Chrome 本地预览测试通过，含浏览、搜索、前后对照、键盘切换和分组筛选。压缩包核对通过。 |

## 最终可复查结果

- `flutter analyze --no-pub` 无问题。`TZ=Asia/Shanghai flutter test --no-pub -r expanded` 与 `TZ=UTC flutter test --no-pub -r expanded` 各 **2,749 通过**。两个时区执行同一套用例。`node --test tool/*recovery*.test.mjs` 46 通过。均为自动化测试。
- `test/support/ios_inner_page_capture.dart` 的平台由 `REFERENCE_PLATFORM` 指定为 `iOS` 或 `android`。中文标准宽度分别 414、360，英文 430、360。另在两平台分别跑 320 宽中英文双倍字号。合计 8 组、920 次离线首屏渲染，通过布局断言，其中 6 组保存 690 张图。两组只做布局断言。另在原提交上用同一合成配置回放两端各 13 个可对照首屏。设备、登录、时间、订单和可用性均为测试状态，部分画面仅验证空态或降级样式。
- 构建共用 `--no-pub --build-name=1.0.21 --build-number=1384` 和中国站参数，不设置推送密钥。Android 使用 `flutter build apk --debug` 和本地 QA 许可下的 `flutter build apk --release`，目标 `android-arm64,android-arm`。两包均通过 `apksigner verify`、`zipalign -c -P 16 4` 和 `aapt dump badging`。最终 QA Release APK 的 SHA-256 为 `3102d59f30dfb19316dac48d18c615bf273e989cdc81f7eaffdedb7d70092c36`。测试签名不用于商店。
- 仅对独立 Android 模拟器执行安装和同签名覆盖，回读 1.0.21（1384）。英文登录 → 功能演示 → 步数详情 → 返回 → 设备 → 我的 → 退出回到登录，检查系统界面文本并截图。没有走实名账号或连接蓝牙。华为原装应用签名不同，未卸载或覆盖。
- iOS 以 `flutter build ios --config-only --no-codesign` 分别配置 Debug 和 Profile，再以 `xcodebuild` 构建 Runner，目标 generic/platform=iOS，临时覆盖 `IPHONEOS_DEPLOYMENT_TARGET=15.0`。Debug 与 Profile 均通过，另构建 Apple Development 签名 Profile，`codesign --verify --deep --strict` 通过，读取版本 1.0.21（1384）。未修改工程最低系统版本。开发构建不等于 TestFlight 或商店归档。
- 15 Pro Max 预检时原开发版仍在运行，未中断或覆盖。在 XR、15 Pro Max、华为上实际登录、自定义排序重启、切账号、设备切换、读屏和动态效果仍待验收。蓝牙断连重连、真实支付与取消、系统相册和测量、分享回流、推送、账号注销、正式渠道覆盖安装未在本轮执行。没有真实首图或操作耗时的前后对照结论。

## 离线首屏命令示例

```sh
flutter test --no-pub -r expanded \
  --dart-define=REFERENCE_PLATFORM=iOS --dart-define=REFERENCE_LANGUAGE=zh \
  --dart-define=IOS_REFERENCE_WIDTH=414 --dart-define=IOS_REFERENCE_SCALE=1 \
  --dart-define=IOS_REFERENCE_TEXT_SCALE=1 --dart-define=IOS_REFERENCE_CAPTURE=true \
  --dart-define=IOS_REFERENCE_OUTPUT="$PWD/build/experience/ios" \
  test/support/ios_inner_page_capture.dart
```

设备、网络和时间有关的验收需记录同型号、版本、账号类型、场景与结果。禁止使用未脱敏的健康记录、真实订单或配对标识作为公开测试资料。
