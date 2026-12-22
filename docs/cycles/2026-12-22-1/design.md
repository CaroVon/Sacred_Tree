# 设计票 2026-12-22-1（architect 出票，designer 评审后修订）

输入：playtest.md（模拟试玩无效，只有截图审阅）、baseline.md、art_audit.md、backlog.md、docs/playtest/2026-11-22/试玩报告.md，以及分支 `cycle/2026-12-14-1--recalibrate` 上的 calibration.md。异构第二意见：`critique_kimi.md`（opencode-go/kimi-k3，本轮唯一一次 opencode 调用）。

## 评审要点

- 硬性规则：没有票违反。第 8 票本身就是在修 seal_box 违反规则 4 的问题。第 2 票的验收统一成规则 2 的 35–55% 硬线。
- 需要拍板：第 2 票（数值 / 新传说）、第 3 票（新机制）标得正确。其余票不改规则、数值或牌型，第 1 票同步的是已拍板的数值。
- owner：第 9 票从 deepseek 改成 engineer（UI、数据驱动、测试），DeepSeek 只负责文案。
- 粒度：第 2 票选 A 时建议拆成 2a 封金匣传说化 和 2b 校准；第 8 票把封金匣美术拆出去。
- 第 3 票采纳 kimi 的意见：方案 A 的触发条件收紧为与疏枝同口径，每回合 1 次；补上解印、落叶的交互测试；共同加「推荐能长出分叉的修剪」。
- 顺序：1 → 3 → 2（校准）；4 → 5（都改 season.gd）。模拟试玩复测依赖 DeepSeek 充值，不阻塞合入。

## 票

| # | id | 类型 | 拍板 | 优先级 | 负责 |
|---|---|---|---|---|---|
| 1 | sync-make-cards-372da71 | bugfix | 否 | 1 | engineer |
| 2 | legend-gap-calibration | balance | **是** | 1 | engineer |
| 3 | tree-full-no-loss-prune | mechanic | **是** | 1 | engineer |
| 4 | auto-pulse-ghost-label | bugfix | 否 | 1 | engineer |
| 5 | stuck-banner-condense | ux | 否 | 2 | engineer |
| 6 | market-price-legibility | ux | 否 | 2 | engineer |
| 7 | playtest-provider-preflight | bugfix | 否 | 2 | engineer |
| 8 | art-redo-remaining-19 | art | 否 | 2 | artist |
| 9 | land-legend-and-glossary-fix | ux | 否 | 2 | engineer |
| 10 | early-report-leftovers | bugfix | 否 | 3 | engineer |
| 11 | preview-number-unify | polish | 否 | 3 | engineer |
| 12 | hand-fan-readability | polish | 否 | 3 | engineer |

### 1. make_cards.py 同步 372da71 手改的 .tres，并加 --check（`sync-make-cards-372da71`）

- 类型 / 负责 / 优先级 / 需拍板：bugfix / engineer / 1 / 否
- **问题**：main 上的 372da71 直接改了 12 张牌的 .tres，make_cards.py 没跟着改。当前分支脚本里还是 link_all_cap=2，熔炉七张也是旧值。重跑脚本会回滚这些改动，第 2 票的校准也会建在错误数据上。
- **方案**：从 cycle/2026-12-14-1--recalibrate 分支的 a778855 只取 game/tools/cards/make_cards.py 中同步 372da71 的几段：gear_perpetual、forge 七张、mirror_myriad、seal_ward、seal_break 和 star_retro 的描述。star_chart 那段不取，本分支已经是 0.06。手工合段，不要整文件 checkout。给 make_cards.py 加 --check：在内存里生成，和磁盘上的 .tres 比较，不一致就列出差异并退出 1。把这个命令写进 CLAUDE.md 的命令段。
- **验收**：重跑 make_cards.py 后 git status game/data/cards 没有改动；--check 退出 0；手动改坏一个 .tres 后 --check 退出 1（改完还原）；全量测试通过（输出里没有 SCRIPT ERROR / Parse Error）。
- **风险 / 评审修改**：数值不变，对平衡和 parity 都没有影响。【评审】核实过：372da71 在 main 和 HEAD 上，a778855 只在 recalibrate 分支上，所以 proposal 里写明了来源分支，并要求只合需要的段落。验收里的「165 个」改成全量通过加脚本错误检查（CLAUDE.md 只写了 136+，具体数会变）。不违反硬性规则，同步的是已拍板的数值，不需要拍板。第 2 票依赖本票。

### 2. 缩小传说加成差距并完成平衡校准（`legend-gap-calibration`）

- 类型 / 负责 / 优先级 / 需拍板：balance / engineer / 1 / 是
- **问题**：基线 any 66.5%，极差 28.3pp（木 65、封印 36.7）。上轮方案 A 有传说时达标（42.5–55%，极差 12.5）；无传说时木 34.2、齿轮 30、熔炉 26.7、镜像 29.2，主要卡在第 2 年春。传说加成：齿轮 +25、商会 +3。根因是结构性的：木、齿轮、熔炉、星辰、镜像各有 2 张同流派传说（含桥牌），商会和封印只有 1 张，传说之选的出现概率和加成都不对等。
- **方案**：共同起点：从 cycle/2026-12-14-1--recalibrate 分支 cherry-pick 214894b（目标 Y2 7500/21000/54000/140000、Y3 160000/680000/1.8M/4.6M，加 13 张牌的调整，改数值走 make_cards.py），叠加选中的方案后跑 calibrate.py real 120，有传说和 --no-legendary 两种模式都跑。不压乘法叠加，不动藤。方案 A：把封金匣 bridge_sealcoin 升为传说，加一条改写规则的被动，让每个流派都有 2 张同流派传说；永动机、锁藤小幅回调；第 2 年春降到约 6000。被动的具体文案和数值要先写成子设计，交用户确认后再实现。方案 B：只回调永动机、锁藤、万象镜、镜炉、凤凰羽，第 2 年春降到 5500–6000。方案 C：直接合入 214894b，把无传说标准放宽到 ≥25% 并且不当硬线。
- **选项**：
  - A. 传说平权（推荐）：封金匣升为商会·封印的传说，加改写规则的被动（被动文案另行确认），每个流派都有 2 张同流派传说；齿轮的传说小幅回调，第 2 年春降到约 6000
  - B. 削强势传说：回调永动机、锁藤、万象镜、镜炉、凤凰羽，第 2 年春降到 5500–6000，不加新东西
  - C. 放宽标准：直接合入上轮校准，无传说标准改为 ≥25% 并且不当硬线，有传说仍然 35–55%（期望 40–55%）、极差 ≤15
