# Say Ring 1.0.19（1372）实物商城下单与网页支付

2026-12-13，上海时间。分支 `codex/say-ring-w8-w9-20261205`。修改前已检查工作树、远端、交接说明和 1371 记录。执行 `git fetch --prune origin` 和 `git pull --ff-only`，一次 TLS 连接失败重试后确认基线为 `f6ab80cc0ba5dccee44ae5cc2219f964a16919c4`，扩展 Android 前再查远端无变更。

## 原因与改动

- 01:22–01:36 排查到旧包未传 `SAY_RING_COMMERCE_ENABLED` 时默认只读，支付入口还限制为 Android。两个按钮被禁用时误报收货市场未开放。原立即购买和购物车结算成功后均未衔接实际订单付款。iOS 缺少支付宝回调注册。
- 01:22–01:48 修改 `lib/domain/global_commerce.dart`、`lib/services/{app_controller,app_payment_bridge,api_client,global_api_client,global_environment}.dart`。iOS 和 Android 生产入口默认包含实物下单，仍受显式构建关闭、商城展示有效期、账号、市场、币种、维护和渠道控制。下单前检查可用方式，保留幂等草稿，付款前重读订单。已有未结束的付款请求时阻止跨渠道重复发起。数字内容和鸿蒙不在本轮范围。
- 同期修改 `ios/Runner/{AppDelegate.swift,Info.plist}` 和 `android/app/src/main/kotlin/cc/saidian/saydian_app/MainActivity.kt`。核对设备上的支付应用，注册 iOS 支付宝查询和回调，处理超时与迟到回调。
- 同期修改 `lib/ui/global_shop_{pages,cart_pages,payment_page,widgets}.dart`、`lib/ui/pages.dart`、`lib/ui/pages/settings.dart` 和 `lib/l10n/legacy_ui_copy.dart`。区分只浏览、维护和市场限制。立即购买、购物车和待付款订单共用付款页。无可用原生渠道时优先显示「在网页商城付款」。用户点按后打开官方商城订单详情，使用下单账号登录，回到 App 后重新查询服务端状态。无可用渠道时不创建新订单。
- 网页链接固定在 `https://app.saydian.cn/global/saidian-mall/#/pages/order-detail/index?id=<UUID>`，只传订单 UUID。公开渠道探测限 `/global/api/saidian-mall/v1/storefront/capabilities`，不带账号凭据、Cookie 或查询串，不跟随重定向。业务请求继续使用第一方 V2。
- 01:27–01:53 更新 `test/{global_shop_flow,global_shop_payment,mobile_shop_checkout}_test.dart`。覆盖双端商品规格和数量、立即购买、购物车、375 宽两倍字号、430 宽、禁用、过期、切账号、渠道切换、非法链接、重试及返回核对。

## 线上只读核对与隔离测试

- 中国站 `/global/api/saydian-app/v2/` 下的 `support/app-display`、`commerce/capabilities`、`commerce/products/9ec30007-1e6f-4947-a059-dac95af3c755` 显示商城可见、中国收货和人民币结算已开放、非只读。W8 Ultra-R 两规格单价 1498 元，黑色 25 件、米色 27 件。App 支付宝已配置，App 微信未开启。网页支持浏览器支付宝，微信 JSAPI 限微信环境。Chrome 在线商品详情可见加购和立即购买。库存及渠道均为当次快照。
- 以线上公开商品、库存和渠道响应在本地回放，账号和交易用替身。首轮 2/4 通过，两倍字号的测试点击早于滚动完成，改为等待布局稳定并核对可点击区域。再次执行 `flutter test --no-pub --reporter expanded build/shop-1372-20261213/w8_replay_test.dart --plain-name 'CN W8'`，iOS 和 Android 各两条路径全部通过。
- Chrome 在本机隔离服务用线上 H5 静态版本 `index-B1Mph1Hm.js` 配合模拟接口，执行 `python3 -u build/shop-1372-20261213/h5-fixture.py`。首次订单列表替身误用对象引起 `s.some is not a function`，按服务端数组契约修正测试后通过。420 宽，登录后返回原单，米色圆形两件合计 2996 元，WAP 发起请求带幂等键，未传入客户端金额。模拟成功回调后订单详情与列表均为待发货。已关闭本地服务。
- 后台基线 `bb62454`，执行 `node --test apps/shop/tests/{global-h5,mobile-payments,product-navigation}.test.mjs tools/h5-checkout-recovery.test.mjs` 通过 110 项。在 `apps/api` 执行 `node_modules/.bin/vitest run src/commerce/{commerce-capabilities-global,commerce-quote,global-commerce-policy,global-commerce-store,commerce-order-filter}.test.ts src/billing/{billing-policy,billing-safety,billing-app-callback,payment-provider-global}.test.ts --maxWorkers=2` 通过 9 个文件、123 项。无服务端改动。

