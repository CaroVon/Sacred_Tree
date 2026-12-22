# 美术盘点（2026-12-22-1，只读）

## 1. REDO 列表（`game/tools/card_art/generate_family_art.py:252`）

共 31 项。脚本注释写明的原因：图版里带汉字、东方风格、跑题、十字架；立牌是已删除的坏图（暂时用流派徽记占位）；器物和地块问题相同；2026-12-14 补入的 3 张是审图时漏掉的（日式金箔、写实风景、写实厚涂）。重画时会追加 `REDO_SUFFIX`：禁止文字、宗教符号、东方纹样、写实厚涂，画风以 berry.png 和 standee_gear_cog.png 为准。

**已重画（commit 62e28eb，2026-12-14），共 12 张**：gear_hub, coin_contract, bridge_sealcoin, coin_copper, mirror_echo, standee_gear_rivet, standee_mirror_echo, standee_mirror_twin, standee_seal_wax, standee_seal_chain, standee_forge_phoenix, relic_cut_badge_mirror

**还没按 REDO_SUFFIX 重画，共 19 张**（git 里最后一次改动是 2026-11-22，早于 12-14 加入的 SUFFIX）：
- 牌面：coin_horn, mirror_twin, seal_box, seal_wax, seal_ward, seal_thunder, curse_debt
- 立牌：standee_coin_contract, standee_mirror_glass, standee_seal_rune, standee_bridge_sealcoin
- 器物：relic_cut_badge_gear, relic_cut_badge_coin, relic_cut_badge_seal, relic_cut_twofaced, relic_cut_signet, relic_cut_timebox
- 地块：land_ore, land_goldsand

这 19 张还挂在 REDO 里。backlog 写的「art-redo 剩 2 张有小瑕疵」和这个数字对不上：要么 12-14 那次只挑了「严重问题图」，要么 backlog 没更新。抽查结果见第 4 节，至少 4 张仍然明显不合格。

## 2. 缺图
`game/data/cards` 下共 88 张牌，每张都有 `assets/art/<id>.png`（牌面）和 `standee_<id>.png`（立牌），**没有缺失**。立牌 PNG 的 md5 也没有重复，说明没有直接复制徽记来占位。所以 backlog 里「部分新牌没有立牌，还在用流派徽记占位」**已经过时**。不过 REDO 里的立牌虽然有文件，画风还是旧的坏版本。

## 3. `game/docs/美学调研.md` 的差距项
文档里阶段 1–4 都标了已完成。我在代码里核对了，以下各项都找得到实现：计分演出 / 空格倍速（season.gd、board_view.gd）、天灾天气（board_3d.gd 里的雷击闪光和虫害）、墨晕转场（transition.gdshader）、金箔与倾斜（card_tilt.gdshader）、稀有度（card_view.gd、board_3d.gd）。
- 唯一标了「本次不做」的是 ⑩ 声音层，但实际已经做了：`assets/music` 有 7 首（四季、天灾、集市、主题曲），`assets/ambience` 有 6 条，`Game.play_music` 也已实现，落牌有 place、slam、shatter 三档。**文档过时，需要把 ⑩ 改成已完成**（音频是 synth_audio.py 合成的，音质是否够格另说）。
- 文档里没有真正还开着的差距项。现在的美术缺口主要在**素材画风一致性**，见第 4 节。

## 4. 抽查 8 张
| 图 | 状态 | 评价 |
|---|---|---|
| berry.png（锚点） | — | 扁平哑光的复古印刷感，有纸纹，配色是土黄、墨绿、赭红。达标 |
| standee_gear_cog.png（锚点） | — | 雕版细线加做旧铜色，古典柱座，抠图干净。达标 |
| gear_hub.png | 已重画 | 技术图版风格，和 gear_cog 一致。达标 |
| standee_forge_phoenix.png | 已重画 | 油画质感的羽毛，比锚点更写实，但还能接受；**尺寸 199×972，极其细长**，在牌桌上显得又小又细，建议换成更宽的构图 |
| seal_box.png | 未重画 | 高饱和紫色彩窗加光面数字绘画，**偏教堂彩窗**（接近宗教意象），和哑光印刷风冲突。不合格 |
| curse_debt.png | 未重画 | 照片级的铁球、锁链和硬币，背景是金色新艺术卷纹，带类似云纹的涡卷。写实、光面、纹样三条都违规。不合格 |
| standee_coin_contract.png | 未重画 | 照片级皮面书，书脊和书口有**金色伪文字**，违反禁文字。不合格 |
| standee_seal_rune.png | 未重画 | 照片级石碑嵌彩窗、底下有苔藓，像产品摄影，和雕版风不搭。不合格 |

**结论**：两张锚点本身就有差异，一张偏扁平印刷，一张偏雕版，但都哑光、旧色、有纸感，可以并存。已重画的图基本向锚点靠拢了。没重画的 REDO 图问题集中在**写实摄影感、光面、彩窗、伪文字**，和锚点差得很远，混进牌桌就是最明显的风格断层。

## 建议（供架构师参考，不在本盘点范围内执行）
1. 跑 `generate_family_art.py --redo` 前，先把已重画的 12 张移出 REDO，只重画剩下的 19 张（MiniMax 调用 19 次左右）。重画后再审一遍，合格的从列表里删掉。
2. standee_forge_phoenix 加一个更宽的 STANDEE_MOTIF，比如「插着羽毛的笔座」，避免细长条。
3. 更新 backlog：去掉「新牌没有立牌」，把「剩 2 张」改成「剩 19 张未重画」。更新美学调研.md 的 ⑩。