- **验收**：硬线（硬性规则 2）：七个主流派规划者 bot 有传说时通关 35–55%，极差 ≤15pp（calibrate.py real 120）；40–55% 是期望值，不是硬线。无传说按所选方案的标准记录。目标梯度：季内 ≥×2.5、天灾 = 冬、每年春 ≥ 上年春 ×8（第 2 年春 6000 时满足：6000 ≥ 87×8，160000 ≥ 6000×8）。test_parity 通过；calibration.md 写进 docs/cycles/2026-12-22-1/，附两种模式的逐流派表。必须在第 1、3 票落地之后校准。
- **风险 / 评审修改**：A 要改传说池，bot 的 _rank_card、图鉴和测试里的牌数断言都要同步，封金匣的立牌要重画。B 可能需要多轮迭代，齿轮、镜像拿到传说后的爽感会下降。第 2 年春降低后要复查 ×8 梯度。【评审】(1) 验收里「35–55%（或 40–55%）」口径含糊，统一成硬性规则 2 的 35–55% 硬线，40–55% 只作期望值，选项 C 的文字同步改。(2) 选 A 等于加一张新传说，带新的改写规则被动（硬性规则 6），被动本身也要拍板，所以 proposal 要求先出子设计。(3) 粒度：选 A 时一个会话做不完（新被动、bot、图鉴、测试、两轮 120 局校准），建议拆成 2a「封金匣传说化」和 2b「校准」两次会话；选 B 或 C 时一个会话可以做完。(4) 依赖里补上第 1 票（make_cards 同步），214894b 的数值必须改在脚本里。目标梯度已按 214894b 的 Y1 [87,220,550,1400] 核算。

### 3. 树满卡死的结构性解法：让修剪不亏或让卡死不发生（`tree-full-no-loss-prune`）

- 类型 / 负责 / 优先级 / 需拍板：mechanic / engineer / 1 / 是
- **问题**：上轮改后试玩 4/4 局死于没有空芽点。提示、推荐修剪、疏枝都做了，模拟玩家仍然认为修剪是「掉几十点脉动换 1 养分」。impatient：「树一长满就变成连续点二十多次『结束回合』」。本轮截图里，第 1 年春第 4 回合树是一条 8 张的直链，空芽点 0，手里 7 张牌。根因是剪下的牌标了 hand_fresh 下回合才能打，修剪等于先亏一回合。另有一个树形根因：直链不留分叉，只解决修剪的账也只是推迟下一次卡死。
- **方案**：方案 A：卡死时（与疏枝同口径：手牌全部没有合法放置位置，不是单看空芽点为 0）的修剪，剪下的牌不标 hand_fresh，本回合就能重新打出，每回合限 1 次，防止玩家故意打光芽点制造卡死、白拿重排。改 RunState.prune()/_remove_to_hand()，传入卡死标记。方案 B：修剪时把被剪末梢本回合收获的 50% 立即计入本季累计，并飘出「+N 入仓」，每回合只算一次；被剪的牌本回合不能再打出，防止重复提款。方案 C：回合结束时如果手牌全部打不出，树心或推荐格自动多 1 个芽点，每季 1 次，取代疏枝。三种方案共同要求：接入 bot.gd 和 play_harness；Pulse.Context.prototype() 模式下关闭；教程「树长满了」那一拍和 Rules 帮助文本同步改；修剪推荐优先标出「剪掉后能长出分叉」的枝，治直链的根因。
- **选项**：
  - A. 剪下即可再打（推荐）：卡死时（手牌全部没有地方放）剪下的牌本回合就能重新打出，每回合 1 次；修剪变成当回合重排，不再先亏一回合
  - B. 落果入仓：剪掉的末梢本回合收获的 50% 立即计入本季累计，修剪的收益直接看得见（每回合 1 次，被剪的牌本回合不能再打）
  - C. 卡死自动发芽：手牌全部打不出时，回合结束树心自动多 1 个芽点（每季 1 次），取代疏枝
- **验收**：新增单元测试覆盖：规则本身、原型模式下关闭；A 另测非卡死时剪下仍标 fresh、每回合只生效 1 次；B 另测每回合只入仓 1 次、被剪的牌本回合不能再打；与 release_on_prune（解印）、落叶 next_tip_bonus 的交互各有一条测试。play_harness bot 跑 30 个固定种子，stuck_total 比改前下降 ≥50%（改前改后用同一组种子，数字写进本轮目录）。test_parity 通过。模拟试玩复测（死于没有空芽点的局 ≤1/4）依赖 DeepSeek 额度，没有额度时记为待测，不阻塞合入。落地后才做第 2 票的校准。
- **风险 / 评审修改**：三种方案都会让第 1 年变容易，所以第 2 票的校准必须排在后面。B 改的是计分，对通关率影响最大；C 会让玩家学不到修剪，芽点经济整体放松。原型模式下都关闭，parity 不受影响。【评审 + kimi-k3 异构意见，见 critique_kimi.md】(1) A 原本的触发条件是「空芽点为 0」，玩家可以故意打光芽点，每回合白拿一次重排，移栽和 hand_fresh 体系会被架空。已收紧为与疏枝同口径的卡死判定，并加每回合 1 次的上限。(2) A 会让解印 release_on_prune 变成每回合稳定触发，封印明显变强；落叶 next_tip_bonus 可以当回合刷完再打。已在验收里加交互测试，校准时重点看封印。(3) B 在指数叠乘下等于开了第二条结算通道。不违反硬性规则 1（没有压制乘法），但扰动最大，熔炉燃烧和镜像复制的叠加都要设上限；「本回合收获」的口径（含不含季节加成）要先定义。已加「被剪的牌本回合不能再打」，防止重复提款。(4) C 取代疏枝，会去掉商会卡死时的养分出口（有测试覆盖），选 C 要同步改那些测试；芽点长在哪里也是新的规则边界。(5) 共同补充：修剪推荐优先标能长出分叉的枝，治直链的根因。(6) 模拟试玩依赖 DeepSeek 充值，已改成不阻塞的验收项。needs_decision=true 正确（新机制，硬性规则 6）。

