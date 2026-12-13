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

## Decisões correlatas registradas (T23)

Registros exigidos pela T23 do plano (`.opencode/plans/20261022_1023_migracao-opencode-2.0.md`)
que não couberam no corpo desta decisão — fontes: `docs/opencode-v2-migration-notes.md`
e o histórico do plano:

- **Target da migração**: última estável no cutover (**2.2.6**, instalada side-by-side e
  revalidada — T8/T9 do plano), não o GA pontual 2.0.32; a regra de fixar 2.0.32 (§8 das
  notas, 08/11/2026) foi superada pela política "última estável": a versão resolvida do
  canal `latest` (volátil — derivou 2.2.6→2.2.7 em 10/11/2026) é fixada explicitamente no
  install e registrada em `.config/opencode/opencode-version.txt` (§12.15).
- **`web`→`serve`** (§1 das notas): o subcomando de servidor da 1.x (`opencode web`) foi
  removido no V2 — o substituto é `opencode serve`; base para o padrão de residuais dos
  stop scripts.
- **Auth** (§4/§5/§12.4 das notas): standalone = Basic auth `opencode:<senha>` via
  `OPENCODE_PASSWORD`; service mode = `service set password` persistido no `service.json`
  (`OPENCODE_PASSWORD`/`OPENCODE_SERVER_PASSWORD` são ignorados nesse modo — medido).
  Anomalia observada em 11/11/2026: a CLI 1.x respondeu `200` **sem** credencial no device
  (asserção de rollback condicional — plano, T26; registrado como observado).
- **Isolamento do DB**: `OPENCODE_DB` sempre prefixado por invocação, NUNCA exportado no
  shell/`.env` — a CLI 1.x **também** honra a variável e falha com `Database is not empty
  and has no session table` (plano, T23/T24). **Supersessão parcial (07/12/2026)**: túnel e
  TUI compartilham o DB padrão — o launcher lê `OPENCODE_TUNNEL_DB` do `.env` e define
  `OPENCODE_DB` apenas para o processo do daemon, nunca global (§12.11/§12.12;
  `AGENTS.md`, "Arquitetura de Config").
- **`debug agent`→`debug agents`** (§2 das notas): renome de subcomando no V2 — o singular
  cai no fallback de ajuda com exit `0`, sem erro explícito.
- **Subcomando `db` removido** (§1 das notas): a limpeza do DB é por REMOÇÃO DE ARQUIVO,
  com o serviço parado antes — `bin/limpar-opencode.sh` (precedência do DB efetivo: §12.12).
- **Serviço compartilhado** (§7/§12.3/§12.12 das notas): daemons no farm `/.l2s/` (comm
  `.l2s.opencode*`, cmdline `serve --service`) — base dos padrões zombie-aware dos scripts
  stop/limpar (ADR-009).
- **OpenTunnel como canal principal**: service mode do próprio CLI (§7 das notas; o fluxo do
  `pair` em §12.9/§12.10) — os canais de túnel externos foram descartados por integração
  nativa ao V2 (nenhum bin/pacote de túnel externo).
- **Plugin órfão (T20)**: dependência `@opencode/plugin` (escrita `@opencode-ai/plugin` no
  plano) sem fonte no repo — nenhuma chave `plugin` nas configs (verificado 13/12/2026).
  Decisão de facto: MANTIDA e alinhada ao V2 — `.config/opencode/package.json` declara
  `@opencode/plugin` + `@opencode/sdk` `^2.4.3`, e lock + `node_modules` resolvem exatamente
  **2.4.3** (§12.5 das notas); `.opencode/package.json` não existe no repo e o
  `package.json` da raiz não declara o plugin (apenas `markdownlint-cli2`).
- **Regressão de skills da 2.2.6**: causa raiz — o scanner não desce em diretório que já
  contém `SKILL.md` na raiz (83 skills vs 91 do 2.0.32; perde as 9 refs de
  `react-native-best-practices/references`); sem knob de config (verificado — T12 do plano);
  mitigação via array `skills` com path relativo + `~` (aplicada no repo — T13; 92 skills;
  fallback com paths absolutos), com follow-up de reportar upstream.
- **Follow-up de conversão nativa V2** (shape legado dual-compatible mantido — T5/T6 do
  plano): `mcp`→`mcp.servers`, `model`→`{providerID, model}`, `skills.paths`→`skills`,
  `permission.skill`→`permissions: [{action, resource, effect}]`; a regra `external_directory`
  NÃO existe no `opencode.json` deste repo (premissa original do plano era errada —
  verificado 08/11/2026, T6) e a conversão nativa dela segue como follow-up.
- **Limitação de checksum (T24/T26 do plano)**: o backup da T1 (08/11/2026) cobre `.db`
  **e** `.db-wal`, mas só o `.db` tem checksum — limitação conhecida, mitigada no cutover:
  o snapshot fresco da T24 grava `.db.sha256` **e** `.db-wal.sha256` (par verificado pelos
  dois hashes).

Estes registros completam o acceptance da T23 do plano; o T20 (plugin) segue 'pending' NO
plano histórico — a decisão de facto está registrada aqui e o plano não é editado.

## Related

- [ADR-009](ADR-009-stop-script-limpeza-orfaos-zumbis.md) — stop canônico e regras de kill que protegem o V1 legado
- [opencode-v2-migration-notes.md](../opencode-v2-migration-notes.md) — evidência empírica completa (§1, §6, §11, §12.12, §12.13, §12.15)
- `AGENTS.md` — arquitetura de config e scripts canônicos do device

> **NOTA DE BACKFILL:** Reconstruído em 12/12/2026 a partir de
> `docs/opencode-v2-migration-notes.md` — a T16 não materializou este ADR na época.
