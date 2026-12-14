# 美术盘点（2026-12-14-1，只读）

## 1. REDO 列表（game/tools/card_art/generate_family_art.py:252）

脚本注释给出的原因分三组：

| 组 | 图 | 原因（脚本注释） |
|---|---|---|
| 牌面图 | gear_hub, coin_contract, coin_horn, mirror_twin, seal_box, seal_wax, seal_ward, seal_thunder, bridge_sealcoin, curse_debt | 图里有汉字或乱码、东方风格、跑题、出现十字架 |
| 立牌 | standee_gear_rivet, standee_coin_contract, standee_mirror_echo, standee_mirror_twin, standee_mirror_glass, standee_seal_wax, standee_seal_rune, standee_seal_chain, standee_bridge_sealcoin | 审图不合格（注释写“已删除的坏图会先用流派徽记占位”） |
| 器物与地块 | relic_cut_badge_gear/coin/mirror/seal, relic_cut_twofaced, relic_cut_signet, relic_cut_timebox, land_ore, land_goldsand | 审图不合格；land_ore 另有专门的 TILE_OVERRIDE 提示词 |

**状态：REDO 很可能从未执行。** 列表里 28 个文件都存在，修改时间都在 2026-11-22 00:24–02:30 之间，早于脚本最后一次提交（2026-11-22 09:11）。抽看 gear_hub.png，左下角仍有乱码英文（“TEMIEW OF POOH”之类），说明还是旧的坏图。需要跑 `generate_family_art.py --redo`（这一步要用 MiniMax 额度）。

## 2. 缺图的牌

game/data/cards 下共 88 张 .tres，逐张检查了 `assets/art/<id>.png`（牌面）和 `assets/art/standee_<id>.png`（立牌）：**两种图都没有缺的。** assets/art 下有 89 张 standee_*.png，多出的 1 张是没有对应牌的孤图。注意：文件存在不等于合格，见第 1、4 节。

## 3. 美学调研.md 里还没做完的差距项

文档里写明的 4 个阶段都标为已完成。第 ⑩ 项声音层原写“本次不做”，查代码发现其实已经实现了：autoload/game.gd 按季节和天灾切换音乐与环境音，assets/music 有 7 首，assets/ambience 有 6 段，共 20 个音效。文档没有更新，属于文档过时。

逐条对照代码，以下几项**没找到实现或无法确认**：
- ⑧ 自定义叶形光标：没有调用 `Input.set_custom_mouse_cursor`，现在只用系统的 CURSOR_POINTING_HAND。**未做。**
- ⑧ 拖拽时从牌上长出一根“枝条”曲线指向目标格：hand_view.gd 的 `_bezier` 只用于飞牌动画，没找到瞄准曲线。**疑似未做，需在游戏里确认。**
- ⑤ 牌框按类别加强度分级装饰：已有 rarity 牌框（tile.gdshader、card_view.gd）和鎏金着色器（card_tilt.gdshader）。“按类别区分框饰”这一半未确认。
- ⑩ 落牌按冲击等级分三档音效：有 place、slam、boom 三个音效，是否按档位调用未核实。

## 4. 抽看 8 张图，评风格一致性

| 图 | 观感 | 是否符合“古典典藏图册”基调 |
|---|---|---|
| standee_berry.png（11-21，旧版） | 扁平剪纸：橙色花头、墨绿叶，无描线 | 一般。比新流派立牌简单很多 |
| standee_gear_cog.png | 铜版雕刻风齿轮，立在多立克石柱上，底部有沙地 | 好。古典建筑和雕版细线都对，是最贴基调的一张 |
| standee_forge_phoenix.png | 写实厚涂火焰羽毛，饱和橙红 | 偏离。没有雕版线，太写实、太艳 |
| standee_seal_wax.png（在 REDO 里） | 彩色玻璃风信封加树纹蜡封 | 偏离。彩窗材质跟别的立牌都不一样，确实该重做 |
| berry.png（牌面） | 中世纪现代扁平印刷：大橙日、对称枝叶、星芒、拱门细线 | 好。哑光旧色加纸纹，是“老画风”的基准 |
| gear_hub.png（在 REDO 里） | 蒸汽朋克海报，蓝铜配色，四角有花饰，左下角有乱码文字 | 偏离，而且有文字，确认需要重做 |
| mirror_echo.png | 吉卜力式写实风景：球形树倒映水面、蓝天白云 | 严重偏离。没有框、没有纸纹，像风景插画 |
| coin_copper.png | 金箔地加日式云纹（琳派风格），铜币塔 | 偏离。属于“东方风格”，但**不在 REDO 列表里** |

**结论：一致性差。** 现在至少混着 5 种画风：扁平中世纪印刷、铜版雕刻、写实厚涂、彩色玻璃、日式金箔。基础牌（berry 等，11-20 生成）和新流派牌（gear、coin、mirror、seal、forge，11-22 生成）之间断层明显。8 张里只有 berry.png 和 standee_gear_cog.png 两张贴合基调。

## 建议
1. 先跑 REDO（28 张）。同时把审图漏掉的加进 REDO：coin_copper（东方风格）、mirror_echo（写实风景）、standee_forge_phoenix（写实厚涂）。
2. 在 standee_gear_cog 的雕版风和 berry 的扁平印刷风之间定一个统一画风。再考虑是否用 `--all` 重做全部牌面和立牌，这一步额度消耗大，需用户拍板。
3. 加一道自动审图（OCR 查文字，加风格相似度打分），避免带字的图再混进来。
4. 更新美学调研.md：把 ⑩ 标为已完成，补上叶形光标和瞄准枝条两项待办。
