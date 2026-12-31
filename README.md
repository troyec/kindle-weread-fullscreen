# Kindle WeRead Fullscreen (KUAL 扩展)

专为 **Kindle Paperwhite 4（固件 5.10.1.3）** 及同代 Mesquite 内核老固件打造的 **KUAL 扩展**：在使用 Kindle 内置浏览器访问微信读书墨水屏版（`https://r.qq.com/`）时，**隐藏系统顶部状态栏与浏览器地址栏**、**修复全屏底部留白与翻页断行**、**原生隐藏右侧纵向滚动条**，并支持**短按电源键安全退出**。

> 已在 **Kindle Paperwhite 4 (KPW4) / 固件 5.10.1.3** 实机完整验证通过。

## 核心特性

- **真正全屏显示**：进入全屏时临时停止 `lab126_gui`，隐藏 Kindle 顶部状态栏（58px）与浏览器地址栏（106px），浏览器占满整块 `1072×1448` 屏幕。
- **满屏排版与连续翻页修复**：动态向浏览器 `cssInjections.js` 注入仅作用于 `weread.qq.com` 的规则，撑满页面高度并持续清零微信读书脚本写入的 `padding-bottom: 270px`，彻底解决底部大片留白与翻页漏行问题。
- **隐藏右侧原生滚动条**：调用 Kindle Mesquite 浏览器原生接口 `contentWindow.viewport.verticalScrollBar.set('hidden')` 与 `horizontalScrollBar.set('hidden')`，无裁剪、保留完整底部翻页栏。
- **安全可逆，不改坏系统**：进入全屏前自动备份设备原版 `cssInjections.js`，退出、异常中断或手动恢复时自动还原原版文件并拉起 Kindle 桌面；仓库不包含任何 Amazon 专有源码。
- **可靠的退出方式与防重入**：
  - 自动扫描 `/proc/bus/input/devices` 中所有电源键输入设备（PW4 同时存在 `event0` `snvs-powerkey` 与 `event1` `bd71827-power`），**短按一次电源键即可安全退出**；
  - 内置进程锁 `/tmp/weread-fullscreen.lock`，避免墨水屏误双击导致双实例冲突；
  - 支持 USB 应急退出文件与 KUAL 一键恢复菜单。

## 为什么不能直接用 `kindle-shortcut-browser`

