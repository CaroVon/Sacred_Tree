export const meta = {
  name: 'shentree-plan',
  description: '神树一轮的前半：盘点（模拟试玩/测试基线/美术盘点）→ 架构师出设计票 → 异构评审',
  whenToUse: '用户说「跑一轮」时先跑它；产出设计票，需拍板的票由总调度用中文选择题问用户，再跑 shentree-build',
  phases: [
    { title: 'Scout', detail: '体验官、测试、美术三路并行盘点' },
    { title: 'Design', detail: '架构师出设计票' },
    { title: 'Critique', detail: '评审设计票（含一次 opencode 异构意见）' },
  ],
}

// 角色：读 .claude/agents/<role>.md 作为职责说明（不依赖 agent 类型注册，新会话/旧会话都能用）
const ROLE_MODEL = { architect: undefined, engineer: undefined, reviewer: undefined, artist: 'sonnet', tester: 'sonnet', playtester: 'sonnet' }
const asRole = (role, prompt) => `你扮演神树项目的「${role}」角色：先完整读 .claude/agents/${role}.md（frontmatter 之后的正文就是你的职责、规则和输出格式），严格照做。\n\n${prompt}`
const roleOpts = (role, o) => { const r = { ...o }; if (ROLE_MODEL[role]) r.model = ROLE_MODEL[role]; return r }

// args: { cycle: 'docs/cycles/2026-12-14-1', focus: ['试玩问题', ...], runs?: 5, maxSteps?: 250 }
const A = args || {}
const CYCLE = A.cycle
if (!CYCLE) throw new Error('需要 args.cycle')
const FOCUS = (A.focus || []).join('、') || '综合优化'

const TICKETS = {
  type: 'object',
  properties: {
    tickets: {
      type: 'array',
      items: {
        type: 'object',
        properties: {
          id: { type: 'string' }, title: { type: 'string' },
          kind: { type: 'string', enum: ['bugfix', 'ux', 'balance', 'content', 'mechanic', 'art', 'polish'] },
          problem: { type: 'string' }, proposal: { type: 'string' }, acceptance: { type: 'string' },
          owner: { type: 'string', enum: ['engineer', 'artist', 'deepseek'] },
          needs_decision: { type: 'boolean' },
          options: { type: 'array', items: { type: 'string' } },
          risk: { type: 'string' }, priority: { type: 'integer' },
        },
        required: ['id', 'title', 'kind', 'problem', 'proposal', 'acceptance', 'owner', 'needs_decision', 'priority'],
      },
    },
  },
  required: ['tickets'],
}

phase('Scout')
const [play, test, art] = await parallel([
  () => agent(asRole('playtester', 
    `本轮目录：${CYCLE}。对当前分支做一次基线体验评估：模拟试玩 --runs ${A.runs || 5} --max-steps ${A.maxSteps || 250}，再加截图视觉审阅。` +
    `写 ${CYCLE}/playtest.md，返回 Top 问题列表。`), roleOpts('playtester', { phase: 'Scout', label: '体验官·基线' })),
  () => agent(asRole('tester', 
    `对当前分支（工作目录就是仓库根）做基线测试：测试、parity、balance_sim 200 局 any，加上 7 个流派各 60 局（wood gear forge star coin mirror seal），random 试玩 3 个种子。` +
    `把结果写到 ${CYCLE}/baseline.md，返回 JSON。`), roleOpts('tester', { phase: 'Scout', label: '测试·基线' })),
  () => agent(
    `你是神树的美术盘点员，只读不改。请列出：` +
    `1) game/tools/card_art/generate_family_art.py 里 REDO 列表中的图及原因；` +
    `2) game/data/cards 里有、但 game/assets/art 缺 standee_<id>.png 或牌面图的牌；` +
    `3) game/docs/美学调研.md 里还没完成的差距项；` +
    `4) 抽看 8 张现有立牌或牌面图（用 Read 打开），评价风格一致性。` +
    `写 ${CYCLE}/art_audit.md，返回要点。`,
    { phase: 'Scout', label: '美术盘点' }),
])

phase('Design')
const design = await agent(asRole('architect', 
  `本轮目录：${CYCLE}。本轮重点：${FOCUS}。\n` +
  `输入材料：${CYCLE}/playtest.md、${CYCLE}/baseline.md、${CYCLE}/art_audit.md、docs/cycles/backlog.md（如果有）、docs/playtest/ 下的历史报告。\n` +
  `体验官摘要：${String(play).slice(0, 3000)}\n测试摘要：${JSON.stringify(test).slice(0, 2000)}\n美术摘要：${String(art).slice(0, 2000)}\n\n` +
  `出 6–12 张设计票，覆盖本轮重点的每一项。` +
  `新机制类出 2–3 个候选，都标 needs_decision=true 并给出中文选项；纯 bug、文案、引导、补图、打磨类不需要拍板。` +
  `priority 取 1（最高）到 3。同时把票写成 ${CYCLE}/design.md（人类可读）。`), roleOpts('architect', { phase: 'Design', schema: TICKETS, label: '架构师' }))

phase('Critique')
const critique = await agent(
  `你是神树设计评审。以下是架构师的设计票（JSON）：\n${JSON.stringify(design)}\n\n` +
  `逐张检查：是否违反 CLAUDE.md 的硬性规则；粒度能否一个会话做完；验收标准是否可检验；owner 是否合适（DeepSeek 只能做推理不重的活）；` +
  `是否漏标了 needs_decision（凡是改规则、数值、牌型、新机制的都要标）。\n` +
  `另外，对 kind=mechanic 的票，把它们写进一个临时任务文件，调用一次异构第二意见（这轮只调这一次）：` +
  `python tools/agents/delegate.py --to opencode:opencode-go/kimi-k3 --task <任务文件> --cycle ${CYCLE} --tag critique --out ${CYCLE}/critique_kimi.md，` +
  `请对方从玩家乐趣、与现有流派的冲突、实现风险三方面点评。如果调用失败，就跳过并注明。\n` +
  `返回修订后的完整票（同一 schema）；把修改理由附在每张票的 risk 字段末尾。最后用修订后的票覆盖 ${CYCLE}/design.md。`,
  { phase: 'Critique', schema: TICKETS, label: '评审' })

const tickets = (critique || design).tickets
log(`设计票 ${tickets.length} 张，其中需拍板 ${tickets.filter(t => t.needs_decision).length} 张`)
return { cycle: CYCLE, tickets, playtest: String(play).slice(0, 4000), baseline: test }
