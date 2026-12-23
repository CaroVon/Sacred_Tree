"""新流派牌的数据表 → data/cards/*.tres。

用法（在 game/ 目录下）：python tools/cards/make_cards.py
      校验（不写盘，.tres 与脚本不一致时列出差异并退出 1）：python tools/cards/make_cards.py --check
只生成/覆盖本表里列出的牌，不动原有的木系牌。数值在阶段 E 统一校准，改这里再重跑即可。

字段与 core/card_def.gd 一一对应；没写的字段用 CardDef 的默认值。
Effect：NONE 0 / ADD 1 / ADD_DEPTH 2 / MUL 3 / SUB_CLAMP 4 / GRAFT 5
Category：CONDUCT 0 / BRANCH 1 / END 2 / AURA 3 / GRAFT 4 / TIME 5 / PRUNE 6
"""
import os
import sys

OUT = os.path.join(os.path.dirname(__file__), '..', '..', 'data', 'cards')

NONE, ADD, ADD_DEPTH, MUL, SUB, GRAFT = range(6)
CONDUCT, BRANCH, END, AURA, GRAFTC, TIME, PRUNE = range(7)

# 传说「复利」（封金匣）的数值，必须与 core/rules.gd 的 COMPOUND_PER_SAP / COMPOUND_SAP_CAP 一致（test_legends 会检查描述）。
COMPOUND_PER_SAP = 0.12
COMPOUND_SAP_CAP = 20

