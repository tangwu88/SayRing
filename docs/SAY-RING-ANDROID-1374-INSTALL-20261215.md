# 最新源码1374正式构建与手机覆盖安装

2026-12-15用户明确要求安装最新版。已检查status/remote/fetch，工作区干净，HEAD=dfd99cea7e64327fa56f88f008d5b3ee11bcd3af；当前安卓跟踪分支d34768c，本地此前只同步尚未推送的22提交保留。开发目标origin/codex/say-ring-w8-w9-20261205=eff777c5da6969070970af82dbd9d83bb4fb3b42，全部非docs源码/配置/依赖锁与本地相同，无待合入的新代码。已读AGENTS、handoff、修改索引、12月14日本地同步记录、最新1373付款记录、原1358安装记录、回归清单及复盘。

唯一USB手机华为JAD_AL00，cn.saydian.ring现版1.0.16（1358），lastUpdateTime=2026-12-09 15:38:13。准备以原正式签名构建最新源码1.0.19（1374），保留direct渠道、生产第一方API/JPush/商城开关；1374高于已记录1373，构建配置显式指定，不用pubspec旧默认版号。runner由本机1358验收脚本仅替换目录、构建号和版本名称，签名保护脚本不改。产物/日志在Git外E:/SayRing-android-1374-install-20261215。

本轮不改产品源码/SDK/服务端或商店，不创建生产订单、不实付、不发起测量或分享；保留账号/绑定/本机及云端记录，覆盖安装不卸载、不重置。原发布的商城实付、W8/W9测量和iOS睡眠待验范围保持，不把自动测试或安装当作实物验收。Windows无Xcode，iOS Debug/Profile不可执行。依次准备依赖、analyze、UTC/上海完整Flutter、Android Debug/原生回归/Release及全部验签包体门禁，然后核对目标和安装回执；具体结果后附，不预记成功。

## 正式构建与完整验收

prepare依赖成功，按已提交的webview依赖锁恢复，未改pubspec或lock。analyze无问题（22.6秒）；UTC全量2658项（5分59秒）、Asia/Shanghai全量2658项（5分28秒）均通过。Android Debug成功（319.5秒），日志中的File modified during build缓存提示未导致退出，最终构建成功且Git运行源码无修改，不把该提示当作产品错误或删去日志。现有Kotlin/厂商编译提示保留。原生JUnit28份报告143项、失败/错误/跳过0；releaseRuntimeClasspath报告成功，包契约/CoolWear实际方法提取/U19生命周期/原生日志隐私Node共23项通过。原证书Release成功（615.2秒），全部verify门禁成功。

APK=E:/SayRing-android-1374-install-20261215/SayRing-1.0.19-1374-release.apk，77240889字节；SHA256=5d6e8dab313e93581bb2bf293a8f2def95f07daf501972177252f1e5db6899e0。原正式证书SHA256=81f35cc98e023821425fefaa0aa8dc998283baabc161b5f9f5ec1295ee8ce5de，cn.saydian.ring、1.0.19、1374、非debug，JPush生产资源、双ARM ABI和ZIP对齐门禁通过；临时android/key.properties不存在。43个ELF中原ARMv7 libDspConfig/libEcgAnaly仍4KB对齐，未声称所有应用市场16KB通过。制品/签名材料不入Git。

## 当前华为保留数据覆盖安装完成

安装前再次核对唯一USB华为，手机在蓝牙设置，Say Ring没有前台运动服务；正常打开旧App，仅检查界面没有结束测量/运动等活动标记，没有点击任何功能。Git外保存检查回执，不提交真实UI内容。核对APK SHA256后执行adb -s已确认目标 install -r，短暂显示华为认证页，随后安装进程返回Performing Streamed Install / Success；未操作或绕过密码/身份验证，没有要求用户发送密码。系统独立回读versionCode=1374、versionName=1.0.19、lastUpdateTime=2026-12-15 16:01:28，随后按包名启动并确认进程存在、MainActivity前台。保留数据覆盖，没有卸载、清数据、解绑/重置或切换账号。

最终仅新增本实施日志及索引；产品运行源码仍与eff777c一致。按安装交付流程准备将本地已有完整合并历史和本日志推回原SayRing安卓分支，不改main或其他产品。提交前再次fetch及diff --check；代码同步/安装不等于商城真实付款、W8W9物理测量或iOS实机问题通过。本轮无订单/支付/测量/分享写入、不部署后台或更新应用市场；Windows未执行iOS Debug/Profile，远端记录继续区分自动回归和实体待验。
