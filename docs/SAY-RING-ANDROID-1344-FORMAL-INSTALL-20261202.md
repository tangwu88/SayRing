# 最新代码1344正式包与当前手机安装

用户在只读检查后要求同步代码，再要求安装到当前手机。本轮仅为已同步的运行代码构建正式版并保留数据覆盖安装，不修改产品功能/后端配置或发布应用市场。

## 基线及准备

- 本地E:/SayRing-market-release-20261005从d3dffeda3148e64da0c2a92f69608e179adeac74干净快进至origin/codex/say-ring-cardiovascular-health-20261201=388ae5431c741bd1ba52453090c08741295c6cad，共8提交，无冲突、不丢历史。安装前status/remote/fetch再次核对，远端目标不变。读取AGENTS、INTERNATIONAL-HANDOFF、修改索引、1344实施记录、回归清单与复盘。
- 当前唯一USB华为JAD_AL00，系统读回旧版1.0.16（1337）、lastUpdateTime=2026-11-28 11:47:57。工作区旧APK是11月28日构建，不能用旧文件冒充新代码；未安装旧包或另机QA包。
- 采用本机原正式签名流程，构建1.0.16（1344）direct渠道，保留既有生产API/JPush/商城编译参数。当前原生渠道默认direct，不使用新合入的Google Play渠道参数；不修改签名材料或原保护脚本，临时key.properties按原脚本回收。
- 专用Git外目录E:/SayRing-android-1344-formal-20261202保留脚本/日志/产物。由既有1337任务runner派生当前目录及1344版本，native阶段改为执行:testDebugUnitTest与releaseRuntimeClasspath依赖报告。沿用已存在的Git外JUnit init脚本，仅补测试依赖，不改应用运行源码/供应商SDK。

## 验证与边界

- 串行prepare（flutter pub get）、analyze、UTC与Asia/Shanghai全量Flutter、Android Debug、原生单测/依赖、原证书正式Release、manifest/ABI/对齐/验签门禁。每阶段保存独立日志，失败立即中止，不回退旧APK。
- Windows不能执行iOS构建；远端文档的iOS/其他手机QA证据不作为本机正式包安装证明。不自动生成/分享健康报告、调用模型或发送回应，不解绑/重置/清数据；最终安装版本以目标手机系统实际读回为准。
- 当前构建尚未完成，后续追加真实检查和安装结果，不预记通过。

## 本机门禁进度

- prepare依赖同步成功；flutter analyze --no-pub无问题（82.0秒）。UTC全量2586项通过（5分57秒）；Asia/Shanghai全量2586项通过（5分20秒）。没有以远端QA记录替代本次运行。
- Android Debug成功，assembleDebug约305.4秒；:app:testDebugUnitTest及releaseRuntimeClasspath依赖报告成功（Gradle约3分32秒）。既有Kotlin插件迁移/过时API警告保留，没有扩大范围升级SDK。正式Release仍在执行，最终签名和安装另记。

## 正式包与安装完成

- 28份JUnit报告独立汇总142项原生测试，失败0、跳过0。正式Release成功，assembleRelease约576.2秒。初次verify沿用旧runner的full-native.log名称，而当前日志实际是native.log，导致ABI步骤找不到报告而停止；verify.log保留失败。更正Git外runner的报告路径后只重跑验包，verify-final.log全部通过，没有重建/换用旧APK或改SDK以绕过门禁。
- apksigner实际核实原正式证书SHA256=81f35cc98e023821425fefaa0aa8dc998283baabc161b5f9f5ec1295ee8ce5de；包名cn.saydian.ring，版本1.0.16、1344且非debuggable；生产API/JPush manifest、双ARM ABI和ZIP对齐检查通过。既有ARMv7 libDspConfig.so/libEcgAnaly.so 4KB ELF例外仍在，不声称所有市场16KB要求通过。临时android/key.properties不存在。
- APK：E:/SayRing-android-1344-formal-20261202/SayRing-1.0.16-1344-release.apk，76650812字节，SHA256=e8ee07a7311c426cc531a01e5eea03ea1222faf973320b61e79faaf5a8f9cb56。安装前再次核对同一SHA256及唯一USB目标，不上传构建/签名材料到Git。
- adb install -r保留数据覆盖安装；手机锁屏遮住安装页，用户本人完成解锁及华为安全验证并回复已安装。安装进程返回Performing Streamed Install / Success；系统独立读回versionCode=1344、versionName=1.0.16、lastUpdateTime=2026-12-02 14:48:06，确认当前JAD手机正式版安装完成。
- 没有卸载/清数据/解绑/重置戒指、切换账号或操作真实报告/回应。没有将安装成功作为新心血管算法、供应商调用、其他手机或iOS实测通过。未上传后台更新清单、Google Play或App Store。
- 最终git diff --check通过，运行源码保持388ae54，仅提交本日志和索引。fetch核实新功能分支仍388ae54、当前分支远端仍d3dffed；仅以非强推同步当前SayRing分支，保留8个已接收提交，不改落后的main或其他产品仓库。
