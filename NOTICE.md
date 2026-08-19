# NOTICE — 第三方致谢与许可

本仓库代码（`src/`、`build/`）遵循 **MIT License**（见 `LICENSE`）。

以下第三方材料**不适用**本仓库的 MIT 许可，请注意区分：

## 内置语言包（构建产物内）

- **内容**：`vmappsdk-zh_CN.dll` / `vmui-zh_CN.dll` / `vmware.vmsg`
- **原始来源**：VMware Workstation **17.6.4 (24832109)** 安装包
- **原始版权**：© VMware, Inc. / Broadcom Inc.（语言资源版权归其所有）
- **整理发布**：[Hermione027/VMware-Workstation-Pro-25H2-zh_CN](https://github.com/Hermione027/VMware-Workstation-Pro-25H2-zh_CN)
  - 许可：**Apache License 2.0**
  - 下载地址：<https://github.com/Hermione027/VMware-Workstation-Pro-25H2-zh_CN/releases/tag/Luo>
- **本仓库使用方式**：构建脚本（`build/build.ps1`）在打包时从上述 Release 下载 `zh_CN.zip`，未修改其内容；构建产物（单文件 `.bat`）内含该语言包，分发产物时请一并遵守 Apache-2.0 要求（保留本 NOTICE 与许可声明）。

## 方案参考（未分发任何文件）

- [Kuroba-Sayuki/VMware-Workstation-Chinese-Localization](https://github.com/Kuroba-Sayuki/VMware-Workstation-Chinese-Localization)
  - 仅参考其「旧版语言文件导入 + `pref.locale`」方案思路。
  - ⚠️ 该仓库声明「无开源许可证，禁止二次分发」，本仓库**未包含、未分发**其任何文件。

## 社区参考

- 卡饭论坛：VMware Workstation Pro 25H2u1 汉化补丁（<https://bbs.kafan.cn/thread-2285802-1-1.html>）
- 无忧启动论坛：VMware Workstation Pro 25H2u1 汉化版与汉化补丁（<https://bbs.wuyou.net/forum.php?mod=viewthread&tid=449934>）
- 吾爱破解：VMware Workstation Pro 26H1 简体中文汉化版与语言包（<https://www.52pojie.cn/thread-2107934-1-1.html>）

## 使用边界

- 本工具与语言包**仅供个人学习研究**使用。
- 请勿将内置语言包用于商业用途或违反 VMware EULA 的再分发。
- 若您认为本仓库侵犯了您的权利，请通过 Issue 联系，将立即处理。
