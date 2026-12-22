export const meta = {
  name: 'shentree-build',
  description: '神树一轮的后半：每张票 实现→测试关卡（最多返工 2 次）→ 集成到本轮分支 → 全量测试/审查/复测试玩 → 中文汇报',
  whenToUse: 'shentree-plan 产出的票经用户拍板后运行；args 传本轮目录、本轮分支、已批准的票',
  phases: [
    { title: 'Build', detail: '程序/美工各自在 worktree 里实现，测试关卡把关' },
    { title: 'Integrate', detail: '把通过的票分支合进本轮分支' },
    { title: 'Verify', detail: '全量测试 + 代码审查 + 改后复测试玩' },
    { title: 'Report', detail: '写本轮汇报和 backlog' },
  ],
}

// 角色：读 .claude/agents/<role>.md 作为职责说明（不依赖 agent 类型注册，新会话/旧会话都能用）
const ROLE_MODEL = { architect: undefined, engineer: undefined, reviewer: undefined, artist: 'sonnet', tester: 'sonnet', playtester: 'sonnet' }
const asRole = (role, prompt) => `你扮演神树项目的「${role}」角色：先完整读 .claude/agents/${role}.md（frontmatter 之后的正文就是你的职责、规则和输出格式），严格照做。\n\n${prompt}`
const roleOpts = (role, o) => { const r = { ...o }; if (ROLE_MODEL[role]) r.model = ROLE_MODEL[role]; return r }

// args: { cycle: 'docs/cycles/2026-12-14-1', branch: 'cycle/2026-12-14-1', tickets: [...], runs?: 5 }
const A = args || {}
const { cycle: CYCLE, branch: BRANCH } = A
const TICKETS = A.tickets || []
if (!CYCLE || !BRANCH || !TICKETS.length) throw new Error('需要 args.cycle / args.branch / args.tickets')

const IMPL = {
  type: 'object',
  properties: {
    branch: { type: 'string' }, summary: { type: 'string' }, files: { type: 'array', items: { type: 'string' } },
    tests: { type: 'string' }, balance: { type: 'string' }, notes: { type: 'string' },
  },
  required: ['branch', 'summary'],
}
const GATE = {
  type: 'object',
  properties: {
    pass: { type: 'boolean' }, tests: { type: 'string' },
    errors: { type: 'array', items: { type: 'string' } },
    bugs: { type: 'array', items: { type: 'string' } },
    balance: { type: 'string' }, tuning: { type: 'array', items: { type: 'string' } },
  },
  required: ['pass', 'tests'],
}
const REVIEW = {
  type: 'object',
  properties: {
    approve: { type: 'boolean' },
    issues: { type: 'array', items: { type: 'object', properties: {
      severity: { type: 'string' }, file: { type: 'string' }, line: { type: 'integer' }, desc: { type: 'string' }, fix: { type: 'string' } },
      required: ['severity', 'desc'] } },
  },
  required: ['approve', 'issues'],
}

const roleOf = t => (t.owner === 'artist' ? 'artist' : 'engineer')
const ticketText = t => `票 ${t.id}「${t.title}」（${t.kind}）\n问题：${t.problem}\n方案：${t.proposal}\n验收：${t.acceptance}` +
  (t.decision ? `\n用户拍板：${t.decision}` : '') +
  (t.owner === 'deepseek' ? '\n这张票是机械类活：优先用 tools/agents/delegate.py --to minimax 生成改动（DeepSeek 当前欠费不可用），你负责审查、应用和验证。' : '')

phase('Build')
const built = await pipeline(
  TICKETS,
  (t) => agent(asRole(roleOf(t), 
    `基线分支：${BRANCH}（先确认 worktree 基于它；如果不是，就 git checkout ${BRANCH} 的内容再开分支）。本轮目录：${CYCLE}。\n${ticketText(t)}\n` +
    `完成后在分支 ${BRANCH}--${t.id} 上提交。`), roleOpts(roleOf(t), { isolation: 'worktree', phase: 'Build', schema: IMPL, label: `实现·${t.id}` })),
  async (impl, t) => {
    if (!impl) return { t, impl: null, gate: { pass: false, tests: '实现失败' } }
    let cur = impl
    for (let round = 0; round < 3; round++) {
      const gate = await agent(asRole('tester', 
        `测试分支 ${cur.branch}（基线 ${BRANCH}）。改动摘要：${cur.summary}；文件：${(cur.files || []).join(', ')}。\n` +
        `用 git worktree add 把该分支检出到临时目录再测，测完删掉这个 worktree。按 tester 流程判定能否过关。`), roleOpts('tester', { phase: 'Build', schema: GATE, label: `测试·${t.id}#${round + 1}` }))
      if (gate && gate.pass) return { t, impl: cur, gate }
      if (round === 2) return { t, impl: cur, gate: gate || { pass: false, tests: '测试代理失败' } }
      const fixed = await agent(asRole(roleOf(t), 
        `返工：分支 ${cur.branch} 没通过测试关卡。\n${ticketText(t)}\n测试报告：${JSON.stringify(gate)}\n` +
        `检出该分支（git checkout ${cur.branch}），修复问题后在同一分支上追加提交。`), roleOpts(roleOf(t), { isolation: 'worktree', phase: 'Build', schema: IMPL, label: `返工·${t.id}#${round + 1}` }))
      if (!fixed) return { t, impl: cur, gate: gate || { pass: false, tests: '返工失败' } }
      cur = fixed
    }
  },
)

