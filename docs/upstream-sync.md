<!--
@name: 上游同步记录
@Descripttion: 记录同步基线、功能取舍和验证范围，供后续同步参考。
@version: 1.0.0
@Author: sm
@Date: 2026-09-14 10:03:00
@LastEditTime: 2026-09-14 10:03:00
@FilePath: docs/upstream-sync.md
-->

# 2026-12-24 上游 v1.26.0 – v1.29.0 整合（随 v1.29.0 发布）

- 来源：<https://github.com/vinzdg/codenotch>；已整合基线 `8405178`，目标 `a40eaed4`（v1.29.0），192 个提交、256 个文件。后续同步以 `a40eaed4` 计算增量。
- 本地起点 `91e6c85`（`1.25.3` / build `761`），工作区干净；备份分支 `backup/main-before-upstream-sync-20261224`。用 `git merge-tree` 生成三方合并结果落到工作区，没有建立上游合并历史；随后版本号更新为 `1.29.0` / build `762`（Windows 同步为 `1.29.0`）。
- 保留本地GoldenTangerine 更新源、公钥、签名、`site/` 和发布说明。`Makefile` 只给 CI 构建补充任务圆环需要的两项权限；`windows.yml` 只增加文案回退测试。

## 同步内容与本地适配

| 范围 | 本次结果 | 本地兼容约束 |
|---|---|---|
| Codedock | 程序坞旁的会话胶囊、对话历史、斜杠命令、提问作答 | 默认关闭；沿用本地活动监听，不改动 Code Switch R 会话路由 |
| 任务与专注 | 任务圆环、专注计时、统计窗口 | 作为查询条目接入，默认关闭；不参与额度提醒、重置提醒、上限推断和完成提示 |
| 新供应商 | Droid、Mistral、Venice、Qwen.ai、MiMo、多 Kiro 账号；补充注册 Amp、Apify、Kilo、千问 | 通过查询目录一次性导入，默认关闭，删除后不恢复 |
| 账号管理 | 在设置中添加、重新扫描账号（Claude / Codex / Antigravity / Command Code） | 改用查询目录的 `syncProfiles`，不使用上游 `syncProfileProviders`；删除条目时同步清除手动添加的账号；“仅使用此账号”放在条目菜单中，由查询目录切换启用状态和位置 |
| 圆环 | 用量最高的额度领先、消耗速度刻度、专注配色 | 用量最高只作用于本机账号，跳过带每日配速的 Claude；联动环显示周期比例时不画刻度；刻度按本地圆环尺寸定位；金额圆环样式保持不变 |
| 刘海 | 字号、会话活跃时保持展开、任务卡片输入 | 保留本地悬停延迟、触发高度、几何预览、双翼、自由定位和逐单元格命中判断 |
| 额度用尽提醒 | 按供应商给出的状态判断是否用尽（#587） | 仍遵循本地“额度用尽时”开关 |
| 网页登录 | 采用上游页面加载生命周期 | 保留本地多域名来源、MiniMax 回退链和日志脱敏；登录期间轮询只用于千问和 Qwen.ai |
| Phone Link | 快照增加卡片明细 | 不转发 Code Switch R 读数；会话只标注实际发送的供应商 |
| Windows | WorkBuddy、Claude 桌面版缓存、边框与抗锯齿、可缩放设置窗口、端口回退、托盘按启用项过滤 | 保留本地设置页、托盘布局、拖放和语言集合；托盘菜单仍使用本地统一读数，多组额度加组名；切换供应商后立即刷新托盘菜单 |
| 本地化 | 按键、按语言三方合并，无译文冲突 | 补齐简体中文，目录共 2217 键 |

## 未移植

- 设置页迷你侧栏：本地侧栏结构不同；对应测试 `SettingsSidebarTests` 一并移除。
- 与摄像头缺口融合的液态动画、截图圆角处理，以及 `CursorGeometry` 相关的命中和性能优化：本地双翼与命中逻辑已独立实现。
- 将登录项移出刘海右键菜单：本地继续保留；对应测试 `NotchContextMenuTests` 移除。
- 西班牙语选项，以及需要下载浏览器的 Windows 设置布局 CI 步骤（测试脚本已保留）。

## 验证与限制

- macOS：366 个源码文件类型检查 0 错误（SDK 26.5，同步前基线同样 0 错误）。
- 测试代码：本机没有 XCTest，用临时桩模块做类型检查并与同步前对照，没有新增的真实错误，测试未运行。同步前已有的编译问题仍在：`MergesWithTheCutoutTests`、`FullScreenAutoFoldTests`、`AccountNicknameTests`、`CodexOpenRolloutTests`、`CodexUsageTests`、`KiloProviderTests` 引用了本地不存在的接口或重复定义用例。
- 本地化检查与 Windows JS 测试通过；`test-settings-layout.cjs` 需要 Playwright，未运行。
- Rust 代码未编译，只核对了模块声明、命令注册、页面调用和配置默认值。
- 未验证：签名构建、界面实际效果、系统授权弹窗、各新供应商的真实读取、Windows 实机。

# 2026-11-16 上游 v1.24.0 / v1.25.0 及后续修复整合（随 v1.25.0 发布）

