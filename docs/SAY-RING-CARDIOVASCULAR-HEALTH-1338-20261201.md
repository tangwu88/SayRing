# Say Ring 心血管健康 1.0.16 (1338)

2026-12-01，Asia/Shanghai。以 Play 分支的 `5e290e4` 和 `origin/codex/android-1320-install-20261124` 的 `d3dffed` 合并提交 `cacbe80` 为修改基线。

## 范围

- `lib/ui/pages/dashboard.dart` 将同宽的心血管健康卡放在睡眠概览和健康数据之间。`lib/ui/pages/health.dart` 的旧入口也指向同一报告。
- `lib/domain/cardiovascular_health.dart`、`lib/ui/cardiovascular_health*.dart` 和 `lib/services/app_controller_ring_experience.dart` 接入大屏本人报告，处理资料缺项、血压来源与静息确认、7／30／90 天、估算年龄尺、十年风险百人图、AI 授权与次数、证据和分享。历史曲线保留，旧手工血压仅在用户选中并确认后写入共享记录。
- 报告的公开分享走服务端快照和系统分享面板。可填写留言。`lib/ui/ring_share_page.dart` 读取新类型快照，回应继续由原来的收件箱和分享历史展示。

## 验证

| 检查 | 结果 |
| --- | --- |
| Dart 格式化和 `flutter analyze --no-pub` | 通过，分析器无问题 |
| `flutter test --no-pub` | Asia/Shanghai 与 UTC 各 2,582 项通过 |
| `flutter test --no-pub test/ring_experience_test.dart` 及血压曲线定向用例 | 45 项通过，覆盖入口顺序、缺项、恢复、两倍字号、中英文和系统分享 |
| Android Debug 与 QA Release APK，`:app:testDebugUnitTest` | 构建通过，142 项原生测试通过 |
| iOS 真机 Debug／Profile | Xcode 27 的工程默认目标 iOS 13 构建失败。仅本次命令传入 iOS 15 构建，Debug 及原团队开发签名 Profile 通过，工程目标配置无改动 |
| 安装与启动 | XR 已覆盖安装，设备回读 `cn.saydian.ring` 1.0.16 (1338)，已启动。早期产物的版本名称核验发现默认值仍为 0.1.21，改为显式构建参数后重新打包并核对双平台元数据 |
| 发行辅助检查 | Python 回归通过。Node 静态检查仍有一项旧素材断言，合并基线的健康首页已经不再引用断言中的文件，当前改动沿用该素材路径状态 |
| H5 联测 | 隔离数据环境以实际 HTTP 请求和无头浏览器核对共享结果、中文窄屏、英文、回应时间和到期失效。模型部分使用合成测试资料和已写入的结构化结果 |

交付目录为 `build/cardiovascular-health-1338`。Android APK 使用 QA 签名，原生产签名包和应用市场渠道应另行构建。iOS IPA 使用开发签名，安装范围由描述文件决定。

## iPhone 15 Pro Max 真机复测

2026-12-01，使用同一份开发签名 IPA。通过 `codesign --verify --deep --strict` 并核对目标设备在描述文件内。用 `xcrun devicectl device info apps`、`device install app` 和 `device process launch` 确认 Say Ring 由 1.0.16 (1332) 原位升级到 1.0.16 (1338)。复测结束后再次读回版本并启动 App。

`xcodebuild build-for-testing` 构建独立 UI 驱动，随后用 `xcodebuild test-without-building` 在 15 Pro Max 验证，两项通过。首页实测睡眠概览、心血管健康、健康数据顺序，两处入口都能打开报告。报告读不到共享结果时显示重试及历史入口。进入历史页后看到「最近一次血压」，切换 30 天再回到 7 天时日期范围按预期变化。测试操作只浏览页面。

首轮第二项用例继承上一项最后打开的页面，改为每项独立启动。第二轮的日期切换断言依赖 iOS 的控件选中属性，改为回读实际日期范围，复跑两项均通过。中国站状态接口仍返回 404，年龄、风险、真实 AI 回包和在线分享待联测。

## 1338 的待联测

