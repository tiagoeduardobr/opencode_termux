# ADR-010: Migração para o OpenCode V2 GA em service mode (OpenTunnel)

## Status

Accepted

## Date

2026-11-08

## Context

A CLI V2 saiu de GA (2.0.32) com breaking changes que afetam todo o device —
detalhes empíricos em `docs/opencode-v2-migration-notes.md`:

- Os subcomandos de servidor e de **banco** da CLI anterior foram removidos: não
  existe `opencode db` no V2 (um subcomando desconhecido nem retorna erro — imprime
  a ajuda do pai com exit `0`, §1 das notas). A limpeza do DB é por **remoção do
  arquivo**, com o serviço parado antes.
- O `/update` do TUI não funciona dentro do proot — não atualiza o prefixo npm do
  V2, que vive no filesystem do Termux. O update passou a ser feito por script
  dedicado (`bin/opencode-update.sh`; §12.13 e §12.15 das notas).
- O **service mode** do próprio CLI (`service start/stop`, `pair --remote`) é o
  canal de túnel — os canais de túnel externos e bins avulsos foram removidos do
  repositório.

A V1 legada permanece instalada no device e **NUNCA é tocada** (a mesma
`opencode.db` é compartilhada entre as instalações — §6 das notas; as regras de
kill/limpeza que a protegem estão no ADR-009).

## Decision

Adotar o OpenCode V2 em **service mode** como canal canônico do device:

- Binário `opencode2-latest` (o canal `latest` do npm é o que fornece o subcomando
  `service`), instalado via npm no prefixo do Termux
  `/data/data/com.termux/files/usr/opt/opencode-v2-latest`;
- Túnel via `service start` + `pair --remote`: launcher `run-opentunnel.sh`
  executado dentro do proot; wrapper `bin/opencode-tunnel.sh` fire-and-forget no
  Termux (disown + PID file; stop canônico no ADR-009);
- V1 legado **NUNCA tocado** — nenhuma rotina desinstala, atualiza ou limpa
  estado da instalação anterior (convivência documentada nas notas de migração).

## Alternatives Considered

1. **Manter a CLI V1** — Rejeitado: o projeto mira o V2 GA; a V1 não tem o service mode do canal `latest`
2. **`opencode serve` standalone sem service mode** — Rejeitado: sem `pair --remote`/daemon do CLI, exigiria túnel externo (canais removidos de propósito)
3. **Atualizar o V2 pelo `/update` do TUI** — Rejeitado: não funciona dentro do proot (não alcança o prefixo npm do Termux) — por isso existe o `bin/opencode-update.sh` (§12.15)

## Consequences

### Positivos

- O túnel é uma capacidade do próprio CLI — nenhum binário ou pacote de túnel externo
- `.config/opencode/opencode-version.txt` registra a versão **INSTALADA** (registro auditável; o setup resolve a versão em 3 níveis — §12.15)
- V1 preservada como fallback no device

### Negativos

- Restrição `os=android` do npm do Termux (dentro do proot não existe npm linux): updates exigem `--force --ignore-scripts` + postinstall manual com shim `.termux-os-linux-shim.cjs` (§12.13)
- DB compartilhado entre túnel e TUI (decisão do device 07/12/2026, apontando `OPENCODE_TUNNEL_DB` ao DB padrão; contenção SQLite mitigada por WAL)
- Sem subcomando `db`: a limpeza é por remoção do arquivo do DB efetivo (`OPENCODE_DB` > `OPENCODE_TUNNEL_DB` > DB padrão), com gate fail-closed para servidor em produção

## Related

- [ADR-009](ADR-009-stop-script-limpeza-orfaos-zumbis.md) — stop canônico e regras de kill que protegem o V1 legado
- [opencode-v2-migration-notes.md](../opencode-v2-migration-notes.md) — evidência empírica completa (§1, §6, §11, §12.12, §12.13, §12.15)
- `AGENTS.md` — arquitetura de config e scripts canônicos do device

> **NOTA DE BACKFILL:** Reconstruído em 12/12/2026 a partir de
> `docs/opencode-v2-migration-notes.md` — a T16 não materializou este ADR na época.
