# ADR-009: Limpeza de órfãos/zumbis no stop script

## Status

Accepted

## Date

2026-08-14

## Context

O stop script original matava apenas o PID do proot via PID_FILE. Processos
órfãos (launcher e serviços auxiliares) sobreviviam à morte do proot. Processos
zumbis `<defunct>` não morriam com `kill` comum. Cenário real observado: órfãos
reparentados ao init + zumbi `<defunct>` do proot.

## Decision

Incorporar a limpeza de órfãos/zumbis ao stop script canônico
(`bin/opencode-tunnel-stop.sh`; implementação original registrada no histórico
do git — `git log -- bin/`):

- Carregar `.env` via `$SCRIPT_DIR` com defaults
- Parada canônica via `service stop` (dentro do proot, onde o daemon vive) + varredura de residuais
- Helpers `is_zombie()` (case `Z*` via `ps -o stat=`) e `kill_graceful()` (SIGTERM → 3×1s → SIGKILL, zombie-aware)
- Limpeza de órfãos **por padrão** (sempre, mesmo sem PID_FILE) em duas fases:
  - Fase A: SIGTERM em todos os processos alvo
  - Espera 3×1s zombie-aware (`kill -0` + `ps -o stat=` com case `Z*` — via `kill_graceful`)
  - Fase B: SIGKILL nos sobreviventes
- Alvos identificados por PID file / padrão restrito ao serviço — nunca por string genérica
- **NUNCA** `pkill -f` com padrão amplo do executável (risco de matar sessão TUI em outro terminal)
- Verificação final: zumbis → INFO (reap pelo init), vivos → WARN com `ps`
- Cleanup inalterado: PID file, handoffs, `service.json` (senha em texto claro — remoção nunca abortada por outra falha), log, `stty sane`, `termux-wake-unlock`

## Alternatives Considered

1. **Manter kill por PID apenas** — Rejeitado: não resolve o cenário real de órfãos reparentados
2. **`pkill -f` com padrão amplo do serviço** — Rejeitado: risco de matar sessão TUI em outro terminal (o caminho seguro é o `kill_graceful` por PID)
3. **Depender apenas do trap de cleanup do launcher** — Mantido como caminho principal, mas insuficiente sozinho (órfãos já observados sobrevivem ao trap quando o proot é morto com SIGKILL)
4. **Depender de `--kill-on-exit` do proot** — Rejeitado: não garante morte dos filhos (evidência real de que falha)

## Consequences

### Positivos

- Stop script limpa cenários reais observados no device (`service stop` + varredura cobrem o daemon e os residuais)
- Zumbis não bloqueiam o script (tratamento zombie-aware via `is_zombie`)
- Padrões de kill seguros (nunca `pkill -f` amplo; `kill_graceful` zombie-aware)
- Verificação final fornece visibilidade sobre processos remanescentes

### Negativos

- Sem limpeza por porta por design — matar por porta (`lsof`/`fuser`) pode atingir processo não relacionado na mesma porta; a identificação é por PID file e cmdline canônica do serviço (padrão restrito, nunca string genérica)
- O padrão restrito ao cmdline canônico do daemon do V2 não casa com um binário renomeado/outra instalação — já documentado no stop canônico (`bin/opencode-tunnel-stop.sh`): um grep por nomes genéricos (`opencode serve`/`opencode2`) reportaria 0 falsos e deixaria o serviço vivo

## Related

- [MULTI_AGENT_ORCHESTRATION.md](../MULTI_AGENT_ORCHESTRATION.md)
- Fato medido (o SIGTERM no PID do proot NÃO propaga para o launcher interno): comentário no próprio stop script (`bin/opencode-tunnel-stop.sh`); contexto da sessão original no histórico do git
- Plano de implementação: `20260814_1142_stop-script-zombies.md` (removido do working tree; histórico no git — `git log -- .opencode/plans/`)