CARDS = [
    # ---------------- 齿轮：联动 / 集群 ----------------
    dict(id='gear_cog', name='齿轮', family=['gear'], kw=['conduct', 'link'], rarity=0, price=3,
         category=CONDUCT, ports=[0], effect=ADD, value=2, adj_family_add=3,
         desc='+{value}；每个相邻的齿轮牌再 +{adj_family_add}'),
    dict(id='gear_link', name='联动齿轮', family=['gear'], kw=['conduct', 'link'], rarity=1, price=6,
         category=CONDUCT, ports=[0], effect=MUL, value=1, adj_family_mul=1.5,
         desc='×(1 + {adj_family_mul}×相邻齿轮牌数)'),
    dict(id='gear_hub', name='枢纽', family=['gear'], kw=['link'], rarity=1, price=5,
         category=GRAFTC, ports=[], effect=GRAFT, value=1.5, graft_sum=True, graft_family='gear',
         graft_count_mul=True,
         desc='放在挨着 2 张以上齿轮牌的空格，把它们接起来：流出 = 它们的流出之和 ×{value} × 张数'),
    dict(id='gear_perpetual', name='永动机', family=['gear'], kw=['link'], rarity=2, price=7,
         category=AURA, ports=[], effect=NONE, value=0, link_all=True, link_all_cap=1,
         desc='末端（不流出）；永动：齿轮牌把牌桌上其他齿轮牌都算作相邻（最多 {link_all_cap} 张），不必挨着'),
    dict(id='gear_rivet', name='铆钉', family=['gear'], kw=['conduct'], rarity=0, price=2,
         category=CONDUCT, ports=[0], effect=ADD, value=1, innate_tough=True,
         desc='+1；天生坚韧（不枯萎，天灾伤不到）'),
    dict(id='gear_diff', name='差速器', family=['gear'], kw=['link'], rarity=0, price=4,
         category=BRANCH, ports=[-1, 1], effect=NONE, value=0, adj_family_add=1,
         desc='向左右分枝；每个相邻的齿轮牌 +{adj_family_add}'),
    dict(id='gear_shaft', name='传动轴', family=['gear'], kw=['conduct'], rarity=1, price=5,
         category=CONDUCT, ports=[0], effect=ADD, value=0, copy_max_neighbor=True,
         desc='流入取“父牌”和“相邻已结算的牌”中最高的流出'),
    dict(id='gear_escape', name='擒纵', family=['gear'], kw=['tip'], rarity=1, price=4,
         category=AURA, ports=[], effect=NONE, value=0, aura_tip_mul=1.0,
         desc='末端，不加值；相邻其他末梢的收获 ×{tip_mul}'),
    dict(id='gear_core', name='机芯', family=['gear'], kw=['tip', 'link'], rarity=1, price=6,
         category=END, ports=[], effect=MUL, value=1, family_count_mul=1.6,
         desc='末端；×(1 + {family_count_mul}×牌桌上的齿轮牌数)'),
    dict(id='gear_spring', name='发条', family=['gear'], kw=['tip', 'timing'], rarity=1, price=4,
         category=END, ports=[], effect=MUL, value=1, mature_step=1.0, mature_cap=6.0,
         desc='末端 ×{value}；每次脉动后倍率 +{mature_step}，最多 ×{mature_max}'),

    # ---------------- 熔炉：燃料（任何牌离开牌桌 = 火候 +1） ----------------
    dict(id='forge_coal', name='炭', family=['forge'], kw=['conduct', 'fuel'], rarity=0, price=2,
         category=CONDUCT, ports=[0], effect=ADD, value=8, heat_on_burn=6,
         desc='+{value}；燃烧（离开牌桌）时火候额外 +{heat_on_burn}'),
    dict(id='forge_furnace', name='熔炉', family=['forge'], kw=['conduct', 'fuel'], rarity=1, price=5,
         category=CONDUCT, ports=[0], effect=MUL, value=1, heat_mul=1.8, innate_tough=True,
         desc='×(1 + {heat_mul}×火候)；天生耐火（不枯萎，天灾伤不到）。火候整局累积'),
    dict(id='forge_ember', name='余烬', family=['forge'], kw=['tip', 'fuel'], rarity=1, price=4,
         category=END, ports=[], effect=ADD, value=15, burn_total_mult=1.0,
         desc='+{value}，末端；燃烧时，下次脉动总分 ×2（可叠加）'),
    dict(id='forge_altar', name='祭坛', family=['forge'], kw=['tip', 'fuel'], rarity=1, price=4,
         category=AURA, ports=[], effect=NONE, value=0, burn_adjacent=True,
         desc='末端；每次脉动后烧掉相邻收获最低的末梢（回到弃牌堆，坚韧的除外）'),
    dict(id='forge_kindle', name='火种', family=['forge'], kw=['fuel'], rarity=0, price=3,
         category=BRANCH, ports=[-1, 1], effect=ADD, value=4, heat_on_burn=4,
         desc='+{value}，向左右分枝；燃烧时火候额外 +{heat_on_burn}'),
    dict(id='forge_anvil', name='铁砧', family=['forge'], kw=['conduct', 'timing'], rarity=0, price=3,
         category=CONDUCT, ports=[0], effect=MUL, value=2.5, mature_step=-0.25, mature_cap=1.5,
         desc='×{value}；每次脉动后倍率 −0.25，最低 ×1（冷了就烧掉它）'),
    dict(id='forge_ash', name='灰烬', family=['forge'], kw=['tip', 'fuel'], rarity=1, price=4,
         category=END, ports=[], effect=ADD, value=0, burned_add=8,
         desc='末端；+{burned_add}×本局累计燃烧的牌数'),
    dict(id='forge_phoenix', name='凤凰羽', family=['forge'], kw=['tip', 'fuel'], rarity=2, price=6,
         category=END, ports=[], effect=MUL, value=2, heat_on_burn=2, burn_fresh=True,
         desc='末端 ×{value}；浴火：只要它在牌桌上，剪下或被烧掉回到手牌的牌当回合就能再打出；它自己燃烧时火候额外 +{heat_on_burn}'),
    dict(id='forge_bellows', name='风箱', family=['forge'], kw=['tip', 'fuel'], rarity=0, price=3,
         category=AURA, ports=[], effect=NONE, value=0, pulse_heat=5,
         desc='末端，不加值；每次脉动火候 +{pulse_heat}'),

    # ---------------- 星辰：时机 ----------------
    dict(id='star_sand', name='星砂', family=['star'], kw=['conduct', 'timing'], rarity=0, price=3,
         category=CONDUCT, ports=[0], effect=ADD, value=0, turn_add=1.5,
         desc='+{turn_add}×当前回合数'),
    dict(id='star_moon', name='满月', family=['star'], kw=['tip', 'timing'], rarity=1, price=5,
         category=END, ports=[], effect=MUL, value=1, turn_mul=True,
         desc='末端；×当前回合数（第 5 回合 ×5）'),
    dict(id='star_tide', name='潮汐', family=['star'], kw=['conduct', 'timing'], rarity=0, price=4,
         category=CONDUCT, ports=[0], effect=MUL, value=1, odd_turn_mul=1.6,
         desc='奇数回合 ×{odd_turn_mul}，偶数回合不变'),
    dict(id='star_meteor', name='流星', family=['star'], kw=['tip', 'timing'], rarity=1, price=4,
         category=END, ports=[], effect=ADD, value=2, last_turn_mult=2.5,
         desc='+{value}，末端；每季最后一回合 ×{last_turn_mult}'),
    dict(id='star_chart', name='星图', family=['star'], kw=['timing'], rarity=1, price=7,
         category=AURA, ports=[], effect=NONE, value=0, star_total_mult=0.035,
         desc='末端；整树总分 ×(1 + {star_total_mult}×牌桌上的星辰牌数)，多张星图叠乘'),
    dict(id='star_retro', name='逆行', family=['star'], kw=['timing'], rarity=2, price=7,
         category=AURA, ports=[], effect=NONE, value=0, retro=True,
         desc='末端（不流出）；逆行：星辰牌的回合倒着数——第 1 回合按本季最后一回合算，最后一回合按第 1 回合算（流星、满月这类看回合的牌改在季初爆发）'),
    dict(id='star_dial', name='日晷', family=['star'], kw=['conduct', 'timing'], rarity=0, price=4,
         category=CONDUCT, ports=[0], effect=MUL, value=1, season_mul=True,
         desc='×季节序号（春 1、夏 2、秋 3、冬与天灾 4）'),
    dict(id='star_comet', name='彗尾', family=['star'], kw=['tip'], rarity=1, price=4,
         category=END, ports=[], effect=ADD, value=3, depth_bonus=3,
         desc='+3，末端；计算长茎时深度 +3'),
    dict(id='star_astrolabe', name='星盘', family=['star'], kw=['timing'], rarity=0, price=3,
         category=BRANCH, ports=[-1, 0, 1], effect=SUB, value=1,
         desc='−1，向前与左右三个方向分枝；星辰牌排成直线 3 张以上成「连星」，流出 ×2'),

    # ---------------- 商会：养分 ----------------
    dict(id='coin_copper', name='铜币', family=['coin'], kw=['tip', 'sap'], rarity=0, price=3,
         category=END, ports=[], effect=ADD, value=3, pulse_sap=2,
         desc='+{value}，末端；每次脉动得 {pulse_sap} 养分'),
    dict(id='coin_bank', name='银行', family=['coin'], kw=['conduct', 'sap'], rarity=1, price=5,
         category=CONDUCT, ports=[0], effect=ADD, value=0, sap_add=2,
         desc='+{sap_add}×当前养分'),
    dict(id='coin_vault', name='金库', family=['coin'], kw=['tip', 'sap'], rarity=1, price=6,
         category=END, ports=[], effect=MUL, value=1, sap_mul=0.2,
         desc='末端；×(1 + {sap_mul}×养分)'),
    dict(id='coin_contract', name='契约', family=['coin'], kw=['conduct', 'sap'], rarity=1, price=5,
         category=CONDUCT, ports=[0], effect=MUL, value=4, pulse_cost=2,
         desc='×{value}；每次脉动花 {pulse_cost} 养分，养分不够时流出 0'),
    dict(id='coin_bond', name='债券', family=['coin'], kw=['sap'], rarity=1, price=4,
         category=AURA, ports=[], effect=NONE, value=0, interest=0.1,
         desc='末端；每回合末养分 +10%（每张最多 +5）'),
    dict(id='coin_caravan', name='驼队', family=['coin'], kw=['sap'], rarity=0, price=3,
         category=BRANCH, ports=[-1, 0, 1], effect=NONE, value=0, play_cost=3,
         desc='向三个方向分枝且不减值；放下时花 3 养分'),
    dict(id='coin_pawn', name='当铺', family=['coin'], kw=['tip', 'sap'], rarity=1, price=4,
         category=END, ports=[], effect=MUL, value=2, prune_out_sap=0.5,
         desc='×2，末端；被剪掉时额外得到它流出一半的养分（最多 30）'),
    dict(id='coin_ledger', name='账本', family=['coin'], kw=['conduct', 'sap'], rarity=1, price=4,
         category=CONDUCT, ports=[0], effect=ADD, value=0, spent_add=0.5,
         desc='+{spent_add}×本局在集市累计花费的养分'),
    dict(id='coin_horn', name='丰饶角', family=['coin'], kw=['tip'], rarity=1, price=7,
         category=END, ports=[], effect=MUL, value=1, relic_mul=True,
         desc='末端；×(器物数 + 1)'),
    dict(id='coin_partner', name='合伙契约', family=['coin'], kw=['tip', 'sap'], rarity=2, price=6,
         category=END, ports=[], effect=MUL, value=2, partner_per=4, partner_cap=2,
         desc='×{value}，末端；合伙：牌桌上每 {partner_per} 张非商会牌，也算 1 张商会牌计入共鸣（最多多算 {partner_cap} 张）'),

    # ---------------- 镜像：对称位置 ----------------
    dict(id='mirror_silver', name='银镜', family=['mirror'], kw=['conduct', 'mirror'], rarity=1, price=6,
         category=CONDUCT, ports=[0], effect=ADD, value=0, mirror_copy=9,
         desc='流出至少是点对称位置那张牌流出的 {mirror_copy} 倍（对面先放的才算）'),
    dict(id='mirror_echo', name='倒影', family=['mirror'], kw=['tip', 'mirror'], rarity=1, price=4,
         category=END, ports=[], effect=ADD, value=10, mirror_tip=True,
         desc='+{value}，末端；收获至少等于对称位置末梢的收获'),
    dict(id='mirror_frame', name='镜框', family=['mirror'], kw=['conduct', 'mirror'], rarity=0, price=3,
         category=CONDUCT, ports=[0], effect=ADD, value=6, mirror_same_mult=5,
         desc='+{value}；对称位置也是镜框时 ×{mirror_same_mult}'),
    dict(id='mirror_phantom', name='幻影', family=['mirror'], kw=['mirror'], rarity=1, price=4,
         category=END, ports=[], effect=ADD, value=8, wild=True,
         desc='+{value}，末端；共鸣计数时还算作离下一阈值最近的另一个流派'),
    dict(id='mirror_kaleido', name='万花筒', family=['mirror'], kw=['tip', 'mirror'], rarity=1, price=5,
         category=END, ports=[], effect=ADD, value=0, pair_add=50,
         desc='末端；牌桌上每有一对对称的同类牌 +{pair_add}'),
    dict(id='mirror_myriad', name='万象镜', family=['mirror'], kw=['mirror'], rarity=2, price=7,
         category=AURA, ports=[], effect=NONE, value=0, phantom_mirror=0.15,
         desc='末端（不流出）；万象：没有对称牌的每个末梢，都在对面映出一个幻影，额外计入它收获的 {phantom_mirror} 倍；每三个幻影算一对对称（镜阵、万花筒都认）'),
    dict(id='mirror_prism', name='棱镜', family=['mirror'], kw=['mirror'], rarity=0, price=3,
         category=BRANCH, ports=[-2, 2], effect=ADD, value=2,
         desc='+{value}，向左右后方两个方向分枝，方便摆出对称的形状'),
    dict(id='mirror_twin', name='双子', family=['mirror'], kw=['mirror'], rarity=1, price=4,
         category=BRANCH, ports=[-1, 1], effect=ADD, value=3, mirror_same_mult=4,
         desc='+{value}，向左右分枝；对称位置也是双子时 ×{mirror_same_mult}'),
    dict(id='mirror_glass', name='镜面', family=['mirror'], kw=['tip', 'mirror'], rarity=0, price=2,
         category=END, ports=[], effect=ADD, value=14,
         desc='+{value}，末端；便宜的对称材料'),

    # ---------------- 封印：封存 ----------------
    dict(id='seal_box', name='封印匣', family=['seal'], kw=['store'], rarity=1, price=6,
         category=AURA, ports=[], effect=NONE, value=0, seal_adjacent=True, seal_rate=5.0,
         desc='末端；相邻末梢的收获存进匣里（当回合不计分）。季末或提前收获时释放：存量 ×(1 + {seal_rate}×封存次数)'),
    dict(id='seal_wax', name='蜡封', family=['seal'], kw=['tip', 'store'], rarity=0, price=3,
         category=END, ports=[], effect=ADD, value=12, seal_self=True, seal_rate=4.0,
         desc='+{value}，末端；自己的收获封存，季末释放 ×(1 + {seal_rate}×封存次数)'),
    dict(id='seal_rune', name='符文石', family=['seal'], kw=['conduct', 'store'], rarity=0, price=3,
         category=CONDUCT, ports=[0], effect=ADD, value=7, release_adj_bonus=0.8,
         desc='+{value}；相邻封印牌释放时，每次封存的倍率再 +{release_adj_bonus}'),
    dict(id='seal_ward', name='护符', family=['seal'], kw=['store'], rarity=1, price=4,
         category=AURA, ports=[], effect=ADD, value=4, aura_tough=True,
         desc='+{value}，末端；相邻的牌视为坚韧（不枯萎，天灾伤不到）'),
    dict(id='seal_thunder', name='雷印', family=['seal'], kw=['tip', 'timing'], rarity=1, price=4,
         category=END, ports=[], effect=MUL, value=5, calamity_mult=5,
         desc='×{value}，末端；天灾季再 ×{calamity_mult}'),
    dict(id='seal_break', name='解印', family=['seal'], kw=['conduct', 'store'], rarity=2, price=5,
         category=CONDUCT, ports=[0], effect=ADD, value=1, release_on_prune=2,
         desc='+1；在牌桌上时季末释放 ×1.5；被剪掉时立即释放牌桌上全部封存，再 ×{release_on_prune}'),
    dict(id='seal_hoard', name='秘藏', family=['seal'], kw=['tip', 'store'], rarity=1, price=6,
         category=END, ports=[], effect=MUL, value=10, seal_self=True, seal_rate=1.5,
         desc='×{value}，末端；自己的收获封存，季末释放 ×(1 + {seal_rate}×封存次数)'),
    dict(id='seal_chain', name='锁链', family=['seal'], kw=['store'], rarity=0, price=3,
         category=BRANCH, ports=[-1, 1], effect=NONE, value=0, seal_feed=12,
         desc='向左右分枝；每次脉动给相邻封印牌的存量 +{seal_feed}'),

    # ---------------- 双流派桥牌（同时算进两个流派的共鸣） ----------------
    dict(id='bridge_bell', name='青铜钟', family=['gear', 'star'], kw=['link', 'timing'], rarity=1, price=5,
         category=CONDUCT, ports=[0], effect=ADD, value=1, adj_family_add=1, last_turn_mult=3,
         desc='+1；每个相邻的齿轮或星辰牌 +1；每季最后一回合 ×3'),
    dict(id='bridge_mint', name='铸币炉', family=['forge', 'coin'], kw=['fuel', 'sap'], rarity=1, price=5,
         category=AURA, ports=[], effect=NONE, value=0, sap_on_burn=1,
         desc='末端；牌桌上每燃烧一张牌，得 1 养分'),
    dict(id='bridge_starfire', name='星火', family=['forge', 'star'], kw=['fuel', 'timing'], rarity=1, price=4,
         category=CONDUCT, ports=[0], effect=ADD, value=2, heat_on_burn_turn=True,
         desc='+2；燃烧时火候额外 + 当前回合数'),
    dict(id='bridge_goldgear', name='金齿轮', family=['gear', 'coin'], kw=['link', 'sap'], rarity=1, price=5,
         category=CONDUCT, ports=[0], effect=ADD, value=2, adj_family_add=2, pulse_sap=1,
         desc='+2；每个相邻的齿轮或商会牌 +2；每次脉动得 1 养分'),
    dict(id='bridge_lockvine', name='锁藤', family=['wood', 'gear'], kw=['link'], rarity=2, price=6,
         category=GRAFTC, ports=[], effect=GRAFT, value=0, graft_self_mult=0.25,
         desc='同藤：放在挨着 2 个以上末梢的空格，养分相乘再 ×{graft_self_mult}；同时算作齿轮牌'),
    dict(id='bridge_spiritfruit', name='灵果', family=['wood', 'star'], kw=['tip', 'timing'], rarity=2, price=6,
         category=END, ports=[], effect=MUL, value=2, mature_step=0.5, mature_cap=2.0, last_turn_mult=2,
         desc='×{value}，末端；每次脉动倍率 +{mature_step}（最多 ×{mature_max}）；每季最后一回合再 ×{last_turn_mult}'),
    dict(id='bridge_mirrorforge', name='镜炉', family=['mirror', 'forge'], kw=['fuel', 'mirror'], rarity=2, price=6,
         category=CONDUCT, ports=[0], effect=MUL, value=1, heat_mul=0.07, mirror_same_mult=1.5,
         desc='×(1 + {heat_mul}×火候)；对称位置也是镜炉时再 ×{mirror_same_mult}'),
    dict(id='bridge_sealcoin', name='封金匣', family=['seal', 'coin'], kw=['store', 'sap'], rarity=2, price=6,
         category=END, ports=[], effect=ADD, value=2, seal_self=True, pulse_sap=1, compound=True,
         desc='+{value}，末端；自己的收获封存，季末释放；每次脉动得 {pulse_sap} 养分；'
              '复利：只要它在牌桌上，所有封存释放 ×(1 + {compound_per_sap}×养分)，养分最多算 {compound_sap_cap}（最多 ×{compound_max}）'),
]

