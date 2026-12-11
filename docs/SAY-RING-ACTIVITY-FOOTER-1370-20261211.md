# Say Ring 运动与步数趋势页底部提示

2026 年 12 月 11 日，北京时间。基线 `bd67ee4`。

用户要求移除运动和步数界面底部的医疗提示。运动页与首页通过共用趋势页打开步数和距离。`health_trend_page.dart` 让步数、距离和运动热量趋势直接结束于现有活动内容或空态。鸿蒙 `WearableMetricContent` 按 `activity` 入口同步移除对应卡片。改动范围为页脚渲染。

## 验证

- 新增页面回归从运动页进入已有步数的趋势，覆盖中英文、332 dp、两倍字号、活动空态和心率页提示。未改源码时三项活动用例复现底部卡片；修改后四项均通过。运动、步数、运动记录和睡眠相关定向 Flutter 共 79 项通过。`dart format` 与 `flutter analyze --no-pub` 通过。
- `node --test harmony-native/tests/*.test.mjs` 共 549 项通过，包含鸿蒙活动趋势页脚的源码校验。
- `flutter test --no-pub --reporter expanded --concurrency=3` 在 Asia/Shanghai 与 UTC 各 2,620 项通过。
- Android 1.0.18（1370）的 Debug 和 QA Release APK 均通过构建、包名版本检查、签名与 16 KB 对齐检查。
- iOS 1.0.18（1370）的 Debug 和开发签名 Profile 构建通过，已核对 `cn.saydian.ring` 与签名。当前 iPhone XR、15 Pro Max 和 Android 手机均未连接，真机装机复核待补。鸿蒙本轮完成源码回归。