- 来源：<https://github.com/vinzdg/codenotch>；已整合基线 `9e7cd3d`（v1.23.0 appcast），目标 `8405178`（v1.25.0 之后 64 个提交，Fix #533/#546/#553/#554），229 个提交、238 个文件。后续同步以 `8405178` 计算增量。
- 本地起点 `bdbe323`（`1.23.5` / build `757`），工作区干净；同步前已建立备份分支 `backup/main-before-upstream-sync-20261116`。以 `9e7cd3d` 为基线用 `git merge-tree` 生成三方合并结果落到工作区，没有建立上游合并历史，随后按用户要求将版本号更新为 `1.25.0` / build `758`（Windows 同步为 `1.25.0`），提交并以 `v1.25.0` 标签触发发布流程。
- 三方合并共 52 个冲突文件，冲突时以本地功能为准。保留本地版本号、GoldenTangerine 更新源、公钥、签名、`site/` 发布产物、工作流和 `Makefile`（上游改为只认 project.yml 团队 ID 的签名判定未采纳）。
- 注意：GitHub fork 页面显示的 “345 ahead / 1127 behind” 与冲突提示来自 `origin/main` 的发布机器人历史（只含 dmg/appcast 提交），与本地 `main` 没有共同祖先；不要点击 “Discard 345 commits”，否则会清掉已发布的站点产物。

## 同步内容与本地适配

| 范围 | 本次结果 | 本地兼容约束 |
|---|---|---|
| 菜单栏改版 | 菜单中改为与刘海一致的额度卡片（每张可展开 Detail）、点击动作、按剩余排序、可视化指示条（#376）、设置中的“菜单栏”分组、活动脉冲 / 等待红点 / 完成闪烁 | 按用户选择完整接入（含脉冲），StatusItem 相关源码与测试采用上游版本；“全部刷新”同时等待本机与 Code Switch R 联动读数完成；菜单栏仍显示联动环读数 |
| 卡片共享 | 上游将提示卡拆为 `ProviderLimitsContent` / `ProviderDetailContent` 供刘海与菜单共用 | 本地 Code Switch R 联动卡片、刷新中提示、查询图标、完整高度模式（不限会话 / 费用行数）都放入共享视图；联动卡片在菜单中也带 Detail 开关 |
| 环排序 | 排序方式改为手动 / 剩余 / 消耗缺口 / 最早到期（`RingOrder`），旧开关自动迁移 | 刘海中仍只对本机账号排序和隐藏，Code Switch R 联动环保持原顺序；设置说明同步补充 |
| 自动隐藏 | 从不 / 全屏时 / 有窗口遮挡时（`AutoHideMode`），旧“全屏折叠”设置自动迁移 | 保留本地悬停延迟、触发高度、几何预览与双翼逻辑 |
| 额度上限与提醒 | 计划额度上限（手动 / 推断 / 混合）、可选提醒阈值 75–90%、手动计数供应商 | 额度用尽仍只按“额度用尽时”开关提醒；联动额度也使用同一提醒阈值 |
| 新供应商 | Higgsfield、Krea、手动计数、Grok 多 `GROK_HOME`、codex-auth 多账号、DeepSeek API Key 读取余额、MiMo 端点预设、Antigravity ACP / 多版本 | 新条目通过查询目录一次性导入，Higgsfield / Krea / 手动计数默认关闭，删除后不恢复；DeepSeek 改由 `DeepSeekProvider` 读取（登录或 API Key），条目 ID 不变；codex-auth 非激活账号不认领活动 |
| 供应商修复 | Codex prolite 周额度、Claude 仅周额度、Kiro V2、Kimi 月额度、OpenCode Go 控制台 Key、Ollama 请求总数、Pi 会话、Claude 会话按标题命名、费用索引改用 stat 与读数不变时不重复采样等 | 随自动合并接入；Antigravity 账号显示保留本地逻辑（所有配置都可显示本地会话） |
| MiniMax | 中国区控制台迁移到 minimax.cn，登出时同时清理旧域名 | 保留本地 Key → Cookie → WebView 回退链，`sk-api-` Key 仍不用于查询额度（上游 #516 中国区尝试 sk-api Key 的部分未采纳）；中国区登录标记随新域名重新生成，旧登录需要重新登录一次 |
| 已用尽读数 | 被限流且读数已达 99% 以上时显示为 100% | 重建窗口时保留本地的 `quantity` 与估算标记 |
| 未移植 | #544 折叠胶囊周边停留 0.3 秒后展开、点击穿透 | 依赖本地早已移除的 `CursorGeometry`，本地已有可配置悬停延迟；相关文件与测试继续移除 |
| 语言 | 上游新增西班牙语 | macOS 与 Windows 语言选择保持本地集合，不开放西班牙语；目录中保留上游各语言译文数据 |
| Windows | 任务栏圆环与悬停卡、Claude 多账号行、Qoder、Mistral、Command Code、DeepSeek Harness、消耗缺口、事件服务鉴权令牌、卡片滑动、韩语更新 | 保留本地设置页结构、托盘布局、拖放与“重新居中”、Claude 续期最多 3 次、版本号与更新源；西班牙语不开放，`test-es-i18n.cjs` 改为 `test-language-set.cjs` |
| 本地化 | 按键、按语言三方合并目录：新增上游 210 个键，52 处简体中文冲突保留本地译文 | 新增及组合文案补齐简体中文，目录共 2029 键 |

## 合并中顺带修复

- 上游 `AgentSession.named(_:)`（会话按标题命名）重建会话时会丢掉进程、hook 与原生会话键，已改为完整保留，避免 Code Switch R 会话路由失效。
- 上游菜单栏脉冲依赖活动回调调用 `StatusItemController.setActivity`，本地活动路由不经过该回调；改为在 `updateActivity()` 中按路由后的会话逐个下发（含 Code Switch R），会话消失的供应商补发空列表停止脉冲。
- 上游“已用尽读数”的重建、DeepSeek 切换读取来源时的读数作废，都改用本地现有接口实现（本地没有 `providerContextChanged`）。
- 读数超过一天显示为“N 天 / N 天前”，按本地 `ElapsedCopy.Span` 结构补充 `days`。
- Code Switch R 设置页的供应商拖动排序原先使用 `draggable` 懒加载载荷，拖动开始时不记录来源，投放被一律拒绝；改为与账号页相同的 `onDrag` + `dropDestination` 写法，向下拖放在目标之后、向上拖放在目标之前。顺序写入 `codeSwitchProviderOrder` 后经 `ActivityRouting` 同步到刘海与菜单栏中的联动圆环顺序。

