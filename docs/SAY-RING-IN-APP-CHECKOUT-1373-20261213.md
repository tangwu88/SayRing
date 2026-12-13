# Say Ring 1.0.19（1373）实物商城 App 内付款

2026-12-13，北京时间。App 基线 `f4cf67f`，开发分支 `codex/say-ring-w8-w9-20261205`。后台对照 `saydianserver@4a61505`。工作目录下的 `build/shop-1373-20261213/` 保存本轮构建脚本、测试日志和签名测试包，均不提交。

## 原因与改动

- 1372 在网页支付时把订单链接交给系统浏览器，未登录网页商城的用户还要登录一次。目标是从立即购买、购物车和待付款订单进入同一收银台，保留原会员和原订单。
- 08:02–08:06，更新 `pubspec.yaml`、`pubspec.lock`、`ios/Podfile.lock`。执行 `flutter pub add 'webview_flutter:^4.14.1'`、`flutter pub add --dev 'webview_flutter_platform_interface:^2.15.1'` 和 `cd ios && pod install` 成功。
- 同期修改 `lib/domain/global_commerce.dart`、`lib/services/{app_controller,app_payment_bridge,global_api_client,global_environment,shop_web_checkout}.dart`。读取中国站和网页渠道开关，再用当前登录会话查询原订单。付款时以现有 App V2 会员身份向 `/global/api/saydian-app/v2/billing/payments` 提交实物订单和 H5 渠道，沿用网页商城的 `commerce-payment:<订单 UUID>:<渠道>`。不传客户端报价。新单使用支付宝 WAP，已有网页支付沿用原渠道，遇到在途原生支付或多种在途渠道时不切换。
- 同期修改 `lib/ui/global_shop_{cart_pages,payment_page,web_checkout_page}.dart` 和 `lib/l10n/legacy_ui_copy.dart`。去掉外部浏览器和网页商城登录提示。核对会员、权限、原订单、待付状态、金额、商户支付单号、渠道和回跳地址。内置 WebView 仅向支付宝正式网关提交服务端签名表单，保留原始业务 JSON。会员令牌、Cookie 和资料不从 App 复制到网页。只有官方钱包唤起链接可以离开收银台，支付宝可能仍需用户完成身份或付款确认。
- 关闭时刷新原订单一次。原订单回跳或从钱包恢复时最多复查四次，只有服务端订单状态能确认到账。切换账号或关闭商城权限会阻止旧收银台继续操作。没有变更会员登录、数字权益、商户配置或后台代码。
- 08:07–08:10，扩展 `test/mobile_shop_checkout_test.dart`。替换外部浏览器断言，覆盖两端 WebView 请求、会话、表单、渠道冲突、重复点按、退出重进、账号切换、错误网址、断网和返回后仍待付款等情况。

## 自动验证

- `dart format` 分三次格式化本轮修改的 Dart 文件，通过。首次 `flutter analyze --no-pub lib` 提示两处条件语句缺少花括号及一处异步后使用页面上下文，补齐花括号和 mounted 检查。08:08 和 08:11 两次 `flutter analyze --no-pub` 均无问题。
- `flutter test --no-pub --reporter expanded test/mobile_shop_checkout_test.dart` 首轮 22 项通过。扩展后执行 `flutter test --no-pub --reporter expanded test/{mobile_shop_checkout,global_shop_payment,global_commerce_api,global_shop_flow}_test.dart`。首轮 64/65，中文界面的测试辅助方法未找到英文返回提示，改点实际 BackButton，复测 65/65。
- 08:08–08:10，只读获取中国站公开商品、App 和 H5 渠道配置。实物下单开放，原生支付宝暂停，网页支付宝 WAP 开放。用这批响应在本机回放 W8 Ultra-R，会员、地址、订单和支付回包均为测试数据。`flutter test --no-pub --reporter expanded build/shop-1373-20261213/w8_replay_test.dart --plain-name 'CN W8'` 首次 2/4。小屏两倍字号的测试在规格滚动完成前点到了底栏，等待布局稳定并校验可点击区域后，两端立即购买与购物车 4/4。
- 08:11–08:14，分别设置 `TZ=Asia/Shanghai` 和 `TZ=UTC` 串行执行 `flutter test --no-pub --reporter expanded --concurrency=3`，各 2658/2658。
- 08:18–08:19，后台仓库 `node --test apps/shop/tests/{global-h5,mobile-payments,product-navigation}.test.mjs tools/h5-checkout-recovery.test.mjs` 两次 110/110。首次 API 测试因内嵌 Node 无法加载 Rollup 原生模块而未启动。切到本机独立 Node 24.24.0 后在 `apps/api` 执行 `node_modules/.bin/vitest run src/commerce/{commerce-capabilities-global,commerce-quote,global-commerce-policy,global-commerce-store,commerce-order-filter}.test.ts src/billing/{billing-policy,billing-safety,billing-app-callback,payment-provider-global}.test.ts --maxWorkers=2`，9 个文件 130/130。