COLOR = {'wood': 'gold', 'gear': 'steel', 'forge': 'ember', 'star': 'astral', 'coin': 'coin', 'mirror': 'mirror', 'seal': 'seal'}

SIMPLE = ['adj_family_add', 'adj_family_mul', 'family_count_mul', 'heat_mul', 'burned_add', 'aura_tip_mul',
          'pulse_sap', 'pulse_heat', 'heat_on_burn', 'burn_total_mult', 'mature_step', 'mature_cap',
          'min_depth', 'aura', 'aura_conduct', 'prune_value', 'graft_min', 'ripen_age', 'ripe_value',
          'turn_add', 'odd_turn_mul', 'last_turn_mult', 'star_total_mult', 'depth_bonus',
          'sap_add', 'sap_mul', 'pulse_cost', 'interest', 'play_cost', 'prune_out_sap', 'spent_add',
          'mirror_copy', 'mirror_same_mult', 'pair_add', 'seal_rate', 'release_adj_bonus', 'calamity_mult',
          'release_on_prune', 'seal_feed', 'sap_on_burn', 'partner_per', 'phantom_mirror', 'link_all_cap', 'partner_cap', 'graft_self_mult']
BOOLS = ['copy_max_neighbor', 'graft_count_mul', 'burn_adjacent', 'innate_tough', 'graft_sum', 'exhaust_on_prune',
         'turn_mul', 'season_mul', 'relic_mul', 'mirror_tip', 'wild', 'seal_adjacent', 'seal_self', 'aura_tough',
         'heat_on_burn_turn', 'burn_fresh', 'retro', 'link_all', 'compound']


