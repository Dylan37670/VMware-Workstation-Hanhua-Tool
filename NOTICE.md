# NOTICE — 第三方致谢与许可

本仓库代码（`src/`、`build/`）遵循 **MIT License**（见 `LICENSE`）。

以下材料**不适用**本仓库的 MIT 许可，请注意区分：

## 内置语言包（构建产物内）

- **内容**：`vmappsdk-zh_CN.dll` / `vmui-zh_CN.dll` / `vmware.vmsg`
- **来源**：VMware Workstation **官方安装包 17.6.4 (24832109)** 安装后的 `messages\zh_CN\` 目录，本仓库逐文件与官方安装哈希一致（SHA256 已验证）
- **版权**：© VMware, Inc. / Broadcom Inc. 及其许可方
- **使用边界**：**仅限个人学习研究**；请遵守 VMware EULA；请勿用于商业用途或未经授权的再分发；若构成侵权，请联系仓库作者删除

## 方案参考（未分发任何文件）

- [Hermione027/VMware-Workstation-Pro-25H2-zh_CN](https://github.com/Hermione027/VMware-Workstation-Pro-25H2-zh_CN)
  - 本仓库早期版本曾使用其 Release 语言包（Apache-2.0）；v1.1.0 起改为官方提取包，不再使用其文件。仅保留方案思路参考。
- [Kuroba-Sayuki/VMware-Workstation-Chinese-Localization](https://github.com/Kuroba-Sayuki/VMware-Workstation-Chinese-Localization)
  - 仅参考其「旧版语言文件导入 + `pref.locale`」方案思路。
  - ⚠️ 该仓库声明「无开源许可证，禁止二次分发」，本仓库**未包含、未分发**其任何文件。

## 社区参考

- 卡饭论坛：VMware Workstation Pro 25H2u1 汉化补丁（<https://bbs.kafan.cn/thread-2285802-1-1.html>）
- 无忧启动论坛：VMware Workstation Pro 25H2u1 汉化版与汉化补丁（<https://bbs.wuyou.net/forum.php?mod=viewthread&tid=449934>）
- 吾爱破解：VMware Workstation Pro 26H1 简体中文汉化版与语言包（<https://www.52pojie.cn/thread-2107934-1-1.html>）

## 语言包哈希（SHA256，供溯源核对）

| 文件 | SHA256 |
|---|---|
| vmappsdk-zh_CN.dll | `5E6BB72D90562A2CB20B10A8D92E4A4ACEB4A0265396AA85265DC37934302FF7` |
| vmui-zh_CN.dll | `EB184CBF2620CF78A2115981EECE6A605CCD9EDBC09F0DC22A3F30AE5E52876E` |
| vmware.vmsg | `1B0D67EC612C1EE3999D6E739363E191654F02BB699CAD9D4868EB72FD526C7D` |
