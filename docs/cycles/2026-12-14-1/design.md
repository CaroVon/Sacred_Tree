# 设计票（2026-12-14-1，architect，已经过设计评审修订）

输入：playtest.md、baseline.md、art_audit.md、backlog.md、docs/playtest/2026-11-22/。
共 13 张（评审时从 art-redo 拆出了 art-audit-tool）。需要拍板的有 4 张：stuck-relief-rule、recalibrate-targets-families、scion-card、art-unified-style。
异构第二意见：stuck-relief-rule 的点评见 critique_kimi.md（Kimi K3 推荐 D > C > B > A）。

## 评审要点

- 没有票违反硬性规则；凡是改规则、数值、牌型或新机制的票都已标需拍板。recalibrate 的选项 C 会让极差停在超线状态，违反硬性规则 2，已注明需要用户豁免。
- 更正事实：①代码里末端牌本来就能加芽点（Growth.free_port_dirs、market.gd），scion-card 的选项 B 实际上只是降价加说明；②已有重抽出口（花 2 养分，Rules.REDRAW_COST），原票都没提；③stuck-relief 的选项 B 原名「堆肥」，和已有器物「堆肥桶」重名，改名为「落叶」，并加了每季 1 次的上限。
- prune-advice 不再重构 bot._unstick：bot 的启发式不该搬进 core 规则层，也要避免校准漂移。
- 粒度：art-redo 拆成审图工具（engineer）和重画（artist）两张；art-unified-style 改为分批、每批一个会话。
- 依赖：bud-counter → readability-pass（共用警告档提示条）；prune-advice → terms-and-tutorial；stuck-relief / scion 定案 → recalibrate；art-audit-tool → art-redo → art-unified-style。

## 根因分析（先读）

1. **「没有空芽点」不是一条失败规则，是树停止生长后分数停滞。** 判负只看「季末累计 < 目标」（`RunState._loss_reason`）。`stuck_turns >= 2` 只决定复盘页显示哪条原因。但玩家的感受就是「卡 5 回合 = 输」。日志证据：newbie 冬季的树只有 8 张牌、0 个空芽点，三个树心芽点全接成了末端（果/藤/果），手里拿着分叉和三叉却打不出去；impatient 夏季的树只有 5 张牌、0 个空芽点，情况一样。**根因：玩家把末端牌接在最后一个空芽点上，游戏没有提示「这会封死整棵树」。** 修剪的预览其实已经有了（`season.gd` 悬停时提示「剪掉 N 张，得 X 养分；下次脉动 A → B」），但只写了眼前的损失（210→166），没写收益（能空出几个芽点、能多打几张牌）。所以玩家看着是纯亏，干脆不剪。
2. **optimizer 那局不能当平衡证据。** 它的 `call_failures=5`、树是空的、5 步就结束，属于模型调用失败，不是难度问题。所以「春季 87 分凑不出来」这个结论不成立。第 1 年「平平平墙」真正的证据只有 newbie 一局，而且那局冬季失败的主因同样是树被封死（1050/1400，最后 4 个回合都是 +210 空转）。
3. **bot 和人类方向相反。** 规划者 bot 通关 66.5%（太容易，超出 35–55% 的验收线）；人类第 1 年就输。bot 会主动避开 0 芽点（`bot._value` 中的 NO_PORT_PENALTY），人类不知道要避开。所以应该先修信息和出路，再重新校准；如果反过来先降第 1 年目标，bot 只会更容易通关。
4. 11-22 笔记里的旧 BUG（指导写「放 2 张」、「结束回合并脉动」、「目标 50」，事件「枯枝变枯枝」）核对代码后确认都已修复，不再出票。

## 票

### P1

**playtest-tool-retry**：模拟试玩工具：解析失败重试/降级，无效局标记，必出 summary（bugfix，engineer）
- 问题：casual、explorer 因模型输出 JSON 解析失败整局丢弃，summary.md 未生成；optimizer 局 call_failures=5、树为空、5 步结束，被误当作「春季 87 太难」的平衡证据。
- 改法：tools/agents/playtest.py：单步解析失败带错误提示重试 2 次，再失败用正则抽 pick，仍失败跳过该步不丢整局；call_failures>=3 的局写 invalid:true，汇总剔除并注明；无论有效局多少都写出 summary.md。为了能离线验收，加一个 --mock-bad-json（或等价的测试钩子），用固定的坏回复替换模型输出，不消耗额度。
- 验收：--runs 5 时 5 个人设都有 json；用 --mock-bad-json 离线跑一局能走到 @@END，日志里能看到重试与正则降级；summary.md 必定存在并列出无效局及原因。
- 风险与评审：只改工具，不影响平衡与 parity。【评审】不违反硬性规则，一个会话能做完。原验收「注入坏 JSON」没说怎么注入，现在补了离线的 mock 钩子，验收可以重复执行，也不消耗模型额度。

**bud-counter-last-bud-warning**：空芽点计数与「封死整棵树」放置警告（ux，engineer）
- 问题：3 局中 2 局死于没有空芽点：newbie 冬季的树只有 8 张牌、0 芽点，三个树心芽点全接成末端；impatient 夏季 5 张牌、0 芽点。原话：「突然所有位置都不能放了，没有一个明显的为什么放不下的提示」。bot 有 NO_PORT_PENALTY 会主动避开，人类不知道要避开。
- 改法：RunState 新增 free_buds_after(t: TreeModel)（复用 free_buds 的逻辑：Growth.targets_for(t, &"stem", ctx()).size()）；season.gd::_preview_placement 的悬停提示加「空芽点 N → M」，M==0 且手里还有分枝牌时，用警告样式提示「这会封死整棵树：之后只能靠修剪、移栽或重抽」，并把 ghost 描红；HUD 常驻「空芽点 N」，N<=1 时变琥珀色。本票先在 season.gd 里加一个提示条警告档的辅助函数（强调色底、字号+2），readability-pass 直接复用，不要各写一套。
- 验收：新增单元测试：构造「放下末端牌后芽点归零」的局面，free_buds_after 返回 0，且与放置后 free_buds() 相等；截图（SHENTREE_SAVE_DIR 设临时目录）显示这种局面下悬停会出现红色警告和描红 ghost；HUD 计数与 free_buds() 一致；test_parity 和全量 run_tests 通过。
- 风险与评审：只改 UI，无平衡影响。【评审】不违反硬性规则，粒度合适。原验收「0 芽点局面下悬停出现警告」写反了：应该是「放下后会变成 0 芽点」时警告，现已改正，并补了能自动跑的单元测试。另外和 readability-pass 都要做警告档提示条，约定由本票先实现、那张票复用，避免冲突。注意 free_buds 按「茎」来数，min_depth 牌的实际可放位置可能更少，提示文案不要写成「可放 N 张」。