def fmt(v):
    if isinstance(v, bool):
        return 'true' if v else 'false'
    if isinstance(v, float):
        return repr(v)
    return str(v)


def sn_array(xs):
    return 'Array[StringName]([%s])' % ', '.join('&"%s"' % x for x in xs)


def num(v):
    if isinstance(v, bool):
        return str(v)
    v = float(v)
    return str(int(v)) if v == int(v) else ('%.2f' % v).rstrip('0').rstrip('.')


def fill_desc(c):
    """描述里的 {字段} 替换成当前数值，调数值时描述自动跟着变。"""
    vals = {k: num(v) for k, v in c.items() if isinstance(v, (int, float))}
    vals.setdefault('seal_rate', num(0.5))
    vals['tip_mul'] = num(1 + float(c.get('aura_tip_mul', 0)))
    vals['mature_max'] = num(float(c.get('value', 0)) + float(c.get('mature_cap', 0)))
    vals['compound_per_sap'] = num(COMPOUND_PER_SAP)
    vals['compound_sap_cap'] = num(COMPOUND_SAP_CAP)
    vals['compound_max'] = num(1 + COMPOUND_PER_SAP * COMPOUND_SAP_CAP)
    return c['desc'].format(**vals)


def render(c):
    """一张牌的 .tres 文本（不落盘）。"""
    lines = [
        '[gd_resource type="Resource" script_class="CardDef" format=3]', '',
        '[ext_resource type="Script" path="res://core/card_def.gd" id="1"]', '',
        '[resource]', 'script = ExtResource("1")',
        'id = &"%s"' % c['id'],
        'display_name = "%s"' % c['name'],
        'category = %d' % c['category'],
        'ports = PackedInt32Array(%s)' % ', '.join(str(p) for p in c['ports']),
        'effect = %d' % c['effect'],
        'value = %s' % float(c['value']),
        'color_key = &"%s"' % COLOR[c['family'][0]],
        'price = %d' % c['price'],
        'rarity = %d' % c['rarity'],
        'family = %s' % sn_array(c['family']),
        'keywords = %s' % sn_array(c['kw']),
        'desc = "%s"' % fill_desc(c),
    ]
    for k in SIMPLE:
        if k in c:
            lines.append('%s = %s' % (k, fmt(c[k])))
    for k in BOOLS:
        if c.get(k):
            lines.append('%s = true' % k)
    if c.get('graft_family'):
        lines.append('graft_family = &"%s"' % c['graft_family'])
    return '\n'.join(lines) + '\n'


