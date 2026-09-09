# VMwareWorkstation一键汉化工具

VMware Workstation Pro **25H2 / 25H2u1 / 26H1 / 26H1U1**（Broadcom 新命名体系）移除了官方简体中文界面。本工具通过社区验证的「旧版语言文件导入」方案，实现**一键汉化 / 一键恢复**，语言包内置、**全程离线**。

> ⚠️ **免责声明**
>
> - 本项目与 VMware / Broadcom **无任何关联**，未获得其官方认可。
> - 本项目原创代码是采用 **GNU GPL v3（GPL-3.0-only）**发布的开源软件。
> - **本工具免费提供，请勿付费购买 · 请认准官方仓库。** 这是一项防误购提示，不是 GPL 之外的附加限制。
> - 内置语言文件**提取自 VMware Workstation 官方安装包 17.6.4 (24832109)**（`messages\zh_CN` 三件套），**版权归 VMware / Broadcom**。
> - 请**仅用于个人学习研究**，遵守 VMware EULA；若构成侵权，请联系仓库作者删除。
> - 汉化属于「旧版翻译过渡方案」：25H2/26H1 系列**新增功能的界面没有对应中文翻译**，会显示英文，属正常现象。

## 特性

- ✅ **纯离线**：语言包直接打包进 `.bat`，运行时零网络请求
- ✅ **版本可见**：工具窗口与日志会显示当前版本，方便反馈问题时确认版本
- ✅ **响应式窗口**：支持缩小、放大和最大化，状态、按钮与日志区域会自动适配
- ✅ **作者入口**：左侧提供作者的抖音与 B 站主页，方便查看教程和反馈问题
- ✅ **许可可见**：界面显示免费防误购提示，并可打开官方仓库和完整许可证
- ✅ **官方语言包**：内置语言文件提取自 VMware 官方 17.6.4 安装包
- ✅ **自动检测版本**：25H2 / 25H2u1 / 26H1 / 26H1U1 / 17.x 自动识别
- ✅ **一键汉化**：自动备份 → 写入 `messages\zh_CN` → 设置 `pref.locale`，重启即中文
- ✅ **一键恢复**：还原汉化前的 `zh_CN` 与语言偏好，同时保留 VMware 升级后的其他语言资源
- ✅ **备份不累积**：始终只保留一份经过校验的原始备份，重复汉化不会生成新目录
- ✅ **重启仍可恢复**：持久化清单记录原始状态，关闭工具、重新打开或提权后仍能识别
- ✅ **中文路径兼容**：备份清单固定按严格 UTF-8 读写，支持中文安装路径、中文目录和中文文件名
- ✅ **偏好编码保护**：修改 `pref.locale` 时识别并保留 UTF-8、UTF-16 或系统 ANSI 编码，其他中文偏好不会乱码
- ✅ **自动提权**：安装目录在 Program Files 下时自动弹出 UAC
- ✅ **安全兜底**：写入前备份原始 `zh_CN` 与语言偏好；语言包和恢复结果均进行完整性校验

## 原理

