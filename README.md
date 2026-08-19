# VMware Workstation 汉化一键工具

VMware Workstation Pro **25H2 / 25H2u1 / 26H1**（Broadcom 新命名体系）移除了官方简体中文界面。本工具通过社区验证的「旧版语言文件导入」方案，实现**一键汉化 / 一键恢复**，语言包内置、**全程离线**。

> ⚠️ **免责声明**
>
> - 本项目与 VMware / Broadcom **无任何关联**，未获得其官方认可。
> - 内置语言文件**提取自 VMware Workstation 官方安装包 17.6.4 (24832109)**（`messages\zh_CN` 三件套），**版权归 VMware / Broadcom**。
> - 请**仅用于个人学习研究**，遵守 VMware EULA；若构成侵权，请联系仓库作者删除。
> - 汉化属于「旧版翻译过渡方案」：25H2/26H1 **新增功能的界面没有对应中文翻译**，会显示英文，属正常现象。

## 特性

- ✅ **纯离线**：语言包直接打包进 `.bat`，运行时零网络请求
- ✅ **官方语言包**：内置语言文件提取自 VMware 官方 17.6.4 安装包，非第三方打包
- ✅ **自动检测版本**：25H2 / 25H2u1 / 26H1 / 17.x 自动识别
- ✅ **一键汉化**：自动备份 → 写入 `messages\zh_CN` → 设置 `pref.locale`，重启即中文
- ✅ **一键恢复**：从备份完整还原（自动选择「未汉化」状态的最近备份）
- ✅ **自动提权**：安装目录在 Program Files 下时自动弹出 UAC
- ✅ **安全兜底**：写入前自动备份 `messages` 目录与 `preferences.ini`；语言包完整性校验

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
| 25H2u1 (25.0.1) | ✅ | 语言包作者标注适用 |
| 26H1 (26.0.x) | ✅ | 已实测 |
| 17.x | 无需汉化 | 官方自带中文 |

## 快速开始

### 方式一：直接使用（推荐）

1. 到 **Release** 页下载 `VMwareWorkstation汉化一键工具.bat`
2. 把 `.bat` 拖到 VMware 安装根目录（含 `vmware.exe` 的文件夹）
3. **双击运行**：
   - 若提示 UAC，点「是」（安装在 Program Files 下时需要管理员权限）
   - 点 **[一键汉化]** → 等待完成 → 重启 VMware 即中文
   - 想还原英文：点 **[一键恢复]**

### 方式二：从源码构建

```powershell
./build/build.ps1
# 产物: release/VMwareWorkstation汉化一键工具.bat
```

构建脚本使用**官方 17.6.4 提取的语言包**：优先用仓库内 `build/zh_CN_pack.zip`（官方真品，哈希已验证）；若不存在，自动从已安装的 VMware 17.x 的 `messages\zh_CN\` 提取打包；两者皆无则提示如何准备。

## 自动化模式（可选）

设置环境变量后直接运行 bat 可免交互执行：

```bat
set VMW_AUTO=hanhua    & 一键汉化
set VMW_AUTO=restore   & 一键恢复
set VMW_LOG=C:\path\to\log.txt   & 日志输出到文件
```

## 目录结构

```
VMware-Workstation-Hanhua-Tool/
├── README.md
├── LICENSE               # MIT（本仓库代码）
├── NOTICE.md             # 第三方致谢 / 语言包来源与许可
├── CHANGELOG.md
├── .gitignore
├── src/
│   └── vmware_zhcn_tool.ps1        # 工具内核（PowerShell）
├── build/
│   ├── build.ps1                   # 构建脚本（生成单文件 bat）
│   └── zh_CN_pack.zip              # 官方语言包（不入库，构建时准备/自动提取）
└── release/                        # 构建产物（不入库）
    └── VMwareWorkstation汉化一键工具.bat
```

## FAQ

**Q：双击后提示「Windows 已保护你的电脑」？**
A：bat 无代码签名，属正常现象。点击「更多信息 → 仍要运行」。来源不明的文件请先杀毒扫描。

**Q：汉化后界面还是英文？**
A：确认 `%APPDATA%\VMware\preferences.ini` 中存在 `pref.locale = "zh_CN"`，且安装目录 `messages\zh_CN\` 下三个文件齐全，然后**完全退出 VMware 再重新打开**。

**Q：VMware 升级后汉化失效？**
A：重新运行一次「一键汉化」即可（会自动生成新备份）。

**Q：为什么有些新界面是英文？**
A：翻译取自 17.6.4，新版本新增功能没有对应翻译，会回退英文——这是该过渡方案的已知局限。

**Q：恢复功能可靠吗？**
A：每次汉化前都会把整个 `messages` 目录与 `preferences.ini` 备份到安装目录下的 `vmware_zhcn_backup_时间戳` 文件夹；恢复时自动选择最近一次「未汉化」状态的备份。

**Q：内置语言包和网上的汉化包有什么区别？**
A：网上的第三方汉化包（如 Hermione027、Kuroba-Sayuki、52pojie 等）经哈希比对，**没有一套是完整的官方 17.6.4 真品**（各自混入了其他 17.x 的文件）。本项目内置包**逐文件与官方 17.6.4 安装目录哈希一致**，来源可验证。

## 致谢

- **语言文件**：提取自 VMware Workstation 官方安装包 17.6.4 (24832109)，版权归 VMware / Broadcom
- [Hermione027/VMware-Workstation-Pro-25H2-zh_CN](https://github.com/Hermione027/VMware-Workstation-Pro-25H2-zh_CN) — 汉化方案思路参考（本项目未分发其文件）
- [Kuroba-Sayuki/VMware-Workstation-Chinese-Localization](https://github.com/Kuroba-Sayuki/VMware-Workstation-Chinese-Localization) — 汉化方案思路参考（本项目未分发其文件，其仓库声明禁止二次分发）
- 卡饭论坛 / 无忧启动论坛 / 52pojie — 社区经验与 25H2u1 汉化补丁

## License

- 本仓库**代码**：MIT License，见 [LICENSE](LICENSE)
- **内置语言包**：独立于本仓库许可，提取自 VMware Workstation 17.6.4 官方安装包，版权归 VMware / Broadcom，**仅限个人学习研究**，详见 [NOTICE.md](NOTICE.md)
