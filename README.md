# 云藏 iPhone 版（自动填充）

让云藏的密码在 iPhone 上实现**系统级自动填充**：在任意 App 或 Safari 的账号/密码框点一下，键盘上方直接给出云藏里的账号，点选即自动填入。

## 原理

- 主 App 用你的邮箱+主密码登录云藏，在**本机**解密所有登录条目，把「域名→账号→密码」写进 App Group 共享容器，并向系统注册凭据标识（只有域名和用户名，不含密码）。
- 凭据提供程序扩展从共享容器读取已解密的密码，供系统自动填充。**扩展不解密、不联网**，所以填充免密（解锁一次后即可，直到你点「清除」或重装）。
- 主密码只用于本地派生密钥，**从不上传、也不存到本机**；服务端仍是零知识，代码零改动。
- 域匹配：按条目网址的 hostname 精确匹配（与浏览器导入的那批数据一致）。

## 构建（本机 Windows 编不了 iOS，走 GitHub Actions）

工程 push 到 GitHub 后，Actions 会自动：
1. 先跑加密一致性验证——用云藏 `crypto.js` 生成的黄金向量校验 Swift 的 Argon2id/HKDF/SHA256/AES-GCM 实现，逐字节一致才继续；
2. 用 XcodeGen 生成工程、编译主 App + 凭据扩展、打包成未签名 IPA。

在 Actions 运行的 artifact `Yuncang-unsigned` 里下载 `Yuncang.ipa`。

> 构建状态：已验证通过（2026-12-15）。加密一致性校验 `ALL_CRYPTO_VECTORS_PASS`，主 App（202 KB）+ 凭据扩展（109 KB）均已打入 IPA。已下载的成品存于本目录 `交付/云藏-未签名-20261215.ipa`。

## 安装到 iPhone（SideStore 免费账号自签）

和墨阅完全一样的流程：

1. iPhone 上装好 SideStore（首次需电脑配合 iloader 放配对文件，之后手机自己续签）。
2. 把 `Yuncang.ipa` 传到手机（AirDrop / 文件 App / SideStore 来源）。
3. SideStore → 我的 App → 安装该 IPA。
4. 首次打开 App → 填服务器地址（默认 `http://192.168.2.112:8088`）、邮箱、主密码 → 点「解锁并同步到自动填充」。
5. 去 **设置 → 通用 → 自动填充与密码** → 打开「自动填充密码」→ 勾选「云藏密码」。
6. 在任意登录框点一下，键盘上方应出现云藏的账号建议，点选即填入。

> 注意：免费 Apple 账号自签最多同时装 3 个 App（含 SideStore 自己），7 天到期由 SideStore 后台自动续签。若账号槽位已满，需先卸载一个，或用 LiveContainer。

## 更新

- 服务端密码有增删：在主 App 里重新点一次「解锁并同步」即可刷新。
- App 壳本身改动：重新构建 IPA，用 SideStore 覆盖安装（数据都在服务端，不丢）。

## 工程结构

```
Yuncang/            主 App（SwiftUI 解锁界面）
  Services/
    VaultAPI.swift      服务端 REST 客户端
    VaultCrypto.swift   零知识加密（与 web/js/crypto.js 同构）
    VaultUnlocker.swift 登录解锁 + 同步凭据
  Views/ContentView.swift
Shared/              主 App 与扩展共享（App Group）
  SharedStore.swift            凭据读写
  CredentialIdentityRegistrar  系统凭据标识注册
YuncangAutoFill/     凭据提供程序扩展（自动填充核心）
CryptoCheck/         加密一致性验证包（CI 编译前运行）
project.yml          XcodeGen 配置
```
