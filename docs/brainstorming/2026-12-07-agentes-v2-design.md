# Design: Agentes v2 + Padrão de Mapa de Contexto

> Aprovado em 07/12/2026 (brainstorming iniciado em 04/12/2026 — ver registro de retomada irmão).
> Status: DESIGN APROVADO — implementação planejada em build futuro.

## Contexto

Dores coletadas na migração OpenCode V2 (12 itens — ver registro de retomada irmão) +
insight do usuário: reuso de sessão de subagentes. Pesquisa de 04/12/2026 (fontes no
registro irmão): AGENTS.md aninhado nativo no OpenCode V2, formato Meta "compass, not
encyclopedia" (25–35 linhas), 3 camadas (raiz/nested/role files), partição
procedimento→skill/path-scoped, repos <20 arquivos → mapa manual.

## Decisões

1. Mecanismo: skill global `context-map` (não convenções soltas, não template).
2. Bootstrap: refino em DUAS FASES, não-destrutivo — Fase 1 (extração: criar nested
   AGENTS.md sem tocar a raiz) · Fase 2 (opcional, delegação separada: enxugar a raiz).
   Projetos com AGENTS.md maduro (ex.: parecer_descritivo, 128 linhas) recebem refino,
   não reescrita.
3. Sem política de modelo por agente (vetado pelo usuário).

## §1 — Skill `context-map` (`.config/opencode/skills/context-map/SKILL.md`)

Padrão em 3 camadas (qualquer projeto onde orquestrador/subagentes trabalham):

- Raiz `AGENTS.md`: invariantes globais (stack, setup, secrets, convenções
  transversais), índice de diretórios (1 linha cada), ponteiros. Alvo ≤ ~120 linhas.
- `AGENTS.md` aninhado por diretório de código: formato Meta (Quick Commands ·
  Key Files (3–5) · Non-Obvious patterns · See Also). 25–35 linhas.
- Role files (`agents/*.md`, globais): papéis/limites/handoff — camada existente.

Bootstrap não-destrutivo em 2 fases: Fase 1 = audit (stack, classificação de docs:
ativas/históricas/arquivadas, legados, resíduos `.opencode/`) + nested por EXTRAÇÃO
(raiz intocada) + achados (legados/resíduos); Fase 2 = enxugar raiz (delegação separada).
Manutenção anti-podre: mapa divergiu do código = finding do code-review, fix no mesmo commit.
Gates da skill: raiz existe e dentro do tamanho; nested para cada diretório de código;
todo comando citado existe (`test -e`); zero referências a legados V1; `lint:docs` limpo.

## §2 — Emendas aos role files (evidência da migração)

- task-build.md: (a) orçamento global = N + max(3, ⌈N/3⌉) tentativas; (b) crash
  recovery formalizado (pós-restart: git status + checkboxes + sessionID salvo);
  (c) política de reuso de sessão (tabela retomar-vs-novo por par de agentes);
  (d) invocar skill context-map em projeto sem mapa.
- task-planner.md: (a) dry-run de gates (executar Run: read-only antes de aprovar);
  (b) consultar mapa para Files/estimativas; (c) calibração ×1.4 em tasks de docs.
- dev.md: (a) consultar o mapa da área antes de ler arquivos grandes (só Key Files +
  Files: da task); (b) timestamp canônico [DD/MM/YYYY:HH:MM]; (c) relatório separa
  trabalho ativo (date +%s) de espera — cap wall 1200s; (d) detectar ambiente antes
  de afirmar paths de device (detalhes por projeto no mapa).
- code-review.md: regra anti-podre do mapa + formalizar re-review escopado.
- git-commit.md: convenção de subject em inglês explícita.
- FU-01 (deny-list do dev: fechar buracos `git checkout <path>`, switch, tag,
  worktree, remote, config, apply, am, format-patch, archive) — INCLUÍDO (entrou
  no escopo do brainstorming de agentes).

## §3 — Rollout (alto nível)

Branch `feature/agentes-v2` → tasks: (1) skill context-map → (2) emendas task-build →
(3) emendas planner → (4) emendas dev → (5) emendas code-review/git-commit →
(6) piloto Fase 1 no parecer_descritivo (nested maps + registro de legados:
run_opencode_web*.sh/bat, requirements.txt.legacy, .opencode/node_modules órfão) →
(7) FU-01 → review por task + consolidada → commit. opencode_termux ganha seu mapa
como parte natural (raiz enxuta + nested já planejados).

## §4 — Fora de escopo

Política de modelo por agente (vetado) · Fase 2 do bootstrap (separada) · limpeza de
legados do parecer (achado do piloto) · trabalho em andamento no parecer
(branch TODO-SEC-13).

## Pendências abertas na aprovação

- Descoberta do piloto no parecer pode refinar o formato Meta (nested por diretório
  de código vs por domínio).
