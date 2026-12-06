# Folio

[English](README_EN.md) | 简体中文

专为 macOS 打造的原生极速 Markdown、Mermaid 与 LaTeX 阅读与编辑器。基于 **AppKit + CoreText + CoreGraphics** 原生渲染，零 WebView、零 Electron。

![Folio 阅读界面总览](docs/screenshots/reader-overview.png)

> [!IMPORTANT]
> **核心出处与致谢（Attribution）**
>
> Folio 的底层解析、Mermaid 图表布局、LaTeX 数学公式解析与主题体系**大量引用并复用了开源项目 [Tinta](https://github.com/oipoistar/tinta) 的 C++ 核心**（MIT 协议）。
> - **Tinta C++ 核心**（`Sources/CTintaCore/vendor/src/`、`Sources/CTintaCore/vendor/include/`）：提供 Markdown AST 构建、扩展语法解析（YAML Frontmatter、脚注、高亮/上标/下标/删除线等）、原生 Mermaid 布局引擎以及 LaTeX 数学公式解析。
> - **Tinta 主题配色**（`Resources/themes/*.css`）：复用 Tinta 的 10 套精选明暗主题。
> - **MD4C**（`Sources/CTintaCore/vendor/md4c/`）：[mity/md4c](https://github.com/mity/md4c)（MIT 协议），高性能 CommonMark / GFM C 解析器。
>
> 完整第三方许可与归属说明请见 [THIRD_PARTY_LICENSES.md](THIRD_PARTY_LICENSES.md)。

---

## 功能界面预览

| 启动页（快速开始 & 主题切换） | 多标签页阅读 & 目录大纲 |
| :---: | :---: |
| ![启动页](docs/screenshots/start-page.png) | ![阅读界面](docs/screenshots/reader-overview.png) |

| 分屏源码编辑与实时预览（Midnight 深色主题） | 页内查找与高亮匹配 |
| :---: | :---: |
| ![分屏编辑器](docs/screenshots/split-editor.png) | ![页内查找](docs/screenshots/find-bar.png) |

---

## 10 套主题效果一览

### 浅色主题（Light Themes）

| Paper | Arctic |
| :---: | :---: |
| ![Paper](docs/screenshots/themes/paper.png) | ![Arctic](docs/screenshots/themes/arctic.png) |

| Meadow | Sakura |
| :---: | :---: |
| ![Meadow](docs/screenshots/themes/meadow.png) | ![Sakura](docs/screenshots/themes/sakura.png) |

| Dusk | |
| :---: | :---: |
| ![Dusk](docs/screenshots/themes/dusk.png) | |

### 深色主题（Dark Themes）

| Midnight | Dracula |
| :---: | :---: |
| ![Midnight](docs/screenshots/themes/midnight.png) | ![Dracula](docs/screenshots/themes/dracula.png) |

| Forest | Ember |
| :---: | :---: |
| ![Forest](docs/screenshots/themes/forest.png) | ![Ember](docs/screenshots/themes/ember.png) |

| Abyss | |
| :---: | :---: |
| ![Abyss](docs/screenshots/themes/abyss.png) | |

---

## 特性

- **纯原生高性能渲染**：采用 Swift + AppKit + CoreText + CoreGraphics 直接绘制页面，无嵌入式浏览器、启动迅速、内存占用低。
- **完整的 Markdown 与扩展语法**：支持 CommonMark、GitHub Flavored Markdown（表格、任务列表、删除线）、YAML Frontmatter、脚注、GitHub Alerts，以及 `==高亮==`、`^上标^`、`~下标~` 等常用扩展。
- **原生 LaTeX 数学公式**：支持行内公式（`$...$`）与块级公式（`$$...$$`）的矢量排版与基线对齐。
- **原生 Mermaid 图表渲染**：无需浏览器引擎，直接由 Tinta 核心计算布局并在 CoreGraphics 上绘制。
- **分屏源码编辑与实时预览**：按 `⌘E` 开启左右分屏，支持语法高亮与实时同步渲染。
- **高效阅读辅助**：
  - 目录大纲侧边栏（`⌘⇧O`），支持标题筛选与跳转
  - 多标签页浏览与拖拽打开 `.md` / `.markdown` / `.mmd` 文件
  - 页内查找（`⌘F`）
  - 阅读宽度调节（紧凑 / 适中 / 铺满）与缩放（`⌘+` / `⌘-` / `⌘0`）
  - 一键注册为 macOS 默认 Markdown 阅读器
- **10 套精选主题**：
  - 浅色：`Paper`、`Arctic`、`Meadow`、`Sakura`、`Dusk`
  - 深色：`Midnight`、`Dracula`、`Forest`、`Ember`、`Abyss`
- **导出与打印**：支持导出**矢量 PDF**（`⌘⇧P`）、HTML 导出及原生打印（`⌘P`）。
- **双语界面**：支持简体中文与 English，可跟随系统或手动切换。

---

## 系统要求与构建

### 环境要求

- macOS 13.0 (Ventura) 或更高版本
- Swift 5.9 或更高版本（Xcode 15+ 或 Xcode Command Line Tools）

### 编译与打包

```bash
# 1. 编译 Release 可执行文件
swift build -c release

# 2. 打包为 macOS 应用（输出至 ./Folio.app，当前版本 0.2.0）
./scripts/build_app.sh
```

打包完成后，可直接将 `Folio.app` 拖入 `/Applications` 目录使用。

---

## 常用快捷键

| 快捷键 | 功能说明 |
| --- | --- |
| `⌘O` / `⌘N` | 打开文件 / 新建笔记 |
| `⌘E` | 切换分屏源码编辑器 |
| `⌘S` / `⌘⇧S` | 保存 / 另存为 |
| `⌘⇧P` / `⌘P` | 导出矢量 PDF / 打印 |
| `⌘⇧O` | 显示 / 隐藏目录大纲侧边栏 |
| `⌘F` | 页内查找 |
| `⌘+` / `⌘-` / `⌘0` | 放大 / 缩小 / 恢复默认 |

---

## 项目结构

```text
Folio/
├── Package.swift                 # Swift Package Manager 配置
├── Resources/
│   ├── AppIcon.icns              # 应用图标
│   └── themes/                   # 10 套 CSS 主题定义（源自 Tinta）
├── Sources/
│   ├── CTintaCore/               # C/C++ 核心桥接与第三方源码
│   │   ├── include/              # Swift 桥接头文件 (tinta_bridge.h)
│   │   ├── tinta_bridge.cpp      # C++ -> C ABI 桥接实现
│   │   ├── compat/               # 跨平台兼容垫片
│   │   └── vendor/               # Tinta C++ 核心与 MD4C 解析器
│   └── Folio/                    # macOS 原生界面、布局引擎与渲染器 (Swift)
├── docs/
│   └── screenshots/              # 功能与主题截图
└── scripts/
    └── build_app.sh              # Folio.app 打包脚本
```

---

## 开源协议

本项目基于 [MIT License](LICENSE) 开源。项目中引用的第三方组件及其协议详情请参阅 [THIRD_PARTY_LICENSES.md](THIRD_PARTY_LICENSES.md)。
