# Say Ring 1.0.19（1380）App Store 送审

2026-12-13，上海时间。用户在 1379 加入 TestFlight 后要求送审，并在送审后更新 `/down2`。

- 21:28，`git fetch --prune` 和 `git pull --ff-only` 后，干净工作树为 `68f65a958ca75b943b2212a1aed5886f7c4e6b0b`。从 1379 的运行源码提交 `97292b5b634daf0e44a56e0cc0500dedb260a661` 以来只有文档改动。1379 的静态检查、上海和 UTC 各 2,742 项回归及双端构建记录见 [1379 修改与测试记录](SAY-RING-PROFILE-SHOP-1379-20261213.md)。
- 21:28–21:29，用 `lib/main.dart` 和沿用的正式配置串行归档。App Store Connect 中 1379 为内部测试专用，正式送审包使用构建号 1380。核对版本 1.0.19、标识 `cn.saydian.ring`、团队 `W7SXQ4A226`、arm64 和最低 iOS 15.0。严格签名校验通过。
- 21:30–21:33，使用 `xcodebuild -exportArchive` 和正式 `Export-AppStore-upload.plist` 上传。在实际上传的 41,449,121 字节 IPA 中核对版本和分发签名，校验生产推送、调试权限、支付回跳和归档 UUID。SHA-256 为 `6b529a93c35201654cd62635b4da2d0b2c31ce43bfb388df91270b94317ca96f`。苹果接收时间 21:33:35。15 个供应商框架缺少 dSYM，与 1379 一致。实测证据存于本机 `build/ios-appstore-1380-20261213/`。
- 在 Mpcms Beijing 团队 Say Ring（6816549943）创建 1.0.19 草稿。写入简体中文更新说明，补充审核员的订单、商城和 R22 重连操作步骤。沿用已设置的审核员登录、联系方式及商店素材，刷新后确认更新说明、审核备注和手动发布均已保存。开发包测试记录以上一轮为准，尚无 1380 真机安装记录。
- 21:39–21:41，构建处理完成后按当前加密依赖和地区供应情况填写标准加密及法国未分发，状态变为「准备提交」。在 1.0.19 草稿选择 [1380](https://appstoreconnect.apple.com/teams/69a6de89-863e-47e3-e053-5b8c7c11a4d1/apps/6816549943/testflight/ios/29d3f3ed-2a30-4d46-97d0-5ac574a04f30) 并保存，回读手动发布已选中。审核草稿仅包含该 iOS 版本。完成最终提交后回读「已提交 1 个项目」和「等待审核」，[App Review 回执](https://appstoreconnect.apple.com/apps/6816549943/distribution/reviewsubmissions/details/f6c10f03-9047-4c26-bbb8-cb71f4381c3a) 与本机 `submission-proof.json` 均记录 1.0.19（1380）。

## 下载页

- 送审前核对 App Store 当前公开版本为 1.0.18（App Store Connect 构建 1366），中国区目录显示该版实际发布日期为 12 月 11 日 13:37。下载清单的公开发布日期仍为 11 月 23 日 22:03。
- 21:34，完整下载安卓 1.0.16（1337）公开安装包，HTTP 200、76,453,716 字节、SHA-256 与清单一致，`apksigner verify` 通过且证书与原公开安装包一致。
- 21:41:46，送审完成后在中国站「客服与更新 → Say Ring App 更新」只调整 `say_ring_app_update.publishedAt` 为 `2026-12-11T05:37:39Z`，对照苹果中国区公开目录。刷新 [下载页](https://app.saydian.cn/down2) 显示 12 月 11 日 13:37，iPhone 仍提供 App Store 的 1.0.18（1366），Android 仍提供已验证的 1.0.16（1337）。
- 21:42，公开清单逐字段比对，Say Ring 仅发布日期变化，其他三个产品清单一致。首次证据脚本的 Python 3.9 不接受 ISO 日期末尾的 `Z`，改为标准 UTC 偏移形式后只读复核通过。网页链接与正式包核验见 `down2-proof.json`。