def card_path(c):
    return os.path.join(OUT, c['id'] + '.tres')


def write(c):
    with open(card_path(c), 'w', encoding='utf-8', newline='\n') as f:
        f.write(render(c))


def check():
    """内存里生成，和磁盘上的 .tres 比较（忽略 CRLF/LF 差异）。一致返回 0，否则列出差异返回 1。"""
    import difflib
    sys.stdout.reconfigure(errors='replace')  # Windows GBK 控制台遇到 − 等字符时不崩
    bad = 0
    for c in CARDS:
        path = card_path(c)
        want = render(c)
        if not os.path.exists(path):
            print('[缺失] %s' % os.path.relpath(path))
            bad += 1
            continue
        with open(path, encoding='utf-8', newline='') as f:
            have = f.read().replace('\r\n', '\n')
        if have != want:
            bad += 1
            name = os.path.basename(path)
            sys.stdout.writelines(difflib.unified_diff(
                have.splitlines(True), want.splitlines(True),
                fromfile='disk/' + name, tofile='make_cards/' + name))
    if bad:
        print('make_cards --check: %d/%d 张牌与脚本不一致（上面 - 是磁盘，+ 是脚本）' % (bad, len(CARDS)))
        return 1
    print('make_cards --check: %d 张牌全部一致' % len(CARDS))
    return 0


if __name__ == '__main__':
    if '--check' in sys.argv[1:]:
        sys.exit(check())
    # --only id1,id2：只重写这几张（有些 .tres 曾被手改而没同步回本表，全量重跑会把它们回滚，见 docs/cycles/backlog.md）
    only = None
    if '--only' in sys.argv:
        only = set(sys.argv[sys.argv.index('--only') + 1].split(','))
        unknown = only - {c['id'] for c in CARDS}
        if unknown:
            sys.exit('unknown card id: %s' % ', '.join(sorted(unknown)))
    n = 0
    for c in CARDS:
        if only is None or c['id'] in only:
            write(c)
            n += 1
    print('wrote', n, 'cards')