VMware 的界面文字是**外置语言资源文件**，按语言放在安装目录 `messages\<语言>\` 下：

```
C:\Program Files (x86)\VMware\<版本>\messages\
├── es\        ← 西班牙语 (vmappsdk-es.dll / vmware.vmsg)
├── fr\        ← 法语
├── ja\        ← 日语
└── zh_CN\     ← 简体中文 (本工具写入)
```

自 25H2 起 Broadcom 移除了 `zh_CN`，而 **17.6.4 是最后一个官方自带中文的版本**。汉化即把 17.6.4 的中文资源（`vmappsdk-zh_CN.dll` / `vmui-zh_CN.dll` / `vmware.vmsg`）放入 `messages\zh_CN\`，并在 `%APPDATA%\VMware\preferences.ini` 写入：

```ini
pref.locale = "zh_CN"
```

重启 VMware 后即为简体中文界面。

## 支持版本

| 版本 | 支持 | 说明 |
|---|---|---|
| 25H2 (25.0.0) | ✅ | 已实测 |
| 25H2u1 (25.0.1) | ✅ | 已实测 |
| 26H1 (26.0.0) | ✅ | 已实测 |
| 26H1U1 (26.0.1 build-25688693) | ✅ | 2026-09-06 实机验证汉化、重启显示及恢复均正常 |
| 17.x | 无需汉化 | 官方自带中文 |

## 快速开始

### 方式一：直接使用（推荐）

1. 到 **Release** 页下载 `VMwareWorkstation一键汉化工具.bat`
2. 放在任意本地文件夹（例如“下载”或“桌面”）
3. **双击运行**：
   - 工具会自动查找 VMware；若安装目录需要写入权限，点击汉化/恢复后按 UAC 提示点「是」
   - 点 **[一键汉化]** → 等待完成 → 重启 VMware 即中文
   - 想还原英文：点 **[一键恢复]**

> 卸载 VMware 前请先点击 **[一键恢复]**。VMware 卸载程序通常会保留本工具添加的 `messages\zh_CN` 和用户目录中的 `pref.locale`；若未恢复就重新安装，界面可能仍然是中文。

> 若 VMware 使用非标准安装路径且未写入注册表，可把工具临时放到含 `vmware.exe` 的安装根目录后再运行。

## 作者 / 教程 / 反馈

- [抖音主页](https://www.douyin.com/user/MS4wLjABAAAAyjtwSVzqumIDxuELwcA9B2B8A5aGBSwY_OF3CHmb3ru8_zDcINALi6-sDowwWMgc?from_tab_name=main)
- [B 站主页](https://space.bilibili.com/1161891017?spm_id_from=333.1387.follow.user_card.click)

## 使用许可

项目原创代码从 v1.2.3 起采用 [GNU General Public License v3.0 only](LICENSE)，是 GPL-3.0-only 开源软件。

GPL 允许使用、修改、免费或收费分发本工具；分发原版或修改版时必须保留版权与许可证，并按 GPL 提供对应源码。修改版还应明确标注已经修改，不得冒充作者或官方版本。

> **本工具官方版本免费提供，请勿付费购买 · 请认准官方仓库。**

这句话用于提醒普通用户避免为官方免费版本付费，不构成 GPL 之外的额外许可限制。v1.2.2 已按 MIT License 发布，其既有授权不受后续版本许可证变更影响。

VMware/Broadcom 语言文件不属于项目原创代码，不包含在上述许可证授权内，详见 [`NOTICE.md`](NOTICE.md)。

### 方式二：从源码构建

```powershell
./build/build.ps1
# 产物: release/VMwareWorkstation一键汉化工具.bat
```

构建脚本使用**官方 17.6.4 提取的语言包**：优先用仓库内 `build/zh_CN_pack.zip`（官方真品，哈希已验证）；若不存在，自动从已安装的 VMware 17.x 的 `messages\zh_CN\` 提取打包；两者皆无则提示如何准备。

## 发布前检查

- 将 `src/vmware_zhcn_tool.ps1` 中的仓库地址替换为实际 GitHub 地址。
- 确认 `$Script:DouyinUrl` 与 `$Script:BilibiliUrl` 仍为作者当前使用的主页链接；工具左侧的「作者 / 教程 / 反馈」入口会直接打开它们。
- 使用 `build/build.ps1` 重新构建；脚本会校验语言包三件套的 SHA-256，校验失败不会生成发布文件。
- 确认源码、README、NOTICE、BAT 和界面中的版权人与许可声明保持一致。
- 在一台未汉化的目标版本 VMware 上分别验证「一键汉化」和「一键恢复」。
- 不要把 `build/zh_CN_pack.zip` 提交到代码仓库；发布前确认你有权分发构建产物中包含的 VMware 版权语言文件。

## 自动化模式（可选）

设置环境变量后直接运行 bat 可免交互执行：

```bat
set "VMW_AUTO=hanhua"
set "VMW_LOG=C:\path\to\log.txt"
"VMwareWorkstation一键汉化工具.bat"

