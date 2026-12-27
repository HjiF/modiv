<div align="center">

<img src="docs/assets/modiv-icon.png" alt="Modiv 应用图标" width="112" height="112" />

# Modiv

**100% 免费开源 macOS 原生平台 · 26 款旗舰工具 · 卸载 0 Byte 零残留**

*用一款超轻量 Swift + Rust 原生应用，替代总价值 $1,228/年 的 36 款热门付费与开源 Mac 工具。*

**[English](README.md)** &nbsp;|&nbsp; **[한국어](README.ko.md)** &nbsp;|&nbsp; **[日本語](README.ja.md)** &nbsp;|&nbsp; **简体中文**

<br />

[![GitHub Stars](https://img.shields.io/github/stars/ezBuilder/modiv?style=for-the-badge&color=F59E0B&label=GitHub%20Star)](https://github.com/ezBuilder/modiv/stargazers)
[![License: GPL v3](https://img.shields.io/badge/License-GPLv3-0EA5E9?style=for-the-badge)](LICENSE)
[![macOS](https://img.shields.io/badge/macOS-14.0%2B_Apple_Silicon_%2F_Intel-0F172A?style=for-the-badge)](https://github.com/ezBuilder/modiv/releases)
[![Swift & Rust](https://img.shields.io/badge/Swift_5.10_+_Rust-2563EB?style=for-the-badge)](Package.swift)
[![Flagships](https://img.shields.io/badge/官方精选商店-26款旗舰-0284C7?style=for-the-badge)](#26-款原生旗舰模块)
[![Languages](https://img.shields.io/badge/多语言-支持_8_种语言-334155?style=for-the-badge)](#原生支持-8-种语言)
[![Sponsors](https://img.shields.io/badge/赞助-GitHub_Sponsors-DB2777?style=for-the-badge)](https://github.com/sponsors/ezBuilder)

<br />

[下载最新版](https://github.com/ezBuilder/modiv/releases) &nbsp;&middot;&nbsp;
[点亮 GitHub Star](https://github.com/ezBuilder/modiv) &nbsp;&middot;&nbsp;
[申请新模块](https://github.com/ezBuilder/modiv/issues/new?template=module-request.yml) &nbsp;&middot;&nbsp;
[报告 Bug](https://github.com/ezBuilder/modiv/issues/new?template=bug-report.yml) &nbsp;&middot;&nbsp;
[功能建议](https://github.com/ezBuilder/modiv/issues/new?template=feature-request.yml)

<br />

> **如果 Modiv 帮你省下了一款付费应用或释放了宝贵内存，欢迎点击右上角 `Star` — 只需 1 秒，就能帮助更多 Mac 用户发现并支持永久免费开源。**

<br />

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/assets/hero-home-dark.png" />
  <source media="(prefers-color-scheme: light)" srcset="docs/assets/hero-home-light.png" />
  <img src="docs/assets/hero-home-dark.png" alt="Modiv Bento 仪表盘" width="100%" />
</picture>

</div>

---

## 为什么选择 Modiv？

大多数 Mac 效率用户会同时安装 **10~20 个常驻后台工具**（剪贴板、窗口分屏、外接显示器 DDC、MX Master 驱动、电池限充、磁盘清理、音频混音），导致数 GB 内存常驻浪费以及 `~/Library` 残留无数配置文件。

**Modiv** 以 **GPL-3.0 开源协议** 将这些能力整合进单个超轻量原生应用。

| 对比维度 | 20~36 款独立工具 | **Modiv** |
|---|---:|---:|
| **常驻后台守护进程** | 12~20 个以上（仅 Logi Options+ 就占 829 MB） | **可选单一核心引擎**（关窗依然无中断） |
| **实测内存 (`phys_footprint`)** | 1.5 GB ~ 3.0 GB+ | **约 47 MB** |
| **卸载残留** | 散落在 `~/Library/Preferences` 与缓存目录 | **0 Bytes**（单一 Vault 彻底隔离） |
| **隐私与安全** | 强制账号或云端遥测 | **100% 本地运行 · 开源可审计** |
| **年度成本** | **$1,228 / 年** | **$0 永久免费（GPL-3.0）** |

---

## 26 款原生旗舰模块

通过内置官方精选商店按需一键安装，或一键安装 **Mac 装机必备套装 / 开发者专业套装 / 外设桌面套装 / 创作者专注套装**，随时无痕 0-Byte 移除。

- **硬件与外设**: **MX 鼠标 Pro**（直连 HID++ 2.0 替代 Logi Options+）、**显示器 DDC Pro**（Apple Silicon IOAVService 1:1 实测同步、RGB、HDR、旋转镜像与恢复出厂）、**音频混音 Pro**（ProcessTap 分应用音量 + 10 段 EQ）、**电池保护 Pro**（80% 充电上限与持久化防休眠）、**输入法与滚轮精调**
- **效率与窗口**: **剪贴板 Pro**（FTS5 毫秒搜索 + Vision OCR）、**窗口分屏 Pro**（边缘拖拽分屏 + 17 组快捷键 + AltTab 预览）、**文件暂存架 · 刘海**、**自动整理与重命名**、**文本扩展**、**自然语言计算本**、**自动时间追踪**、**智能链接路由**、**划词快捷弹窗**、**对话框快速跳转**
- **系统与媒体**: **系统监控 Pro**（大小核负载 + IOReport 实时功耗）、**Mac 清理与磁盘图**（旭日图 + 后台代理彻底清除）、**本地端口与 Docker**、**网络与安全卫士**、**截图与 OCR**、**日历会议与专注**、**演示调暗**、**护眼与镜像**、**PDF 专业工坊**、**媒体转换与纯净 ZIP**、**本地语音与字幕**

---

## 原生支持 8 种语言

自动跟随 macOS 系统语言，并可在标题栏或设置中即时切换：
**한국어** · **English** · **日本語** · **简体中文** · **繁體中文** · **Español** · **Deutsch** · **Français**

---

## 从源码构建

```bash
swift test
bash scripts/build.sh
```

---

## 社区 · 点亮 Star · 申请新模块

- **点亮 GitHub Star**: 点击右上角 **Star** 是支持免费开源开发最直接的方式。
- **申请官方商店新模块**: [提交模块申请](https://github.com/ezBuilder/modiv/issues/new?template=module-request.yml)
- **反馈模块 Bug**: [提交 Bug 报告](https://github.com/ezBuilder/modiv/issues/new?template=bug-report.yml)
- **赞助开发**: [GitHub Sponsors](https://github.com/sponsors/ezBuilder)
- **直接联系**: `builder.ez+modiv@gmail.com`

---

## Star History

<div align="center">
<a href="https://star-history.com/#ezBuilder/modiv&Date">
 <picture>
   <source media="(prefers-color-scheme: dark)" srcset="https://api.star-history.com/svg?repos=ezBuilder/modiv&type=Date&theme=dark" />
   <source media="(prefers-color-scheme: light)" srcset="https://api.star-history.com/svg?repos=ezBuilder/modiv&type=Date" />
   <img alt="Star History Chart" src="https://api.star-history.com/svg?repos=ezBuilder/modiv&type=Date" width="100%" />
 </picture>
</a>
</div>
