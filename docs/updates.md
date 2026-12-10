# 发布应用内更新

应用从 GitHub 的最新正式 Release 获取更新。每个支持应用内更新的版本需要同时提供正式 DMG 和 `appcast.xml`。订阅指向该版本标签下的固定下载地址，更新归档和订阅都使用 Sparkle Ed25519 签名。

## 生成并验证发布附件

1. 在仓库根目录更新 `Info.plist` 的 `CFBundleShortVersionString` 和 `CFBundleVersion`。前者对应 Git 标签（如 `v1.5.0`），后者是每次发布都要递增的构建号。
2. 在维护者的 Apple Silicon Mac 上构建正式版。脚本会下载项目锁定的 Sparkle 工具链、生成 DMG 并校验映像。

   ```sh
   ./scripts/build-dmg.sh
   ```

3. 签署刚生成的 DMG 并生成订阅。将示例版本号换为本次版本号。可在末尾附上 Markdown 更新说明文件的路径，内容会嵌入订阅。

   ```sh
   ./scripts/sign-update.sh dist/release/Cultivate-1.5.0-macOS-arm64.dmg
   ```

   签名脚本从钥匙串获取本应用的密钥，检查应用公钥、DMG 签名、订阅签名、构建号和下载信息。验证通过后，将 `appcast.xml` 写入本次 DMG 所在目录。
4. 创建 GitHub Release 草稿，标签为 `v<CFBundleShortVersionString>`。上传该 DMG 和同批生成的 `appcast.xml`，然后发布为最新正式版本。两份文件配对使用；如重新构建了 DMG，需重新生成订阅。

固定订阅地址为 [最新正式 Release 的 appcast.xml](https://github.com/Huan-Xee/cultivate/releases/latest/download/appcast.xml)。签名脚本只写本地文件。现有用户从已有更新器的版本升级时会安装这份 DMG 中的应用。

## 维护签名密钥

公钥在 `Info.plist` 的 `SUPublicEDKey` 中。与它对应的私钥保存在维护 Mac 的登录钥匙串，服务为 `https://sparkle-project.org`，账户为 `local.shengzhang.Growth`。后续官方版本沿用这把密钥。换维护机器前请安全备份或迁移原密钥；仅有公钥无法签署能让已安装版本接受的更新。独立 fork 应为自己的应用标识、更新地址和发布渠道配置独立密钥。[Sparkle 密钥与签名文档](https://sparkle-project.org/documentation/#eddsa-ed25519-signatures)

发布工具随 SwiftPM 的 Sparkle 二进制包提供，默认路径为 `.build/artifacts/sparkle/Sparkle/bin`。如用官方相同版本的独立分发包，可用 `SPARKLE_BIN` 指向其 `bin` 目录。