### 4. 修复右栏「连续脉动」说明文字压住按钮的重影（`auto-pulse-ghost-label`）

- 类型 / 负责 / 优先级 / 需拍板：bugfix / engineer / 1 / 否
- **问题**：season.png 里「连续脉动」和「提前收获」之间有三行淡灰字（「手牌都打不出了，但还可以：……」），压在提前收获按钮上，内容和红色提示条重复。上轮 backlog 已经记过。来源是 season.gd 的 _refresh_auto 里的 lbl_auto。
- **方案**：season.gd:_refresh_auto：_auto_armed 为假时不再写「手牌都打不出了」那条，只保留二次确认说明和「树没有变化」。lbl_auto 放进右栏 VBox 的正常布局流（autowrap，宽度等于栏宽），颜色用 Palette.INK 加衬底。同时把教学气泡的锚点下移，不再压住「下次脉动预计」框的上沿。
- **验收**：设好 SHENTREE_SAVE_DIR 后用 shot.gd season 复现卡死状态（带窗口，不加 --headless），右栏没有任何文字和按钮重叠；点一次连续脉动后，确认说明出现在按钮下方，并把下面的按钮往下推；ui_smoke 通过；前后截图存进本轮 shots/。
- **风险 / 评审修改**：只改 UI，不影响平衡。【评审】没有违规，粒度合适。验收补了截图要带窗口、存档目录和截图入库的要求。和第 5 票都改 season.gd，要先做本票，第 5 票接在后面，避免冲突。

### 5. 卡死提示条缩成一行推荐，其余出口放进悬停和按钮高亮（`stuck-banner-condense`）

- 类型 / 负责 / 优先级 / 需拍板：ux / engineer / 2 / 否
- **问题**：体验官：红色提示条约 4 行，同时塞了疏枝、移栽、修剪三个选项，信息过载，新手容易觉得被惩罚。
- **方案**：season.gd 第 778/781 行附近的提示改成一行：「没有空芽点了 → 推荐：修剪标出的花（空芽点 0→1）」。移栽、疏枝、集市加芽点放进 tooltip 和右栏按钮高亮（第 652 行附近已经会高亮）。同一季第一次出现时用琥珀色的提示档，第二次再用红色警告档。第 3 票落地后文案跟着改（例如选 A 时写明「剪下的牌本回合可再打」）。
- **验收**：1600×900 截图（设 SHENTREE_SAVE_DIR，带窗口）中提示条 ≤2 行；悬停能看到完整的出口列表；同一季第一次是琥珀色、第二次是红色（有单元测试或截图对照）；ui_smoke 通过。
- **风险 / 评审修改**：只改文案，不影响平衡。【评审】没有违规。行号会漂，改成「附近」。验收补了颜色分档的检验方法。依赖第 3 票的方案（文案）和第 4 票（同一个文件），排在两票之后。

### 6. 集市价格与描述放大、提高对比度（`market-price-legibility`）

- 类型 / 负责 / 优先级 / 需拍板：ux / engineer / 2 / 否
- **问题**：market.png：价格「4 养分」在牌面底部几乎看不清；摊位牌的描述字小色淡。
- **方案**：ui/card_view.gd 第 228 行附近：note 改成独立价签，字号 ≥15px（按 k 缩放），墨色加米色衬底；买不起时价签用 Palette.TERRA 并灰化，不要把整张牌都调淡。market.gd:414 附近的器物价格用同一种样式。描述文字的对比度 ≥4.5:1。
- **验收**：market 截图（设 SHENTREE_SAVE_DIR）中价格在 100% 缩放下清晰可读；买得起和买不起一眼能分清；价签和描述的前景色/背景色对比度用公式算出 ≥4.5:1，写进提交说明；前后对照截图入库；ui_smoke 通过。
- **风险 / 评审修改**：无。【评审】没有违规，粒度合适。「对比度 ≥4.5:1」原本没有检验方法，补了「算出来写进提交说明」；补了 ui_smoke。

### 7. 模拟试玩额度预检、可切换模型，修截图工具没有产出（`playtest-provider-preflight`）

- 类型 / 负责 / 优先级 / 需拍板：bugfix / engineer / 2 / 否
- **问题**：本轮 5 局模拟试玩全部无效：DeepSeek 402（余额不足）加连接重置，每局只跑了 6 步。readability_shots 和 tutorial_smoke 没有产出文件，原因没查。
- **方案**：tools/agents/playtest.py 开跑前先发一个最小请求做预检，碰到 402 或 401 立即退出并提示充值或换模型。加 --provider/--model 参数；用 opencode 时每局都计入 OPENCODE_CAP，预检本身也算一次，默认不自动切换 provider。连接重置时有限次重试（例如 2 次，指数退避）。查清 readability_shots.gd 和 tutorial_smoke.gd 没出文件的原因：目录参数的引号（参考 error 193），以及是否误用了 --headless（截图需要窗口）。把正确的命令（含 SHENTREE_SAVE_DIR）写进 CLAUDE.md。
- **验收**：没有额度时 playtest.py 10 秒内以非 0 退出，并给出明确提示（用无效 key 或模拟 402 的单元测试验证）；--provider opencode 时 usage.jsonl 记账正确；两个截图工具按文档命令能产出文件；汇报里提醒用户 DeepSeek 需要充值。
- **风险 / 评审修改**：无。【评审】没有违规。补了三点：预检走 opencode 时也要计入上限，防止悄悄吃额度；连接重置要有限次重试；402 用单元测试验证，不依赖真实欠费状态。

### 8. 重画剩余 19 张 REDO 图，凤凰羽立牌改宽构图（`art-redo-remaining-19`）