中国站尚未部署此次新增接口，XR 当前完成安装和启动核验，15 Pro Max 已完成前述功能入口及历史回退复测。仍需已配置的测试服务和专用会员跑一次真实模型成功回包，核实双端同一会员报告、U19M／U19S 真机来源以及首次安装与切换账号。华为真机及微信和 WhatsApp 打开与回应待验证。

## 1339 已部署大屏接口对齐

2026-12-01。App 修改基线 `4bf1aa0`，远端等内容树的记录提交 `c09a23d`。中国站 `/global/health` 回读运行版本 `f8bfe45`。大屏的会员登录选项返回已启用，本人风险接口未登录时返回 401，App 1338 先前调用的 Say Ring 专用路径返回 404。

- `ring_experience_api.dart` 在收到路由尚未注册的响应时，使用已部署的 `member-health-screen/login/session` 和 `member-health-screen/me` 接口。用当前会员换取本人会话，风险评估、风险资料、静息血压和 AI 任务均发送至大屏同一套接口。独立开关的显式禁用和权限错误保留。账号变化时丢弃过期请求。
- 同期图表读取大屏已返回的逐日数据，风险、来源、评估日期和次数直接使用后台结果。报告页面保留风险两位小数，可选自动采用最近的合格血压。未授权及没有次数可同时显示。三项结果分享继续依赖独立快照服务。
- 格式化、`flutter analyze --no-pub` 和 `git diff --check` 通过。双时区 `flutter test --no-pub` 各 2,586 项通过，覆盖已部署接口结构、共享次数、请求契约、显式关闭和换账号。定向测试首轮的合成 HTTP 响应漏写 UTF-8 编码，补齐响应头后通过。静态分析初次提示两个缺少花括号的分支，修正后通过。
- iOS Debug 和开发签名 Profile、Android Debug 和 QA Release 通过。iOS 使用命令行指定 iOS 15 作为本次 Xcode 27 构建目标。15 Pro Max 覆盖安装并回读 1.0.16 (1339)，已启动。真机读报告前设备连接中断，未取得同会员对照结论。

测试包见 `build/cardiovascular-health-1339`。已部署大屏的 AI 资格由原服务处理。写入、授权和扣次使用隔离测试资料。

## 1339 Android 真机调试准备

2026-12-01，基于本地 `db77ccb` 及远端等内容树的 `fbbe459`。复用上节已通过构建的 Android 1339 Debug，用原发行证书签署设备调试包 `build/cardiovascular-health-1339/SayRing-1.0.16-1339-Android-Device-Debug.apk`。

- `apksigner verify` 确认签名与本机保存的 1317 正式 APK 相同，`zipalign -c -P 16 4` 通过，`aapt dump badging` 回读 `cn.saydian.ring`、1.0.16 (1339)、可附加调试及双 ARM 架构。首次签署两次打开同一口令流后到达 EOF，改用 PKCS12 同一口令后签署成功。
- 多次 `adb devices -l`、`adb mdns services` 和 USB 枚举均未发现安卓真机。安装、手机现装签名比对、Flutter 调试连接和报告读取待设备可访问后执行。

### 1339 Android 真机复测

同日设备恢复可访问。华为 PPA-LX3 使用原证书覆盖安装 1.0.16 (1339)，应用标识、安装时间、UID 和数据目录保持一致，回读 APK 与安装包一致。启动后 Flutter 调试连接成功。系统不支持增量安装，自动改为流式安装后完成。

使用手机当前账号检查：首页心血管卡紧挨睡眠概览下方，点击可进入报告。中国站会员会话及资料读取成功。风险服务返回资料未齐，App 显示补资料入口。血压历史可打开，确认 7 天和 30 天跨度切换。未修改会员资料和测量记录，本次没有取得可供和截图比对的风险数值。

R8 错误截图的提示对应 App 同步流程 `_syncDeviceData` 的通用异常处理，可由设备历史读取、记录解析或本机保存等同步阶段触发。华为一度只有文件传输接口，重插后恢复日志读取。设备页为「添加智能设备」，再次扫描发现 R12、R21、R22 和 U19M，未发现 SD_RING_R8。系统蓝牙已打开，App 日志没有对应的异常栈。此次只读扫描未更改绑定，原始失败阶段仍待 R8 在线复现。