**prune-advice-preview**：修剪/移栽决策预览与推荐（ux，engineer）
- 问题：newbie：「210 掉到 166/162/159，看不出剪完是赚是亏，所以干脆不剪」；impatient：「看不出修剪后能不能马上放牌」。现有悬停提示（RunState 第 305 行一带的 prune 预览）只写眼前损失，没写空出几个芽点、能多打几张牌。
- 改法：在 RunState 新增 prune_advice() -> Array[{k, count, loss, gain, buds_freed, playable_next}]，只算客观数据（脉动 A→B、养分、空出芽点、下回合手里能打出的张数），推荐排序用一个简单、公开的公式（例如：先看 playable_next，再看 loss）。bot._unstick 不改：bot 的排序依赖 bot._value 里的启发式（含 NO_PORT_PENALTY），不应搬进 core/RunState，也不要为了共用代码让校准漂移。修剪模式下每个候选格浮出「−44 / +2芽」小标签，最优的加「推荐」描边；悬停提示改为「剪掉 N 张：脉动 A→B，养分 +X，空出 M 芽点，下回合 K 张手牌可打出」；hand_stuck 时自动高亮推荐格，并在提示里顺带提到「也可以花 2 养分重抽」（已有的 redraw）；移栽同样显示芽点 N→M。
- 验收：单元测试：构造的局面下 prune_advice 给出确定的推荐格和各字段值；git diff 显示 core/sim/bot.gd 没有改动（或固定种子跑 20 局，bot 结果与改动前逐局一致）；test_parity 与全量 run_tests 通过；截图显示修剪模式下有小标签和推荐描边。
- 风险与评审：纯 UI 与只读查询，不改规则。【评审】原方案要把 bot._unstick 的评估搬进 RunState 再让 bot 调用：bot 的启发式会混进 core 规则层，校准也有漂移风险，而且收益只是少几行重复代码。现在改为 bot 不动，prune_advice 只提供客观数据和公开的推荐公式。补上了已有的重抽出口（Rules.REDRAW_COST=2），原票漏了它。粒度：一个会话能做完，但比较满，可以先做修剪部分，移栽的 N→M 显示放到最后。

**stuck-relief-rule**：树被封死时的低成本出口（规则候选）（mechanic，engineer，**需拍板**）
- 问题：即使有预览，修剪仍要立刻降分，剪下的牌下回合才能打；被末端封死的树没有低成本的出路，玩家会连续多个回合空转，直到季末不达标。现有的出口有修剪、移栽、花 2 养分重抽（RunState.redraw）、集市加芽点（代码里末端牌也能加）、每年树心多长 1 个芽点，但都没有在卡死时告诉玩家。
- 改法：四选一：A 树心每季开始长 1 个芽点（SEED_PORT_PER_YEAR 改为按季）；B「落叶」（原名「堆肥」，和已有器物「堆肥桶」重名，所以改名）：手牌全部打不出时，可弃 1 张手牌换 1 养分，并获得本回合 1 次免费修剪，每季限 1 次，堆肥桶不叠加；C「末梢抽芽」：末端牌成熟到上限后向外长 1 个芽点，每张只长一次，仅非 prototype 模式；D 不改规则，先上线 bud-counter、prune-advice 两张预览票（含重抽提示）再观察一轮。
- 选项：
  - A 每季开始树心多长 1 个芽点（最简单，但 bot 通关率已经偏高，还会继续上升）
  - B 落叶：卡死时弃 1 张手牌换 1 养分 + 免费修剪 1 次，每季限 1 次（架构师推荐；决策感最强，但要防止故意封树刷养分，商会经济要复核）
  - C 末梢抽芽：末端牌成熟满后向外长 1 个芽点，每张只长一次（主题贴切，规则更复杂，各流派依赖末端的程度不同）
  - D 不改规则，只上线空芽点警告和修剪推荐，下轮复测再决定（Kimi 第二意见推荐：风险最低，不抬高已偏高的 bot 通关率）
- 验收：选 A/B/C：所选方案有单元测试，覆盖触发条件、次数上限，以及与堆肥桶、商会养分的交互；bot 会在卡死时使用；Pulse.Context.prototype() 下行为不变，test_parity 通过；与 recalibrate 一起重新验收，七流派 35–55%、极差 ≤15pp。选 D：本票关闭，下一轮的 playtest 记录卡死回合数（stuck_total），与本轮对比。
- 风险与评审：A/C 让成长更顺，any 通关率会从 66.5% 继续上升，必须配合目标重校；B 影响最小；三个方案都不能动 prototype 模式。【评审】needs_decision 标注正确（新机制，属于硬性规则 6）。改动：①B 原名「堆肥」与已有器物「堆肥桶」（compost，修剪每张 +1 养分）重名，改为「落叶」，并写明不和堆肥桶叠加、每季限 1 次，防止故意封树刷养分；②补上原票漏掉的已有出口（重抽、集市对末端牌加芽点）；③D 加了可检验的收尾条件。异构第二意见（Kimi K3，docs/cycles/2026-12-14-1/critique_kimi.md）推荐 D > C > B > A：D 风险最低，不会把已偏高的 bot 通关率再往上推；B 决策感最强，但会冲击商会经济，七流派重校准的成本最高；A 只是把封树往后推。粒度：A 半个会话；B、C 各一个会话，加上 bot 用法，校准另算在 recalibrate 里。

**recalibrate-targets-families**：重新校准：整体通关率与流派极差（balance，engineer，**需拍板**）
- 问题：基线 any 66.5%（线 35–55%）；star 61.7%、wood 58.3% 超线，coin 38.3%、seal 41.7% 偏低，极差 23.4pp（线 ≤15pp）。人类 newbie 在第 1 年冬季以 1050/1400 撞墙，但主因是树被封死；optimizer 那局是工具失败，不算证据。当前 Rules.TARGETS 第 1 年为 87/220/550/1400/1400。
- 改法：改 Rules.TARGETS 和 make_cards.py 里 coin/seal 的字段（改脚本后重跑生成 .tres，不手改），跑 calibrate.py real 120（误差约 ±4.5pp）。藤不削弱，不压乘法。三个方向见选项。必须等 stuck-relief-rule 和 scion-card 定案、实现完以后再做，否则要校两遍。
- 选项：
  - A 先做出口规则和预览，再统一校准：第 1 年目标不动，第 2、3 年上调，只加强商会/封印（推荐）
  - B 现在就调：第 1 年降为 70/176/440/1100/1100，第 2、3 年上调抵消，同时加强商会/封印
  - C 只上调第 2、3 年目标，不动流派强度：极差会继续超线，违反硬性规则 2，只能当临时状态，需要用户明确豁免
