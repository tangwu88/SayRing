# 体验改版最新源码同步与安卓正式1387安装

2026-12-18用户要求同步本地并安装手机。已读AGENTS、handoff、修改索引、1374安装记录、体验改版/逐页索引与1385/1386/TestFlight记录、回归清单及复盘；status/remote/fetch成功，初始工作区干净，HEAD与跟踪远端均bee8bc65a0c5fcf3e8c02c979a526404635a42bf。新目标origin/codex/say-ring-experience-20261217=d5c92eedb147ce26614a6af5c9082b58ec4ec0dc，双方各6条独有提交。保留本机既有正式构建/安装历史，在干净树合并；仅docs/CHANGE-TEST-LOG.md有新增索引冲突，保留两边全部记录，非文档源码与目标树一致，无功能源码冲突。无reset/clean/强推，未修改远端产品实现。

当前唯一USB华为JAD_AL00，系统旧cn.saydian.ring=1.0.19（1374），lastUpdateTime=2026-12-15 16:01:28。按最新1.0.21源码构建1387，高于远端已记录1386。原正式证书、direct渠道、生产第一方API/JPush/商城配置沿用，runner由本机1374已验收脚本只替换目录/版号/构建号派生；签名保护脚本不改。E:/SayRing-android-1387-install-20261218存放Git外日志及制品，运行源码及SDK不作额外改动。

准备串行依赖、analyze、UTC/上海全量Flutter、Android Debug/原生JUnit与实际方法/依赖报告、Release/验签包体门禁，再核对唯一目标与活动状态，保留数据覆盖安装。Windows无Xcode，iOS Debug/Profile不可执行；不把Mac远端QA签名或真机记录当作本机正式证书/手机验收。卡片按本机账号环境保存，旧历史保留；本轮不触发运动测量、健康报告、真实订单/付款、发送分享、换号、解绑/重置、修改生产配置或部署网页。远端实付/外设/临床等未验事项仍待实际验证。

索引冲突合并后首轮diff --check发现EOF多余空行，已清除并保留全部内容；保护退出使runner尚未生成，后续启动找不到runner而未执行构建，补生成后重跑。没有因此修改产品源码。
