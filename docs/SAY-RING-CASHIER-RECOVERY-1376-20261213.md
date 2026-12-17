# Say Ring 1.0.19 (1376) 支付宝收银台跳转和原订单重试

2026-12-13，上海时间。P1，影响 iOS、Android 实物商城的 App 内支付宝网页付款。基线为已记录 TestFlight 分发的 1375，提交 `7cbec636ba91dd6a0f684e9fb4427498b0423136`。1376 为本地构建号。

## 现象和证据

用户反馈点「提交并支付」后立即显示「收银台暂时无法打开，请返回订单重试」，未看到支付宝。该提示在 App 收到并校验付款表单、进入网页收银台后才会出现。现象与 30 秒超时不符。没有这台 iPhone 当次的错误码或钱包回执，无法确认该笔触发的具体回调，更不能据此判断订单是否已扣款。

同一套合成订单和本机回环网关在 iOS 27.0 模拟器的 WKWebView、Android 16 模拟器的系统 WebView 中运行。复用受测页面和表单解析器，测试程序替换网关为回环端口，模拟钱包无法接手，记录导航类型和返回事件。真实系统网页组件负责 POST、重定向、执行页面脚本和发送错误回调。测试地址仅存在于隔离程序，正式包不允许该地址。

| 情况 | 1375 的 iOS 模拟结果 | 1376 的双端模拟结果 |
| --- | --- | --- |
| 正常重定向、空白子框、钱包发起后仍有 H5、子框发起钱包、新窗口 | 5 组均返回原订单 | 5 组都返回原订单 |
| 未放行的支付宝路径、其他自定义链接、主框空白页 | 3 组均触发截图中的错误页，原网页消失 | 拦截跳转，3 组均保留原网页并处理原订单回跳 |
| 网关直接 302 到钱包，钱包未打开且没有 H5 | 拦截后 WebKit 立即返回 102，进入通用错误页 | 识别 iOS 102 和安卓对被拦截钱包地址的完成通知，等待备用网页，无网页时明确提示并可重开 |

每端 9 个场景均验证单次 POST、签名参数和表单原文未变，测试请求不带会员授权头或 Cookie。8 个可返回场景的返回仅指收到原订单回跳。第 9 个场景预期留在失败恢复界面，不能自动显示已付款。

## 变更

- 12:20–12:24，`lib/ui/global_shop_web_checkout_page.dart` 区分已拦截的跳转和实际加载的页面。忽略空的临时地址、空白探测、被取消的请求和关联的导航中断，继续拦截陌生链接。真正加载了非许可页面或发生主文档错误仍关闭网页。未增加可跳转的网址、App 权限和脚本桥。
- 同时更新 `lib/ui/global_shop_payment_page.dart` 和 `lib/l10n/legacy_ui_copy.dart`。提供中英文「重新打开收银台」和「返回订单」。重试由用户触发，释放上一次付款锁后才会重查会员、原订单、币种、金额和渠道。订单已付、金额变更、渠道变更或关闭时停止重开。返回仅触发服务端订单核对。
- 12:25–12:34，补齐无法唤起支付宝的专属提示。发起唤起后 6 秒内没有离开 App 时结束等待钱包，若仍无可用页面再等 3 秒。明确唤起失败则直接等待备用页 3 秒。已离开 App 的用户回前台后查单。Android 的被拦截钱包完成回调只忽略与本次地址一致且符合钱包规则的通知。日志仅记录失败阶段及数字错误码。
- `test/mobile_shop_checkout_test.dart` 为收银台增加 16 项回归，覆盖拦截与真实错误、主框与子框、重复唤起、离开和恢复、无响应、迟到的 H5、重查与复用原单。旧版已有支付记录、切换账号、表单校验与模块关闭回归继续保留。

## 接口与订单边界