- 验收：calibrate.py real 120 七流派都在 35–55%，极差 ≤15pp；有传说 40–55%、无传说 ≥35%；季内梯度 ≥×2.5、天灾季 ≥冬季、每年春 ≥上一年春×8；校准输出存进 docs/cycles/2026-12-14-1/；test_parity 通过。
- 风险与评审：数值改动，必须按硬性规则 2 重新验收；单流派样本小，结论要多跑几轮确认。【评审】needs_decision 正确。选项 C 会让极差停在 23pp 左右，直接违反硬性规则 2，已在选项里注明需要用户豁免。补了依赖：要排在 stuck-relief 和 scion 之后。补了「改脚本不手改 .tres」和校准结果入库，验收才能复查。粒度：七流派 ×120 局可能要迭代 2–3 次，一个会话勉强做完；如果做不完，就把「目标数值」和「商会/封印加强」拆成两步提交。

**art-audit-tool**：自动审图工具 audit_art.py（从 art-redo 拆出）（art，engineer）
- 问题：审图全靠人眼，上一轮漏了 coin_copper（日式金箔）、mirror_echo（写实风景）、standee_forge_phoenix（写实厚涂），gear_hub.png 的乱码字也没拦住。
- 改法：新增 game/tools/card_art/audit_art.py：①文字检测：优先用本机已有的 OCR 库（先确认 easyocr / pytesseract 是否已装，不擅自装大依赖）；没有 OCR 时退而求其次，用 MiniMax 或 deepseek 的看图接口问「图里有没有文字」；②与 berry.png（牌面）和 standee_gear_cog.png（立牌）比颜色直方图并打分；③输出 markdown 报告，不合格的名单可以写回 generate_family_art.py 的 REDO 列表（加 --write-redo 开关，默认只报告）。
- 验收：对已知的坏图 gear_hub.png、coin_copper、mirror_echo、standee_forge_phoenix 都判为不合格，对 berry.png、standee_gear_cog.png 判为合格；报告写进 docs/cycles/2026-12-14-1/art_audit_auto.md。
- 风险与评审：只加工具，不影响平衡与 parity；如果走看图接口，会消耗少量额度。【评审】新拆出的票。原 art-redo 票里同时有重画 31 张和写 OCR+直方图审图工具，一个会话做不完，而且审图工具是代码活，交给 engineer 更合适。验收用已知好图、坏图做回归，可以检验。

**art-redo-28-plus-3**：补跑 REDO 28 张 + 漏审 3 张（art，artist）
- 问题：REDO 28 张从未执行：文件时间 11-22 00:24–02:30 早于脚本提交 09:11，gear_hub.png 仍有乱码文字。coin_copper（日式金箔）、mirror_echo（写实风景）、standee_forge_phoenix（写实厚涂）审图时漏掉。另有 1 张孤立立牌。
- 改法：generate_family_art.py 的 REDO 补进这 3 张；提示词统一追加禁止文字/汉字/宗教符号/东方纹样/中式建筑/写实厚涂，风格锚定 berry.png 与 standee_gear_cog.png；跑 --redo（不带 --all，也绝不跑不带 --only 的 generate_art.py --force）。跑完用 art-audit-tool 审一遍，不合格的最多重跑 1 次，仍不合格的列进报告交人工。孤立立牌：查 standee 的引用表，没有对应牌就删掉，有对应牌就补上引用，并在报告里写明是哪种情况。更新 美学调研.md（⑩ 已完成，补光标和瞄准枝条两项待办）。
- 验收：31 张重画完成，文件修改时间晚于本轮开始；audit_art.py 报告这 31 张文字检出 0、风格分不低于阈值（未过的单独列出）；孤立立牌已处理且写明原因；游戏内不再有流派徽记占位（用 shot.gd 截集市和牌桌各 1 张佐证）。
- 风险与评审：消耗 MiniMax 额度；不影响平衡与 parity。【评审】审图工具拆到 art-audit-tool，本票只管重画，排在它之后。提示词禁项补了「中式建筑」（硬性规则 4）。「处理孤立立牌」原来写得太含糊，现在给了判定办法。验收补了文件时间和截图佐证，避免再出现「以为跑了其实没跑」。

### P2

**auto-pulse-to-season-end**：连续脉动到季末按钮（ux，engineer）
- 问题：impatient：「一季点五次结束回合，纯空转」，建议加连续脉动到季末；newbie：「每次都 +210，是 bug 吗」。
- 改法：season.gd：手牌全部打不出、修剪和移栽次数已用完、养分也不够重抽时，在印章按钮旁显示「连续脉动到季末（预计 +X×N）」；如果还能重抽或修剪，按钮旁先提示这些出口，不要诱导玩家直接放弃。逐回合播放精简动效（遵守 Game.reduce_motion），遇到事件、枯萎或达标时停下；预计分重复时提示条注明「树没有变化，所以每回合得分相同」。只是循环调用现有的结束回合逻辑，不新增规则路径。
- 验收：ui_smoke（SHENTREE_SAVE_DIR 设临时目录）能触发并跑到季末；固定种子下，连续脉动和手动逐回合脉动得到的季末分数、日志完全一致（加一个对比测试）；reduce_motion 开启时没有动画。
- 风险与评审：纯 UI，无规则改动。【评审】不违反硬性规则，粒度合适。补了「还能重抽时不显示」的条件：已有的重抽是出口，直接跳到季末会掩盖它，和 prune-advice 的方向冲突。验收补了固定种子的对比测试，原来的「完全一致」才有办法检验。

**terms-and-tutorial-pages**：术语词条补全，新手总结拆页，补「树长满」一拍（ux，engineer）
- 问题：newbie：「一直没搞懂末梢指哪几个」「枯萎提示没说和修剪有没有关系」；optimizer：嫁接点何时能拿到没有提示；impatient：「5 个回合是累计还是连续」。指导结尾一次塞 7 条规则，也没讲树满了怎么办。
- 改法：tutorial.gd 在修剪那步后加一拍「树长满了」：演示末端封死芽点和修剪推荐。结尾总结拆成 3 页（计分 / 成长与芽点 / 季节、枯萎与集市）。glossary.gd 补「枯萎」「空芽点」「嫁接点」「末梢」。_loss_reason 写明「本季累计」。Rules.help_text 按小标题分组。文案交 deepseek 起草，Claude 对照代码（RunState.wither、wither_preview、移栽、Rules.WINTER_WITHER、嫁接点的获取条件）逐条核实事实后再合入。
- 验收：tutorial_smoke（SHENTREE_SAVE_DIR 设临时目录）走完新增的一拍；结尾每页不超过 3 条；悬停「枯萎」「空芽点」「嫁接点」「末梢」都弹出词条；词条里的每条规则表述都附代码出处，由 Claude 审过；命名符合硬性规则 4。
- 风险与评审：只改文案和引导，无平衡影响。【评审】owner 用 engineer 合适，deepseek 只起草文案（推理不重），事实核对必须由 Claude 做：比如「刻坚韧或移栽能保住」这一条要对照 wither 的代码确认。依赖：「树长满」这一拍要演示修剪推荐，必须排在 prune-advice 之后。补了「末梢」词条，原票的问题里提到了，改法里却漏了。

