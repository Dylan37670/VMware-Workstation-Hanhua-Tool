# CHANGELOG

## v1.0.0 (2026-08-19)

首个公开发布版本。

- 支持 VMware Workstation 25H2 / 25H2u1 / 26H1 一键汉化与一键恢复
- 语言包内置（来自 Hermione027 项目，Apache-2.0），运行时纯离线
- 自动版本检测、自动备份、自动提权、完整性校验
- 图形界面：一键汉化 / 一键恢复 / 打开安装目录
- 自动化模式：`VMW_AUTO=hanhua|restore`，`VMW_LOG=<文件>` 落盘日志

### 开发历程（供参考）

- v1：初版（旧版 `languages\zh-CN` 方案）——经真实机验证为错误方向，25H2 实际使用 `messages\zh_CN` 方案
- v2：改为 `messages\zh_CN` + `pref.locale` 方案，在线下载语言包
- v3：语言包内嵌，去除全部联网逻辑（本地语言包 / 在线下载路径移除）
- v4：开源整理，补充版权声明、NOTICE 与构建脚本
