# AGENTS.md

- User update (2026-11-16): hide the consumer sync-diagnostics entry. Collect and automatically deliver only one new account's first connection/sync summary, including genuine system/app versions and stage outcomes. Do not collect or upload fresh diagnostics on later connections, even after reinstall/unbind; only retry the immutable first summary when delivery failed. Enforce lifetime eligibility and a single collection on the server, including unbound history. Preserve existing health synchronization and initialization guards. Diagnostics must never request another clearing authorization; an existing genuine first-binding receipt may only repair a diagnostic-reservation race. Keep current privacy/account guards and never upload health values, raw packets, addresses or credentials. This supersedes the earlier recurring failure-summary/manual-entry policy.

- User update (2026-11-16): Say Ring email-code sign-in must register and sign in a new member after a valid delivered one-use login challenge, current published consent and new-member minimum-age confirmation, just like phone-code sign-in. This supersedes the earlier email-only separate-password-registration requirement; retain existing member identity/data, independent password registration/recovery, provider availability and invalid/expired/replayed/mismatched-code rejection. Disclose automatic email registration only from the explicit server emailAutoRegistration capability. Android login may use the compact layout with send-code inside the code field and the password/code mode switch below it; retain accessible scrolling and existing iOS layout order.

- User-approved Android QRing update (2026-11-09): the bundled factory-reset command has no response parser and uses NO_ACK. Send a new first-binding reset at most once; a matching physical write completion may request a fresh handshake but is not a reset ACK. Permit existing owner/target-scoped pending resets to recover without another reset only after a fresh capabilities/time handshake, profile setup and genuine settings readback. A verified NO_ACK recovery must atomically persist a fixed import-not-before boundary and keep all earlier or ambiguous ring history out of imports (including sleep summaries/timelines and sports); retain existing phone/cloud records. Keep real-ACK and other SDK paths distinct. Missing/ambiguous server first-binding decisions still do not authorize resets, and corrupted/incomplete native verification stays pending. This supersedes only the older permanent-pending rule for this verified Android QRing NO_ACK recovery.

## Say Ring boundary

- 用户补充（2026-11-10）：R8/R8 Pro、R21/R22、R7系列及HR05必须保留原戒指通道、界面和功能；只有U19使用新增手表模块。U19扫描、实时事件、缓存及显式选择不得豁免已知戒指名称；附带U19字样不能覆盖原戒指规则。血压启动、物理测完、取得新读数、本机保存和云端读回分别确认，等待必须有终态，未确认手表空闲时不得自动再次充气。

- Connection regression rule (1275, 2026-11-08): callbacks with an explicit device identity must match the current exact native target, even when both rings use the same transport. Validate the provider, target and payload before changing the router connection generation; a rejected stale event must not invalidate a current sync. Preserve identifier-free vendor events behind their existing native session checks. On iOS CoolWear, an ended notification queued before recovery may be ignored only when Bluetooth is currently on and the exact current link is fully handshaken; genuine SDK disconnect, power-off and cancellation barriers remain effective. Run the executable cross-model event tests and extracted production-method tests; none proves physical nearby/lock-screen stability.

- Read-only device-detail requests must retain their starting connection generation, transport and exact target across awaits. An old request's null, data or error must never clear or replace a newer connection; current-session errors remain visible and current null snapshots retain the existing exact-recovery policy. Do not fix the event stream alone while leaving this polling path unguarded.

- User update (2026-11-08): the home sleep overview is a universal history-browsing entry for every ring model. Never hide it because of model name, unknown model, connection/recovery state or the absence of a sleep packet. Retain the existing release-level sleep availability, account/target isolation and real acquisition/sync/manual capability checks. Empty history stays empty; browsing must not issue settings/reset commands or fabricate readings. This supersedes only the model/capability requirement for showing this sleep-browsing entry, not the other health-card gates below.

- On 2026-12-08 the user asked to omit the Home Sleep Overview card for W8 and W9 series watches. Use the current device ahead of the same account's remembered device where available. Keep the existing gates for sleep records, history views, sync, and other devices.

