# 心血管微信分享及30岁以下评估排查

用户要求30岁以下能够估算，并让心血管报告与其他页面一样分享到微信。修改前status/remote/fetch成功，工作区干净，当前48fa72f1505081cde829be1690264de707520db9与当前跟踪分支一致；远端心血管分支388ae54已在本分支历史。已阅读AGENTS、handoff、最新1344记录、1335微信分享记录、回归清单与复盘。

## P2 分享入口不一致

点击心血管分享实际只调用ringSystemShare，安卓未复用其他报告已存在的原生微信链接卡片。改cardiovascular_health_page.dart为ringShareLink，保留同一建链请求、已选周期/报告核验、重试token及账号/页面有效性屏障；标题和简介不额外带健康数值，沿用现有微信错误及复制链接降级。iOS继续原系统分享通道。没有双入口、自动替用户发送、改服务端分享范围或公开私有报告。

调整现有跨平台两倍字号流程测试：Android断言shareWechatWebpage及正确url，iOS仍断言share/text，服务端发送仍无客户端snapshot、包含原周期/报告ID。测试均用合成数据；新代码尚未构建/安装，真实微信发送由用户本人确认。

## 年龄模型边界

当前服务端Framingham general CVD BMI模型仅允许30～74岁，年龄越界返回NOT_APPLICABLE及age_not_supported，并非仅前端隐藏。实际查阅官方10年模型说明及官方30年模型说明，后者适用于20～59岁，指标/期限不同，不能将年龄夹成30或直接放宽当前算法校验。已请求用户明确是否接受为20～29岁新增30年长期风险评估，或继续核查30岁以下心血管年龄的依据。当前未修改公式、年龄边界、授权、数据库或生产设置，待用户选择后继续。

官方来源：https://www.framinghamheartstudy.org/fhs-for-researchers/fhs-risk-functions/cardiovascular-disease-10-year-risk/ 与 https://www.framinghamheartstudy.org/fhs-for-researchers/fhs-risk-functions/cardiovascular-disease-30-year-risk/ 。工具首轮曾在Windows用通配路径及错误仓库目录搜索，随后改为正确目录配合-g并读取原实现，没有据失败读取修改文件。

## 用户确认及实现

用户已明确接受20～29岁使用30年长期风险，实际年龄满30但结果低于30显示＜30岁。新增CardioRisk期限解析、年轻人适用条件确认（不清楚不计算）、风险/生成/分享请求一致传递本次回答，页面不显示年轻人的虚构风险年龄，分享快照支持risk30yPercent。原30～74岁服务端对象及公式保持；共享web后台针对新期限显示正确标签。官方XLS只读校验/事实基线提取在服务器实施日志详述，非AI生成概率。

定向Flutter首次40项通过、analyze无问题；新增两项年轻资格未知/明确否流程与成人＜30结果显示回归，现42项通过。dart format完成。服务端首次typecheck发现共享Vue缺少cancer_history文案，已补齐对应输入及30年显示，保留失败日志。Windows通配路径/错误工作树读取失败无写入，改为显式路径。待完整回归、Android Debug/Release/原证书验签；本轮Windows无Xcode，不宣称iOS构建/实机微信发送通过。

## 最终验证与正式包

补查到年轻结果的分享预览原先只统计年龄/十年风险字段，会禁用仅30年结果的分享；已把risk30yPercent加入预览资格，首页也区分期限。适用条件对话框可滚动，320px/两倍字号测试覆盖未知不计算、明确否后计算、仅30年结果启用微信卡片、请求不含客户端snapshot；成人＜30显示保持可用。最后42项专项通过。首次final analyze提示map可用null-aware元素，已改成Dart null-aware写法，后续无问题。

最终代码完整检查串行通过：analyze无问题；UTC与Asia/Shanghai各2588项Flutter测试；Android Debug；原生testDebugUnitTest（142项、0失败/错误/跳过）和release依赖报告；原证书Release和全部包体验证。Debug288.2秒、Release573.6秒，现有Kotlin迁移/厂商R8提示没有新增失败。未重复扩大测试；先前完整UTC2588通过后，因补查分享预览和大字号对话框产生新改动，重新跑最终两时区门禁。

本机正式包：E:/SayRing-cardio-wechat-age-20261204/SayRing-1.0.16-1345-release.apk，76,667,192字节；SHA256=4d566d73430ef2ee480835cf0d778d345aaf1ce45796ca86fe9265680e754abf。package=cn.saydian.ring、versionName=1.0.16、versionCode=1345、非debug；证书SHA256=81f35cc98e023821425fefaa0aa8dc998283baabc161b5f9f5ec1295ee8ce5de，JPush production及ARMv7/64门禁通过；临时key.properties已删除。43个ELF中原ARMv7 libDspConfig/libEcgAnaly仍为4KB对齐的既有限制，未宣称所有商店16KB验收。构建产物/工作簿/私钥未入Git。

服务端实现ee2c421通过PR80完整CI，隔离health-screen真实PG新用例及授权/收费/分享流程通过，已合入main=d300d5ec51ba54a2a578e15ba1b915a8a95c35f2，线上部署另核对。无schema迁移、账户/绑定/测量数据清理及生产开关改变。此轮未更改真实会员年龄、未生成真实健康报告或替用户发送微信；手机当前版本未由本轮覆盖安装。Windows无Xcode，iOS二进制与本轮真机微信实际发送尚未验收，共享Dart页面和iOS系统分享路径已覆盖自动化回归。

## 服务端上线回执

2026-12-04晚，原CN自动发布因镜像慢速拉取达到60分钟上限；未跳过任何源码/实库门禁。用户批准同版恢复，直接终止命令被工具审批拦截而未执行；采用原有自然超时及已核验原始镜像导入流程完成恢复。Export47318181081导入成功，Deploy production47331347122的resolve/deploy均success。最终/health/ready与/global/health/ready均为d300d5ec51ba54a2a578e15ba1b915a8a95c35f2，公开分享页已实际返回risk30yPercent与30年期限说明。无真实报告/分享写入，不替用户发送微信，没有改会员年龄或病史、没有删除健康历史。App源码15aea1b和本次APK1345对应代码未再改变，本追加仅记录线上回执，不重编。手机尚未安装1345；iOS二进制及真人微信发送仍待验收。