rem 恢复时改为：set "VMW_AUTO=restore"
```

自动化执行成功时返回退出码 `0`；未找到安装、版本不受支持、VMware 仍在运行或操作失败时返回非零退出码。

## 目录结构

```
VMware-Workstation-Hanhua-Tool/
├── README.md
├── LICENSE               # GNU GPL v3（GPL-3.0-only，项目原创代码）
├── NOTICE.md             # 许可与语言包说明
├── CHANGELOG.md
├── .gitignore
├── src/
│   └── vmware_zhcn_tool.ps1        # 工具内核（PowerShell）
├── build/
│   ├── build.ps1                   # 构建脚本（生成单文件 bat）
│   └── zh_CN_pack.zip              # 官方语言包（不入库，构建时准备/自动提取）
└── release/                        # 构建产物（不入库）
    └── VMwareWorkstation一键汉化工具.bat
```

## FAQ

**Q：双击后提示「Windows 已保护你的电脑」？**
A：bat 无代码签名，属正常现象。点击「更多信息 → 仍要运行」。来源不明的文件请先杀毒扫描。

**Q：汉化后界面还是英文？**
A：确认 `%APPDATA%\VMware\preferences.ini` 中存在 `pref.locale = "zh_CN"`，且安装目录 `messages\zh_CN\` 下三个文件齐全，然后**完全退出 VMware 再重新打开**。

**Q：VMware 升级后汉化失效？**
A：重新运行一次「一键汉化」即可。工具会复用唯一的原始备份，不会反复生成目录。

**Q：提示「新备份校验失败」是什么意思？**
A：这是工具在写入语言包前对原始备份进行校验时发现异常，因此会安全中止，不会修改语言文件或 `pref.locale`。中文安装路径、中文文件名以及隐藏文件引发的误报已在 v1.2.4 修复；请先确认正在使用 v1.2.4 或更新版本。若新版仍提示失败，请复制完整日志反馈，日志会明确指出是清单 UTF-8/JSON、路径、文件数量、大小或 SHA-256 的哪一项不一致。不要手动删除已有的 `vmware_zhcn_backup`，以免丢失可恢复的原始状态。

**Q：为什么有些新界面是英文？**
A：翻译取自 17.6.4，新版本新增功能没有对应翻译，会回退英文——这是该过渡方案的已知局限。

**Q：恢复功能可靠吗？**
A：首次汉化前会在安装目录创建唯一的 `vmware_zhcn_backup`，并用清单记录原始 `zh_CN` 和原始语言偏好。恢复时只处理这两项，不覆盖其他语言目录或其他 VMware 偏好；验证恢复成功后会删除该备份目录。

**Q：为什么卸载再安装 VMware 后仍然是中文？**
A：`messages\zh_CN` 是工具添加的文件，`%APPDATA%\VMware\preferences.ini` 是用户配置，它们通常不会被 VMware 卸载程序删除。请在卸载前先点「一键恢复」。如果已经重装，修复版会识别可验证的旧备份或残留语言偏好并协助恢复。

**Q：可以收费分发或发布修改版吗？**
A：GPL-3.0-only 允许收费分发，但必须保留版权和许可证，并向接收者提供符合 GPL 要求的对应源码；修改版应明确标注修改，不得冒充作者或官方版本。作者发布的官方版本始终免费，请认准本仓库。

## 致谢

- **语言文件**：提取自 VMware Workstation 官方安装包 17.6.4 (24832109)，版权归 VMware / Broadcom，仅限个人学习研究

## License

- 项目**原创代码**：GNU GPL v3（SPDX：`GPL-3.0-only`），开源软件，见 [LICENSE](LICENSE)
- **版权声明**：Copyright (C) 2026 Dylan37670
- **内置语言包**：独立于项目代码许可，提取自 VMware Workstation 17.6.4 官方安装包，版权归 VMware / Broadcom，**仅限个人学习研究**，详见 [NOTICE.md](NOTICE.md)