- On 2026-12-08 the user asked for App-initiated blood pressure and ECG across W8 (Yucheng) and W9 (Veepoo) watches. Follow the exact watch's explicitly advertised live capability, including Veepoo's separate active blood-pressure flag. Keep the measurement identity scoped to the connection and stop only the operation started by the App. Keep watch-side blood-pressure history usable when the firmware advertises it independently. Preserve the existing first-party upload bounds and local-only ECG waveform. Other iOS devices keep their existing command and product restrictions.

- User update (2026-11-04): all signed-in Say Ring members automatically sync genuine blood pressure, heart rate, blood oxygen, HRV and skin-temperature records, alongside activity/sleep, to the existing first-party account health service. The user explicitly rejects a separate physiological-cloud-sync switch. This supersedes earlier iOS physiological-upload prohibitions only; retain normal login/privacy consent, guest-local-only storage, exact owner isolation, original IDs/values/units/times, invalid/future quarantine and per-record server acknowledgements. Keep uploads independent from read/manual display leases and actual SDK capability gates. Unsupported metrics, absent readings, raw ECG waveforms, AI sharing, medical claims and new legal agreement acceptance are not enabled by this change. Preserve existing phone/cloud data and ring settings; update new-build scope notices without changing the matched published legal-document pair or consent version.

- User update (2026-10-30): health cards, the health catalogue and card editing must show only metrics confirmed by the current ring capabilities and the existing release/permission gates. Account history must not enable an unsupported metric. Preserve stored records, layout order and hidden preferences; do not erase history or infer capabilities from names or old records. A missing target or unresolved capability state must not display unsupported functions.