**readability-pass**：可读性修补：主菜单小字、警告提示条、集市卡字号、悬停卡避让（polish，engineer）
- 问题：主菜单左下季节说明压在石板背景上读不出；顶部提示条小而淡，「没有空芽点」等关键警告也用同一样式；集市卡描述约 9–10px，星图长描述接近溢出；悬停卡盖住棋盘中心；集市页提示条被右侧面板截断。
- 改法：menu.gd 底部说明加深色半透明衬底、字号至少 14；season.gd 提示条的警告档复用 bud-counter 票里加的辅助函数，用于 hand_stuck、封死警告、冬季枯萎；market.gd 卡描述至少 12px，超长时缩字或省略并支持悬停看全文；悬停卡放到光标所在格的远侧；集市提示条宽度限制在面板左侧。
- 验收：1600×900 下 readability_shots（SHENTREE_SAVE_DIR 设临时目录）复拍，并按清单逐项对照：主菜单说明字号 ≥14 且有衬底；警告档与普通档能看出区别；集市卡描述 ≥12px 且最长的星图描述不溢出；悬停卡不盖住光标所在格；集市提示条不被截断。前后截图都入库；Iris Xe 上约 60 FPS 不下降。
- 风险与评审：纯 UI。【评审】原验收「逐项对照通过」太主观，现在列出了具体清单。警告档提示条和 bud-counter 重复，约定复用那边的实现，所以要排在 bud-counter 之后。

**scion-card**：新内容候选：解决末端堵口的「接穗」（content，engineer，**需拍板**）
- 问题：封死的树都是末端牌占满芽点，现有的牌里没有一张能直接解开末端堵口。更正：原票说「集市芽点服务对末端牌没有可加的方向」，这个说法不对。Growth.free_port_dirs 只排除树心、已有芽点和来向，market.gd 也没有拦末端牌，所以代码里末端牌本来就能加芽点。问题在于玩家不知道，而且 5 养分偏贵。
- 改法：A 新基础牌「接穗」（木、普通）：只能接在一张末端牌的位置上，把那张末端牌顶到外侧一格，自己长出左右 2 个芽点（借鉴杀戮尖塔解决卡手的功能牌）；改 make_cards.py、Growth.targets_for，补测试、bot 用法和一张牌面（另开美术票）；要定义清楚外侧一格被占、是岩石或超出牌桌时怎么处理。B 不加牌：集市芽点服务价格 5→4（Rules.PORT_PRICE），并在集市芽点服务的说明里、以及卡死提示里明确写「末端牌也能加芽点」。C 不做。
- 选项：
  - A 新增基础牌「接穗」：接在末端牌上，把它顶出去并长出 2 个芽点（新放置规则，要改 bot、补美术、重新校准）
  - B 不加牌：集市芽点服务降价 5→4，并在说明和卡死提示里讲清「末端牌也能加芽点」（改动小，代码里本来就支持）
  - C 都不做，靠出口规则和预览票解决
- 验收：A：单元测试覆盖正常顶出、外侧被占或是岩石、prototype 模式下不可用；bot 能使用；test_parity 通过；与 recalibrate 一起重新达标。B：单元测试确认末端牌 can_add_port 为真（作为回归保护），价格常量更新，文案里出现「末端牌也能加芽点」；与 recalibrate 一起重新达标。
- 风险与评审：A 新增放置规则，要改 bot 并重新校准，且不能影响 prototype 模式；B 对平衡影响小。【评审】needs_decision 正确（新牌型、改价格都属于硬性规则 6）。核对代码后更正了问题描述：末端牌本来就能加芽点（growth.gd 第 35 行 free_port_dirs，market.gd 第 462 行），B 实际上只是降价加说明。A 要补外侧被占、是岩石时的规则，还需要配一张牌面；一个会话只能做完规则、bot 和测试，美术另开票。

### P3

**juice-aim-branch-bud-pop**：爽感：叶形光标、拖拽瞄准枝条、芽点冒出反馈（polish，engineer）
- 问题：美学调研 ⑧ 的叶形光标（代码里没有 set_custom_mouse_cursor）和拖拽枝条瞄准曲线（hand_view._bezier 只用于飞牌）都没做；爽点集中在「接到远端、预计分翻倍」，修剪后空出芽点没有任何正反馈。
- 改法：Input.set_custom_mouse_cursor 换叶形光标（含悬停态；光标图先用代码绘制或现有素材，不另外占用生图额度）；hand_view.gd 拖拽时画一条贝塞尔枝条指向目标格（可放为绿、不可放为灰）；修剪空出芽点时芽点放大冒出并飘出「+N 芽」（短暂出现，不常驻，符合「文字仅悬停」的美学约定）；预计分翻倍时数字跳动加大。全部遵守 Game.reduce_motion。
- 验收：Iris Xe 1600×900 约 60 FPS（拖拽时记录 FPS）；reduce_motion 开启时没有曲线动画，只保留静态线、没有冒出动画；截图能看到光标和枝条。
- 风险与评审：纯表现，注意集显性能。【评审】不违反硬性规则（第 5 条已覆盖），一个会话能做完。补了光标素材来源，免得变成隐性的美术依赖，并补了和「文字仅悬停」约定的兼容说明。

**art-unified-style**：统一画风（需拍板，额度消耗大）（art，artist，**需拍板**）
- 问题：抽看 8 张图至少混着 5 种画风（扁平印刷、铜版雕刻、写实厚涂、彩色玻璃、日式金箔），只有 berry.png 和 standee_gear_cog.png 贴合「古典典藏图册」基调；11-20 的基础牌和 11-22 的新流派牌断层明显。
- 改法：在 art-audit-tool 和 art-redo 之后按选项执行；按 --only 列表分批跑，每批不超过约 30 张、每批一个会话，禁止不带 --only 的 generate_art.py --force；每批过 audit_art.py。
- 选项：
  - A 统一为扁平中世纪印刷风（以 berry 为准），重画所有新流派牌面和立牌（约 180 张，要分 6 批左右）
  - B 立牌统一为铜版雕刻风（以 standee_gear_cog 为准），牌面保持扁平印刷风，各自统一
  - C 只做 REDO 31 张，以后按审图结果逐张替换