## 构建与模拟器

- 08:08–08:12，`zsh build/shop-1373-20261213/build-all.sh` 通过。两端指定 1.0.19、1373 和中国站。Android 执行 `flutter build apk` 的 Debug 和 QA Release，目标 android-arm64、android-arm。两包通过 `apksigner verify`、`zipalign -c -P 16 4` 及版本检查。iOS 串行执行 `flutter build ios --no-codesign --no-pub --config-only` 的 Debug、Profile 及对应的 `xcodebuild -workspace ios/Runner.xcworkspace -scheme Runner -sdk iphoneos`，最低系统 15.0。未签名 Debug 和开发签名 Profile 均通过。用 `ditto -c -k --keepParent --norsrc` 生成开发 IPA，解包后 `codesign --verify --deep --strict` 通过，含 WKWebView 插件。
- 08:11–08:17，创建独立包名的测试程序，复用收银台代码和同版本插件。用本机回环 HTTP 服务替代网关、模拟会员和钱包，回跳到测试域名。测试程序的地址替换与本地网络设置均留在忽略目录。两端系统网页组件均只提交一次 POST，表单类型、中文与特殊字符、签名编码、无会员授权头及无预置 Cookie 均符合预期。页面脚本返回后收银台关闭。没有向真实支付平台发送测试表单。
- Android 测试程序首次创建命令包含不支持的 `--local` 参数，移除后创建成功。首次构建遇到 Google Maven 握手失败，使用项目现有镜像源后 `flutter build apk --debug --no-pub --target-platform=android-arm64` 通过。用 `adb install`、`am start -W` 和测试进程日志确认通过，移除临时测试程序。08:14，核实模拟器原包与新版签名相同，`adb -s emulator-5554 install -r` 从 1372 覆盖到 1373，首次安装时间保留，冷启动成功。
- iOS 测试程序用 `flutter build ios --simulator --debug --no-pub --no-codesign`。初始目标 13 低于本机模拟器支持范围，改为 15 后通过。首次启动脚本结束标记换行错误，纠正后执行 `simctl install` 与 `simctl launch`。控制台未捕获 Flutter 日志而超时，同次模拟器统一日志确认成功。再次按进程读取统一日志，复测通过并移除测试程序。仅清理本轮临时测试程序的构建中间文件，保留日志。
- `git diff --check` 通过。终端 HTTPS 推送预检缺少凭据，使用 GitHub 连接器校验原分支和提交树。

## 仍需实机验证

`xcrun devicectl list devices` 显示 XR、15 Pro Max 不可用，`adb devices -l` 仅有安卓模拟器。仍需真机验证支付宝实际页面、钱包唤起与取消、签名通知及到账后订单刷新。未创建生产订单、扣款或上传 TestFlight。已安装的 1372 需要更新客户端才能改变付款路径。