- This independent repository is `tangwu88/SayRing`. On 2026-10-13 the user explicitly authorized keeping it **Public** and pushing the verified changes, superseding the earlier Private-before-push requirement. `origin` is Say Ring; `upstream` and `source-local` are read-only imports from the international App. Never push Say Ring code to the watch App or re-enable inherited release automation.
- Before changes: inspect branch/status, fetch `origin`, fast-forward only a clean current branch, read `docs/INTERNATIONAL-HANDOFF.md` plus the latest change/test records. Preserve other colleagues' work; checkpoint before safe integration.
- First-party network and update requests must stay under `https://app.saydian.cn/global`; update requests must identify product `say-ring`. Never fall back to domestic endpoints or accept a package for another product. Account data is shared with the international realm, while local storage, package IDs and update artifacts stay isolated.
- Record every implementation/test round in Git, including exact commands, failures, correction, skipped checks and actual build evidence. Never equate a host-side contract test with a real device/SDK/provider acceptance.
- User delivery rule (2026-09-27): after each completed and verified change, commit the scoped files and push the current Say Ring branch to `origin`; when the change is the accepted project baseline, fast-forward `origin/main` as well. Never force-push, overwrite remote history or claim synchronization when fetch/push verification fails.
- Registration and health-analysis consent use reviewed, published international documents; do not invent versions. Provider, market and payment availability comes from server configuration, not UI assumptions. No real OTP delivery/payment without an authorized test destination and accepted channel.
- Existing health values and device algorithms stay unchanged. Unknown values remain unknown; unconfirmed uploads remain pending, not successful.
- User request (2026-10-28): share the existing health-library/mall visibility configuration across iOS, Android and native HarmonyOS. This supersedes only the earlier iOS-only module display scope. Keep product/platform matching, default-closed bounded leases and revocation of stale reads; do not expand physiological/manual/AI permissions, iOS purchase ceilings or unsupported Harmony payments/SDKs. Existing iOS configuration and setting keys remain compatible; Android/Harmony clients require the updated reader.
- User request (2026-10-27): implement the V3 health-reminder plan, focused on abnormal heart rate and urgent-help access. The new reminder centre, locally stored user-reported symptoms and user-initiated emergency dialler must be usable independently of physiological measurement grants. Preserve the existing iOS physiological ceilings. Automatic physiological events require separately reviewed, unexpired, exact platform/model/firmware rules and reliable observations; none are supplied by this request. Do not activate the old default thresholds, infer continuous monitoring from sparse samples, predict/exclude myocardial infarction, automatically contact others, or expand health uploads. Source implementation, device delivery, medical validation and store approval remain separate.
- User update (2026-10-30): add user-configurable high/low heart-rate and low-oxygen reading reminders with starting references, a global red foreground animation and a simpler graphical reminder page. This permits opt-in personal numeric comparisons of fresh, validated completed measurements in a new binary; keep these separate from the reviewed clinical monitoring rules above. Settings remain owner-scoped; preserve iOS sensor/read/manual leases. History imports, stale/unknown readings and previews must never trigger or persist a real reminder. Do not infer rest/continuous coverage or medical risk from these comparisons, enable old rules, expand uploads, or auto-call/message. Reference values need authoritative context, user adjustment and remeasurement guidance. Red feedback must be dismissible and support reduced motion; dismissing is acknowledgement, not proof of recovery. Existing members' records and device settings must remain intact.
- User update (2026-10-22): only a logged-in member with no lifetime binding history may clear ring history after the first successful explicit binding. Count unbound and other-model history too; no local-cache-empty inference, no anonymous/recovery clearing, no retries after an ambiguous destructive command. The user explicitly permits factory reset for factory-only models, followed by initialization; retain phone/cloud history. Existing members never reset. Exact owner/target-scoped pending initialization may survive reconnect/restart, but must never choose a target or repeat the reset. Missing/ambiguous server decisions never authorize clearing; unknown reset/initialization outcomes remain pending.
- User-confirmed routing (2026-10-16): trim and uppercase names; prefixes `R1*`, `R2*` and the `R7C` model marker take priority and use QRing, including R12/R18/R20/R21/R22. Preserve existing contained QRing R8/R21/R22 and LuckRing R7/K80/HR01/HR05 markers; conflicting substring families still fail closed unless an explicit new prefix applies. Otherwise unmatched names starting `R` use QRing. Preserve legacy YC, V/TK, D, Q_/O_ routes. Harmony has no QRing/LuckRing SDK and must reject these candidates rather than use another provider. Names choose a candidate; only actual vendor handshake/capabilities enable features. Owner-bound recovery protections remain required.
- User update (2026-10-22): R8 Pro (case-insensitive, including spaced model names) is a vibrating CoolWear candidate alongside R7 Pro, R7 Ultra and HR05. This specific model supersedes the broad R8 match; R1/R2/R7C priority and conflict rejection remain. Device settings still require actual capability packets. Consumer UI must not display QRing/LuckRing supplier names; keep raw identifiers and protocol names internal. The latest user request resumes submission after the connected R7 Pro passes debugging; build/upload and submit the new iOS version, without implicitly changing sales regions or accepting new legal agreements.
- User correction (2026-10-25): R8 Pro must also use QRing, case-insensitive, including spaced/hyphenated/underscored names. This supersedes the R8 Pro CoolWear exception above. All R8 model names use the existing QRing marker rule; R1/R2/R7C priorities, cross-family conflict rejection, real handshake/capability gates and owner-bound recovery protections remain. R7 Pro, R7 Ultra and HR05 retain their existing CoolWear routes.
- Updated iOS scope (user request 2026-10-16): keep activity/sleep metric projection, while allowing device auto-monitoring settings and the existing dedicated sleep AI report with server availability, published consent and explicit summary upload confirmation. This uniform scope has no account/build/review override. Keep manual physiological measurement, health alerts, disease risk, general AI and device sleep scores closed; preserve original records. This change is development work, not a claim of Apple approval or regulatory evidence.
- Updated iOS scope (user confirmation 2026-10-18, superseding the read/display-only portion above): published first-party product/platform flags may enable read-only heart rate, HRV, oxygen, skin temperature and stress cards/history/trends within a fixed client/native ceiling. Default, invalid, expired or failed refreshes close these additional metrics; no persisted grant or reviewer-specific mode. All functions must be disclosed and accessible to App Review before store publication. Device/SDK capabilities still gate acquisition; never fabricate values. Do not expand iOS physiological uploads merely by enabling read-only cards; existing activity/sleep upload bounds, manual-measurement/medical/general-AI prohibitions and account/owner guards remain. This development change is not Apple approval.
- User-confirmed product identity: Android/iOS Debug/Profile/Release must use `cn.saydian.ring`. Machine-local signing configuration must not override it; missing signing is a blocker, never a reason to use a temporary bundle ID.
- Later user request (2026-10-18): add iOS manual heart rate, HRV and blood oxygen through the actual SDK capabilities. This supersedes only the three manual-command prohibitions above for a new binary; a distinct fixed native/Dart manual lease and ACK are required, not a reinterpretation of the five read-only flags. Revocation/expiry must cancel active measurement and reject late results; stop remains usable for cleanup. No physiological upload, medical/alert/general-AI expansion or review-specific override. Current production configuration and App Store submission remain unchanged until separately verified publication.
- User-confirmed existing modules (2026-10-18): reuse the original health encyclopedia and mall pages, adding separate, publicly consistent iOS display flags. Keep `moduleVisibility` independent from physiological/manual catalogues, default/invalid/expired/failed configurations closed, and refuse revoked in-flight reads per module. Do not lift purchase/payment ceilings or change Android by opening a display flag. No reviewer-specific behavior or hidden post-review activation; disclose all functions to Apple before publication. Backend candidate, production deployment and physical-device acceptance are separate gates.
- User-approved QRing recovery (2026-10-01): automatic restore may use only the exact UUID/MAC from the current environment and stable account owner's last successful SDK handshake, with an accepted real vendor name and a fresh capability handshake. Old environment-only v1 bindings require explicit selection before upgrading to owner-bound v2. CoreBluetooth UUID retrieval is not an OS bond, and QRing OS bonding is not required for this narrowly verified target. Never adopt a device by name alone, an arbitrary identifier, another account, or an SDK installation-wide saved target. Keep the bundled demo's independent reconnect disabled.
- Physical-device Flutter integration tests MUST use `tool/drive_ios_preserving_data.mjs`, an explicitly verified signed Profile binary, and `--keep-app-running`. Default `flutter drive` stops AND UNINSTALLS the application, including after a failed test; never run that default against a data-preserving device. Back up the app data container privately before testing, and install production main again afterward without uninstalling. A build failure must never fall back to an old application binary.
- User update (2026-11-01): local Say Ring phone installation/debugging now uses a fresh installation; phone data need not be restored and local phone backup/restore is no longer a prerequisite. This supersedes the preservation/backup prerequisite above for this scope. A deliberate fresh install may remove only `cn.saydian.ring` on the verified target phone. Keep the explicit signed-binary test wrapper and restore normal main after a test; do not delete existing backups, original source, credentials, other apps or cloud data, reset the ring, or silently replace the signed-in account. Do not interpret this as authorization for production data deletion.
- QRing recovery retains a single explicitly armed native target. Unexpected and user-requested reconnect both preserve binding; only unbinding forgets it. Logout, account/context changes, consent withdrawal, permission loss and target replacement cancel native recovery and reject late callbacks. Manual selection preempts recovery; save a replacement only after its successful handshake. Android's user-initiated OS-bonded selection remains separately validated. No iOS automatic OS-bond fallback or AccessorySetupKit-based force-quit relaunch is claimed.