- 中国站只读检查 `GET /global/api/saidian-mall/v1/storefront/capabilities`，允许中国市场人民币结算，浏览器渠道 `alipay_wap` 和 `alipay_page` 启用。未带交易参数的网关 GET 可达，仅代表当时该网络能访问。未修改商户设置、后端或线上订单。
- App 复用会员身份和 `/global/api/saydian-app/v2` 路径。重试先读商城能力和 `GET /commerce/orders/{id}`。有权限、待付款且复核通过后才请求 `POST /billing/payments`，沿用 `commerce_order`、原订单 ID、原网页渠道、`h5` 和 `commerce-payment:{orderId}:{channel}`。不再次提交创建订单请求。
- 只向既有支付宝 HTTPS 网关提交校验后的签名表单。打开钱包、网页跳转成功和本机提示都不能替代服务端支付状态。未用实际会员创建订单，未发起真实收款，也未验证正式商户签名和异步通知。

## 执行记录

本地目录 `build/shop-cashier-1376-20261213/` 保留日志、测试脚本和产物。隔离调试程序使用单独包名，完成后卸载，仅清理该程序的临时编译目录及本次打包中间目录。没有卸载或覆盖正式 Say Ring。

| 时间 | 结果 |
| --- | --- |
| 修改前至 12:18 | 确认分支 `codex/say-ring-w8-w9-20261205` 和干净工作树。首次指定 HTTP/1.1 拉取时报 SSL_ERROR_SYSCALL，恢复默认网络配置执行 `git fetch --prune origin`、`git pull --ff-only` 成功，无需更新。阅读索引、1375 与 1373 记录、复盘和回归清单。iOS 原版隔离测试 9 组中 4 组显示错误页，见 `ios-before-run.log`。12:18 只读检查中国站和网关。 |
| 12:21–12:26 | `flutter test --no-pub --reporter expanded test/mobile_shop_checkout_test.dart --plain-name 'cashier recovery'` 首轮旧版 3 过、8 失败，钱包调用缺少测试替身。显式模拟唤起失败后，旧版 11 项均失败，修复并格式化后 11 项全部通过。见 `cashier-before*.log`、`cashier-after1.log` 和 `format-1.log`。iOS 第一次复测有网页的 8 组均返回，无文档一组进入通用恢复页，进一步区分钱包打不开的情况。 |
| 12:30–12:31 | 第 2 次格式化通过，扩充到 16 项均通过。首次 `flutter analyze --no-pub` 提示异步后读取付款页 context，显式检查挂载后第 3 次格式化和第 2 次分析通过。iOS 重新构建隔离测试，8 组返回、1 组钱包提示，见 `ios-final-run.log`。商城首次定向 141 项通过。 |
| 12:31 | 服务端 `4a61505` 只读运行 `node --test apps/shop/tests/{global-h5,mobile-payments,product-navigation}.test.mjs tools/h5-checkout-recovery.test.mjs`，110 项通过，见 `backend-1.log`。 |
| 12:31–12:34 | Android 首次隔离测试冷启动超过 5 秒，首组未发请求。还发现 302 钱包地址触发完成通知，误报文档错误。模拟该事件后 16 项中 5 项失败。修正回调后第 4 次格式化、第 3 次静态分析及 16 项回归通过，见 `cashier-android-*.log`。第一轮上海时区全量 2710 项通过，首轮 UTC 与这次修改重叠，2705 过、相同 5 项失败，完整重跑见下。 |
| 12:34–12:36 | Android 第二轮已出现预期钱包提示，但与 iOS 启动并行期间有 3 组超过探针等待时间。单独启动相同 Android 安装包，未改产品超时，9 组均通过。iOS 最新隔离程序 9 组也通过。`check.py` 逐项断言 `ios-second-run.log`、`android-third-run.log`。 |
| 12:36–12:40 | 最终代码 `flutter test --no-pub --reporter expanded` 运行商城、支付、媒体、地址、R7 Ultra 相关 8 个测试文件，141 项通过。全量加 `--concurrency=3`，UTC 和 Asia/Shanghai 分别 2710 项通过，见 `targeted-2.log`、`full-UTC-2.log`、`full-Shanghai-2.log`。 |
| 12:37–12:40 | `build-all.sh` 依次构建 1.0.19 (1376) Android Debug、QA Release、iOS Debug、Profile。两个 APK 均通过 apksigner、zipalign 和版本检查。iOS Debug 未签名编译通过，Profile 开发签名、包名、版本、设备范围和支付宝回跳配置核对通过。未使用商店签名分发。 |
| 12:40 | `package.sh` 打包 Profile IPA，解压后校验结构、codesign 签名、包名版本和 15 Pro Max 的开发描述文件覆盖范围，通过。SHA-256 为 `68322c3180a7e17ade24d3730cf3ed43a3a5a0e45d4adaba0c2816855bd86580`。其他产物摘要见 `sha256.txt`。 |

