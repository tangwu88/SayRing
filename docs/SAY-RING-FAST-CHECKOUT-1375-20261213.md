# Say Ring 1.0.19 (1375) 商城结算

2026-12-13 上海时间。范围为 Say Ring iOS 和 Android 的实物商城，复用现有会员、地址、报价、订单与 App 内 H5 支付。记录与截图使用测试数据。

## 从立即购买到收银台

同一份 W8 Ultra-R 米色、数量 2 的隔离数据，会员已登录，中国站仅支付宝网页支付可用。下表包含「立即购买」和最后发起付款的按钮，不含选规格、预先复制、键盘输入、系统权限提示和支付宝最终确认。

| 场景 | 流程点击 | App 接口请求 | 地址列表读取 | 付款前订单详情读取 |
| --- | --- | --- | --- | --- |
| 首次下单，整段地址可识别 | 7 → 4 | 18 → 13 | 3 → 1 | 2 → 1 |
| 已有可配送的默认地址 | 3 → 2 | 15 → 12 | 1 → 1 | 2 → 1 |

- 首次下单原来依次要点立即购买、选择收货地址、新增地址、保存、选中地址、提交订单、支付宝支付，另录入六个字段。现在点立即购买、粘贴识别、保存并使用、提交并支付。无完整地址时可分项填，也可直接搜索区县。
- 已有地址时保留确认订单页。核对收货信息、规格、数量和运费以后，点一次提交并支付。保存地址本身不会下单或付款。
- 测量只计入测试客户端的 HTTP 请求，未包含钱包页面资源、支付回调或真实网络耗时。四条路径各创建一个订单、一次支付请求。旧版对照运行取自 ead1e06 的商品、结算和支付页，使用相同的客户端测试替身。两次能力确认分别在提交前与支付前执行。

## 问题和改动

- 11:10–11:12，确认基线。工作树干净，分支 `codex/say-ring-w8-w9-20261205`，本地 `ead1e06`，跟踪分支 `eff777c`。执行 `git status --short --branch`、`git remote -v`、`git fetch origin --prune`、`git pull --ff-only`，无远端更新。阅读记录索引、上一轮商城记录、复盘和回归清单。对照会员商城服务的地址存取和订单预览返回、旧地址联动、现有商品和付款页。未取得独立小程序原型作实机对照。
- 11:12–11:15，P2。唯一可用付款方式时仍需另外选择支付宝，进入订单与发起支付连续拉取两套数据。`lib/domain/global_commerce.dart`、`lib/services/app_controller.dart`、`lib/ui/global_shop_payment_page.dart` 和 `lib/ui/global_shop_cart_pages.dart` 将确认金额绑定到新订单。并行读取最新订单和渠道并共用本次结果，在申请支付前比对订单号、可付状态、币种、精度、金额、渠道、账号和商城权限。仅当前页、首次明确提交且只有 WAP 可用时直接进入原收银台。已有支付记录、未知提交结果重试、恢复旧订单或渠道改变均不自动发起。钱包返回依旧只信订单服务结果。
- 11:15–11:19，P2。无地址先看到空页面，保存后还需重新加载并手选。结算和地址页复用本轮已加载的地址，缺地址直接填，新增或编辑后选中接口回传的地址并重算价格。原来可用的默认地址优先，默认地址不可配送时不擅自改送另一人。可选的券列表独立加载，失败可重试。增加 `lib/domain/shop_delivery_address.dart` 和 `lib/ui/global_shop_region_picker.dart`，复用 `assets/china_regions.json`。仅主动点击后读取剪贴板，在本机识别完整大陆地址，结果可修改。不完整、重复手机号、地区不明确时保留原输入。不读取定位，不把剪贴板内容写入日志。支持省市区联选、搜索、手动填写、系统自动填充及非中国地址的国际电话。九份 `lib/l10n/app_*.arb` 和八份生成文件同步。
- 11:19–11:26，`test/mobile_shop_checkout_test.dart`、`test/shop_delivery_address_test.dart`、`test/global_shop_flow_test.dart` 增补模拟接口、首次购买、购物车、已有默认地址、编辑与改选、直辖市、姓名电话、多次点击、券延迟、会员切换、报价地址不匹配、金额变化、支付中途退出与原单重试。根据测试将地址索引改为复用已解析数据，保存按钮置于键盘上方，校验时滚到首个缺项。加上地址市场复核和路由切换保护，避免切换账号或离开页面后继续确认付款。