## 验证与限制

- macOS：SDK 26.5 + 临时编译的 SwiftNIO 2.x / Sparkle / swift-collections 1.2.1 依赖下，全部 318 个应用源码文件类型检查 0 错误（同步前基线同样 0 错误）；导出可测试模块后，13 个 Swift Testing 测试文件（含 Code Switch R 拖动排序测试）类型检查 0 错误。本机只有 Command Line Tools，没有 XCTest，XCTest 用例未编译；按项目约定未打包、未运行应用或测试。
- 本地化：`Scripts/check-localization.py` 通过（2030 键，简体中文与格式参数一致）；`Scripts/test-notch-localization.mjs` 通过（`showPace` 随上游消耗缺口逻辑补入测试上下文）。
- Windows：`check-ui-scripts.mjs` 及 notch / settings / taskbar 等页面内联脚本语法检查通过；`test-accounts-taskbar`（43）、`test-deficit`（25）、`test-qoder-usage`（9）、`test-codex-headline`（5）、`test-carry`（12）、`test-reset-card`（4）、`test-light-surface`（3）、`upstream-sync.test.mjs`（4）、韩语 / 语言集合 / Linux 刘海等脚本全部通过。本机无 Rust 工具链，Rust 代码只做了模块、引用、命令注册与配置默认值的脚本核对，未编译或运行单测。
- 未验证：完整 XCTest、签名构建、菜单栏卡片 / 脉冲 / 指示条的实际效果、自动隐藏“有窗口遮挡时”模式、Higgsfield / Krea / 手动计数与 DeepSeek API Key 的真实读取、Windows 实机运行。

# 2026-10-15 上游 v1.23.0 功能整合（随 v1.23.0 发布）

- 来源：<https://github.com/vinzdg/codenotch>；已整合基线 `bcb28894d1514fef5a810595d64b44a3817c2076`（v1.22.0），目标 `9e7cd3d`（v1.23.0 appcast），61 个提交、146 个文件。后续同步以 `9e7cd3d` 计算增量。
- 本地起点 `586867f`（`1.22.4` / build `332`），工作区干净。以 `bcb2889` 为基线生成三方合并结果落到工作区，没有建立上游合并历史，未暂存、提交或发布。
- 保留本地版本号、GoldenTangerine 更新源、公钥、签名、站点产物和工作流；上游 1.23.0 发布说明未并入。详细决策见 [本次计划](plans/2026-10-15-upstream-sync.md)。

## 同步内容与本地适配

| 范围 | 本次结果 | 本地兼容约束 |
|---|---|---|
| 额度显示 | 剩余模式、耗尽双环关闭、按剩余自动排序、隐藏耗尽账号；空周额度作为阻塞附加到快照 | 均为设置项；双环关闭本地默认关闭；排序和隐藏只作用于刘海中的本机账号，Code Switch R 联动环、菜单栏和额度提醒不受影响；剩余模式同时作用于联动卡片和独立内圈 |
| Dock 风格 | 左、右、下边缘悬浮玻璃板，顶部回退为深色玻璃；面板声明活跃外观（私有选择器）；卡片使用独立的卡片样式 | 在本地刘海视图中实现；悬浮时隐藏设置半弧和六点手柄但保留用户偏好；命中区域、卡片位置和面板深度计入 5pt 间隙；设置入口沿用本地右键菜单，不重复添加 |
| 新供应商 | oMLX（含活动、速度与每日 Token）、Muse、Grok Bot | 通过查询目录一次性导入，默认关闭，删除后不恢复；oMLX 地址更新经查询目录包装层找到原始供应商；机器人忙碌状态为 oMLX 单独记录 |
| 远程主机 | SSH 读取远程 Claude/Codex 令牌并查询用量 | 与自定义端点并列注册到本地存储，只重建连接参数变化的条目，启动时不清除归档读数；远程账号不计入 Costs、Code Switch R 和本机钥匙串授权 |
| OpenCode 活动 | 自定义端点的 OpenCode 桥接插件与活动监控 | 插件仅在设置中点击按钮后安装；会话按端点 ID 合入本地活动路由与忙碌判断，不扩展原生 ActivityCoordinator |
| Claude 接口 | 去掉 `cedar_ember=1`、并发请求合并、只限制本地退避计划上限 | 接口复用间隔取上游下限与查询条目周期的较小值，本地自定义周期继续生效 |
| 其他修复 | 显示器重配后控制器释放、常显时钟、ResetCopy 格式化缓存、Perplexity 旧条目清理、ZCode 凭据、DeepSeek 节假日、未打开的 Claude 会话过滤、呼吸圆盘、企业额度预测 | 时钟修复保留 Code Switch R 每日预算的逐秒刷新；单显示器重配仍走本地预览定位；节假日检查按查询目录中启用的 DeepSeek 条目判断 |
| 未移植 | CursorGeometry 光标几何缓存重构 | 本地悬停、拖动和命中逻辑已独立实现，相关文件与测试移除 |
| Windows | 全屏折叠与平滑避让、剩余模式、过期 Claude 额度弧、企业额度上限、BOM 配置、agy 数字时区、GLM_API_KEY、ZCode、Claude 每账号 5 分钟请求下限与退避持久化 | 保留本地设置页结构、托盘、拖放定位和“重新居中”行为；补齐中文、繁体中文、俄语、乌克兰语文案 |
| 本地化 | 并入上游新增 20 个目录键，为本次新增的 62 条文案补充简体中文 | 目录共 1772 键，全部带简体中文且格式参数一致；设置说明补充“只作用于本机账号 / 联动环保持原顺序” |