## 真机待验

多次检查 `xcrun devicectl list devices`，iPhone 15 Pro Max、XR 均为 unavailable。未取得这次实机的原始错误码，未完成实机安装、正式钱包唤起、支付回跳、交易通知或到账核对。本地验收时尚未提交 TestFlight，后续分发见下文。

真机可用后先核对原订单状态和钱包账单。如已扣款或状态不确定，先查账，避免再次付款。仅对确认未付且仍可支付的原订单试开收银台，在确认支付前退出，检查自动查单和订单数量。若仍报错，收集 `[ShopCheckout]` 的阶段和数字码即可，勿记录付款 URL、签名、令牌、地址或完整订单号。

## TestFlight 内测分发

12:40 完成本地验收后，用户要求提交 TestFlight。以下时间为 2026-12-13 上海时间。

- 14:05 检查工作树，执行 `git fetch --prune origin` 和 `git pull --ff-only`，已是最新。源提交 `c6c0b05c0e5bbf5f33642cf4c8c862f8b042cef7`。复核本次商城 141 项和双时区全量测试、静态分析和平台构建日志。与 1375 比较未变更 iOS 原生工程、依赖或加密实现。
- 14:06–14:07 从 `lib/main.dart` 重新生成 Release 配置并串行执行 Xcode Runner 归档。沿用正式环境配置、iOS 15.0 最低版本和 1375 的团队，已验证包名 `cn.saydian.ring`、1.0.19 (1376)、签名、支付宝回跳及源码状态。凭前一包实际归档大小和可复用的编译缓存，将本次临时脚本的可用空间检查从 3 GiB 调至 2 GiB。没有删除其他版本。
- 14:07–14:10 执行 `xcodebuild -exportArchive`，保留构建号，`testFlightInternalTestingOnly=true`。检查 Apple Distribution 签名、禁用调试、生产推送环境和归档与上传包可执行文件 UUID。分发包 41,456,909 字节，SHA-256 为 `2f8f5f21672938adc35bff34527a2281f4a36c4fff62de225db5b266ba468e15`。
- 14:10:58 Xcode 确认上传成功。与 1375 相同的 15 个厂商框架缺失 dSYM，可能影响对应崩溃日志的符号解析，没有其他上传警告。Chrome 确认 Mpcms Beijing 团队 Say Ring（6816549943）上传列表出现 1376，状态为「正在处理」。
- 14:27 前在 Chrome 复查，1376 已完成处理。初始为「缺少出口合规证明」。只读核实 174 个地区供应、法国未供应。沿用 1375 已保存的标准加密和不在法国分发选项，状态变为「准备测试」。未修改任何地区配置。
- 在 [1376 构建详情](https://appstoreconnect.apple.com/teams/69a6de89-863e-47e3-e053-5b8c7c11a4d1/apps/6816549943/testflight/ios/a4f7d0d5-e13b-4247-a986-41e0b480e690) 保存简体中文、英语（美国）测试说明，刷新后逐字比对两种内容。提示用确认未付的原测试订单，验证支付宝唤起、退出后查单和失败重开，在实际付款前退出。
- 只添加 [Say Ring 真机验证](https://appstoreconnect.apple.com/teams/69a6de89-863e-47e3-e053-5b8c7c11a4d1/apps/6816549943/testflight/groups/d46bbf49-2fc9-44f6-a313-b018f88b37dc) 这一个内部组。详情显示内部 4 人，返回构建列表核对到「正在测试」、90 天后过期、邀请 4 人。未发起外部测试或 App Store 上架审核。未核实测试员手机的安装、钱包打开和付款结果。

签名分发包、测试说明和验证记录仅存本地 `build/ios-testflight-1376-20261213/`。归档、分发包、上传和分组分别见 `archive-proof.json`、`distribution-proof.json`、`upload-proof.json` 和 `group-proof.json`。