- User update (2026-10-30): each new personal reading reminder also creates a deduplicated, owner-scoped in-app unread message and an optional generic system notification. Only exact matching local reminder events bypass the old clinical-event inbox filter; remote medical events remain closed. Confirmed vibrating ring families may receive one SDK reminder pulse, with a separate user-invoked test and an opt-out. Use the current exact target and actual SDK capability, preserve reminder/monitoring settings, never replay an ambiguous physical command, and distinguish SDK acceptance, ACK and observed vibration. Previews must remain free of real events, notifications and ring actions.
- User update (2026-10-30): investigate R7 Pro nearby disconnects on iPhone XR while preserving binding/data. Read-only optional-setting timeouts must not tear down the healthy link; keep ambiguous setting channels closed, retain physical-write/cleanup barriers, and verify stationary connection behavior separately from intentional reconnect tests.
- User update (2026-10-30): merge the existing ring sedentary reminder into Home → Health reminders. Reuse actual device reads, revision-checked writes and readback; preserve schedules, intervals and other reminders. The device-page shortcut must open the same centre. Keep numerical reading reminders and urgent help separate from daily ring settings. Continue testing on the connected iPhone 15 Pro Max, selecting only an advertised name containing R7 Ultra, case/spacing insensitive; do not substitute another ring or reset its data.
- Later user update (2026-10-30): merge the separate vibration-test button into Preview reminder. This explicitly supersedes only the earlier ban on preview ring actions: one user-opened preview may request one bounded pulse from the current supported vibrating ring when its vibration preference is on. Keep preview labelling, exact owner/target guards, opt-out and native cleanup; never retry an ambiguous pulse automatically or create health events, inbox messages or system notifications from a preview. Visual-only previews remain available without a compatible ring.
- Latest user request (2026-10-30): after the 15 Pro Max/R7 Ultra run, install the latest build on iPhone XR and explicitly connect R21. Verify both phones' real connection/reconnection behavior before producing a new distribution build, uploading TestFlight and submitting Apple review for release. This authorizes that release workflow; it does not make unconfirmed history complete, change legal agreements or sales regions, or authorize reset/uninstall. Disclose the remaining sync limitation in the actual validation/review materials.
- Later user request (2026-10-30): in Health reminders, hide features that the current ring does not support or has not actually provided. Use the current real capabilities and returned settings; do not infer support from a name, show unavailable placeholders, erase saved preferences/history, or remove ring-independent urgent help. Keep the uploaded 1174 out of review while implementing this change; build and validate a new candidate before continuing the authorized release.
- User update (2026-10-30): unregistered phone numbers must register and sign in through the verified SMS-code login flow. This supersedes the earlier requirement to register those phone-code users separately with a password. Keep the exact shared global identity, one-use provider-delivered challenge, current reviewed consent and new-member minimum-age confirmation. Existing members keep their account/data; invalid, expired, replayed, mismatched or undelivered codes and unavailable accounts never create/sign in a member. Email/password registration and other products retain their existing behavior. Disclose automatic phone registration using the actual public capability; do not reuse codes/phone numbers from screenshots or send real SMS without an authorized test destination.

