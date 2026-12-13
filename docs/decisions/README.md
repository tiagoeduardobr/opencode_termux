# Índice de ADRs

Architecture Decision Records (ADRs) do repositório: decisões arquiteturais do
workflow multi-agente e do device, uma por arquivo neste diretório. Formato:
número, arquivo e decisão em poucas palavras. Decisões não são reescritas no
ADR antigo — uma decisão nova gera um ADR novo que referencia (e, quando for o
caso, supersede) o anterior.

- [ADR-001](ADR-001-loop-de-trabalho-vs-task-build.md) — Padronizar loop de trabalho em relação ao workflow do task-build
- [ADR-002](ADR-002-rbac-syntax.md) — Usar formato "agente": "deny" para RBAC de subagentes
- [ADR-003](ADR-003-task-build-nao-edita-arquivos.md) — task-build delega toda edição de código para dev
- [ADR-004](ADR-004-task-planner-apenas-planejador.md) — task-planner é exclusivamente planejador
- [ADR-005](ADR-005-revisao-plano-plan-reviewer.md) — Revisão de Plano via plan-reviewer
- [ADR-006](ADR-006-gate-dinamico-pos-revisao.md) — Gate Dinâmico Pós-Revisão
- [ADR-007](ADR-007-timeouts-padronizados.md) — Timeouts Padronizados
- [ADR-008](ADR-008-adicao-skills-upstream.md) — Adição de 10 skills upstream do synapse-ai-hub/opencode-skills
- [ADR-009](ADR-009-stop-script-limpeza-orfaos-zumbis.md) — Limpeza de órfãos/zumbis no stop script
- [ADR-010](ADR-010-migracao-opencode-v2-ga.md) — Migração para o OpenCode V2 GA em service mode (OpenTunnel)