## 接口范围

沿用第一方 `/global/api/saydian-app/v2` 下的商城与账单接口。地址 GET 与保存 POST、PATCH 由会员接口处理。报价基于已选地址 ID、商品 SKU、数量、券、积分；下单携带最新报价指纹及同一请求的幂等键。支付前重查 `/orders/{id}` 的 PAY 权限和支付能力，`/billing/payments` 继续使用原会员、原订单与渠道幂等键。仅向原网关提交核验后的签名参数。未改线上配置、库存、价格、服务端协议、支付开关及真实会员数据。

## 执行和验证

本机日志、旧版对照、截图测试与构建脚本保留在 `build/fast-checkout-1375-20261213/`，以下用 `$d` 代指此目录。失败记录均另存，未用复测覆盖。

| 上海时间 | 执行和结果 |
| --- | --- |
| 11:12 | 原版截图脚本首次生成时测试结尾定位失败，`before-1.log` 找不到测试文件。修正结尾后 `flutter test --no-pub --reporter expanded $d/before_test.dart` 通过，留存原版确认页、空地址页和表单。 |
| 11:16–11:19 | `flutter gen-l10n` 成功。`dart format` 第 1、2 轮通过。首次 `flutter analyze --no-pub` 报 13 处提示。对地址解析、结算和付款使用 `dart fix --apply --code=curly_braces_in_flow_control_structures,prefer_interpolation_to_compose_strings`，手动补挂载检查。六个商城文件首次定向 90 项通过。 |
| 11:21 | 第 3 轮格式化通过。分析第 2 轮提示测试字符串拼接，已改为插值。新增用例后 103 过、7 失败。测试初始化跨异步环境缓存 Future，导致地区选择器和粘贴回填未及时完成。缓存已解析地区数据后定向 110 项全部通过，见 `targeted-2.log`、`targeted-3.log`。 |
| 11:22–11:26 | `flutter test --no-pub --reporter expanded $d/after_test.dart` 通过，核对地址录入、地区、回填、付款和取消返回。第 4 轮格式化通过，分析第 3 轮报 2 处括号提示，定向 110 项通过。手动补齐后，第 5 轮格式化及分析第 4 轮通过。扩展至 125 项全部通过，含 iOS、Android 及小屏两倍字号、键盘遮挡、英文地址与原回归。 |
| 11:25–11:26 | 在 saydianserver 执行 `node --test apps/shop/tests/{global-h5,mobile-payments,product-navigation}.test.mjs tools/h5-checkout-recovery.test.mjs`，110 项通过。 |
| 11:26–11:30 | 分别设 `TZ=Asia/Shanghai` 和 `TZ=UTC` 执行 `flutter test --no-pub --reporter expanded --concurrency=3`，两轮各 2,694 项通过。 |
| 11:26–11:29 | `zsh "$d/build-all.sh"` 先执行 Android Debug、QA Release，再串行 iOS Debug、Profile。Android 两个 APK 均通过 apksigner、zipalign 和包名版本核验。iOS Debug 未签名编译通过，Profile 开发签名、包名、版本、授权设备和支付宝回跳配置核对通过。产物版本均为 1.0.19 (1375)，摘要见 `sha256.txt`。 |
| 11:27–11:28 | `flutter test --no-pub --reporter expanded $d/final_test.dart` 再次通过。首次生成对比运行命令时变量转义错误，测试尚未启动。修正后对 `old_compare_test.dart` 和 `new_compare_test.dart` 分别执行 `flutter test --no-pub --reporter expanded --dart-define=REPEAT=true/false`，四组均通过，见 `measure-*.log`。 |
| 11:30–11:32 | 对比页首次生成时中文输入编码异常导致 `node --check` 未找到文件，改为 Unicode 转义传入后通过。Chrome 首次无头渲染未等到异步截图断言，窗口最小宽度影响手机预览。改为固定 1280、390 宽度的内嵌视口核对切换、内容宽度和放大关闭，两组脚本均返回 VERIFIED，并查看渲染图。 |