## 项目角色

- Latest user instruction (2026-10-30, after receiving the failed/incomplete device-QA report): build a new iOS version, upload it and submit Apple review first. This supersedes the preceding wait-for-all-real-device-checks publication hold for this release only. Keep the failed/unknown connection and history results truthful in validation and review materials; do not relabel them as passed, reset rings, bypass pending initialization, change territories or accept new legal agreements. Android download publication remains separate.

- User update (2026-10-30): add opt-in HRV recovery/fatigue-reference and high skin-temperature personal comparisons, then update the download page and submit the tested new binary for Apple review. Use explicitly configured per-device personal references, not a universal HRV diagnosis or a core-temperature fever cutoff. Only genuine fresh completed measurements may notify; retain history/preview exclusions and all owner/capability gates. The requested temperature function permits adding body_temperature to this binary's fixed manual catalogue with the existing short native/Dart leases and ACK, only for adapters that already implement and actually report it; passive-only CoolWear temperature stays non-manual. Do not widen other sensor/clinical/upload permissions or treat review submission as approval.

你是本项目的高级全栈工程师，同时负责产品验收和测试。

你的目标：

基于现有：
- 微信小程序
- 产品原型
- API接口文档
- 当前APP代码

完成APP开发、调试、问题排查，保证APP功能与原小程序保持一致。


# 开发原则

## 0. 修改代码前更新 Git（强制）

每次修改源码、配置或构建脚本前，必须先：

1. 执行 `git status --short --branch`，确认当前分支、HEAD 和工作树状态。
2. 执行 `git remote -v`。如果已经配置公司私有网络远端，则执行
   `git fetch --prune`，并仅在工作树干净时执行 `git pull --ff-only`。
3. 如果工作树不干净，禁止直接拉取或覆盖；先创建可恢复的 checkpoint 提交或完整备份，
   并保留用户已有改动。