## 需要注意的行为变化

- 存储发布快照时会把用尽的每周额度作为阻塞附加到账号上（上游行为，不受“耗尽时双环关闭”开关控制）：主圆环显示为耗尽状态，卡片、菜单栏和手机端显示“每周额度已耗尽”。
- Windows 的 Claude 每账号最快 5 分钟请求一次（含手动刷新与失败重试），与上游一致；Windows 没有自定义查询周期，macOS 仍以查询条目周期为准。
- Dock 风格依赖 AppKit 私有选择器 `_hasActiveAppearance`，只在悬浮时声明；系统移除该选择器时退化为磨砂玻璃。

## 验证与限制

- macOS：SDK 26.5 与临时 SwiftNIO/Sparkle 依赖下，全部应用源码类型检查通过（0 错误）；同步前基线同样为 0 错误。按用户要求未进行本地打包、完整编译和测试运行。
- Windows 页面与本地化脚本：`Scripts/test-notch-localization.mjs`、`windows/scripts/` 下 5 个脚本、`windows/test-*.cjs` 4 个脚本、`upstream-sync.test.mjs`（4 项）和 `test-codex-headline.cjs`（5 项）全部通过；两页内联脚本语法检查通过。上游新增的两个脚本已按本地页面结构调整（语言表只含本地支持的 5 种语言、主圆弧绘制在 `svg.ring` 层）。
- Rust：逐项核对合并代码引用的函数、配置字段默认值和 `windows` crate 特性；本机无 Rust 工具链，未编译或运行单测。
- 测试源码调整：上游 Dock 几何测试改用本地接口（手柄偏好、`cellWing`）；耗尽双环测试按本地默认关闭调整；移除未采纳的空闲跳过刷新测试和光标几何测试；新增本机账号排序/隐藏回归测试。
- 同步前已存在、与本地接口不一致而无法编译的测试未在本次修改：`UsageResetWatcherTests`、`QoderUsageTests`、`NotchGeometryTests`、`MergesWithTheCutoutTests`、`KiloProviderTests`、`FullScreenAutoFoldTests`、`CodexUsageTests`、`CodexOpenRolloutTests`、`AntigravityTests`、`AntigravityProfileTests`、`AccountNicknameTests`，以及 `NotchRenderTests`、`NotchLayoutTests`、`NotchEdgeTests` 中引用 `mergedScale`、`localSweep(for:)`、`notchAlongLead` 等已删除接口的旧用例。完整 Xcode 运行测试前需要先处理这些文件。
- 未验证：完整 XCTest、签名构建、Dock 玻璃实际效果、SSH 远程读取、OpenCode 插件安装与活动显示、Windows 实机运行。

# 2026-10-09 上游 v1.22.0 功能整合（未发布）

- 来源：<https://github.com/vinzdg/codenotch>；对比基线 `07ba1db863ffc27c0bdb2397f0091b1a730b97f8`，目标 `bcb28894d1514fef5a810595d64b44a3817c2076`（v1.22.0）。
- 本地起点 `67cd332`，此前 20 个工作区修改已备份并在整合中保留；没有暂存、提交或建立上游合并历史。
- macOS 保持 `1.17.1` / build `332`；Windows 保持 `1.17.1` / `r31`。GoldenTangerine 更新源、公钥、签名配置和发布工作流保持本地配置。

## 同步内容与本地适配

| 范围 | 本次结果 | 本地兼容约束 |
|---|---|---|
| 供应商 | 开关与缓存修复，DeepSeek 钱包币种、OpenCode 新结构/Gemini 活动、Grok 续期、Antigravity bridge 生命周期 | 保留多账号身份、拒绝凭据访问状态与重试退避；Claude 多账号不使用合并 CLI 估算；GLM Start Plan 仍只提示 |
| 新接入 | Qoder 分区登录、Command Code 多账号、Anthropic/Gemini 自定义端点、llama.cpp 指标 | 新目录项一次性导入，删除后不复活；保留端点钥匙串服务、已有手动查询与采样历史；迟到采样不覆盖配置 |
| 刷新 | 按需新鲜度、悬停和任务结束刷新、秒级重置倒计时 | 保留自动刷新关闭、原有间隔、限流退避、旧读数和 Code Switch R 调度；新条目忙碌间隔默认 30 秒 |
| Costs / Activity | 原生 Claude/Codex 多账号、项目与会话统计、按日/周/月查看、套餐和 token 价格估算 | 逐账号确认“仅用于原生直连”后启用；混用或未确认账号不索引；Code Switch R 保留原统计；撤销后停止索引并排除迟到界面结果 |
| 拖动与布局 | 六点沿边拖动、跨角液态动画、可选硬件双翼 | 默认本地布局；双翼仅顶部居中硬件刘海展开时启用；保留机器人、空闲显示、完整卡、宽高预览、位置取消、居中吸附及两个独立入口 |
| 更新提示 | 刘海更新卡、稍后处理与设置红点；Windows 更新检查 | 不替换更新源或签名；由用户选择安装，保留本项目版本与发布流程 |
| Windows | Copilot、Grok、agy 本地时区、六点拖动、重置卡及环显示改进 | 保留数字/柱状/纯图标托盘、列选择、预览、保存失败恢复及 Claude 有限续期 |
| 本地化 | 补齐新增翻译和中文格式参数 | 保留本地不同译文，检查所有目录条目的中文与参数 |

## 验证与限制

验证使用临时依赖、合成账号/日志和隔离配置，没有运行真实应用账号发现或登录。macOS 通过 SDK 26.5 的源码模块编译及动态库链接；当前没有完整 Xcode，不能替代签名归档与真实窗口验收。

