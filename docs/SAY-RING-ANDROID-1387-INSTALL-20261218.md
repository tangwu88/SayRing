# 体验改版最新源码同步与安卓正式1387安装

2026-12-18用户要求同步本地并安装手机。已读AGENTS、handoff、修改索引、1374安装记录、体验改版/逐页索引与1385/1386/TestFlight记录、回归清单及复盘；status/remote/fetch成功，初始工作区干净，HEAD与跟踪远端均bee8bc65a0c5fcf3e8c02c979a526404635a42bf。新目标origin/codex/say-ring-experience-20261217=d5c92eedb147ce26614a6af5c9082b58ec4ec0dc，双方各6条独有提交。保留本机既有正式构建/安装历史，在干净树合并；仅docs/CHANGE-TEST-LOG.md有新增索引冲突，保留两边全部记录，非文档源码与目标树一致，无功能源码冲突。无reset/clean/强推，未修改远端产品实现。

当前唯一USB华为JAD_AL00，系统旧cn.saydian.ring=1.0.19（1374），lastUpdateTime=2026-12-15 16:01:28。按最新1.0.21源码构建1387，高于远端已记录1386。原正式证书、direct渠道、生产第一方API/JPush/商城配置沿用，runner由本机1374已验收脚本只替换目录/版号/构建号派生；签名保护脚本不改。E:/SayRing-android-1387-install-20261218存放Git外日志及制品，运行源码及SDK不作额外改动。

准备串行依赖、analyze、UTC/上海全量Flutter、Android Debug/原生JUnit与实际方法/依赖报告、Release/验签包体门禁，再核对唯一目标与活动状态，保留数据覆盖安装。Windows无Xcode，iOS Debug/Profile不可执行；不把Mac远端QA签名或真机记录当作本机正式证书/手机验收。卡片按本机账号环境保存，旧历史保留；本轮不触发运动测量、健康报告、真实订单/付款、发送分享、换号、解绑/重置、修改生产配置或部署网页。远端实付/外设/临床等未验事项仍待实际验证。

索引冲突合并后首轮diff --check发现EOF多余空行，已清除并保留全部内容；保护退出使runner尚未生成，后续启动找不到runner而未执行构建，补生成后重跑。没有因此修改产品源码。

串行验证全部通过：依赖准备、flutter analyze无问题；TZ=UTC与Asia/Shanghai全量Flutter各2753项通过；Android Debug构建成功；原生JUnit 150项、Node实际接入/隐私等23项通过；正式Release成功（Gradle 10m2s）。正式签名保护、包名/版号、非调试属性、生产JPush、双ABI及zipalign检查通过；临时android/key.properties已清理。43个ELF中两个既有armeabi-v7a供应商库libDspConfig.so/libEcgAnaly.so仍为4KB对齐，未据此声称完整16KB上架验收。

制品：E:/SayRing-android-1387-install-20261218/SayRing-1.0.21-1387-release.apk，77585273字节；SHA256=EE62E66506E31737145EFB496B287C46A25916A46E17DF050649AFCD87BCD653；正式证书SHA256=81f35cc98e023821425fefaa0aa8dc998283baabc161b5f9f5ec1295ee8ce5de。制品与详细日志均在Git外。再次fetch成功，目标分支仍d5c92ee、Android跟踪远端仍bee8bc6；已合并源码553eae8，未出现新增远端变更。

安装前仅见唯一指定USB手机；没有Say Ring前台运动/测量服务。已发起adb install -r保留数据覆盖安装，目前锁屏AOD遮挡系统确认，仍读回1374；已请求本人解锁及完成系统安装验证，不代输密码，不卸载/清数据。安装和启动最终读回待本人确认后补记。

本人回复已安装后，adb安装进程返回Success（exit 0）；系统读回cn.saydian.ring versionName=1.0.21、versionCode=1387，lastUpdateTime=2026-12-18 15:26:24。通过正常Launcher启动后进程存在，前台为cn.saydian.ring/cc.saidian.saydian_app.MainActivity，完成正式包版本/启动核验。安装使用-r，未卸载、清数据、换号、解绑或重置。仅验证安装和启动，不将连接/测量/订单等本轮未执行的真机功能标记为通过。