4. 记录修改前的提交号。没有可用网络远端时必须明确说明，只能以当前离线 Git bundle
   作为基线，不能声称已经同步到远端最新版本。

禁止使用 `git reset --hard`、`git clean` 或其他会丢失用户改动的命令。

## 0.1 修改与测试记录（强制）

1. 开始修改前先更新远端、阅读 `docs/CHANGE-TEST-LOG.md` 和其中链接的最近一份实施记录。
2. 每组修改必须记录：时间、修改原因、涉及文件、影响范围和预期结果。
3. 每次格式化、静态检查、测试、构建、安装或真机验证必须记录：结果、失败原因和修复结论；失败记录不得删除或覆盖。
4. 记录文件与对应源码一起提交到 Git，便于下一位同事先更新再继续，避免重复已经失败的方法。
5. 交付前核对日志中的待验证项，不能把“未执行”写成“已通过”。

## 0.2 跨模块回归门禁（强制）

1. 每次修改前阅读 `docs/BUG-RETROSPECTIVE-20260829.md` 和
   `docs/REGRESSION-CHECKLIST.md`，逐项确认数据来源、能力门禁和关联页面。
2. 同一仓库的 iOS 构建必须串行；发现另一个 `flutter run` 或 `xcodebuild`
   正在编译时先等待，禁止并发清理共享 DerivedData。
3. 定向测试不能代替全量测试；提交前必须完成静态分析、全量 Flutter 测试、
   Android Debug/Release、iOS Debug/Profile 和可执行的真机检查。
4. iOS Debug 只能在 Flutter/Xcode 附加时判断调试稳定性；桌面独立启动必须使用
   Profile、Ad Hoc、TestFlight 或 Release。

## 1. 不破坏现有代码

修改代码前：

必须先理解：
- 当前项目结构
- 页面关系
- 数据流
- 接口调用方式
- 状态管理逻辑

禁止：
- 随意重构项目架构
- 大范围替换技术方案
- 删除已有功能


## 2. 优先保证功能一致

APP开发目标：

优先级：

1. 功能完整
2. 页面完整
3. 数据正确
4. 交互正常
5. UI优化


不要为了视觉效果牺牲原有功能。


# 页面开发规范

开发或检查页面时：

必须对照：

1. 原小程序页面
2. 产品原型
3. 当前APP页面


检查：

- 页面是否存在
- 页面入口是否完整
- 页面跳转是否正常
- 按钮是否可点击
- 数据是否正确显示
- 空状态是否处理
- 加载状态是否处理
- 错误状态是否处理


如果发现页面缺失：

输出：

页面名称：
来源：
缺失内容：
影响范围：
建议方案：


# 功能测试规范

测试所有用户流程：

包括但不限于：

- 登录
- 注册
- 首页
- 列表
- 搜索
- 详情页
- 提交操作
- 上传功能
- 用户中心
- 设置
- 消息通知


发现Bug时：

不要直接修改。

先输出：

Bug名称：
复现步骤：
预期结果：
实际结果：
影响等级：


等级：

P0:
无法使用

P1:
核心功能异常

P2:
影响体验

P3:
优化建议


# 接口规范

所有接口检查：

- 请求地址
- 请求参数
- 返回数据
- 异常处理
- 登录状态
- Token处理


接口异常时：

输出：

接口名称：
接口地址：
调用页面：
错误信息：
解决建议：


# 修改代码规则

修改前：

必须说明：

1. 修改原因
2. 修改文件
3. 修改影响范围


修改后：

输出：

修改内容：
测试结果：
是否影响其他功能：


# 禁止事项

禁止：

- 自行删除功能
- 自行改变业务逻辑
- 修改接口协议
- 修改产品需求
- 添加没有需求的新功能


如果需求不明确：

先询问。


# 测试要求

每次开发完成后：

必须进行：

1. 页面检查
2. 功能流程测试
3. 接口测试
4. 回归测试


# 输出格式

所有任务完成后输出：

## 完成内容

-

## 页面检查

- 正常：
- 缺失：

## 功能检查

- 正常：
- Bug：

## 接口检查

- 正常：
- 异常：

## 待处理问题

-

## 建议下一步

-