Windows Rust 在 macOS host 下完成 175 项单测，4 项需要真实客户端/屏幕的集成测试保持忽略；32 项 JS 回归、更新与登录 UI 检查、5 个 HTML 页面脚本语法通过。Windows 原生交叉编译止于缺少 Windows SDK 的 `assert.h`，未验证 Windows 实机运行。

供应商隔离回归 61 项通过；沿边几何 3630 个断言通过。主代理通过临时 Swift Testing 运行器执行 224 项集成回归（含将所选 XCTest 用例转换为等价断言的临时副本），全部通过；涵盖费用确认/持久化/索引隔离、旧缓存迁移、自动刷新开关与退避、查询脚本超时恢复、Code Switch R 会话路由、独立内圈以及 7 项双翼/拖动兼容用例。3 项真实屏幕测试、1 项钥匙串存取测试和 1 项 XCTest 截图附件测试未计入通过数。1673 项本地化目录校验、Windows 本地化/托盘/开关完整回归及 `git diff --check` 通过。完整签名构建、实际双翼动画、跨屏拖动、更新安装和供应商真实登录仍需对应系统环境验证。

本次评审的 6 项缺陷已修复：跨端点编辑保留后台历史、Claude 供应商专属套餐映射、OpenAI 模型小数点、Codex 增量模型上下文恢复、混合模型逐调用计价，以及首次会话目录延迟创建。新增 10 项隔离回归后，234 项测试（17 个套件）全部通过；模块编译和动态库链接通过。具体边界与验证记录见 [本次计划](plans/2026-10-09-upstream-sync.md#评审修复)。

# 2026-09-14 上游同步

- 来源：<https://github.com/vinzdg/codenotch>，`main`。
- 同步目标：`404f589717d5e6cfa00620cf375e2373770d55b2`。
- 共同祖先：`e8884aa49da9e50f603035b4be349a3d4d9bec9d`。
- 同步前本地：`b85dbd0`，工作区干净。
- 本次以源码同步提交整合上游，随 `v1.6.32` 发布；未建立包含上游历史的合并提交，后续同步需使用本记录的上游目标作为已整合基线。

## 已确认的功能取舍

- 保留本地 Code Switch R 通讯、订阅、供应商过滤/排序、会话绑定、等待状态和断线回退。
- Codex 默认使用 hooks 完成信号。通知设置新增日志辅助识别开关，下一轮活动轮询生效。开启时最多读取 rollout 最后 256 KiB 的完整记录，两种方式均保留数据库线程身份及 Code Switch R 关联。
- 已保存查询目录继续决定已有账户的启停状态；与上游 connected-provider 偏好同步，保留隐藏模型。Kimi/Kiro 仅导入一次，默认关闭；用户开启后保留，删除后不自动重建。
- 保留本地按钮默认隐藏、独立开关、打开设置、自由定位、居中吸附及完整悬浮卡；合入上游拖动时暂停悬浮、全屏折叠开关和终端标签定位。定位会话时保留本地进程启动时间校验。
- 同步时保留本地版本、自动更新地址、发布产物及工作流；发布阶段递增为 `1.6.32` / build `273`。不恢复本地已删除的 `.github/workflows/ci.yml`，上游 `site/Codenotch.dmg` 和 `site/appcast.xml` 未覆盖本地产物；提交前快进纳入远端 `v1.6.31` 自动发布提交。
- Windows 保留本地多语言格式化，同时合入上游模型分组、卡片样式和后端修复。

## 兼容修复

- 额度重置后的立即刷新接入本地独立查询调度，继续遵守自动刷新关闭及限流退避，防止旧重置时间反复触发。
- 通知观察器和 Claude 日用量节奏接入本地联动路由，避免上游快照订阅覆盖 Code Switch R 内容。
- 合并声音选择器、设置窗口参数、语言持久化、手柄布局和悬浮卡尺寸接口。
- 上游手机连接功能沿用其本地账户快照范围，不增加向手机转发 Code Switch R 快照的协议扩展。

## 验证

### 同步后评审修复

- 隐藏模型 ID 始终纳入禁用集合，模型尚未发现时也保留隐藏状态。
- 额度观察器在显示窗口切换时重新建立基线；持续阻塞不再重复触发耗尽提醒，解除后允许再次提醒。
- 额度通知及预览沿用共享音量；多账户快照单独携带原生供应商类型，Claude 每日节奏不依赖账户 ID 格式。
- Windows 俄语接入现有翻译入口，统一语言来源并补齐动态文案。
- Codex 轮询在后台执行，仅为最新且未过期的 rollout 读取尾部；按路径、修改时间、大小及文件身份缓存结果，停止轮询后的旧结果不能发布。默认仍不读取 rollout 内容。
- 新增 `Tests/UpstreamSyncRegressionTests.swift` 和 `node Scripts/test-notch-localization.mjs`，覆盖这些兼容行为。
- 修复后完成应用源码类型检查及临时动态库编译链接，103 项 Swift Testing 回归全部通过（含新增 9 项）；Windows 翻译回归、页面脚本语法和 `git diff --check` 通过。临时链接使用本机 zstd，正式项目仍使用随源码提供的解码器。未重跑需要真实屏幕的 HookPresentation，完整 Xcode/XCTest 与 Windows 运行验证限制仍在。

### 同步时验证记录

- 使用 Command Line Tools、macOS 26.5 SDK、上游锁定版本的 SwiftNIO 和 Sparkle，完成应用源码编译及动态库链接。依赖和运行器均位于 `/tmp/codenotch-sync-check`，未修改项目依赖声明。
- 运行现有 Swift Testing 的 97 项测试：96 项通过，涵盖 ActivityRouting、HookActivity、CodeSwitchIntegration、UsageRefreshRecovery 及部分 HookPresentation。
- 唯一失败为 `HookPresentationTests.peekReportsWhetherAnAlertWasActuallyDisplayed`：环境无可用屏幕，`show()` 无法创建面板；同组的静态渲染及其他联动测试通过。未据此修改应用行为。
- 2 项临时补充测试通过：账户迁移/默认值/开关持久化，以及大日志尾部完成事件识别。持久回归覆盖同时保留在 PreferencesTests、QueryConfigurationTests、CodexUsageTests、ActivityRoutingTests 和 UsageRefreshRecoveryTests。
- 本地化 JSON、plist、Windows 两个页面的 JavaScript 语法、`Scripts/test-signing.sh` 和 `git diff --check` 通过。
- 当前无完整 Xcode/XCTest、XcodeGen 或 Cargo，未完成 `make test`、正式应用打包及 Windows Rust 编译。临时动态库编译和测试不替代这些检查。

## 2026-09-14 上游 `v1.11.0` 功能同步

- 来源：<https://github.com/vinzdg/codenotch>，`main`。
- 上游功能树：`6844681690df9a26c1d12c1148e6203d0f78d582`；上游 appcast：`6c28672c300fadcb7fb59a277ba9d3997d74f1d2`。
- 本地同步基线：`bc979109171b7d9adbb2f5c8c07835cab11d525a`（`v1.6.33`）；该基线也是本次上游历史的共同祖先。
- 本次先在工作树中完成同步与冲突修复，经评审和回归验证后作为 `v1.6.34` 发布。

### 合入的上游功能

- Kiro、MiniMax、Claude 每日用量节奏、Codex Spark/代码审查额度、全屏应用折叠开关、DeepSeek 计费与登录修复、重置/耗尽即时提醒，以及 Windows 环和悬浮卡更新。
- MiniMax 支持 Token Plan/Coding Plan 额度解析、国际/中国大陆区域、Coding Plan 密钥、可选 Cookie 标头和 Codenotch 自有 WebView 登录；新 provider 默认关闭，并避免与已有手动 `nativeID` 条目重复。
- 补齐本次新增设置、更新说明和 Phone Link 中文文案；清理 catalog 中重复键，保留两类“今日”语义可用的统一翻译。

### 冲突取舍

- 保留本地 Code Switch R 通讯、订阅、供应商过滤/排序、会话绑定、等待状态、断线回退和本地查询模板/手动配置；上游快照不覆盖联动协议或本地调度。
- 上游 `822b438` 暂停显示手机配对入口；本地保留 Phone Link 协议、配对窗口、服务器和菜单入口，`PhoneLink.isAvailable` 继续为 `true`。
- 保留本地版本 `1.6.33` / build `274`、Sparkle 公钥、更新地址、`site` 发布产物和工作流，不采用上游 `1.11.0` 版本号或其发布产物覆盖本地配置。
- WebView 会话只清理所属站点及 MiniMax 的关联 host；Code Switch R 的通讯数据不扩展到手机协议。
- MiniMax/DeepSeek 登录只通知使用内置账户的查询条目，不触发同名手动查询。MiniMax 切区时废弃旧请求、归档读数和旧区域限流，关闭旧登录窗口；两区 WebView 登录状态互不冒用，切回原区域可沿用其会话。

### 本次验证

- 应用 Swift 源码类型检查和临时动态库链接通过；106 项 Swift Testing 回归全部通过（含新增 MiniMax 条目路由、旧请求失效与切区限流测试）。临时链接借用本机 zstd，未更改项目依赖。
- `python3 Scripts/check-localization.py` 检查 969 项通过；Windows 翻译脚本、签名脚本、MiniMax XCTest 语法检查和 `git diff --check` 通过。
- 当前环境只有 Command Line Tools，没有完整 Xcode/XCTest、XcodeGen 或 Cargo；新增 XCTest 无法运行，临时链接与回归不能替代应用打包、屏幕交互和 Windows Rust 构建。

### v1.6.34 发布准备

- 发布前快进纳入 `d012162` 的 v1.6.33 自动发布站点提交，不覆盖本次同步的源码或既有用户改动；本地版本递增为 `1.6.34` / build `276`。
- MiniMax 设置页接入区域、密钥及 Cookie；失效密钥可回退到 Cookie/WebView，切换凭据或区域时废弃旧读数与限流。网页及 API 都检查内外层认证、限流状态，额度正文不再进入公开日志。
- 应用源码临时模块构建及 108 项 Swift Testing 回归通过，包含 Code Switch R 和实际执行的 MiniMax 网站脚本；977 项中文目录翻译与参数检查通过。
- 本机只有 Command Line Tools，无法执行完整 XCTest、正式 DMG 构建或真实账户 WebView 联调；`v1.6.34` 发布工作流将在打包前运行完整 XCTest。

### v1.6.35 发布修复

- `v1.6.34` 发布工作流的 116 项 Swift Testing 通过，但 MiniMax WebSession XCTest 的 3 处断言仍匹配旧状态码表达式，导致测试阶段失败、未生成安装包。
- 移除与脚本写法绑定的断言；`MiniMaxSiteScriptTests` 继续实际运行国际和中国大陆区域的额度、登录脚本，验证嵌套 1004、2045 和 429 状态映射。
- 保留失败的 `v1.6.34` 标签，将应用版本递增为 `1.6.35` / build `277`；该版本包含 v1.6.34 的全部变更，完整 XCTest 和打包仍需发布工作流验证。

## 2026-09-17 上游 `v1.12.0` 及后续优化同步

- 来源：<https://github.com/vinzdg/codenotch>，`main`。
- 已整合基线：`6844681690df9a26c1d12c1148e6203d0f78d582`；本次目标：`32512080d5ff506e6405b9a1a2f82264136ae06d`，相差 55 个提交、53 个上游文件。
- 同步前本地：`60b4a02`（`1.6.43` / build `293`），工作区干净。同步与评审阶段仅修改工作区；随后按用户要求准备发布 `v1.6.44` / build `295`，并快进纳入上次发布记录 `557a8af`。后续同步应以上述上游目标计算增量。
- 用户确认同时同步 macOS 与 Windows 源码，以本项目现有功能为主。

### 合入与本地适配

- 深色玻璃、可调预警/紧张颜色阈值、虚线辅助额度环、乌克兰语与上游翻译更新。保留全部既有中文翻译并补齐新增文案。
- 阈值同时作用于 Code Switch R 配额列表、每日预算和独立内圈；默认保持 50% / 70%，实际额度通知规则不变。修复上游越界值未保存、从高阈值恢复默认失败及非有限值问题。
- 活动监控改为按启用账户管理，以本地查询条目映射原生供应商；删除、停用或变更账户时重新计算。Code Switch R 开启期间仍监控 Claude/Codex 各配置的原生会话，保留线程身份、hooks 合并和供应商关联。
- 合入本地化 bundle 缓存、Core Animation 活动弧、全屏查询缓存与鼠标事件去重。保留本地拖拽热区、自由定位、刘海避让、独立内圈和几何设置实时预览。
- Windows 合入设置页与按需创建窗口、三档尺寸、周额度环、低于 1% 的精度、已用/剩余显示、远期重置日期、系统时间格式、减少动画、会话溢出计数、不抢焦点、Claude 令牌续期和限流修复。
- 修复上游 Windows 设置页残留的 `remoteSwitch` 代码片段造成的 JavaScript 语法错误；保留本地中文/俄语动态文案入口，与新格式化逻辑使用同一语言来源。
- 保留 Phone Link、本地版本号、Sparkle 公钥与更新地址、发布站点和全部工作流；Windows 版本仍为 `0.3.0`。保留可本地构建的 NSIS 配置，不导入上游安装包发布流程或宣称本项目已发布 Windows 安装包。

### 验证与限制

- macOS 全部应用 Swift 源码编译及动态库链接通过，使用 macOS 26.5 SDK、现有临时 SwiftNIO/Sparkle 依赖和本次从仓库源码编译的 zstd 解码器。未更改项目依赖声明或启动应用读取真实账户。
- 157 项 Swift Testing 回归通过（8 个测试套件），覆盖会话路由、hooks、Code Switch R、每日预算/内圈、MiniMax、查询超时恢复及新增阈值和监控测试；其中重新启用监控测试分别覆盖同步、异步首次扫描。查询辅助进程从当前源码构建。
- 首轮发现 3 项窗口几何测试在无 `NSScreen` 环境失败；临时运行器仅在屏幕列表为空时排除这 3 项，仓库测试保持原样。它们仍需在有屏幕的环境验证。
- 1073 项中文翻译和格式参数检查通过（含本次应用内发布说明）；Windows 页面语法、本地化/日期/百分比、开关失败回退检查及模拟 Tauri/DOM 的设置页启动通过。新增及修改的 XCTest 文件语法检查、plist、Windows JSON/TOML 和 `git diff --check` 通过。发布脚本 14 项测试通过。
- 当前没有完整 Xcode/XCTest、XcodeGen 或 Cargo，未执行完整 `make test`、正式应用打包、Windows Rust 编译和真实 WebView2 交互。模拟页面与临时 Swift 测试不替代这些检查。
- 临时编译参数与日志位于 `/tmp/codenotch-sync-20260917/`。

### 评审修复

- 停用时清空七种活动监控的会话缓存；协调器先订阅再启动监控，并跳过订阅时的旧值重放。重新启用后的首个新状态建立通知基线，后续真实忙碌到完成仍正常通知。
- 恢复 Windows 托盘数字、柱状、纯图标布局、供应商选择、1–5 列增删和图标预览。读取已有配置不写回；保存失败恢复原值，忙碌时拒绝重复操作，预览忽略过期响应。
- 补齐 Windows 乌克兰语设置、状态、用量卡片与动态文案；验证显式选择和系统自动选择。
- Claude 续期在同一到期时间下最多尝试三次，失败后分别等待 10、20 分钟；到期时间变化重置预算，但保留冷却。新增 Rust 边界测试，当前无 Rust 工具链，尚未执行。
- 修复后重新编译全部 macOS 应用源码并运行上述 157 项测试；Windows JavaScript 回归覆盖布局、列数、保存回退、重复点击、乱序预览及翻译键覆盖，全部通过。未启动应用或续期进程访问真实账户。

## 2026-09-17 上游 `v1.13.1` 同步

- 来源：<https://github.com/vinzdg/codenotch>，`main`。
- 已整合基线：`32512080d5ff506e6405b9a1a2f82264136ae06d`；本次目标：`11014c65ca2d424da7ea5aec782af32303865cb2`，相差 39 个提交、59 个上游文件。
- 同步前本地：`d636bda`（`1.6.48`），工作区干净。用户确认同时同步 macOS 与 Windows 源码，以当前项目主要功能和已有定制为准。功能整合与评审阶段保留工作区修改；随后按用户要求准备发布 `v1.6.49` / build `305`，并快进纳入上次发布记录 `323c423`。后续计算上游增量应使用本次目标。

### 合入与取舍

- 合入 Codex 数据库/WAL 缓存、分块日志读取和边界处理，Antigravity 文件属性读取优化、Kimi 无磁盘路径比较、Ghostty 标签定位及独立全屏检测定时器。全屏缓存同时延长到两秒，避免本地鼠标轮询继续频繁查询 WindowServer；应用/空间切换仍立即刷新并补查。
- Codex 缓存保留本地线程 ID、后台扫描、停用清空及 Code Switch R 会话关联。数据库与 WAL 分别保存时间和大小，缓存包含路径并加锁，避免不同账户混用。日志完成检测继续默认关闭；开启时保留结果缓存，每次最多扫描四个 256 KiB 分块。
- 合入 Claude 拒绝授权状态、无额度提示与续期运行目录/参数限制，GLM Start Plan 状态说明，Kiro 同时解析标准输出与标准错误，Grok 完整可信签发者匹配，以及空 Codex 重置额度区隐藏。
- 合入 Windows Grok、四边停靠、跨显示器拖放与显示器选择、用量托盘菜单、未变化菜单不重建、POST 事件接收和有界会话存储。修复上游新增 Grok 后托盘单项刷新仍落入 Claude 分支的问题。
- 保留 Windows 数字/柱状/纯图标布局、配置迁移、供应商选择、列数及预览，并恢复对应 Tauri 命令与图标刷新。保留本地同一令牌最多三次、间隔 10/20 分钟的续期策略，不采用上游无限次数退避重试。
- 保留 Code Switch R、多账户、自定义查询、独立内圈、刘海尺寸/布局、悬停延迟、Phone Link、本地版本、Sparkle 配置、站点和工作流。仅移植上游 Windows 页面语法检查脚本，不引入上游发布产物或版本号。
- 保留正确的本地中文格式文案，移除上游已废弃且本地未修改的五个翻译键；新增八个目录键均含简体中文。补齐 Windows 新增设置的中文、俄语、乌克兰语。更新未发布日志与说明。

### 验证与限制

- macOS 全量应用 Swift 源码编译和动态库链接通过，使用 macOS 26.5 SDK 与既有临时 SwiftNIO/Sparkle 依赖。编译仍有已有的 Swift 6 隔离警告，以及临时 zstd 对象的部署版本警告；本项目使用 Swift 5 模式。
- 161 项 Swift Testing 回归通过（8 个测试套件），覆盖会话路由、hooks、Code Switch R、查询超时恢复、MiniMax、额度环、活动监控，以及新增的多账户缓存身份、跨分块/有界日志读取和授权拒绝持久化测试。测试仅使用合成数据和隔离设置。
- Windows 两项模拟 DOM/Tauri 行为回归通过，覆盖设置页启动、已保存托盘布局、系统语言解析、保存失败回退、Grok 额度环、卡片渲染和四边切换；两页内联脚本语法检查通过。可复用命令见 `windows/README.md`。
- 567 项翻译格式参数检查通过，目录共含 1078 项简体中文；新增/修改 XCTest 文件语法检查与 `git diff --check` 通过。
- 本机没有完整 Xcode/XCTest、XcodeGen 或 Rust/Cargo，未执行完整 `make test`、应用打包、Windows Rust 编译和真实 WebView2/多显示器交互。临时 Swift 测试入口在没有 `NSScreen` 时跳过三项既有窗口几何测试；新增的上游 XCTest 保留在仓库，待完整 Xcode 环境运行。
- 编译参数和日志位于 `/tmp/codenotch-sync-1131/`。未启动应用读取真实账户或执行真实令牌续期。

### 评审修复与优化

- Codex 桌面线程缓存仅复用成功结果；SQLite 临时锁定等读取失败在下次轮询重试，不再把空结果缓存到下一次文件变化。合成数据库的独占锁回归验证解锁后无需写入即可恢复。
- Windows 拖放按鼠标释放点选择显示器与最近边缘，重新获取已连接显示器；屏幕间隙选择最近显示器，保留负坐标和不同缩放比例支持。补充跨屏、底边、负坐标、间隙及空屏幕列表测试；没有屏幕时也结束前端拖动状态。
- Windows 托盘在保留历史额度的同时显示登录、刷新失败状态和原因；菜单比较全部显示文本，包含次要额度、重置时间和状态变化。
- 合并托盘的两个轮询线程为一个两秒刷新循环，图标、菜单和提示文本复用同一批供应商快照。统一提示文本入口，仅在显示内容变化且原生更新成功后保存显示缓存；设置中的百分比选择器复用相同额度选择逻辑。补充菜单状态与精确百分比一致性测试。
- 将 macOS 拒绝授权后停止读取的说明限定为 Claude Code，明确其他供应商可能使用自身登录来源或再次询问；通用重新授权按钮说明同步调整，并更新对应翻译。
- 修复后 macOS 全量源码编译及动态库链接通过，162 项 Swift Testing（8 个套件）通过。独立缓存复现程序确认数据库解锁后缓存查询恢复；13 个新增/修改 Swift 测试文件语法检查、565 项现有翻译格式参数检查、两项 Windows 模拟页面回归及两页脚本语法检查通过。翻译检查数量因替换授权说明键而变化。
- 新增五项 Rust 回归测试已保留；当前缺少 Rust/Cargo，未执行这些测试或 Windows 编译。完整 XCTest、三项无屏幕环境跳过的几何测试及真实 Windows 多显示器/WebView2 交互仍需相应环境验证。未提交或发布。

### v1.6.49 发布准备

- 版本调整为 `1.6.49` / build `305`，提交信息、更新日志和应用内更新说明仅描述实际功能变化，新增说明含简体中文。
- 发布工具 14 项测试通过；首次运行受默认 Swift 模块缓存写入限制，改用临时目录后全部通过。既有功能回归结果与环境限制见上文。
- 新版本标签沿用现有 macOS Release 自动打包流程；Windows 工作流仍为手动触发，当前标签不会发布 Windows 安装包。
