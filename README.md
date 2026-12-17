# Netcatty Mobile

> 这是 pandablin 的 Android / iOS 定制分支，基于 [wxte/Netcatty-mobile](https://github.com/wxte/Netcatty-mobile)（其上游为 [kmh1145/Netcatty-mobile](https://github.com/kmh1145/Netcatty-mobile)）。持续同步上游功能，并保留本分支的命令分组、自有 GitHub OAuth、同步兼容性和安全修复。安装包见本仓库 [Releases](https://github.com/pandablin/Netcatty-mobile/releases)，每个版本的改动见 [docs/releases](docs/releases)。

### 本分支保留的定制

- 手机端按桌面命令分组折叠显示，保留分组、命令和编辑元数据。
- 构建时配置自有 GitHub OAuth 应用，CI 使用仓库公开变量，不内置第三方默认 Client ID。
- 保留桌面端同步字段和删除信息、空目录检查、响应大小限制、加密参数及 SFTP 文件名校验。
- 保留终端手动复制粘贴，同时限制远程终端默认读取系统剪贴板。
- 安卓测试包名称为 **Netcatty**，沿用此前测试包的安装身份和签名；[1.10.0 更新说明](docs/releases/v1.10.0.md)列出本轮合入内容。

### 保留的上游优化

- **连接**：修复连接瞬间失败时 Android 闪退（上游 #38 #40）；IPv6 地址与 HTTP / SOCKS5 代理握手修正。
- **私钥**：加密私钥未保存口令时弹窗输入，可保存到钥匙串；解密在后台进行（上游 #41）。
- **终端**：可设置点击终端是否弹出键盘，翻看历史时不再跳回底部（上游 #36）；输入法联想词可正常选择、候选栏不再闪烁；中文等多字节字符不再因分包显示乱码；键盘弹出时终端不再抖动；Telnet 协商修正。
- **保险库**：首次打开与保存主机不再卡顿；修复重复弹窗与修改被覆盖（上游 #38）；已连接主机显示状态点；系统图标去掉彩色边框。
- **同步**：加解密移到后台线程并缓存派生密钥；Gist 使用 ETag 增量检查；修正同步文件大小判断；SSH 连接不再触发同步上传。
- **进程管理**：性能监控里展开 CPU / 内存可看占用最高的进程；完整进程页支持搜索、按 CPU / 内存 / PID / 名称 / 用户排序、暂停 / 继续 / 结束 / 强制结束和调整优先级（参考桌面版系统管理）。
- **网络详情**：性能监控的网络卡片可展开查看吞吐最高的端口和来源 IP；完整的「网络连接」页按端口、来源 IP、单条连接查看实时收发速率和对应进程，可筛选入站 / 出站、按吞吐或连接数排序、搜索、复制 IP。
- **灵动岛**：切到后台时显示连接、时长和最近命令；Catty 处理中时显示进度，回答完成、出错或等你确认命令时弹出提醒并响铃（可选用定位保持后台，让灵动岛在后台实时更新；不开时用系统通知提醒）。
- **其他**：iOS 图标去黑框；启动屏跟随系统深浅色；性能监控按需采样。推送到 main 会运行 CI，新版本通过检查后自动发布。

### 上游 #58 合入的功能

- **终端缓冲区搜索与关键字高亮**。在终端菜单中搜索最近 10,000 行，支持大小写、正则和上/下跳转。在「设置 → 终端与连接」中管理关键字高亮规则。
- **SSH 密钥生成**。可在手机端生成 Ed25519 或 RSA 密钥对，并保存到加密保险库。
- **主机状态**。可选开启已保存主机的 TCP 延迟探测，默认关闭。主机菜单可复制不含凭据的连接信息。
- **SFTP**。支持图片、日志和 PDF 预览，并按主机保存目录书签与最近访问路径。

Netcatty 的 Android / iOS 移动端实现：一个面向服务器管理、SSH 终端、SFTP 文件管理和远程运维的开源工作台。

项目延续桌面版 Netcatty 的深色工作台设计、Vault 数据模型和 `netcatty-vault.json` 加密同步格式，并针对触屏、多任务、移动文件系统和系统安全存储重新实现交互。

[![Mobile CI](https://github.com/pandablin/Netcatty-mobile/actions/workflows/mobile.yml/badge.svg)](https://github.com/pandablin/Netcatty-mobile/actions/workflows/mobile.yml)
[Releases](https://github.com/pandablin/Netcatty-mobile/releases)
[![License](https://img.shields.io/github/license/pandablin/Netcatty-mobile)](LICENSE)

## 软件特色

- **完整的移动连接管理**：可直接在手机上新增和编辑 SSH、Telnet 连接，配置密码、私钥、私钥口令、跳板机、HTTP/SOCKS5 代理、启动命令、环境变量、保活和连接超时。
- **为触屏设计的终端**：支持同一服务器多个标签页、拖动排序、分屏、全屏、可调文本选区与复制、中文输入、系统安全键盘、可作用于软键盘的 Ctrl/Alt/Shift、自定义快捷键、画中画、连接终止和 Android 前台服务保活。
- **单栏 / 双栏 SFTP**：按场景切换完整宽度单栏或跨设备双栏；两侧可独立选择服务器或手机目录，支持跨服务器传输、上传、下载、分享、重命名、删除、目录书签、图片/流式日志/PDF/文本预览与编辑及实时传输进度。大文件全程流式处理，并针对 iOS 调整了并发与界面刷新频率。
- **系统管理面板**：在终端内集中管理远程进程、Docker 容器与镜像、Docker Compose 项目、systemd/OpenRC 服务、Caddy 和 tmux 会话。
- **服务器状态一目了然**：连接后自动识别系统和发行版图标，可查看 CPU、内存、磁盘、网络吞吐、负载与运行时间。
- **与桌面端兼容的保险库**：支持 WebDAV、GitHub OAuth/Gist 和 S3 云同步，可选开启自动同步；手动同步统一为一个“立即同步”入口，并使用与桌面端一致的 base/local/remote 三方合并、删除墓碑与写入前版本校验，避免 PC 已删除的主机和密钥被手机旧数据重新上传。
- **完整中英文界面**：可在设置中切换中文或英文，界面文案覆盖由自动化测试持续检查。
- **安全优先**：密码、私钥、同步主密码和 API Key 分别保存到 Android Keystore / iOS Keychain；云端保险库采用 PBKDF2-SHA256 与 AES-256-GCM 加密。
- **高度可定制**：网格、列表、树形三种主机视图，浅色/深色主题库，命令片段、可排序的终端快捷键，以及支持全局/仅终端范围、不透明度和九宫格对齐的自定义背景图片。
- **内置更新检查**：设置页检查本仓库已发布的 Release（包括预发布、不含草稿），并打开本仓库对应版本的下载页面。源码与安卓定制包均来自 [pandablin/Netcatty-mobile](https://github.com/pandablin/Netcatty-mobile)。

## 特色功能预览

### 画中画终端

<p align="center">
  <img src="docs/images/terminal-pip.jpg" width="720" alt="画中画终端">
</p>

将终端缩小为系统画中画窗口，在查看其他页面或切换应用时仍能观察 SSH 输出。Android 展示实时 Flutter 终端画面，iOS 通过原生文本帧保持文字清晰和方向正确。画中画也能提高会话在多任务场景中的可见性，但不会绕过移动系统本身的后台网络限制。

<table>
  <tr>
    <td align="center" width="50%">
      <img src="docs/images/system-management.jpg" width="280" alt="系统管理面板"><br>
      <sub>系统管理：进程、Docker、Compose 与 tmux 三合一工作台</sub>
    </td>
    <td align="center" width="50%">
      <img src="docs/images/performance-monitor.jpg" width="280" alt="服务器性能监控面板"><br>
      <sub>性能监控：CPU、内存、磁盘、网络、负载与运行时间</sub>
    </td>
  </tr>
</table>

- **系统管理面板**直接复用当前 SSH 会话，可搜索、筛选和操作远程进程，管理 Docker 容器、镜像、Compose 项目、systemd/OpenRC 服务和 Caddy 反向代理，并创建或重新连接 tmux Session。危险操作会先进行二次确认。
- **性能监控面板**连接后自动识别操作系统、发行版、主机名和内核，以卡片形式实时呈现资源占用和网络吞吐，不需要在多个命令之间来回切换。

## 更多界面

<table>
  <tr>
    <td align="center" width="50%">
      <img src="docs/images/vault-grid.jpg" width="280" alt="服务器网格视图"><br>
      <sub>服务器网格视图：搜索、分组与系统图标</sub>
    </td>
    <td align="center" width="50%">
      <img src="docs/images/vault-tree.jpg" width="280" alt="服务器树形视图"><br>
      <sub>服务器树形视图：按分组展开连接</sub>
    </td>
  </tr>
  <tr>
    <td align="center">
      <img src="docs/images/ssh-keys.jpg" width="280" alt="SSH 密钥管理"><br>
      <sub>SSH 密钥管理：移动端独立维护私钥</sub>
    </td>
    <td align="center">
      <img src="docs/images/themes.jpg" width="280" alt="主题选择器"><br>
      <sub>主题系统：搜索、预览并切换 50+ 套主题</sub>
    </td>
  </tr>
  <tr>
    <td align="center">
      <img src="docs/images/snippets.jpg" width="280" alt="命令片段"><br>
      <sub>命令片段：保存常用命令并发送到终端</sub>
    </td>
    <td align="center">
      <img src="docs/images/vault-list.jpg" width="280" alt="服务器列表视图"><br>
      <sub>服务器列表视图：在窄屏上快速浏览和操作</sub>
    </td>
  </tr>
</table>

> 截图中的连接信息已经脱敏；仓库不保存真实主机地址、账号、Token、私钥或签名文件。

## 功能概览

### 保险库与连接

- 主机搜索、标签筛选和自定义分组
- 网格、列表、树形三种视图
- SSH 密码、OpenSSH/PEM 私钥、私钥口令和 keyboard-interactive/MFA
- 跳板机、HTTP/SOCKS5 代理、本地转发和动态 SOCKS5 转发
- 主机密钥算法与 SHA-256 指纹确认
- SSH 连接后识别 Linux 发行版、macOS、FreeBSD、主机名和内核
- SSH 密钥、代理配置与命令片段管理
- 桌面端解密 JSON 导入和完整保险库 JSON 导出

### 终端

- 多会话标签；重复点击同一服务器也会创建独立标签，并支持长按拖动调整顺序
- 建连等待弹窗可主动终止连接，取消后同步释放已经创建的网络与 SSH 资源
- 标签关闭二次确认、横向/纵向分屏和终端全屏
- 10,000 行回滚、中文输入、文本选择、拖动选区与系统剪贴板复制
- `Esc`、`Alt`、`Ctrl`、`Shift`、`Tab`、方向键、`Home`、`End`、粘贴等默认触控键
- 自定义快捷键、排序和自动换行布局
- 性能监控、Catty Agent、端口转发和系统管理入口
- Android 画中画显示实时 Flutter 终端；iOS 画中画显示终端文本帧

### SFTP 与手机文件

- 单栏 / 双栏布局一键切换；双栏可独立选择任意已连接 SSH 会话或手机目录
- 服务器到服务器递归传输：同服务器优先内部复制/移动；不同服务器优先 SFTP 直传，不满足直连或认证条件时，经确认改用手机中转
- 文件和目录的上传、下载、分享、重命名、删除与新建，支持修改 Unix 权限和复制完整路径
- 可从远程目录一键跳转到对应 SSH 终端，并自动执行安全转义后的 `cd`
- 长按文件或通过“更多 → 多选”批量选择文件/目录，支持同服务器复制、剪切、粘贴和跨设备移动；移动确认后才执行，传输失败时保留源文件，同名冲突不会直接覆盖
- 多选压缩：服务器侧支持 TAR.GZ / ZIP（需安装 tar / zip）；手机侧流式生成 ZIP（暂不支持 ZIP64，单文件及整个压缩包须小于 4 GiB）
- 远程文本文件编辑支持与正文同步缩放的行号、自动换行、双指缩放字体、撤销/重做、未保存修改提示和代码高亮；可在打开的文件中按普通文本、全词或正则表达式搜索，支持区分大小写及上/下匹配导航；高亮可在设置中关闭，超过 20 万字符时自动暂停高亮
- 远程压缩文件可通过“解压缩”菜单在服务器上解压到新目录，支持 ZIP、TAR、TGZ、TAR.GZ、TAR.BZ2、TAR.XZ、7z、RAR（需服务器安装对应工具）；手机文件不提供此操作
- 显示传输百分比、已传输/总大小和实时速度
- 服务器直传使用源服务器已有的默认 SSH 密钥及可信主机指纹，不上传手机密码/私钥；需源端安装 OpenSSH `sftp`、目标端支持执行 `mv -nT`。手机代理/跳板机配置不自动迁移到服务器，直传受限时可选择手机中转。服务器内部操作不预扫描整个目录大小，显示操作阶段；大文件复制可读取目标临时文件大小显示进度
- Android 通过 Storage Access Framework 挂载用户选择的目录并持久保存权限
- iOS 使用“文件”App 中的“我的 iPhone/iPad > Netcatty”目录

### 系统管理

- **性能监控**：SSH 连接建立后即开始采集并缓存数据；点击 CPU、内存和根分区卡片可通过过渡动画展开每核心占用/CPU 型号、内存与 Swap、各挂载分区使用详情；CPU 和内存详情列出占用最高的 5 个进程（CPU 为最近一个采样周期的实时占用，与 top 一致按单核百分比计算），可进入完整进程页搜索、排序和结束进程；网络区展示带时间轴的最近约 3 分钟吞吐曲线，按住或拖动可查看具体采样时间与收发速度，并显示累计收发流量和已建立 TCP 连接数（累计值来自服务器网络接口，不是当前 SSH 会话流量）。
- **进程**：搜索和排序，查看 CPU/内存、PPID、状态、运行时间、RSS/VSZ；支持 STOP、CONT、TERM、KILL 和 renice。
- **Docker**：容器与镜像搜索/筛选，start、stop、restart、pause、resume、kill、删除、日志和进入容器终端；权限不足时支持 sudo 回退。
- **Compose**：发现 Compose 项目，执行启动、停止、重启、拉取镜像、重建、查看日志和删除。
- **服务**：自动识别 systemd 或 OpenRC，搜索并按状态筛选服务，执行启动、停止、重启和开机自启管理。
- **Caddy**：检测 Caddy 安装与版本，直接在主 Caddyfile 中新增、编辑或删除带清晰标记的反向代理站点；保存前校验完整配置，重载失败自动回滚，并保留用户已有配置。
- **tmux**：查看版本、Session、Window 和 Client，新建 Session，并可从已保存片段选择启动命令。

### 云同步与安全

- WebDAV、GitHub OAuth Device Flow / 私有 Gist 与 S3
- 可选自动同步：本地修改防抖同步、启动/回到前台刷新及周期云端检查
- 手动操作只保留“立即同步”，与自动同步共用桌面端同款三方合并流程
- 本地加密保存上次成功同步基线，严格识别新增、修改和删除；删除墓碑会继续传递给尚无基线的设备
- 兼容桌面端 `netcatty-vault.json` 加密格式及 v2 收敛同步数据，WebDAV、GitHub Gist、S3 均保持删除记录与未知字段
- PBKDF2-HMAC-SHA256 600,000 次派生，AES-256-GCM 认证加密
- 本地普通偏好设置不保存密码、私钥、同步密码、Token 或 API Key
- Android 禁用明文网络和系统备份；iOS 凭据使用设备 Keychain
- **Catty Agent 可以像桌面版一样自己处理问题**：调用工具在服务器上执行命令、读取结果、继续排查，直到给出结论或完成任务；命令走同一 SSH 连接上的独立执行通道，不影响当前终端。执行权限可切换为「仅建议 / 每步确认 / 只读自动（默认）/ 完全自动」，删除、格式化、重启等高危命令在任何模式下都要确认，每步命令和输出都可查看。
- Catty Agent 支持流式聊天与停止、多服务商/模型切换、自动拉取模型和思考强度；面板可拖动至全屏，聊天历史本机保存，长对话自动摘要。可控制终端输出上传、预览上下文、隐藏身份和脱敏；命令确认后在当前终端执行，输出可预览后交给 AI 分析。首次使用有风险提示，新增配置和历史不进入云同步。[使用与安全边界](docs/AI_ASSISTANT.md)
- 自定义背景图片保存在 App 管理目录并使用可迁移引用，iOS 更新或重新签名后可自动重新定位旧图片
- 在设置页手动检查本仓库的更新，也可以开启启动时检查

## 平台差异

| 能力 | Android | iOS |
| --- | --- | --- |
| SSH / Telnet / 多标签终端 | 支持 | 支持 |
| 后台连接 | 前台服务通知保活 | 受 iOS 系统后台策略限制，提供短暂后台收尾与画中画 |
| 画中画 | 实时 Flutter 终端画面 | 原生渲染终端文本帧 |
| 手机文件 | SAF 挂载任意授权目录 | “文件”App 内的 Netcatty App 文件夹 |
| 安装包 | 签名 APK | 可重签的无签名 IPA |

移动系统无法原样运行桌面版的本地 PTY、串口、Eternal Terminal、Electron 插件沙箱或外部桌面 Agent SDK。相关字段会在 Vault 中保留，移动端同步不会删除它们。Mosh 入口目前会提示需要后续接入适合移动平台的 UDP 原生运行时。

## 下载与安装

前往本仓库的 [Releases](https://github.com/pandablin/Netcatty-mobile/releases) 页面：

- Android：本分支的 ARM64 定制包命名为 `Netcatty-X.Y.Z-android-arm64.apk`，应用名称为 **Netcatty**。已发布测试包使用 `app.netcatty.mobile.audit`；覆盖升级需要包名、签名证书与当前安装版本一致，且 `versionCode` 递增。可用架构和安装要求以该 Release 的附件及构建清单为准。
- iOS：下载 `Netcatty-X.Y.Z-ios-arm64-unsigned.ipa`，用自己的签名工具重签后侧载安装。它不是 App Store/TestFlight 包，不能直接点击安装；随包提供 iOS 构建清单和校验和。安装步骤及扩展签名要求见 [iOS 侧载说明](docs/ios-sideload.md)。
- 完整性校验：GitHub Release 的安装包资产会直接显示 SHA-256 Digest，可与下载文件的散列值核对。

预发布版本在 Release 页面标记为 Pre-release。本定制分支的更新检查也会纳入已发布的预发布版本，按可用版本号提示更新；草稿不会进入更新检查。检查更新与下载入口均指向本仓库。

本仓库的 [Mobile CI](https://github.com/pandablin/Netcatty-mobile/actions/workflows/mobile.yml) 和 [Actions](https://github.com/pandablin/Netcatty-mobile/actions) 页面提供检查与构建记录。构建成功及已上传的产物以对应 Run 为准，Artifacts 默认保留 30 天。上游同步与自动发布的配置、失败处理及验收条件见 [上游同步说明](docs/UPSTREAM_SYNC.md)。

[Netcatty iOS](https://github.com/pandablin/Netcatty-mobile/actions/workflows/ios.yml) 可以为已发布标签补充未签名 IPA。后续 Android 发布成功后会自动为同一源码构建 IPA 并补充到同一 Release，iOS 失败不会撤销 Android 发布。

同步或发布失败的 GitHub Issue 提醒规则、通知设置和中文处理矩阵见 [失败提醒与处理](docs/UPSTREAM_SYNC.md#失败提醒与处理)；是否已启用以实际 Actions 和 Issue 记录为准。

## 开发

本版本使用 Flutter 3.50.2、Dart 3.14.2 和 Android SDK。构建 iOS 还需要 macOS、Xcode 16+ 和 CocoaPods。

```bash
flutter pub get
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test
flutter run
```

Android 构建：

```bash
flutter build apk --release
flutter build appbundle --release
```

iOS 可重签构建：

```bash
flutter build ios --release --no-codesign \
  --dart-define="GITHUB_OAUTH_CLIENT_ID=<your-client-id>"
```

### 配置自有 GitHub OAuth 应用

GitHub 网页授权页上的应用名称与所属账号由 **OAuth Client ID** 决定，不由 APK 显示名称或当前登录账号决定。构建时应使用自己或可信发布者注册的 OAuth 应用，不再默认使用第三方 Client ID。

1. 在自己的 GitHub 账号下进入 **Settings → Developer settings → OAuth Apps**，注册 OAuth App，并启用 **Device Flow**。可参考 GitHub 官方的 [OAuth App 注册说明](https://docs.github.com/en/apps/oauth-apps/building-oauth-apps/creating-an-oauth-app) 和 [Device Flow 说明](https://docs.github.com/en/apps/oauth-apps/building-oauth-apps/authorizing-oauth-apps#device-flow)。
   当前客户端尚未实现 refresh token 自动续期。保留 **Expire user access tokens** 时，令牌八小时后需要重新登录；若按官方兼容说明关闭该项，则失去这项八小时过期保护，应妥善保护令牌并按需撤销。
2. 复制该应用的公开 **Client ID**，在编译时注入：

```bash
flutter run --dart-define="GITHUB_OAUTH_CLIENT_ID=<your-client-id>"
flutter build apk --release --split-per-abi --target-platform android-arm64 \
  --dart-define="GITHUB_OAUTH_CLIENT_ID=<your-client-id>"
```

3. 使用本仓库 CI 时，在 **仓库 Settings → Secrets and variables → Actions → Variables** 新增 Repository variable `NETCATTY_GITHUB_OAUTH_CLIENT_ID`，值为该公开 Client ID。Android 与 iOS 构建均将其值传给 Dart 编译参数 `GITHUB_OAUTH_CLIENT_ID`；手动构建也需通过上述 Dart 参数注入。

注意这两个名字属于不同层：GitHub 仓库配置变量使用 `NETCATTY_GITHUB_OAUTH_CLIENT_ID`，因为 [GitHub 禁止配置变量以 `GITHUB_` 开头](https://docs.github.com/en/actions/reference/workflows-and-actions/variables#naming-conventions-for-configuration-variables)；本地和 CI 的 `--dart-define` 参数名仍是 `GITHUB_OAUTH_CLIENT_ID`，不要改成带 `NETCATTY_` 的名字。

本地未注入 Client ID 的构建中，GitHub Device Flow 登录不可用，不会回退到其他人的 OAuth 应用；手动 Token、WebDAV 和 S3 仍可使用。本仓库的自动签名构建和发布要求配置批准的自有 Client ID，缺失或不匹配会阻止发布。Client ID 是编译期设置，修改变量后需要重新构建安装包。当前申请权限仍为 `gist read:user`，请在 GitHub 授权页核对应用所属账号和权限。

**此 Device Flow 配置不需要 Client Secret，也不需要把 GitHub Token 提供给构建流程。** 不要把 OAuth Client Secret、GitHub Token、主机凭据或签名私钥提交到仓库。

## 开发文档

- [文档索引](docs/README.md)
- [架构与关键数据流](docs/ARCHITECTURE.md)
- [开发、测试与发布流程](docs/DEVELOPMENT.md)
- [项目目录与文件职责](docs/PROJECT_STRUCTURE.md)
- [安全与隐私约定](docs/SECURITY.md)

## 与桌面端的关系

移动端参考并兼容上游 [binaricat/Netcatty](https://github.com/binaricat/Netcatty) 的交互和数据格式，但 Flutter 代码是针对 Android/iOS 平台重新实现的。修改同步、模型或加密代码时，必须保留未知字段并运行兼容性测试，避免破坏与桌面端的数据往返。

## License

本项目采用 [GPL-3.0-or-later](LICENSE)，延续上游 Netcatty 的许可证。