const ok = built.filter(b => b && b.gate && b.gate.pass)
const failed = built.filter(b => !(b && b.gate && b.gate.pass))
log(`通过 ${ok.length} 张，未通过 ${failed.length} 张`)

phase('Integrate')
const integ = await agent(
  `在仓库根目录（当前就在 ${BRANCH} 分支）按顺序把这些票分支合并进 ${BRANCH}（git merge --no-ff，提交信息用中文）：\n` +
  ok.map(b => `- ${b.impl.branch}：${b.t.title}`).join('\n') +
  `\n有冲突就理解两边的意图后正确解决；某个分支实在解决不了就 git merge --abort 跳过它并说明。` +
  `每合一个都跑一次 run_tests.gd，确保不退化。牌数据冲突时重跑 make_cards.py / make_relics.py。` +
  `返回已合并和跳过的分支，以及最终的测试结果。`,
  { phase: 'Integrate', label: '集成' })

phase('Verify')
const [full, review, play] = await parallel([
  () => agent(asRole('tester', `对 ${BRANCH} 分支（仓库根目录）做全量验收：测试、balance_sim 200 局 any、7 个流派各 60 局、ui_smoke、random 试玩 3 个种子。写 ${CYCLE}/test_report.md。`), roleOpts('tester', { phase: 'Verify', schema: GATE, label: '全量测试' })),
  () => agent(asRole('reviewer', `审查 git diff main...${BRANCH}（本轮全部改动）。`), roleOpts('reviewer', { phase: 'Verify', schema: REVIEW, label: '代码审查' })),
  () => agent(asRole('playtester', `本轮目录：${CYCLE}。对改动后的 ${BRANCH} 做复测：模拟试玩 --runs ${A.runs || 5}，输出到 ${CYCLE}/playtest_after，再加截图审阅。` +
    `对照 ${CYCLE}/playtest.md（改前基线），写 ${CYCLE}/playtest_after.md：哪些问题改善了、哪些还在、出现了什么新问题。`), roleOpts('playtester', { phase: 'Verify', label: '复测试玩' })),
])

phase('Report')
const report = await agent(
  `为本轮写中文汇报 ${CYCLE}/report.md，读者是游戏作者本人：简洁、具体、先说结论。\n` +
  `内容：本轮做了什么（每张票一行，附状态）；未通过或跳过的票及原因；全量测试和平衡数据（和 ${CYCLE}/baseline.md 对比）；` +
  `代码审查的问题；改前和改后试玩的对比（评分、Top 问题）；关键截图路径；成本账单（汇总 ${CYCLE}/usage.jsonl，按 provider/model 统计调用次数和 token）；下一轮建议。\n` +
  `同时更新 docs/cycles/backlog.md：去掉已完成的条目，加入遗留问题和新发现。最后在 ${BRANCH} 上提交这些文档。\n` +
  `材料：通过=${JSON.stringify(ok.map(b => ({ id: b.t.id, summary: b.impl.summary, gate: b.gate })))}\n` +
  `未通过=${JSON.stringify(failed.map(b => ({ id: b && b.t && b.t.id, gate: b && b.gate })))}\n集成=${String(integ).slice(0, 2000)}\n` +
  `全量测试=${JSON.stringify(full)}\n审查=${JSON.stringify(review)}\n复测=${String(play).slice(0, 3000)}`,
  { phase: 'Report', label: '汇报' })

return { cycle: CYCLE, branch: BRANCH, passed: ok.map(b => b.t.id), failed: failed.map(b => b && b.t && b.t.id),
  review, full, report: String(report).slice(0, 3000) }