- 验收：每批的 audit_art.py 报告入库；最后抽样 20 张，审图打分都在阈值以上，人工确认风格一致。
- 风险与评审：只涉及美术；MiniMax 额度消耗大，可能要跨多天分批跑。【评审】needs_decision 正确。选项 A 约 180 张，一个会话做不完，已改为按批次执行、每批一个会话，并要求每批的审图报告入库。依赖 art-audit-tool。

## 建议顺序
playtest-tool-retry → bud-counter → prune-advice →（拍板）stuck-relief / scion-card → recalibrate → 复测试玩。art-audit-tool → art-redo → art-unified-style 与 UI 打磨（readability 在 bud-counter 之后，terms-and-tutorial 在 prune-advice 之后）可以并行。

## 机器可读

```json
{
 "tickets": [
  {
   "id": "playtest-tool-retry",
   "title": "模拟试玩工具：解析失败重试/降级，无效局标记，必出 summary",
   "kind": "bugfix",
   "problem": "casual、explorer 因模型输出 JSON 解析失败整局丢弃，summary.md 未生成；optimizer 局 call_failures=5、树为空、5 步结束，被误当作「春季 87 太难」的平衡证据。",
   "proposal": "tools/agents/playtest.py：单步解析失败带错误提示重试 2 次，再失败用正则抽 pick，仍失败跳过该步不丢整局；call_failures>=3 的局写 invalid:true，汇总剔除并注明；无论有效局多少都写出 summary.md。为了能离线验收，加一个 --mock-bad-json（或等价的测试钩子），用固定的坏回复替换模型输出，不消耗额度。",
   "acceptance": "--runs 5 时 5 个人设都有 json；用 --mock-bad-json 离线跑一局能走到 @@END，日志里能看到重试与正则降级；summary.md 必定存在并列出无效局及原因。",
   "owner": "engineer",
   "needs_decision": false,
   "priority": 1,
   "risk": "只改工具，不影响平衡与 parity。【评审】不违反硬性规则，一个会话能做完。原验收「注入坏 JSON」没说怎么注入，现在补了离线的 mock 钩子，验收可以重复执行，也不消耗模型额度。"
  },
  {
   "id": "bud-counter-last-bud-warning",
   "title": "空芽点计数与「封死整棵树」放置警告",
   "kind": "ux",
   "problem": "3 局中 2 局死于没有空芽点：newbie 冬季的树只有 8 张牌、0 芽点，三个树心芽点全接成末端；impatient 夏季 5 张牌、0 芽点。原话：「突然所有位置都不能放了，没有一个明显的为什么放不下的提示」。bot 有 NO_PORT_PENALTY 会主动避开，人类不知道要避开。",
   "proposal": "RunState 新增 free_buds_after(t: TreeModel)（复用 free_buds 的逻辑：Growth.targets_for(t, &\"stem\", ctx()).size()）；season.gd::_preview_placement 的悬停提示加「空芽点 N → M」，M==0 且手里还有分枝牌时，用警告样式提示「这会封死整棵树：之后只能靠修剪、移栽或重抽」，并把 ghost 描红；HUD 常驻「空芽点 N」，N<=1 时变琥珀色。本票先在 season.gd 里加一个提示条警告档的辅助函数（强调色底、字号+2），readability-pass 直接复用，不要各写一套。",
   "acceptance": "新增单元测试：构造「放下末端牌后芽点归零」的局面，free_buds_after 返回 0，且与放置后 free_buds() 相等；截图（SHENTREE_SAVE_DIR 设临时目录）显示这种局面下悬停会出现红色警告和描红 ghost；HUD 计数与 free_buds() 一致；test_parity 和全量 run_tests 通过。",
   "owner": "engineer",
   "needs_decision": false,
   "priority": 1,
   "risk": "只改 UI，无平衡影响。【评审】不违反硬性规则，粒度合适。原验收「0 芽点局面下悬停出现警告」写反了：应该是「放下后会变成 0 芽点」时警告，现已改正，并补了能自动跑的单元测试。另外和 readability-pass 都要做警告档提示条，约定由本票先实现、那张票复用，避免冲突。注意 free_buds 按「茎」来数，min_depth 牌的实际可放位置可能更少，提示文案不要写成「可放 N 张」。"
  },
  {
   "id": "prune-advice-preview",
   "title": "修剪/移栽决策预览与推荐",
   "kind": "ux",
   "problem": "newbie：「210 掉到 166/162/159，看不出剪完是赚是亏，所以干脆不剪」；impatient：「看不出修剪后能不能马上放牌」。现有悬停提示（RunState 第 305 行一带的 prune 预览）只写眼前损失，没写空出几个芽点、能多打几张牌。",
   "proposal": "在 RunState 新增 prune_advice() -> Array[{k, count, loss, gain, buds_freed, playable_next}]，只算客观数据（脉动 A→B、养分、空出芽点、下回合手里能打出的张数），推荐排序用一个简单、公开的公式（例如：先看 playable_next，再看 loss）。bot._unstick 不改：bot 的排序依赖 bot._value 里的启发式（含 NO_PORT_PENALTY），不应搬进 core/RunState，也不要为了共用代码让校准漂移。修剪模式下每个候选格浮出「−44 / +2芽」小标签，最优的加「推荐」描边；悬停提示改为「剪掉 N 张：脉动 A→B，养分 +X，空出 M 芽点，下回合 K 张手牌可打出」；hand_stuck 时自动高亮推荐格，并在提示里顺带提到「也可以花 2 养分重抽」（已有的 redraw）；移栽同样显示芽点 N→M。",
   "acceptance": "单元测试：构造的局面下 prune_advice 给出确定的推荐格和各字段值；git diff 显示 core/sim/bot.gd 没有改动（或固定种子跑 20 局，bot 结果与改动前逐局一致）；test_parity 与全量 run_tests 通过；截图显示修剪模式下有小标签和推荐描边。",
   "owner": "engineer",
   "needs_decision": false,
   "priority": 1,
   "risk": "纯 UI 与只读查询，不改规则。【评审】原方案要把 bot._unstick 的评估搬进 RunState 再让 bot 调用：bot 的启发式会混进 core 规则层，校准也有漂移风险，而且收益只是少几行重复代码。现在改为 bot 不动，prune_advice 只提供客观数据和公开的推荐公式。补上了已有的重抽出口（Rules.REDRAW_COST=2），原票漏了它。粒度：一个会话能做完，但比较满，可以先做修剪部分，移栽的 N→M 显示放到最后。"
  },
  {
   "id": "stuck-relief-rule",
   "title": "树被封死时的低成本出口（规则候选）",
   "kind": "mechanic",
   "problem": "即使有预览，修剪仍要立刻降分，剪下的牌下回合才能打；被末端封死的树没有低成本的出路，玩家会连续多个回合空转，直到季末不达标。现有的出口有修剪、移栽、花 2 养分重抽（RunState.redraw）、集市加芽点（代码里末端牌也能加）、每年树心多长 1 个芽点，但都没有在卡死时告诉玩家。",
   "proposal": "四选一：A 树心每季开始长 1 个芽点（SEED_PORT_PER_YEAR 改为按季）；B「落叶」（原名「堆肥」，和已有器物「堆肥桶」重名，所以改名）：手牌全部打不出时，可弃 1 张手牌换 1 养分，并获得本回合 1 次免费修剪，每季限 1 次，堆肥桶不叠加；C「末梢抽芽」：末端牌成熟到上限后向外长 1 个芽点，每张只长一次，仅非 prototype 模式；D 不改规则，先上线 bud-counter、prune-advice 两张预览票（含重抽提示）再观察一轮。",
   "acceptance": "选 A/B/C：所选方案有单元测试，覆盖触发条件、次数上限，以及与堆肥桶、商会养分的交互；bot 会在卡死时使用；Pulse.Context.prototype() 下行为不变，test_parity 通过；与 recalibrate 一起重新验收，七流派 35–55%、极差 ≤15pp。选 D：本票关闭，下一轮的 playtest 记录卡死回合数（stuck_total），与本轮对比。",
   "owner": "engineer",
   "needs_decision": true,
   "options": [
    "A 每季开始树心多长 1 个芽点（最简单，但 bot 通关率已经偏高，还会继续上升）",
    "B 落叶：卡死时弃 1 张手牌换 1 养分 + 免费修剪 1 次，每季限 1 次（架构师推荐；决策感最强，但要防止故意封树刷养分，商会经济要复核）",
    "C 末梢抽芽：末端牌成熟满后向外长 1 个芽点，每张只长一次（主题贴切，规则更复杂，各流派依赖末端的程度不同）",
    "D 不改规则，只上线空芽点警告和修剪推荐，下轮复测再决定（Kimi 第二意见推荐：风险最低，不抬高已偏高的 bot 通关率）"
   ],
   "priority": 1,
   "risk": "A/C 让成长更顺，any 通关率会从 66.5% 继续上升，必须配合目标重校；B 影响最小；三个方案都不能动 prototype 模式。【评审】needs_decision 标注正确（新机制，属于硬性规则 6）。改动：①B 原名「堆肥」与已有器物「堆肥桶」（compost，修剪每张 +1 养分）重名，改为「落叶」，并写明不和堆肥桶叠加、每季限 1 次，防止故意封树刷养分；②补上原票漏掉的已有出口（重抽、集市对末端牌加芽点）；③D 加了可检验的收尾条件。异构第二意见（Kimi K3，docs/cycles/2026-12-14-1/critique_kimi.md）推荐 D > C > B > A：D 风险最低，不会把已偏高的 bot 通关率再往上推；B 决策感最强，但会冲击商会经济，七流派重校准的成本最高；A 只是把封树往后推。粒度：A 半个会话；B、C 各一个会话，加上 bot 用法，校准另算在 recalibrate 里。"
  },
  {
   "id": "recalibrate-targets-families",
   "title": "重新校准：整体通关率与流派极差",
   "kind": "balance",
   "problem": "基线 any 66.5%（线 35–55%）；star 61.7%、wood 58.3% 超线，coin 38.3%、seal 41.7% 偏低，极差 23.4pp（线 ≤15pp）。人类 newbie 在第 1 年冬季以 1050/1400 撞墙，但主因是树被封死；optimizer 那局是工具失败，不算证据。当前 Rules.TARGETS 第 1 年为 87/220/550/1400/1400。",
   "proposal": "改 Rules.TARGETS 和 make_cards.py 里 coin/seal 的字段（改脚本后重跑生成 .tres，不手改），跑 calibrate.py real 120（误差约 ±4.5pp）。藤不削弱，不压乘法。三个方向见选项。必须等 stuck-relief-rule 和 scion-card 定案、实现完以后再做，否则要校两遍。",
   "acceptance": "calibrate.py real 120 七流派都在 35–55%，极差 ≤15pp；有传说 40–55%、无传说 ≥35%；季内梯度 ≥×2.5、天灾季 ≥冬季、每年春 ≥上一年春×8；校准输出存进 docs/cycles/2026-12-14-1/；test_parity 通过。",
   "owner": "engineer",
   "needs_decision": true,
   "options": [
    "A 先做出口规则和预览，再统一校准：第 1 年目标不动，第 2、3 年上调，只加强商会/封印（推荐）",
    "B 现在就调：第 1 年降为 70/176/440/1100/1100，第 2、3 年上调抵消，同时加强商会/封印",
    "C 只上调第 2、3 年目标，不动流派强度：极差会继续超线，违反硬性规则 2，只能当临时状态，需要用户明确豁免"
   ],
   "priority": 1,
   "risk": "数值改动，必须按硬性规则 2 重新验收；单流派样本小，结论要多跑几轮确认。【评审】needs_decision 正确。选项 C 会让极差停在 23pp 左右，直接违反硬性规则 2，已在选项里注明需要用户豁免。补了依赖：要排在 stuck-relief 和 scion 之后。补了「改脚本不手改 .tres」和校准结果入库，验收才能复查。粒度：七流派 ×120 局可能要迭代 2–3 次，一个会话勉强做完；如果做不完，就把「目标数值」和「商会/封印加强」拆成两步提交。"
  },
  {
   "id": "art-audit-tool",
   "title": "自动审图工具 audit_art.py（从 art-redo 拆出）",
   "kind": "art",
   "problem": "审图全靠人眼，上一轮漏了 coin_copper（日式金箔）、mirror_echo（写实风景）、standee_forge_phoenix（写实厚涂），gear_hub.png 的乱码字也没拦住。",
   "proposal": "新增 game/tools/card_art/audit_art.py：①文字检测：优先用本机已有的 OCR 库（先确认 easyocr / pytesseract 是否已装，不擅自装大依赖）；没有 OCR 时退而求其次，用 MiniMax 或 deepseek 的看图接口问「图里有没有文字」；②与 berry.png（牌面）和 standee_gear_cog.png（立牌）比颜色直方图并打分；③输出 markdown 报告，不合格的名单可以写回 generate_family_art.py 的 REDO 列表（加 --write-redo 开关，默认只报告）。",
   "acceptance": "对已知的坏图 gear_hub.png、coin_copper、mirror_echo、standee_forge_phoenix 都判为不合格，对 berry.png、standee_gear_cog.png 判为合格；报告写进 docs/cycles/2026-12-14-1/art_audit_auto.md。",
   "owner": "engineer",
   "needs_decision": false,
   "priority": 1,
   "risk": "只加工具，不影响平衡与 parity；如果走看图接口，会消耗少量额度。【评审】新拆出的票。原 art-redo 票里同时有重画 31 张和写 OCR+直方图审图工具，一个会话做不完，而且审图工具是代码活，交给 engineer 更合适。验收用已知好图、坏图做回归，可以检验。"
  },
  {
   "id": "art-redo-28-plus-3",
   "title": "补跑 REDO 28 张 + 漏审 3 张",
   "kind": "art",
   "problem": "REDO 28 张从未执行：文件时间 11-22 00:24–02:30 早于脚本提交 09:11，gear_hub.png 仍有乱码文字。coin_copper（日式金箔）、mirror_echo（写实风景）、standee_forge_phoenix（写实厚涂）审图时漏掉。另有 1 张孤立立牌。",
   "proposal": "generate_family_art.py 的 REDO 补进这 3 张；提示词统一追加禁止文字/汉字/宗教符号/东方纹样/中式建筑/写实厚涂，风格锚定 berry.png 与 standee_gear_cog.png；跑 --redo（不带 --all，也绝不跑不带 --only 的 generate_art.py --force）。跑完用 art-audit-tool 审一遍，不合格的最多重跑 1 次，仍不合格的列进报告交人工。孤立立牌：查 standee 的引用表，没有对应牌就删掉，有对应牌就补上引用，并在报告里写明是哪种情况。更新 美学调研.md（⑩ 已完成，补光标和瞄准枝条两项待办）。",
   "acceptance": "31 张重画完成，文件修改时间晚于本轮开始；audit_art.py 报告这 31 张文字检出 0、风格分不低于阈值（未过的单独列出）；孤立立牌已处理且写明原因；游戏内不再有流派徽记占位（用 shot.gd 截集市和牌桌各 1 张佐证）。",
   "owner": "artist",
   "needs_decision": false,
   "priority": 1,
   "risk": "消耗 MiniMax 额度；不影响平衡与 parity。【评审】审图工具拆到 art-audit-tool，本票只管重画，排在它之后。提示词禁项补了「中式建筑」（硬性规则 4）。「处理孤立立牌」原来写得太含糊，现在给了判定办法。验收补了文件时间和截图佐证，避免再出现「以为跑了其实没跑」。"
  },
  {
   "id": "auto-pulse-to-season-end",
   "title": "连续脉动到季末按钮",
   "kind": "ux",
   "problem": "impatient：「一季点五次结束回合，纯空转」，建议加连续脉动到季末；newbie：「每次都 +210，是 bug 吗」。",
   "proposal": "season.gd：手牌全部打不出、修剪和移栽次数已用完、养分也不够重抽时，在印章按钮旁显示「连续脉动到季末（预计 +X×N）」；如果还能重抽或修剪，按钮旁先提示这些出口，不要诱导玩家直接放弃。逐回合播放精简动效（遵守 Game.reduce_motion），遇到事件、枯萎或达标时停下；预计分重复时提示条注明「树没有变化，所以每回合得分相同」。只是循环调用现有的结束回合逻辑，不新增规则路径。",
   "acceptance": "ui_smoke（SHENTREE_SAVE_DIR 设临时目录）能触发并跑到季末；固定种子下，连续脉动和手动逐回合脉动得到的季末分数、日志完全一致（加一个对比测试）；reduce_motion 开启时没有动画。",
   "owner": "engineer",
   "needs_decision": false,
   "priority": 2,
   "risk": "纯 UI，无规则改动。【评审】不违反硬性规则，粒度合适。补了「还能重抽时不显示」的条件：已有的重抽是出口，直接跳到季末会掩盖它，和 prune-advice 的方向冲突。验收补了固定种子的对比测试，原来的「完全一致」才有办法检验。"
  },
  {
   "id": "terms-and-tutorial-pages",
   "title": "术语词条补全，新手总结拆页，补「树长满」一拍",
   "kind": "ux",
   "problem": "newbie：「一直没搞懂末梢指哪几个」「枯萎提示没说和修剪有没有关系」；optimizer：嫁接点何时能拿到没有提示；impatient：「5 个回合是累计还是连续」。指导结尾一次塞 7 条规则，也没讲树满了怎么办。",
   "proposal": "tutorial.gd 在修剪那步后加一拍「树长满了」：演示末端封死芽点和修剪推荐。结尾总结拆成 3 页（计分 / 成长与芽点 / 季节、枯萎与集市）。glossary.gd 补「枯萎」「空芽点」「嫁接点」「末梢」。_loss_reason 写明「本季累计」。Rules.help_text 按小标题分组。文案交 deepseek 起草，Claude 对照代码（RunState.wither、wither_preview、移栽、Rules.WINTER_WITHER、嫁接点的获取条件）逐条核实事实后再合入。",
   "acceptance": "tutorial_smoke（SHENTREE_SAVE_DIR 设临时目录）走完新增的一拍；结尾每页不超过 3 条；悬停「枯萎」「空芽点」「嫁接点」「末梢」都弹出词条；词条里的每条规则表述都附代码出处，由 Claude 审过；命名符合硬性规则 4。",
   "owner": "engineer",
   "needs_decision": false,
   "priority": 2,
   "risk": "只改文案和引导，无平衡影响。【评审】owner 用 engineer 合适，deepseek 只起草文案（推理不重），事实核对必须由 Claude 做：比如「刻坚韧或移栽能保住」这一条要对照 wither 的代码确认。依赖：「树长满」这一拍要演示修剪推荐，必须排在 prune-advice 之后。补了「末梢」词条，原票的问题里提到了，改法里却漏了。"
  },
  {
   "id": "readability-pass",
   "title": "可读性修补：主菜单小字、警告提示条、集市卡字号、悬停卡避让",
   "kind": "polish",
   "problem": "主菜单左下季节说明压在石板背景上读不出；顶部提示条小而淡，「没有空芽点」等关键警告也用同一样式；集市卡描述约 9–10px，星图长描述接近溢出；悬停卡盖住棋盘中心；集市页提示条被右侧面板截断。",
   "proposal": "menu.gd 底部说明加深色半透明衬底、字号至少 14；season.gd 提示条的警告档复用 bud-counter 票里加的辅助函数，用于 hand_stuck、封死警告、冬季枯萎；market.gd 卡描述至少 12px，超长时缩字或省略并支持悬停看全文；悬停卡放到光标所在格的远侧；集市提示条宽度限制在面板左侧。",
   "acceptance": "1600×900 下 readability_shots（SHENTREE_SAVE_DIR 设临时目录）复拍，并按清单逐项对照：主菜单说明字号 ≥14 且有衬底；警告档与普通档能看出区别；集市卡描述 ≥12px 且最长的星图描述不溢出；悬停卡不盖住光标所在格；集市提示条不被截断。前后截图都入库；Iris Xe 上约 60 FPS 不下降。",
   "owner": "engineer",
   "needs_decision": false,
   "priority": 2,
   "risk": "纯 UI。【评审】原验收「逐项对照通过」太主观，现在列出了具体清单。警告档提示条和 bud-counter 重复，约定复用那边的实现，所以要排在 bud-counter 之后。"
  },
  {
   "id": "scion-card",
   "title": "新内容候选：解决末端堵口的「接穗」",
   "kind": "content",
   "problem": "封死的树都是末端牌占满芽点，现有的牌里没有一张能直接解开末端堵口。更正：原票说「集市芽点服务对末端牌没有可加的方向」，这个说法不对。Growth.free_port_dirs 只排除树心、已有芽点和来向，market.gd 也没有拦末端牌，所以代码里末端牌本来就能加芽点。问题在于玩家不知道，而且 5 养分偏贵。",
   "proposal": "A 新基础牌「接穗」（木、普通）：只能接在一张末端牌的位置上，把那张末端牌顶到外侧一格，自己长出左右 2 个芽点（借鉴杀戮尖塔解决卡手的功能牌）；改 make_cards.py、Growth.targets_for，补测试、bot 用法和一张牌面（另开美术票）；要定义清楚外侧一格被占、是岩石或超出牌桌时怎么处理。B 不加牌：集市芽点服务价格 5→4（Rules.PORT_PRICE），并在集市芽点服务的说明里、以及卡死提示里明确写「末端牌也能加芽点」。C 不做。",
   "acceptance": "A：单元测试覆盖正常顶出、外侧被占或是岩石、prototype 模式下不可用；bot 能使用；test_parity 通过；与 recalibrate 一起重新达标。B：单元测试确认末端牌 can_add_port 为真（作为回归保护），价格常量更新，文案里出现「末端牌也能加芽点」；与 recalibrate 一起重新达标。",
   "owner": "engineer",
   "needs_decision": true,
   "options": [
    "A 新增基础牌「接穗」：接在末端牌上，把它顶出去并长出 2 个芽点（新放置规则，要改 bot、补美术、重新校准）",
    "B 不加牌：集市芽点服务降价 5→4，并在说明和卡死提示里讲清「末端牌也能加芽点」（改动小，代码里本来就支持）",
    "C 都不做，靠出口规则和预览票解决"
   ],
   "priority": 2,
   "risk": "A 新增放置规则，要改 bot 并重新校准，且不能影响 prototype 模式；B 对平衡影响小。【评审】needs_decision 正确（新牌型、改价格都属于硬性规则 6）。核对代码后更正了问题描述：末端牌本来就能加芽点（growth.gd 第 35 行 free_port_dirs，market.gd 第 462 行），B 实际上只是降价加说明。A 要补外侧被占、是岩石时的规则，还需要配一张牌面；一个会话只能做完规则、bot 和测试，美术另开票。"
  },
  {
   "id": "juice-aim-branch-bud-pop",
   "title": "爽感：叶形光标、拖拽瞄准枝条、芽点冒出反馈",
   "kind": "polish",
   "problem": "美学调研 ⑧ 的叶形光标（代码里没有 set_custom_mouse_cursor）和拖拽枝条瞄准曲线（hand_view._bezier 只用于飞牌）都没做；爽点集中在「接到远端、预计分翻倍」，修剪后空出芽点没有任何正反馈。",
   "proposal": "Input.set_custom_mouse_cursor 换叶形光标（含悬停态；光标图先用代码绘制或现有素材，不另外占用生图额度）；hand_view.gd 拖拽时画一条贝塞尔枝条指向目标格（可放为绿、不可放为灰）；修剪空出芽点时芽点放大冒出并飘出「+N 芽」（短暂出现，不常驻，符合「文字仅悬停」的美学约定）；预计分翻倍时数字跳动加大。全部遵守 Game.reduce_motion。",
   "acceptance": "Iris Xe 1600×900 约 60 FPS（拖拽时记录 FPS）；reduce_motion 开启时没有曲线动画，只保留静态线、没有冒出动画；截图能看到光标和枝条。",
   "owner": "engineer",
   "needs_decision": false,
   "priority": 3,
   "risk": "纯表现，注意集显性能。【评审】不违反硬性规则（第 5 条已覆盖），一个会话能做完。补了光标素材来源，免得变成隐性的美术依赖，并补了和「文字仅悬停」约定的兼容说明。"
  },
  {
   "id": "art-unified-style",
   "title": "统一画风（需拍板，额度消耗大）",
   "kind": "art",
   "problem": "抽看 8 张图至少混着 5 种画风（扁平印刷、铜版雕刻、写实厚涂、彩色玻璃、日式金箔），只有 berry.png 和 standee_gear_cog.png 贴合「古典典藏图册」基调；11-20 的基础牌和 11-22 的新流派牌断层明显。",
   "proposal": "在 art-audit-tool 和 art-redo 之后按选项执行；按 --only 列表分批跑，每批不超过约 30 张、每批一个会话，禁止不带 --only 的 generate_art.py --force；每批过 audit_art.py。",
   "acceptance": "每批的 audit_art.py 报告入库；最后抽样 20 张，审图打分都在阈值以上，人工确认风格一致。",
   "owner": "artist",
   "needs_decision": true,
   "options": [
    "A 统一为扁平中世纪印刷风（以 berry 为准），重画所有新流派牌面和立牌（约 180 张，要分 6 批左右）",
    "B 立牌统一为铜版雕刻风（以 standee_gear_cog 为准），牌面保持扁平印刷风，各自统一",
    "C 只做 REDO 31 张，以后按审图结果逐张替换"
   ],
   "priority": 3,
   "risk": "只涉及美术；MiniMax 额度消耗大，可能要跨多天分批跑。【评审】needs_decision 正确。选项 A 约 180 张，一个会话做不完，已改为按批次执行、每批一个会话，并要求每批的审图报告入库。依赖 art-audit-tool。"
  }
 ]
}
```
