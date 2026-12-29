# 星辰守卫者 · 微信小游戏

在微信开发者工具选择「小游戏 → 导入项目」。普通包导入 `build/wechat`，排行榜包导入 `build/wechat-rank`。使用压缩包时先解压外层 ZIP，保持 `subpacks/godot.zip` 和 `engine/godot.wasm.br` 原样。普通包可使用测试号，排行榜包需要与云环境关联的小游戏 AppID。

## 排行榜包

首次使用请按[微信排行榜接入](RANKING.md)创建私有数据库集合和索引，并部署云函数。排行榜包将游戏和云函数分放在 `minigame/` 与 `cloudfunctions/`。构建只在临时副本中关闭调试按钮，本地编辑器工程的开关保留。

使用下方「重建」列出的依赖，从工程根目录运行。需要完整环境 ID，可从微信云开发控制台复制。

```powershell
$appId = (Get-Content .\build\wechat\project.config.json -Raw | ConvertFrom-Json).appid
$cloudEnv = Read-Host "微信云开发环境 ID"
$target = Join-Path $PWD ("build\wechat-rank-" + (Get-Date -Format yyyyMMdd-HHmmss))
.\tools\wechat\build.ps1 -Archives "$env:TEMP\mg_research\downloads" -AppId $appId -CloudEnv $cloudEnv -Output $target
```

本地回归测试可在 Node.js 24 与 Godot 4.8 中执行。模拟测试不会连接云环境。

```powershell
node --test tests/wechat/*.test.js
godot --headless --path . --script res://tests/wechat/ranks_test.gd
godot --path . --resolution 540x1020 --audio-driver Dummy --script res://tests/wechat/ranks_test.gd -- --capture
```

可在「详情 → 基本信息 → 本地代码」展开包体统计。主包包含加载画面和适配脚本，两个普通分包分别提供 Godot 引擎和游戏资源。冷启动时需要同时加载这两个包。分包限制以[微信小游戏官方说明](https://developers.weixin.qq.com/minigame/dev/guide/base-ability/code-package.html)为准。

## 加载画面

主包里的加载页由 `tools/wechat/loading_screen.js` 绘制。标题和游戏主界面共用 `ui/logo.svg`，适龄提示使用 `tools/wechat/p_8.png`。星空取自 `planet/stardust.gdshader`，正常打包直接使用已渲染的 `stardust.jpg`。如需随主界面更新星空，可在工程根目录用带图形渲染的 Godot 4.8 运行 `godot --path . --script res://tools/wechat/bake_sky.gd`，再重建微信包。

## 重建

主工程由 Godot 4.8 编辑。脚本在临时目录中使用 4.7.2 和匹配的小游戏模板重新导入资源，沿用 Portrait 预设，并增加 `wechat` 特性以避让微信胶囊。请勿用旧版本编辑器直接打开原工程。

将下列原始 ZIP 放在同一个目录。本机这次使用 `$env:TEMP\mg_research\downloads`，临时目录清理后需重新准备依赖。

- [Godot 4.7.2](https://github.com/godotengine/godot/releases/tag/4.7.2-stable) 的 `Godot_v4.7.2-stable_win64.exe.zip`
- [Godot Mini Game v0.3.4](https://github.com/AnranS/godot_for_minigame/releases/tag/v0.3.4) 的 `godot_mini_game_v0.3.4.zip`
- 同一插件的匹配引擎模板 `godot_minigame_template_4.7.2-stable_emsdk-4.0.3_2d-full_release_abi-1_r2.zip`

从工程根目录用 PowerShell 7 运行。以下命令沿用已导入工程的 AppID，生成新的普通包，保留开发者工具中的项目和个人配置。需要同时生成外层压缩包时，去掉 `-NoZip`。

```powershell
$testId = (Get-Content .\build\wechat\project.config.json -Raw | ConvertFrom-Json).appid
$target = Join-Path $PWD ("build\wechat-" + (Get-Date -Format yyyyMMdd-HHmmss))
.\tools\wechat\build.ps1 -Archives "$env:TEMP\mg_research\downloads" -AppId $testId -Output $target -NoZip
```

首次构建可省略 `-AppId`，导入时在开发者工具中选择测试号。脚本仅做本地导出，不上传。新版本建议在模拟器检查启动、补给、战斗、暂停及重新编译后的存档，再用手机验证首屏时间、帧率、音效和多点触控。