- 类型 / 负责 / 优先级 / 需拍板：art / artist / 2 / 否
- **问题**：art_audit：REDO 共 31 项，12 张已在 62e28eb 重画，剩 19 张早于 REDO_SUFFIX。抽看的 seal_box（彩窗，接近教堂意象，违反硬性规则 4）、curse_debt、standee_coin_contract、standee_seal_rune 都是照片级写实，是牌桌上最明显的风格断层。standee_forge_phoenix 是 199×972，太细长。
- **方案**：generate_family_art.py 的 REDO 列表删掉已重画的 12 项，加入 standee_forge_phoenix 并要求宽构图（不窄于 1:3），然后跑 --redo（约 20 次 MiniMax 调用）。禁止用 generate_art.py --force。提示词里显式排除宗教符号、彩窗、汉字和伪文字，用希腊神殿风。重画后逐张对照锚点 berry.png 和 standee_gear_cog.png，不合格的留在 REDO，每张最多重试 2 次。封金匣的传说化美术不在本票做，等第 2 票选 A 并实现后另开小票。最后更新 backlog 美术段落和美学调研.md 的第 ⑩ 项。
- **验收**：19 张全部重画或留档说明原因；没有宗教符号、汉字或伪文字，没有写实厚涂；凤凰羽立牌宽高比 ≥1:3；牌桌截图入库到 shots_art_redo/；art_audit 复审通过；backlog 美术段落更新；MiniMax 调用数记进 usage。
- **风险 / 评审修改**：只换图，不影响平衡。【评审】没有违规，本票本身就是在修 seal_box 对硬性规则 4 的违反，提示词里加了显式排除项。原 proposal 写「第 2 票选 A 就在这里一起处理封金匣」，但那时牌的机制和名字可能还没定，拆出去另开小票，免得返工；加了每张重试上限，控制 MiniMax 调用量。

### 9. 地图地块改成图例，修过时的词条（`land-legend-and-glossary-fix`）

- 类型 / 负责 / 优先级 / 需拍板：ux / engineer / 2 / 否
- **问题**：map.png：7 种地块挤成一段约 8 行的小字（Land.legend() 拼成一长串），术语对新手陌生。glossary.gd 的土地词条只写了 3 种地块。glossary.gd:41 写了「繁茂（多 1 个芽点）」，但 Rules.MARKS 里没有繁茂；还写了「集市在每年天灾之后」，实际每季都进集市。
- **方案**：地图上的地块说明改成一行小图标图例（色块加名字），悬停看效果，数据来自 Land.NAMES/LOOKS/desc_of。glossary 的土地词条由 Land 数据生成；年轮词条改为遍历 Rules.MARKS；集市改成「每季结束后」。代码由 engineer 写；只有词条的润色文案交给 DeepSeek，Claude 审。
- **验收**：map 截图（设 SHENTREE_SAVE_DIR）中图例 ≤2 行，悬停每种地块都能看到说明；glossary 里没有「繁茂」，地块和年轮的条目数量与数据一致；新增测试断言 glossary 提到的年轮名都在 Rules.MARKS 里、地块数等于 Land.NAMES.size()；全量测试通过。
- **风险 / 评审修改**：无。【评审】owner 从 deepseek 改成 engineer：本票要改地图 UI（图例、悬停）、让词条由数据驱动、写新测试，推理不轻，超出 DeepSeek 的分工；DeepSeek 只负责文案润色，由 Claude 审。已核实 glossary.gd:41 确实有「繁茂」和「集市在每年天灾之后」。

### 10. 清理早期试玩报告遗留的显示 bug（`early-report-leftovers`）

- 类型 / 负责 / 优先级 / 需拍板：bugfix / engineer / 3 / 否
- **问题**：docs/playtest/2026-11-22 里仍然存在的条目：board_3d.gd:1741「每次脉动输出 %d」和 1754「流出 %d」显示的是原始整数，后期会显示成 578552256；悬停里「不再是末梢：树心 −1」是黑话；器物星象仪没有图标；启程者写「星辰·镜像」，但镜像未解锁时牌组里已经有镜像牌，说法矛盾。新手指导节的 8 条还没有逐条核对。
- **方案**：分数和流出量的显示一律改用 Pulse.big()，grep 全部 UI（game/ui、game/scenes）里显示分数和流出量的 %d 一起改（回合数、养分这类小整数不改）。悬停文案改成「接上后它不再计分（不再是末梢）」。星象仪先用流派徽记兜底，不在本票生图。启程者卡片对未解锁流派加注说明。把报告里遗留的条目逐条标成已修或不修（附理由）。
- **验收**：新增测试：构造第 3 年量级（≥1e8）的分数，断言悬停和流出文字走 Pulse.big()，不出现 9 位以上的原始整数；报告遗留条目的核对表写进本轮目录；全量测试通过。
- **风险 / 评审修改**：无。【评审】没有违规。原验收「第 3 年高分局面下悬停显示大数写法」需要手动凑局面，改成用构造数据的单元测试。grep 范围限定为分数和流出量，避免误改回合数这类小整数。星象仪图标改用徽记兜底，免得本票牵出 MiniMax 调用，控制粒度。

### 11. 统一放牌预览和「预计 +X」的口径（`preview-number-unify`）

- 类型 / 负责 / 优先级 / 需拍板：polish / engineer / 3 / 否
- **问题**：backlog 和上轮试玩：放牌预览显示「44→52」，同时「预计 +55」，两处数字对不上，新手困惑。
- **方案**：查清两处数字的来源（RunState.preview().total，还是 AutoPulse.forecast、next_tip_bonus、季节加成）。都改成显示「下次脉动总分」，差值标注成 +N；如果是故意不同，就在标签上写清楚各自含义。只改显示层，不改 Pulse 计分。
- **验收**：新增测试：同一局面下两处 API 返回同一个数（如果是故意不同，测试断言差值正好等于标出来的那一项加成）；截图中两处一致或各自标注清楚；test_parity 通过。
- **风险 / 评审修改**：只改显示，不改计分，parity 不受影响。【评审】没有违规。验收补了「故意不同」时的测试写法，以及 test_parity。如果查下来发现是计分 bug，要停下来另开票，不能顺手改 Pulse。

### 12. 手牌扇形上移、牌名放大、悬停完整显示（`hand-fan-readability`）