## 回归与构建

- `dart format` 格式化改动的 Dart 文件，暂存前 `git diff --name-only -- '*.dart' | xargs dart format --output=none --set-exit-if-changed test/mobile_shop_checkout_test.dart` 检查 16 个文件无差异。`plutil -lint ios/Runner/Info.plist`、`xcrun swiftc -frontend -parse ios/Runner/AppDelegate.swift`、`git diff --cached --check` 通过。
- `flutter analyze --no-pub` 首轮 6 条提示，补全 mounted 检查和控制块后第二轮通过。第三轮发现 1 处异步上下文和 7 处测试控制块问题，补检查并执行 `dart fix --apply --code=curly_braces_in_flow_control_structures test/ios_shop_checkout_test.dart`，后两轮通过。
- `flutter test --no-pub --reporter expanded --concurrency=3 test/mobile_shop_checkout_test.dart test/global_shop*test.dart test/global_commerce_api_test.dart test/module_visibility_test.dart test/health_report_payment_controller_test.dart test/app_payment_bridge_test.dart`。首轮原用例 81 项通过。新增 iOS 独立文件时 13 项通过、3 项因测试平台覆盖重复而失败，去掉重复设置后 16 项均通过，合并回归 97 项通过。扩展到双端并更名后 102 项通过。`flutter test --no-pub --reporter expanded --dart-define=SAY_RING_COMMERCE_ENABLED=false test/mobile_shop_checkout_test.dart test/module_visibility_test.dart --plain-name 'release still requires'` 两端均通过。
- 分别设置 `TZ=Asia/Shanghai`、`TZ=UTC` 执行 `flutter test --no-pub --reporter expanded --concurrency=3`，初版各 2645 项通过，最终各 2650 项通过。
- 01:48–01:52 最终构建。两轮 `zsh build/shop-1372-20261213/build-all.sh` 及中间的 `zsh build/shop-1372-20261213/android-build.sh` 通过。脚本、日志与签名包留在本机忽略目录。Android 分别执行 `flutter build apk` 的 `--debug` 与 `--release`，附 `--no-pub --target-platform android-arm64,android-arm --build-name=1.0.19 --build-number=1372`。两包均通过 `apksigner verify`、`zipalign -c -P 16 4` 和 `aapt dump badging`。
- iOS 分别执行 `flutter build ios` 的 `--debug` 与 `--profile`，附 `--no-codesign --no-pub --config-only --target=lib/main.dart --build-name=1.0.19 --build-number=1372`。再用 `xcodebuild -workspace ios/Runner.xcworkspace -scheme Runner -sdk iphoneos` 构建 Debug 未签名和 Profile 开发签名。核对包名 `cn.saydian.ring`、版本、支付宝 scheme 和查询项，`ditto -c -k --keepParent --norsrc` 打包 Payload，解包后 `codesign --verify --deep --strict` 通过。
- 同签名 Android 模拟器执行 `adb -s emulator-5554 install -r` 从 1371 覆盖至候选及最终 1372，首次安装时间保留。`adb -s emulator-5554 shell am start -W --user 0 -n cn.saydian.ring/cc.saidian.saydian_app.MainActivity` 冷启动成功，1099 ms。`xcrun devicectl list devices --timeout 8` 显示 XR、15 Pro Max 不可用，未连接安卓真机。
- iOS 开发 IPA SHA-256 为 `34a007eff6198fb8b5ba56c23a9e7b26865ff3b20753934cef99f2bac555e112`。Android QA Release APK SHA-256 为 `ba5fae536ea9d8ff76f0d09dcb31e8350b70e1e74bcc654a9a6debdd2d0a3f45`。
- Git HTTPS 推送预检缺少终端凭据。改用 GitHub 连接器核对父提交和暂存树，限定当前分支快进。此次未改服务器配置，未上传商店或 TestFlight，未发验证码、创建生产订单或付款。仍待真机验证支付应用唤起、浏览器回跳及真实渠道通知。