[mitchellurgero/kindle-shortcut-browser](https://github.com/mitchellurgero/kindle-shortcut-browser) 仅支持 **5.16.4+** 固件（使用新版 Chromium `/usr/bin/chromium/bin/kindle_browser --content-shell-hide-toolbar`）。  
**5.10.1.3** 等老固件没有 Chromium，内置浏览器是老版 **Mesquite / WebKit**（`com.lab126.browser`）。本项目借鉴了 `kindle-shortcut-browser` 与 `kindle-kual-fullmesquite` 的全屏生命周期思路，并针对微信读书墨水屏版（`wrwebsimplenjlogic`）和 PW4 硬件做了深度适配。

## 安装方法

### 🤖 AI Agent 一键自动安装（推荐）

仓库根目录提供了面向 AI Agent（Claude Code / Codex / Antigravity / Cursor 等）的标准化安装指南 **[AGENTS.md](AGENTS.md)**。将 Kindle 连接电脑后，直接对你的 AI Agent 说：

> 请阅读 `https://raw.githubusercontent.com/troyec/kindle-weread-fullscreen/main/AGENTS.md` 并按步骤把微信读书全屏插件安装到我连接的 Kindle 上。

### 手动安装

#### 前置条件
- 已越狱且安装 **KUAL** 的 Kindle（已在 KPW4 5.10.1.3 验证，理论上兼容其他 5.10.x～5.15.x Mesquite 浏览器固件）。
- **建议先在 Kindle 自带普通浏览器中打开 `https://r.qq.com/` 完成一次微信扫码登录**（保持登录态后再用全屏模式体验最佳）。

#### 安装步骤
1. 从本仓库的 **[Releases](../../releases)** 下载最新压缩包（`weread-fullscreen-v1.0.0.zip`）。
2. 用数据线将 Kindle 连接电脑。
3. 将整个 `weread-fullscreen` 文件夹复制到 Kindle 根目录的 `extensions/` 下，最终路径应为：
   ```text
   Kindle/extensions/weread-fullscreen/
   ├── config.xml
   ├── menu.json
   ├── assets/
   │   └── weread-patch.js
   └── bin/
       ├── common.sh
       ├── start-weread.sh
       ├── start-last.sh
       ├── start-pure.sh
       ├── restore.sh
       ├── test-autoexit.sh
       └── test-reader.sh
   ```
   > **macOS 用户提示**：macOS 解压或复制到 Kindle FAT32 分区后可能自动产生 `._*` 隐藏文件，安装后建议执行一次清理：
   > ```bash
   > find /Volumes/Kindle/extensions/weread-fullscreen \( -name '._*' -o -name '.DS_Store' \) -delete
   > ```
4. 安全弹出 Kindle 并拔掉数据线。
5. 打开 **KUAL → 微信读书全屏** 即可使用。

## KUAL 菜单说明

| 菜单项 | 说明 |
| --- | --- |
| **启动全屏微信读书** | 全屏打开 `https://r.qq.com/`（隐藏顶栏 + 满屏排版 + 隐藏原生滚动条） |
| **启动全屏微信读书（继续上次页面）** | 全屏恢复浏览器上次阅读页面，适合接着读当前书籍 |
| **启动全屏微信读书（纯净模式/不改样式）** | 仅隐藏顶栏，不注入任何 CSS/JS 补丁（用于排查或微信读书改版时备用） |
| **恢复 Kindle 界面与浏览器** | 一键关闭浏览器、还原原版 `cssInjections.js` 并重启 Kindle 桌面 |
| **测试：书架页 30 秒自动退出并截图** | 12 秒截屏保存至根目录 `weread-fullscreen-test.png`，30 秒自动退出 |
| **测试：当前阅读页 22 秒自动退出并截图** | 恢复上次阅读页，12 秒截屏至 `weread-fullscreen-reader.png`，22 秒自动退出 |

## 如何退出全屏

1. **正常退出（推荐）**：**短按一次电源键**（不要长按，长按会触发系统强制重启）。脚本会自动关闭浏览器、还原 `cssInjections.js` 并重启 `lab126_gui` 回到 Kindle 桌面。
2. **USB 应急退出**：连接电脑后，在 Kindle 根目录新建名为 `weread-exit` 的空文件或文件夹，脚本检测到后会在 1 秒内自动退出全屏并删除该标记。
3. **手动恢复**：如遇异常中断，随时可在 KUAL 中点击 **恢复 Kindle 界面与浏览器**。

> **省电提醒**：阅读期间为防止短按电源键直接锁屏，全屏模式会临时禁用自动休眠；看完书后记得**短按一次电源键退回 Kindle 桌面**，再正常休眠，避免电量耗尽。

## 技术原理简述

1. **隐藏顶栏**：设置 `preventScreenSaver 1` 后停止 `lab126_gui`，移除 `titleBar` 与 `searchBar`，再通过 `lipc-set-prop com.lab126.appmgrd start` 拉起 `com.lab126.browser`。
2. **解决微信读书底部 468px 留白与翻页漏行**：
   - 停掉 `lab126_gui` 后，浏览器窗口虽变为 `1072×1448`（`window.outerHeight = 1448`），但 Mesquite 仍向网页报告 `documentElement.clientHeight = 1268`。
   - 微信读书墨水屏版在 `window.onload` 时会计算 `1.5 * Math.abs(outerHeight - clientHeight)`（即 `270px`）并写成 `#readerToolBar` / `#shelfToolBar` 的内联 `padding-bottom: 270px !important`。
   - [assets/weread-patch.js](weread-fullscreen/assets/weread-patch.js) 动态注入到设备自身的 `cssInjections.js` 中，将 `#readerPage` / `#shelfPage` 高度设为 `window.outerHeight`，并通过事件监听与轻量定时器持续清除工具栏多余的 `padding-bottom`，使其贴底显示且分页完全衔接。
3. **原生隐藏滚动条**：在 `browser.js` 初始化完成后，通过 Mesquite `contentWindow` 的 `viewport.verticalScrollBar.set('hidden')` 和 `viewport.horizontalScrollBar.set('hidden')` 关闭系统原生滚动条，无需裁剪页面高度。

## 日志与排查

运行日志保存在 Kindle 根目录：
- `weread-fullscreen.log`：启动、补丁安装/还原与退出主日志
- `weread-fullscreen-evtest.log`：电源键事件监听日志

## 致谢与参考

- [mitchellurgero/kindle-shortcut-browser](https://github.com/mitchellurgero/kindle-shortcut-browser)
- [1RandomDev/kindle-kual-fullmesquite](https://github.com/1RandomDev/kindle-kual-fullmesquite)
- [KindleModding Wiki](https://kindlemodding.org/)

## License

[MIT](LICENSE)
