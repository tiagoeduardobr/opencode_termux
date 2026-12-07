# Brainstorming (em andamento): Agentes v2 + Mapa de Contexto como padrão

> **Status:** PAUSADO em 04/12/2026 — retomar com "novo brainstorming do mapa de contexto".
> Sessão original: migração OpenCode V2 concluída e publicada (main @ 485f8ff).
>
> **Atualização 07/12/2026:** brainstorming concluído — design aprovado em `2026-12-07-agentes-v2-design.md` (skill + emendas; FU-01 incluído). Implementação pendente de build.

## Pedido do usuário (registro textual)

- "Essa estrutura de mapa de contexto tem que ser um padrão para todos os sistemas que o
  orquestrador e sub agentes trabalharem" — incluir projetos como `parecer_descritivo`
  em `/root/Projetos/`; verificar o projeto para entender o contexto.
- "Vamos planejar a abordagem e mudança dos agentes com um novo brainstorming do mapa de contexto."

## Decisões já tomadas nesta sessão

1. Objetivo: design completo "v2 dos agentes" (permissões, prompts, orçamento, timeouts,
   plan-review, crash recovery) baseado em evidência da migração.
2. Formato: revisão consolidada dos 5 prompts (`.config/opencode/agents/*.md`) + `opencode.json`.
3. Sem política de modelo por agente (decisão do usuário: "não estipular modelo").
4. Insight do usuário: **reuso de sessão de subagentes** (retomar `sessionID` quando possível) —
   ataca custo, tempo e contexto (funcionou na migração com planner e code-review).

## Dores coletadas (matéria-prima)

1. Deny-list git do dev tem buracos (`git checkout <path>` plain descarta mudanças; faltam
   `switch`, `tag`, `worktree`, `remote`, `config`, `apply`, `am`, `format-patch`, `archive`) — FU-01 ampliado.
2. Orçamento global de 20 tentativas não escala com planos de 20 tasks (zero margem; estendido 2× → 26).
3. Cap de 600s do dev mede wall-clock (latência de orquestração inflava; virou ruído).
4. Plan-reviewer deixou passar gates contraditórios/intragáveis (T03B, T06B) e docs órfãs (T07) —
   dry-run de gates no plan-review teria pegado.
5. Restarts abortavam delegações longas; checkpoint/dead-letter nunca acionados.
6. "Sempre pergunte" + restarts = fricção de gates humanos.
7. Estimativas do planner ~1.4× abaixo do real (T13).
8. Leitura de contexto dominou o tempo do dev (T03B: launcher de 1646 linhas).
9. Estimativa de custo/limite de uso (limite gratuito atingido no meio do build).
10. Tempo total do build (dias na prática, com interrupções).
11. Preservar: failure modes do dev (pegaram bug de posse de daemon), re-review escopado,
    budget de granulação 6 dimensões, marcação de checkboxes pelo dev.

## Pesquisa realizada (04/12/2026) — fontes

- **AGENTS.md aninhado é padrão nativo** (spec stewardada pela Linux Foundation; OpenAI repo tem 88
  arquivos aninhados; resolução walk-up, "closest wins"; 3 camadas: raiz invariantes → AGENTS.md por
  diretório → role files por agente).
  Fontes: zread.ai/openai/agents.md/8-monorepo-and-nested-files · agentfriendlycode.com/guide/agents-md-monorepo ·
  betterclaw.io/blog/agents-md-multi-agent-best-practices · ssdnodes.com/learn/lang/pcm/nested-agents-md-for-monorepos
- **OpenCode V2 suporta nativamente AGENTS.md aninhados**: "Reading a file or listing a directory loads
  any AGENTS.md files between that target and the workspace" (nearest-first, dedup). Agentes em
  subdirs de `.opencode/agents/` viram ID com path.
  Fontes: opencode.ai/docs/instructions · opencode.ai/docs/agents
- **Meta "compass, not encyclopedia"**: arquivos de contexto 25–35 linhas (~1.000 tokens), 4 seções:
  Quick Commands · Key Files (3–5) · Non-Obvious patterns · See Also; framework das "cinco perguntas"
  (o que faz, como modifica, o que quebra, o que depende, o que não está documentado).
  Fonte: engineering.fb.com/2026/04/06/developer-tools/how-meta-used-ai-to-map-tribal-knowledge-in-large-scale-data-pipelines
- **Repository Map Pattern (AST+PageRank, aider)**: overkill em repos <~20 arquivos — mapa manual é o certo aqui.
  Fontes: agentpatterns.ai/context-engineering/repository-map-pattern · aipatternbook.com/codebase-map
- **100:1**: tokens de entrada dominam custo; partição: "procedimento multi-passo ou específico de uma
  parte do codebase → skill ou regra path-scoped" (Claude Code docs).

## Proposta em mesa (a validar na retomada)

**Abordagem A refinada (recomendada)**: emendas cirúrgicas nos 5 role files + opencode.json
(permissões, orçamento `N + max(3, ⌈N/3⌉)`, timeout 1200s medindo trabalho ativo, política de
reuso de sessão, crash recovery com sessionID, dry-run de gates no plan-review, dev não relê o
plano inteiro, timestamp canônico, convenção EN no git-commit) + **mapa de contexto em camadas**
(raiz AGENTS.md enxuta ~60–80 linhas + AGENTS.md aninhados de 25–35 linhas por diretório no
formato Meta + regra anti-podre: mapa divergiu do código = finding no review).
Alternativas B (reescrita enxuta) e C (híbrido) descritas e deixadas de lado por risco.

## Primeira olhada em `parecer_descritivo` (04/12/2026, a aprofundar na retomada)

- Stack: FastAPI + alembic (`parecer_backend/`), frontend (`parecer_frontend/`), Dockerfile, Poetry.
- `AGENTS.md` raiz: 128 linhas (bem menor que o do opencode_termux) — ponto de partida do mapa.
- `docs/`: espalhados históricos (AI_HANDOVER_CONTEXT, MASTER_PROMPT, PROJECT_BACKLOG_MVP/PHASE2,
  CONTEXTO_08-06-2026, AUDIT_REPORT_20260612, DESIGN_SYSTEM, PROJECT_OVERVIEW...).
- `.opencode/`: `node_modules` órfão (mesmo padrão removido no opencode_termux), plans, plugins,
  package.json/lock.
- **Legados V1**: `run_opencode_web.bat`, `run_opencode_web_termux.sh`, `run_opencode_web_termux_127.sh`,
  `requirements.txt.legacy` — candidatos a mapear/remover no padrão de mapa.
- Implicação: o padrão de mapa precisa ser genérico o bastante para projetos heterogêneos
  (stacks diferentes, docs históricas espalhadas, legados V1, `.opencode/` com resíduos).

## Próximos passos na retomada

1. Explorar `parecer_descritivo` a fundo (AGENTS.md 128 linhas, docs/, .opencode/plans, legados).
2. Novo brainstorming do padrão de mapa de contexto **multi-projeto** (como o orquestrador
   descobre/aplica o mapa em qualquer projeto em `/root/Projetos/*`).
3. Definir o formato final da mudança dos agentes (emendas vs reescrita) e planejar.
