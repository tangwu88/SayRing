# 最新W8/W9代码同步、安卓1358正式构建与手机安装

用户要求同步最新代码并安装当前手机。修改前已读AGENTS（含远端新增W8/W9首页例外及按实际能力测量规则）、INTERNATIONAL-HANDOFF、最新修改索引/1348记录/W8W9最新记录、回归清单及复盘。status/remote/fetch成功，本地干净3050f57919dbbde9f7ff906709d186546a2da9b5，当前跟踪远端一致；新目标origin/codex/say-ring-w8-w9-20261205=009c78a2cf665a0335187e1a59f221c99a4b04fb。本地额外1条1348安装记录，远端8提交，不能快进；在干净工作区合并保留双方历史，无强推/覆盖。未修改产品源码、服务端或供应商设置。

唯一USB华为JAD_AL00，现版cn.saydian.ring=1.0.16（1348），lastUpdateTime=2026-12-07 12:00:24。本轮保留数据覆盖安装，不卸载/解绑/重置/换账号，不主动测量或分享。构建1.0.16（1358），高于远端记录的1357；沿用原正式证书、direct渠道、生产API/JPush/商城参数，构建脚本由本机1348已验收runner仅替换任务路径和构建号派生，签名保护脚本不改。任务日志/制品目录E:/SayRing-android-1358-install-20261209，产物及密钥均不提交Git。

## 门禁及待验收

准备串行依赖、analyze、两时区全量Flutter、Android Debug/原生测试与依赖/正式Release/验签及包体检查，然后再次核对唯一目标、安装前无真实运动测量、APK哈希及实际手机版本。Windows不能执行iOS Debug/Profile；远端真机记录不作为本机验收。最新分支仍披露W9 Pro新ECG保存及W8血压/ECG实体测量待验，本轮安装不将这些改记通过；保留原始数据及能力门禁。

依赖首轮flutter pub get网络TLS握手中断，未进入分析/编译。pubspec及lock与原1348相同，改用相同PUB_CACHE的flutter pub get --offline成功，未升级/替换依赖；final-prepare.log保留失败，prepare-offline.log留成功证据。

## 全量门禁和正式包

离线依赖恢复后，analyze无问题（76.0秒）；UTC完整2605项（6分59秒）、Asia/Shanghai完整2605项（5分01秒）均通过。Android Debug通过（271.0秒）；原生JUnit28份报告142项，失败/错误/跳过均0，releaseRuntimeClasspath报告通过，client_package_contract/CoolWear实际方法提取/U19生命周期/原生日志隐私共23项Node测试通过。Release成功（504.5秒）；完整verify通过，没有新增门禁失败；既有Kotlin和厂商编译提示保留，不升级依赖或供应商SDK。

APK=E:/SayRing-android-1358-install-20261209/SayRing-1.0.16-1358-release.apk，76847416字节，SHA256=915ca3cbfd23d94e8d4e4f5930c844fe67948d8ac5e3324687437e94d664da39。apksigner原正式证书SHA256=81f35cc98e023821425fefaa0aa8dc998283baabc161b5f9f5ec1295ee8ce5de；cn.saydian.ring、1.0.16、1358、非debug，JPush生产配置、双ARM/ZIP对齐和资源门禁通过，临时key.properties不存在。原ARMv7 libDspConfig/libEcgAnaly 4KB ELF例外不变，不宣称全部市场16KB验收。

## 保留数据覆盖安装成功

再次核对唯一USB华为与1348旧版。安装前Say Ring没有运行的前台运动服务，前台为另一应用/锁屏，未主动进入任何测量或启动运动。核对APK SHA256后执行adb -s目标 install -r，华为确认被锁屏遮住，用户本人解锁确认并回复已安装。install.log返回Performing Streamed Install / Success；系统独立读回versionCode=1358、versionName=1.0.16、lastUpdateTime=2026-12-09 15:38:13，随后启动Say Ring，MainActivity前台和进程存在。无卸载、清数据、解绑、重置、换账号或代为测量/发送真实分享。

提交前fetch发现W8/W9远端从009c78a前进到dee725f78595d000f7e1e206c42929651f6fd4fa，新增仅iOS App Store 1358构建/上传文档，运行源码无变化。该文档随后合入保留全部历史，不重建相同源码APK；Android仍1.0.16（1358），远端iOS的1.0.17（1358）是另一平台产物。后续只将显式日志和索引及本轮已合并历史推回当前SayRing安卓分支，不改旧main、不提交制品/凭据、不发布后台下载清单或应用市场。

Windows无Xcode，本轮iOS Debug/Profile不可执行。未以此次安装证明W8/W9实体测量、心电新记录保存或其他客户机问题已通过；保持远端待验披露和实际能力校验。未改变服务端、健康数据、历史/云端上传边界或隐私同意。