- 类型 / 负责 / 优先级 / 需拍板：polish / engineer / 3 / 否
- **问题**：season.png：手牌扇形下缘被屏幕底部裁掉，牌名字号小，「分叉」「三叉 −2」几乎看不清。
- **方案**：ui/hand_view.gd：扇形整体上移，牌顶露出 ≥40%；牌名字号 ≥16px 并加衬底；悬停时牌抬到完整可见，遵守 Game.reduce_motion（关闭动效时直接到位）。借鉴杀戮尖塔：手牌常驻露出名字和费用，悬停放大。
- **验收**：1600×900 截图（设 SHENTREE_SAVE_DIR）下 7 张手牌的牌名都能读清；悬停的牌不被裁切；reduce_motion 开启时悬停不播 tween，直接到位（代码审查或测试确认）；不新增每帧分配或新的 shader；ui_smoke 正常。
- **风险 / 评审修改**：无。【评审】没有违规（硬性规则 5 已覆盖）。「帧率不下降」没有可靠的无头测法，改成可检查的约束：不新增每帧分配和 shader，并明确 reduce_motion 的检验方式。

## 原始 JSON

```json
{
 "tickets": [
  {
   "id": "sync-make-cards-372da71",
   "title": "make_cards.py 同步 372da71 手改的 .tres，并加 --check",
   "kind": "bugfix",
   "problem": "main 上的 372da71 直接改了 12 张牌的 .tres，make_cards.py 没跟着改。当前分支脚本里还是 link_all_cap=2，熔炉七张也是旧值。重跑脚本会回滚这些改动，第 2 票的校准也会建在错误数据上。",
   "proposal": "从 cycle/2026-12-14-1--recalibrate 分支的 a778855 只取 game/tools/cards/make_cards.py 中同步 372da71 的几段：gear_perpetual、forge 七张、mirror_myriad、seal_ward、seal_break 和 star_retro 的描述。star_chart 那段不取，本分支已经是 0.06。手工合段，不要整文件 checkout。给 make_cards.py 加 --check：在内存里生成，和磁盘上的 .tres 比较，不一致就列出差异并退出 1。把这个命令写进 CLAUDE.md 的命令段。",
   "acceptance": "重跑 make_cards.py 后 git status game/data/cards 没有改动；--check 退出 0；手动改坏一个 .tres 后 --check 退出 1（改完还原）；全量测试通过（输出里没有 SCRIPT ERROR / Parse Error）。",
   "owner": "engineer",
   "needs_decision": false,
   "priority": 1,
   "risk": "数值不变，对平衡和 parity 都没有影响。【评审】核实过：372da71 在 main 和 HEAD 上，a778855 只在 recalibrate 分支上，所以 proposal 里写明了来源分支，并要求只合需要的段落。验收里的「165 个」改成全量通过加脚本错误检查（CLAUDE.md 只写了 136+，具体数会变）。不违反硬性规则，同步的是已拍板的数值，不需要拍板。第 2 票依赖本票。"
  },
  {
   "id": "legend-gap-calibration",
   "title": "缩小传说加成差距并完成平衡校准",
   "kind": "balance",
   "problem": "基线 any 66.5%，极差 28.3pp（木 65、封印 36.7）。上轮方案 A 有传说时达标（42.5–55%，极差 12.5）；无传说时木 34.2、齿轮 30、熔炉 26.7、镜像 29.2，主要卡在第 2 年春。传说加成：齿轮 +25、商会 +3。根因是结构性的：木、齿轮、熔炉、星辰、镜像各有 2 张同流派传说（含桥牌），商会和封印只有 1 张，传说之选的出现概率和加成都不对等。",
   "proposal": "共同起点：从 cycle/2026-12-14-1--recalibrate 分支 cherry-pick 214894b（目标 Y2 7500/21000/54000/140000、Y3 160000/680000/1.8M/4.6M，加 13 张牌的调整，改数值走 make_cards.py），叠加选中的方案后跑 calibrate.py real 120，有传说和 --no-legendary 两种模式都跑。不压乘法叠加，不动藤。方案 A：把封金匣 bridge_sealcoin 升为传说，加一条改写规则的被动，让每个流派都有 2 张同流派传说；永动机、锁藤小幅回调；第 2 年春降到约 6000。被动的具体文案和数值要先写成子设计，交用户确认后再实现。方案 B：只回调永动机、锁藤、万象镜、镜炉、凤凰羽，第 2 年春降到 5500–6000。方案 C：直接合入 214894b，把无传说标准放宽到 ≥25% 并且不当硬线。",
   "acceptance": "硬线（硬性规则 2）：七个主流派规划者 bot 有传说时通关 35–55%，极差 ≤15pp（calibrate.py real 120）；40–55% 是期望值，不是硬线。无传说按所选方案的标准记录。目标梯度：季内 ≥×2.5、天灾 = 冬、每年春 ≥ 上年春 ×8（第 2 年春 6000 时满足：6000 ≥ 87×8，160000 ≥ 6000×8）。test_parity 通过；calibration.md 写进 docs/cycles/2026-12-22-1/，附两种模式的逐流派表。必须在第 1、3 票落地之后校准。",
   "owner": "engineer",
   "needs_decision": true,
   "options": [
    "A. 传说平权（推荐）：封金匣升为商会·封印的传说，加改写规则的被动（被动文案另行确认），每个流派都有 2 张同流派传说；齿轮的传说小幅回调，第 2 年春降到约 6000",
    "B. 削强势传说：回调永动机、锁藤、万象镜、镜炉、凤凰羽，第 2 年春降到 5500–6000，不加新东西",
    "C. 放宽标准：直接合入上轮校准，无传说标准改为 ≥25% 并且不当硬线，有传说仍然 35–55%（期望 40–55%）、极差 ≤15"
   ],
   "priority": 1,
   "risk": "A 要改传说池，bot 的 _rank_card、图鉴和测试里的牌数断言都要同步，封金匣的立牌要重画。B 可能需要多轮迭代，齿轮、镜像拿到传说后的爽感会下降。第 2 年春降低后要复查 ×8 梯度。【评审】(1) 验收里「35–55%（或 40–55%）」口径含糊，统一成硬性规则 2 的 35–55% 硬线，40–55% 只作期望值，选项 C 的文字同步改。(2) 选 A 等于加一张新传说，带新的改写规则被动（硬性规则 6），被动本身也要拍板，所以 proposal 要求先出子设计。(3) 粒度：选 A 时一个会话做不完（新被动、bot、图鉴、测试、两轮 120 局校准），建议拆成 2a「封金匣传说化」和 2b「校准」两次会话；选 B 或 C 时一个会话可以做完。(4) 依赖里补上第 1 票（make_cards 同步），214894b 的数值必须改在脚本里。目标梯度已按 214894b 的 Y1 [87,220,550,1400] 核算。"
  },
  {
   "id": "tree-full-no-loss-prune",
   "title": "树满卡死的结构性解法：让修剪不亏或让卡死不发生",
   "kind": "mechanic",
   "problem": "上轮改后试玩 4/4 局死于没有空芽点。提示、推荐修剪、疏枝都做了，模拟玩家仍然认为修剪是「掉几十点脉动换 1 养分」。impatient：「树一长满就变成连续点二十多次『结束回合』」。本轮截图里，第 1 年春第 4 回合树是一条 8 张的直链，空芽点 0，手里 7 张牌。根因是剪下的牌标了 hand_fresh 下回合才能打，修剪等于先亏一回合。另有一个树形根因：直链不留分叉，只解决修剪的账也只是推迟下一次卡死。",
   "proposal": "方案 A：卡死时（与疏枝同口径：手牌全部没有合法放置位置，不是单看空芽点为 0）的修剪，剪下的牌不标 hand_fresh，本回合就能重新打出，每回合限 1 次，防止玩家故意打光芽点制造卡死、白拿重排。改 RunState.prune()/_remove_to_hand()，传入卡死标记。方案 B：修剪时把被剪末梢本回合收获的 50% 立即计入本季累计，并飘出「+N 入仓」，每回合只算一次；被剪的牌本回合不能再打出，防止重复提款。方案 C：回合结束时如果手牌全部打不出，树心或推荐格自动多 1 个芽点，每季 1 次，取代疏枝。三种方案共同要求：接入 bot.gd 和 play_harness；Pulse.Context.prototype() 模式下关闭；教程「树长满了」那一拍和 Rules 帮助文本同步改；修剪推荐优先标出「剪掉后能长出分叉」的枝，治直链的根因。",
   "acceptance": "新增单元测试覆盖：规则本身、原型模式下关闭；A 另测非卡死时剪下仍标 fresh、每回合只生效 1 次；B 另测每回合只入仓 1 次、被剪的牌本回合不能再打；与 release_on_prune（解印）、落叶 next_tip_bonus 的交互各有一条测试。play_harness bot 跑 30 个固定种子，stuck_total 比改前下降 ≥50%（改前改后用同一组种子，数字写进本轮目录）。test_parity 通过。模拟试玩复测（死于没有空芽点的局 ≤1/4）依赖 DeepSeek 额度，没有额度时记为待测，不阻塞合入。落地后才做第 2 票的校准。",
   "owner": "engineer",
   "needs_decision": true,
   "options": [
    "A. 剪下即可再打（推荐）：卡死时（手牌全部没有地方放）剪下的牌本回合就能重新打出，每回合 1 次；修剪变成当回合重排，不再先亏一回合",
    "B. 落果入仓：剪掉的末梢本回合收获的 50% 立即计入本季累计，修剪的收益直接看得见（每回合 1 次，被剪的牌本回合不能再打）",
    "C. 卡死自动发芽：手牌全部打不出时，回合结束树心自动多 1 个芽点（每季 1 次），取代疏枝"
   ],
   "priority": 1,
   "risk": "三种方案都会让第 1 年变容易，所以第 2 票的校准必须排在后面。B 改的是计分，对通关率影响最大；C 会让玩家学不到修剪，芽点经济整体放松。原型模式下都关闭，parity 不受影响。【评审 + kimi-k3 异构意见，见 critique_kimi.md】(1) A 原本的触发条件是「空芽点为 0」，玩家可以故意打光芽点，每回合白拿一次重排，移栽和 hand_fresh 体系会被架空。已收紧为与疏枝同口径的卡死判定，并加每回合 1 次的上限。(2) A 会让解印 release_on_prune 变成每回合稳定触发，封印明显变强；落叶 next_tip_bonus 可以当回合刷完再打。已在验收里加交互测试，校准时重点看封印。(3) B 在指数叠乘下等于开了第二条结算通道。不违反硬性规则 1（没有压制乘法），但扰动最大，熔炉燃烧和镜像复制的叠加都要设上限；「本回合收获」的口径（含不含季节加成）要先定义。已加「被剪的牌本回合不能再打」，防止重复提款。(4) C 取代疏枝，会去掉商会卡死时的养分出口（有测试覆盖），选 C 要同步改那些测试；芽点长在哪里也是新的规则边界。(5) 共同补充：修剪推荐优先标能长出分叉的枝，治直链的根因。(6) 模拟试玩依赖 DeepSeek 充值，已改成不阻塞的验收项。needs_decision=true 正确（新机制，硬性规则 6）。"
  },
  {
   "id": "auto-pulse-ghost-label",
   "title": "修复右栏「连续脉动」说明文字压住按钮的重影",
   "kind": "bugfix",
   "problem": "season.png 里「连续脉动」和「提前收获」之间有三行淡灰字（「手牌都打不出了，但还可以：……」），压在提前收获按钮上，内容和红色提示条重复。上轮 backlog 已经记过。来源是 season.gd 的 _refresh_auto 里的 lbl_auto。",
   "proposal": "season.gd:_refresh_auto：_auto_armed 为假时不再写「手牌都打不出了」那条，只保留二次确认说明和「树没有变化」。lbl_auto 放进右栏 VBox 的正常布局流（autowrap，宽度等于栏宽），颜色用 Palette.INK 加衬底。同时把教学气泡的锚点下移，不再压住「下次脉动预计」框的上沿。",
   "acceptance": "设好 SHENTREE_SAVE_DIR 后用 shot.gd season 复现卡死状态（带窗口，不加 --headless），右栏没有任何文字和按钮重叠；点一次连续脉动后，确认说明出现在按钮下方，并把下面的按钮往下推；ui_smoke 通过；前后截图存进本轮 shots/。",
   "owner": "engineer",
   "needs_decision": false,
   "priority": 1,
   "risk": "只改 UI，不影响平衡。【评审】没有违规，粒度合适。验收补了截图要带窗口、存档目录和截图入库的要求。和第 5 票都改 season.gd，要先做本票，第 5 票接在后面，避免冲突。"
  },
  {
   "id": "stuck-banner-condense",
   "title": "卡死提示条缩成一行推荐，其余出口放进悬停和按钮高亮",
   "kind": "ux",
   "problem": "体验官：红色提示条约 4 行，同时塞了疏枝、移栽、修剪三个选项，信息过载，新手容易觉得被惩罚。",
   "proposal": "season.gd 第 778/781 行附近的提示改成一行：「没有空芽点了 → 推荐：修剪标出的花（空芽点 0→1）」。移栽、疏枝、集市加芽点放进 tooltip 和右栏按钮高亮（第 652 行附近已经会高亮）。同一季第一次出现时用琥珀色的提示档，第二次再用红色警告档。第 3 票落地后文案跟着改（例如选 A 时写明「剪下的牌本回合可再打」）。",
   "acceptance": "1600×900 截图（设 SHENTREE_SAVE_DIR，带窗口）中提示条 ≤2 行；悬停能看到完整的出口列表；同一季第一次是琥珀色、第二次是红色（有单元测试或截图对照）；ui_smoke 通过。",
   "owner": "engineer",
   "needs_decision": false,
   "priority": 2,
   "risk": "只改文案，不影响平衡。【评审】没有违规。行号会漂，改成「附近」。验收补了颜色分档的检验方法。依赖第 3 票的方案（文案）和第 4 票（同一个文件），排在两票之后。"
  },
  {
   "id": "market-price-legibility",
   "title": "集市价格与描述放大、提高对比度",
   "kind": "ux",
   "problem": "market.png：价格「4 养分」在牌面底部几乎看不清；摊位牌的描述字小色淡。",
   "proposal": "ui/card_view.gd 第 228 行附近：note 改成独立价签，字号 ≥15px（按 k 缩放），墨色加米色衬底；买不起时价签用 Palette.TERRA 并灰化，不要把整张牌都调淡。market.gd:414 附近的器物价格用同一种样式。描述文字的对比度 ≥4.5:1。",
   "acceptance": "market 截图（设 SHENTREE_SAVE_DIR）中价格在 100% 缩放下清晰可读；买得起和买不起一眼能分清；价签和描述的前景色/背景色对比度用公式算出 ≥4.5:1，写进提交说明；前后对照截图入库；ui_smoke 通过。",
   "owner": "engineer",
   "needs_decision": false,
   "priority": 2,
   "risk": "无。【评审】没有违规，粒度合适。「对比度 ≥4.5:1」原本没有检验方法，补了「算出来写进提交说明」；补了 ui_smoke。"
  },
  {
   "id": "playtest-provider-preflight",
   "title": "模拟试玩额度预检、可切换模型，修截图工具没有产出",
   "kind": "bugfix",
   "problem": "本轮 5 局模拟试玩全部无效：DeepSeek 402（余额不足）加连接重置，每局只跑了 6 步。readability_shots 和 tutorial_smoke 没有产出文件，原因没查。",
   "proposal": "tools/agents/playtest.py 开跑前先发一个最小请求做预检，碰到 402 或 401 立即退出并提示充值或换模型。加 --provider/--model 参数；用 opencode 时每局都计入 OPENCODE_CAP，预检本身也算一次，默认不自动切换 provider。连接重置时有限次重试（例如 2 次，指数退避）。查清 readability_shots.gd 和 tutorial_smoke.gd 没出文件的原因：目录参数的引号（参考 error 193），以及是否误用了 --headless（截图需要窗口）。把正确的命令（含 SHENTREE_SAVE_DIR）写进 CLAUDE.md。",
   "acceptance": "没有额度时 playtest.py 10 秒内以非 0 退出，并给出明确提示（用无效 key 或模拟 402 的单元测试验证）；--provider opencode 时 usage.jsonl 记账正确；两个截图工具按文档命令能产出文件；汇报里提醒用户 DeepSeek 需要充值。",
   "owner": "engineer",
   "needs_decision": false,
   "priority": 2,
   "risk": "无。【评审】没有违规。补了三点：预检走 opencode 时也要计入上限，防止悄悄吃额度；连接重置要有限次重试；402 用单元测试验证，不依赖真实欠费状态。"
  },
  {
   "id": "art-redo-remaining-19",
   "title": "重画剩余 19 张 REDO 图，凤凰羽立牌改宽构图",
   "kind": "art",
   "problem": "art_audit：REDO 共 31 项，12 张已在 62e28eb 重画，剩 19 张早于 REDO_SUFFIX。抽看的 seal_box（彩窗，接近教堂意象，违反硬性规则 4）、curse_debt、standee_coin_contract、standee_seal_rune 都是照片级写实，是牌桌上最明显的风格断层。standee_forge_phoenix 是 199×972，太细长。",
   "proposal": "generate_family_art.py 的 REDO 列表删掉已重画的 12 项，加入 standee_forge_phoenix 并要求宽构图（不窄于 1:3），然后跑 --redo（约 20 次 MiniMax 调用）。禁止用 generate_art.py --force。提示词里显式排除宗教符号、彩窗、汉字和伪文字，用希腊神殿风。重画后逐张对照锚点 berry.png 和 standee_gear_cog.png，不合格的留在 REDO，每张最多重试 2 次。封金匣的传说化美术不在本票做，等第 2 票选 A 并实现后另开小票。最后更新 backlog 美术段落和美学调研.md 的第 ⑩ 项。",
   "acceptance": "19 张全部重画或留档说明原因；没有宗教符号、汉字或伪文字，没有写实厚涂；凤凰羽立牌宽高比 ≥1:3；牌桌截图入库到 shots_art_redo/；art_audit 复审通过；backlog 美术段落更新；MiniMax 调用数记进 usage。",
   "owner": "artist",
   "needs_decision": false,
   "priority": 2,
   "risk": "只换图，不影响平衡。【评审】没有违规，本票本身就是在修 seal_box 对硬性规则 4 的违反，提示词里加了显式排除项。原 proposal 写「第 2 票选 A 就在这里一起处理封金匣」，但那时牌的机制和名字可能还没定，拆出去另开小票，免得返工；加了每张重试上限，控制 MiniMax 调用量。"
  },
  {
   "id": "land-legend-and-glossary-fix",
   "title": "地图地块改成图例，修过时的词条",
   "kind": "ux",
   "problem": "map.png：7 种地块挤成一段约 8 行的小字（Land.legend() 拼成一长串），术语对新手陌生。glossary.gd 的土地词条只写了 3 种地块。glossary.gd:41 写了「繁茂（多 1 个芽点）」，但 Rules.MARKS 里没有繁茂；还写了「集市在每年天灾之后」，实际每季都进集市。",
   "proposal": "地图上的地块说明改成一行小图标图例（色块加名字），悬停看效果，数据来自 Land.NAMES/LOOKS/desc_of。glossary 的土地词条由 Land 数据生成；年轮词条改为遍历 Rules.MARKS；集市改成「每季结束后」。代码由 engineer 写；只有词条的润色文案交给 DeepSeek，Claude 审。",
   "acceptance": "map 截图（设 SHENTREE_SAVE_DIR）中图例 ≤2 行，悬停每种地块都能看到说明；glossary 里没有「繁茂」，地块和年轮的条目数量与数据一致；新增测试断言 glossary 提到的年轮名都在 Rules.MARKS 里、地块数等于 Land.NAMES.size()；全量测试通过。",
   "owner": "engineer",
   "needs_decision": false,
   "priority": 2,
   "risk": "无。【评审】owner 从 deepseek 改成 engineer：本票要改地图 UI（图例、悬停）、让词条由数据驱动、写新测试，推理不轻，超出 DeepSeek 的分工；DeepSeek 只负责文案润色，由 Claude 审。已核实 glossary.gd:41 确实有「繁茂」和「集市在每年天灾之后」。"
  },
  {
   "id": "early-report-leftovers",
   "title": "清理早期试玩报告遗留的显示 bug",
   "kind": "bugfix",
   "problem": "docs/playtest/2026-11-22 里仍然存在的条目：board_3d.gd:1741「每次脉动输出 %d」和 1754「流出 %d」显示的是原始整数，后期会显示成 578552256；悬停里「不再是末梢：树心 −1」是黑话；器物星象仪没有图标；启程者写「星辰·镜像」，但镜像未解锁时牌组里已经有镜像牌，说法矛盾。新手指导节的 8 条还没有逐条核对。",
   "proposal": "分数和流出量的显示一律改用 Pulse.big()，grep 全部 UI（game/ui、game/scenes）里显示分数和流出量的 %d 一起改（回合数、养分这类小整数不改）。悬停文案改成「接上后它不再计分（不再是末梢）」。星象仪先用流派徽记兜底，不在本票生图。启程者卡片对未解锁流派加注说明。把报告里遗留的条目逐条标成已修或不修（附理由）。",
   "acceptance": "新增测试：构造第 3 年量级（≥1e8）的分数，断言悬停和流出文字走 Pulse.big()，不出现 9 位以上的原始整数；报告遗留条目的核对表写进本轮目录；全量测试通过。",
   "owner": "engineer",
   "needs_decision": false,
   "priority": 3,
   "risk": "无。【评审】没有违规。原验收「第 3 年高分局面下悬停显示大数写法」需要手动凑局面，改成用构造数据的单元测试。grep 范围限定为分数和流出量，避免误改回合数这类小整数。星象仪图标改用徽记兜底，免得本票牵出 MiniMax 调用，控制粒度。"
  },
  {
   "id": "preview-number-unify",
   "title": "统一放牌预览和「预计 +X」的口径",
   "kind": "polish",
   "problem": "backlog 和上轮试玩：放牌预览显示「44→52」，同时「预计 +55」，两处数字对不上，新手困惑。",
   "proposal": "查清两处数字的来源（RunState.preview().total，还是 AutoPulse.forecast、next_tip_bonus、季节加成）。都改成显示「下次脉动总分」，差值标注成 +N；如果是故意不同，就在标签上写清楚各自含义。只改显示层，不改 Pulse 计分。",
   "acceptance": "新增测试：同一局面下两处 API 返回同一个数（如果是故意不同，测试断言差值正好等于标出来的那一项加成）；截图中两处一致或各自标注清楚；test_parity 通过。",
   "owner": "engineer",
   "needs_decision": false,
   "priority": 3,
   "risk": "只改显示，不改计分，parity 不受影响。【评审】没有违规。验收补了「故意不同」时的测试写法，以及 test_parity。如果查下来发现是计分 bug，要停下来另开票，不能顺手改 Pulse。"
  },
  {
   "id": "hand-fan-readability",
   "title": "手牌扇形上移、牌名放大、悬停完整显示",
   "kind": "polish",
   "problem": "season.png：手牌扇形下缘被屏幕底部裁掉，牌名字号小，「分叉」「三叉 −2」几乎看不清。",
   "proposal": "ui/hand_view.gd：扇形整体上移，牌顶露出 ≥40%；牌名字号 ≥16px 并加衬底；悬停时牌抬到完整可见，遵守 Game.reduce_motion（关闭动效时直接到位）。借鉴杀戮尖塔：手牌常驻露出名字和费用，悬停放大。",
   "acceptance": "1600×900 截图（设 SHENTREE_SAVE_DIR）下 7 张手牌的牌名都能读清；悬停的牌不被裁切；reduce_motion 开启时悬停不播 tween，直接到位（代码审查或测试确认）；不新增每帧分配或新的 shader；ui_smoke 正常。",
   "owner": "engineer",
   "needs_decision": false,
   "priority": 3,
   "risk": "无。【评审】没有违规（硬性规则 5 已覆盖）。「帧率不下降」没有可靠的无头测法，改成可检查的约束：不新增每帧分配和 shader，并明确 reduce_motion 的检验方式。"
  }
 ]
}
```
