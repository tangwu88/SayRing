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

## 待联测

中国站尚未部署此次新增接口，XR 当前完成安装和启动核验，15 Pro Max 已完成前述功能入口及历史回退复测。仍需已配置的测试服务和专用会员跑一次真实模型成功回包，核实双端同一会员报告、U19M／U19S 真机来源以及首次安装与切换账号。华为真机及微信和 WhatsApp 打开与回应待验证。