最终格式化命令为 `dart format lib/domain/{global_commerce,shop_delivery_address}.dart lib/services/app_controller.dart lib/ui/global_shop_{region_picker,payment_page,cart_pages}.dart test/{global_shop_flow,mobile_shop_checkout,shop_delivery_address}_test.dart`。前几轮仅对当时已改的子集执行。最终定向测试使用 `flutter test --no-pub --reporter expanded test/{mobile_shop_checkout,global_shop_payment,global_commerce_api,global_shop_flow,global_shop_pages,global_shop_media,shop_delivery_address,r7ultra_followup}_test.dart`。

## 验证边界

11:22–11:23、11:34 执行 `adb devices -l`、`xcrun devicectl list devices`，只有 Android 模拟器在线，iPhone XR、15 Pro Max 均显示不可用。11:34 用 `shasum -a 256 -c` 复查两份 APK 和 iOS Runner，三项一致。未覆盖已有安装。未实际创建生产订单或扣款。真机待验系统粘贴权限、软键盘、支付宝唤起、取消与真实到账通知。截至 11:34 仅完成本地测试构建。后续内测分发见下文。

## TestFlight 内测分发

2026-12-13，上海时间。商城下单、地址填写及 App 内收银台优化。源提交 `1da64fd456b7ea3f3b0e2554b989a721965ec20b`，归档前工作树干净。首次拉取因 TLS 连接中断，使用 Git HTTP/1.1 重试 fetch 和 pull --ff-only 成功，无远端新增内容。

- 11:40–11:41 执行 `build-ios.py`，从 `lib/main.dart` 启动 Release，Flutter 生成配置，Xcode 用 Runner scheme 归档。包名 `cn.saydian.ring`，签名团队 `W7SXQ4A226`，最低 iOS 15。正式环境配置与前一包一致，关闭 QA。归档签名和支付宝回跳配置通过。
- 11:43–11:46 使用 `xcodebuild -exportArchive` 上传。保留构建号，设置 `testFlightInternalTestingOnly=true`。核对 Apple 分发包和归档的可执行文件 UUID、签名、推送环境与禁用调试标志。上传包 41,448,059 字节，SHA-256 为 `adf89b048b6783e41869b291028f95d9b27183c6ab6b7f2e449b9c6d6e54bb9f`。
- 11:46:19 Xcode 返回上传成功。15 个厂商框架缺少 dSYM，与 1373 相同，会影响相应崩溃堆栈的符号解析。未出现其他上传警告。随后 Chrome 中核对 Mpcms Beijing 团队 Say Ring（6816549943），苹果列出 1375 正在处理。
- 11:48 检查 iPhone XR 和 15 Pro Max，均未连接到 Xcode。本次未安装、未创建真实订单、未实付、未提交上架审核。静态检查、全量测试和平台构建见上文。

本地验证记录在 `build/ios-testflight-1375-20261213/`，包括归档、分发包、Xcode 上传日志与 `archive-proof.json`、`distribution-proof.json`、`upload-proof.json`。签名产物和原始日志仅留在本机。

### 苹果处理与分组

- 11:52–11:57 Chrome 复查，1375 完成处理，最初显示「缺少出口合规证明」。和 1373 相比本次没有改动 iOS 原生工程和依赖，确认法国仍未供应，沿用 1373 的标准加密及不在法国分发选项后状态变为「准备测试」。
- 在[1375 构建详情](https://appstoreconnect.apple.com/teams/69a6de89-863e-47e3-e053-5b8c7c11a4d1/apps/6816549943/testflight/ios/84e31c6a-3531-40fe-854c-97129d104805)中保存简体中文、英语（美国）测试说明，提示测试地址识别、切换地址、App 内付款及退出后继续同一订单，在确认付款前退出。刷新后逐字核对两种说明一致。
- 仅将 1375 加入[Say Ring 真机验证](https://appstoreconnect.apple.com/teams/69a6de89-863e-47e3-e053-5b8c7c11a4d1/apps/6816549943/testflight/groups/d46bbf49-2fc9-44f6-a313-b018f88b37dc/builds)。重新读取详情可见 1 个内部组、4 名测试员。构建列表显示「正在测试」，90 天后过期。核对结果见 `group-proof.json`。未更改测试员权限或其他分发配置。未核验测试员手机上的安装状态。
