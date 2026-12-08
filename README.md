# INARI Playtest 简体中文补丁

为 **INARI: The Seven Daughters Playtest** 加入独立的“简体中文”选项，保留英文和韩文。

**[下载 v1.1.1 汉化补丁](https://github.com/xuelin632/inari-playtest-zh-cn/releases/download/v1.1.1/INARI_Chinese_v1.1.1.zip)** · [版本与下载页](https://github.com/xuelin632/inari-playtest-zh-cn/releases/latest) · [反馈问题](https://github.com/xuelin632/inari-playtest-zh-cn/issues)

## 适配版本

| 项目 | 要求 |
| --- | --- |
| 游戏 | Steam 的 INARI Playtest（App ID `5573140`） |
| 游戏 Build | **27228847**（同时兼容 `27201184` / `27135551`） |
| 系统 | Windows 10 / 11 |
| 字体 | 系统已有微软雅黑或宋体 |
| 补丁版本 | v1.1.1 |

安装器会检查游戏文件。版本不匹配时会停止，避免覆盖其他版本。正式版、其他 Build 和 Steam Deck / Linux 尚未验证。

## 安装

1. 退出游戏，从上方链接下载 ZIP，**完整解压**。
2. 双击 **`安装中文.cmd`**。
3. 安装器会自动查找 Steam 游戏库；未找到或存在多个安装位置时，选择游戏目录里的 **`Inari.exe`**。
4. 启动游戏，点击主菜单的 **Language / 语言**，循环切换到 **“语言 - 简体中文”**。选择会被保存。

也可以把 `Inari.exe` 或游戏文件夹拖到 `安装中文.cmd` 上。查找游戏目录：Steam → 游戏属性 → 已安装文件 → 浏览。

无需额外安装 Python、.NET SDK 或汉化工具。请保留压缩包里的全部文件夹；如果提示拒绝访问，退出游戏后右键脚本，选择“以管理员身份运行”。

## 卸载与更新

- 退出游戏后，双击 **`卸载还原.cmd`**。
- 删掉分享包后，仍可运行游戏目录中的 **`InariChinese_Backup/Uninstall.cmd`**。
- 原版 DLL 备份会保留，卸载不会删除游戏存档。
- v1.0 / v1.0.1 / v1.0.2 / v1.1.0 用户在 Steam 更新游戏后，可直接运行 `v1.1.1` 安装；安装器会自动归档旧版备份并生成新版原版备份。
- Steam 更新或验证文件可能覆盖补丁。若重装时提示版本不匹配，请等待新版本适配。

## v1.1.1 更新说明

> 吐槽：游戏这两天连着更新了好几次（中途还回滚了一次），就是死活不愿意顺手把官方中文加上，害得汉化包也跟着一版接一版地更新……

- 适配 Steam Playtest 最新更新 **Build 27228847**，同时兼容 `Build 27201184` 与 `Build 27135551`（三版本通吃）。
- 新版仅调整了分辨率/画面设置等逻辑，本地化文本与资源表结构无变动（1,031 条记录 / 894 条有效译文完整延续）。
- 延续旧版备份自动归档升级、浏览器安全标记（MOTW）内存加载规避、Steam 失效盘符容错及路径大小写去重等全部稳定性修复。

## 汉化范围

覆盖六张语言表，共 **1,031 条记录、894 条有效译文**，包括菜单、设置、操作教程、剧情对白、角色与场景名、道具、文档、载入报告和场景短对白。

其余 137 条为空文本、开发占位、纯标点或署名等，保留原样。游戏标题图片与配音保持原版。

这是**非官方、AI 辅助制作的文本汉化**。主菜单、设置、存档/难度界面、游戏内移动教程、三语切换与重启记忆已实机验证；**完整剧情尚未逐场通关校对**。

## 效果预览

![中文主菜单](效果预览/INARI_中文主菜单.png)

![中文设置页](效果预览/INARI_中文设置.png)

![游戏内中文教程](效果预览/INARI_中文游戏教程.png)

## 文件与源码

| 路径 | 内容 |
| --- | --- |
| `payload/` | 中文加载模块与译文 |
| `scripts/` | 安装、卸载、Steam 游戏库查找，以及在本地修改游戏 DLL 的逻辑 |
| [源码/ZhPatch.cs](源码/ZhPatch.cs) | 中文加载模块源码 |
| `lib/` | Mono.Cecil 0.11.6 与许可证 |
| `package.json` | 适配版本和文件校验信息 |
| `SHA256SUMS.txt` | 分享包内文件的 SHA-256 校验清单 |
| [LICENSE](LICENSE) | MIT 开源许可证 |

安装器对玩家自己安装的游戏 DLL 进行两处语言入口修改，并保存原版备份。本仓库和 Release 不包含完整游戏、原版或预先修改的游戏 DLL、存档及系统字体。

本项目代码与脚本采用 MIT 许可证，详见 [LICENSE](LICENSE)；第三方库 Mono.Cecil 采用 MIT 许可证，原文见 [lib/Mono.Cecil.LICENSE.txt](lib/Mono.Cecil.LICENSE.txt)。

## 验证与反馈

分享版安装器已在隔离目录使用 Windows PowerShell 5.1 验证：带浏览器安全标记（MOTW）下的多 Build（`27228847` 与 `27135551`）安装、旧版备份自动归档升级、重复安装、独立卸载、版本不匹配拒绝、未解压提示、cmd 启动、中文及特殊字符路径、Steam 失效盘符跳过与多库去重识别。生成的游戏 DLL 与已实机验证的版本逐字节一致。译文的富文本与变量标记已逐条校验，使用字符已检查字体覆盖。

发现错译、漏译或排版问题时，请在 [Issues](https://github.com/xuelin632/inari-playtest-zh-cn/issues) 提供出现位置、截图和游戏 Build。

需要自行修订译文时，可编辑游戏目录下 `Inari_Data/StreamingAssets/InariChinese/zh-Hans.json`，保留 ID、键名、GUID、字体配置及格式标签。完整说明见 [README_先看这里.txt](README_先看这里.txt)。