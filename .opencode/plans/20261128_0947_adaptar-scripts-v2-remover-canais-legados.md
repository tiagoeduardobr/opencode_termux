# Plano: Remover integralmente o OpenCode V1, adaptar scripts ao V2 e fechar T18/T19

- **Data:** 28/11/2026
- **Timestamp:** 20261128_0947
- **Revisão:** 28/11/2026 — refinamento do usuário ("Não vamos usar nada do Opencode antigo, limpar todos os arquivos"): varredura completa refeita incluindo os caminhos antes marcados como fora de escopo, escopo ampliado para todo vestígio de V1 e tasks adicionais. Incorpora o `REJECT` anterior do `plan-reviewer` (T01 cobrindo `opencode_web_stop`; ordem `T12 → T11`) e a segunda rodada de correções (T03B: proibição generalizada de `pkill` preservada; T06B: gate do lock restrito às entradas V1; T01/T13/T13B: padrões alinhados aos da T14).
- **Revisão 2 (29/11/2026):** ajuste pós-review da T06 (FIND-001 Medium) — o plugin V2 foi **renomeado no registry**: `@opencode-ai/plugin` não tem nenhuma versão 2.x (latest 1.19.6); o pacote correto é **`@opencode/plugin`**, hoje 2.4.2, em lockstep com `@opencode/cli@2.4.2` e `@opencode/sdk@2.4.2` (verificado via `npm view`); spec, gates e Feature List (id 8) da T06B reescritos. Follow-up do review da T05 (Low FIND-001) — o comentário das linhas 12–13 de `bin/opencode-tunnel-stop.sh` cita `docs/opencode-v2-facts-20261109.md` (que a T09B exclui integralmente): reescrita do comentário sem citar o doc acrescida à T10 (3º arquivo, dentro do budget de ≤3).
- **Revisão 3 (30/11/2026):** follow-ups dos reviews de T06B e T06C, todos concentrados na T14 (Revisão 2 preservada como contexto) — (1) FIND-001 Medium (T06C): remover `.opencode/node_modules/` órfão (62 MB, 24 pacotes, `@opencode-ai/plugin@1.17.9` e `@opencode-ai/sdk@1.17.9` — vestígio físico V1 não versionado, invisível à varredura porque os greps excluem `node_modules`) **antes** da varredura final; (2) OBS-001 Low (T06B): regravar `.config/opencode/opencode-version.txt` com o semver de `npm view @opencode/cli@latest version` resolvido na execução (mesma fonte do setup — o snapshot 2.4.2 de 28/11 ficou defasado frente ao lock/registry 2.4.3; regra "nunca literal congelado" mantida); (3) OBS-002 Low (T06B): nota histórica na seção T06B sobre `@opencode/sdk` como dependência **direta** (o plugin 2.x não depende mais do SDK — o lockstep real é de release, não de grafo de dependências) e avaliação na T14 de manter plugin+SDK ou virar follow-up de remoção. Os gates de T14 permanecem em 5: limpeza + semver combinados com `&&` no Gate 5. Follow-up do review da T07 (FIND-001 High) — guarda anti-referências-órfãs aos três itens excluídos na T09B (`opencode-v2-facts`, `SESSION_CONTEXT_20260618`, plano arquivado `20261005_1338`): o grep foi especificado como Gate 4 da T09B, mas é **inexecutável lá** (T09B roda ANTES de T13/T13B — plano antigo com 11 refs e índice com 1 ref ainda presentes; e corre em paralelo com T10 — comentário do stop e ADR-009 ainda não reescritos) e a varredura revelou um órfão **permanente** — `docs/decisions/ADR-008-adicao-skills-upstream.md:50` linka `SESSION_CONTEXT_20260618.md` sem nenhuma task tratá-lo — além de refs que não são termos V1 em `README.md` (linhas 49, 442) e `AI_HANDOVER.md`/`docs/MULTI_AGENT_ORCHESTRATION.md` (linhas 20, 217, 827), cujos gates atuais de T08/T09 não capturam. Decisão: guarda movida para o **Gate 3 da T13B** (única posição executável — roda após T10/T13; escopo integral do repo, sem `--exclude-dir=plans`), com garantias upstream mínimas para a cadeia fechar: T08 e T09 removem as refs a `SESSION_CONTEXT_20260618.md` (Gate 1 ampliado em ambos), T10 remove explicitamente o link do ADR-009 (Gate 4 ampliado), T13 remove do índice a linha do plano arquivado (Gate 2 ampliado), T13B corrige o ADR-008 (2º arquivo alterado, dentro do budget de ≤3) e recebe a guarda, e o Gate 1 da T14 ganha os 3 padrões como defesa final (T14 permanece em 5 gates).
  - OBS-001 do review da T07 preventivamente endereçada (padrão `opencode-v2-facts` nos Gate 1 de T13/T13B).
  - FIND-002 do review da T07B: a forma abreviada `facts N.N` (citação à `docs/opencode-v2-facts-20261109.md`, excluída na T09B) entra nas guardas — `facts [0-9]\.[0-9]` acrescentado ao Gate 3 da T13B e ao Gate 1 da T14 (defesa final, sem exclusões de arquivo) e, preventivamente, aos Gate 1 de T13/T13B; contagem verificada por grep: 14 ocorrências `facts N.N` no launcher (linhas 33, 38, 59, 89, 113, 116, 580, 724, 860, 1109, 1425, 1453, 1523, 1620) + 1 variante `facts §4.7` (linha 731), 3 em `bin/limpar-opencode.sh` (90, 114, 179) e 1 no plano antigo (linha 577, escopo da T13) — reescrita dos comentários SEM a citação (fatos autosscontidos, inlinados como na T07) alocada ao fluxo pré-varredura da T14 (Files da T14 agora incluem `run-opentunnel.sh` e `bin/limpar-opencode.sh`); o Gate 3 da T13B exclui temporariamente os dois scripts ainda não reescritos nessa posição. Gap remanescente conhecido (fora do escopo deste ajuste): as ~45 variantes `facts §N.N` do plano antigo não são capturadas pelo padrão prescrito — candidato a follow-up.
  - OBS-001 do review da T07B: falso positivo previsto no Gate 1 da T14 — `AGENTS.md:177` contém a negação intencional "Nenhum pacote `opencode-linux-arm64` e nenhum binário de túnel externo..." (doc de dependências, T07; a menção é proibitiva, não residual, e nenhuma task é dona da linha); expectativa do gate ajustada para "sem saída exceto a negação documentada em `AGENTS.md:177`", com o padrão do grep inalterado e o falso positivo documentado na seção "Fora".
  - **Adenda da Revisão 3 (01/12/2026 — fixes do review da T13, aprovação condicional: 2 findings Medium):** T13B ampliada — as 47 citações `facts §N.N` do plano antigo passam a ser inlinadas no arquivo INTEGRAL (as 28 da faixa 1–600 escapavam: Gate 1 da T13 sem `§` — FIND-003), T19 tornado coerente nas três representações (L918 com a data real da T06, `[28/11/2026:22:12]`; Feature List L1197 `done`; nota L1174 19 done / 8 pending) e L14/L68 redactadas no estilo da Premissa 4 (canais legados dispensados em 25/11/2026); guardas atualizadas — Gate 1 da T13B e Gate 3 com `facts §?[0-9]` (Gate 3 também case-insensitive), Gate 1 da T14 com `[Cc]loudflare|[Tt]ailscale` + `facts §?[0-9]` — varredura verificou que a única exposição nova das guardas sem dono é o comentário `run-opentunnel.sh:481` (forma capitalizada `Cloudflare/Tailscale`), alocado ao fluxo de comentários da T14; gates permanecem 5 em T13B e T14; estimativa da T13B sobe para ~250 linhas (≤400, dentro do budget).
- **Adenda da Revisão 3 (02/12/2026 — fix do review da T13B, FIND-001 Medium):** gap hífen/underscore fechado no Gate 1 da T14 — formas com HÍFEN (`opencode-web`, `opencode-tailscale`, `opencode-web-stop`; caso do Run T26 do plano antigo, já corrigido pelo dev) escapavam à guarda que cobria apenas as formas com underscore; o padrão ganha a alternativa `opencode-(web|tailscale)(-stop)?`, mantendo todo o restante; gates permanecem 5.
- **Repositório:** `/root/Projetos/opencode_termux`
- **Branch:** `feature/migracao-opencode-v2` (ahead 10 de `origin`)
- **Substitui:** `.opencode/plans/20261022_1023_migracao-opencode-2.0.md` para o trabalho ainda pendente (T18 marcada como done mas não commitada, T19 pendente, T17 dispensada). Não replanejar cutover de DB, E2E em device nem rollback.

## Objetivo

Remover **todo** vestígio do OpenCode V1 do working tree — comandos (`opencode web`, `opencode db`, `opencode upgrade`, `opencode version`), versões (`1.17.9`, `1.18.x`, `1.19.3`), pacote `opencode-linux-arm64`, plugin `@opencode-ai/plugin` 1.x, canais legados, variáveis e textos históricos — mantendo exclusivamente o fluxo V2 (`opencode2`/`opencode2-latest`, service mode, `OPENCODE_CONFIG` absoluto, `OPENCODE_DB` isolado, `pair --remote` sobre OpenTunnel). Validar/fechar T18, concluir T19 e manter a varredura final T14 por último.

## Escopo

- **Dentro:**
  - `bin/limpar-opencode.sh` (T18): remover as 43 ocorrências de termos V1, incluindo as 4 de `opencode_web_stop`, preservando lógica de `service stop`, posse de `service.json`, `auth.json`/`account.json`, `--yes`/`--force-live-db` (redescrito de forma genérica) e `stats`.
  - `shell/aliases.sh`, `.env`, `.env.example`, launchers, wrappers, stops e `scripts/setup.sh`.
  - `run-opentunnel.sh`: 14 ocorrências V1, incluindo `V1_WEB_PORT` e a lógica de colisão de porta com a "4096 do V1".
  - Dependências de plugin V1 em `.config/opencode/package.json` + lock e `.opencode/package.json` + lock.
  - `AGENTS.md`, `README.md`, `AI_HANDOVER.md`, `docs/MULTI_AGENT_ORCHESTRATION.md`, plano antigo, `.opencode/plans/README.md`, `docs/opencode-v2-migration-notes.md`.
  - `docs/decisions/ADR-009-stop-script-limpeza-orfaos-zumbis.md` e `docs/termux/ssh-sftp-access.md`.
  - Exclusão integral de arquivos mortos V1: `docs/cloudflare/*.md`, `docs/tailscale/README.md`, `docs/SESSION_CONTEXT_20260618.md`, `docs/opencode-v2-facts-20261109.md`, `.opencode/plans/archive/20261005_1338_resolver-dividas-agentes-docs.md`.
  - Varredura final, revisão de código e delegação de commit.
- **Fora (decisões documentadas após varredura, não são pendências):**
  - `.config/opencode/skills/**` e `.config/opencode/agents/**`: as únicas ocorrências são genéricas e sem relação com o OpenCode V1 — `Pydantic V1 syntax` (`fastapi-expert/SKILL.md`), `SEV1` (`devops-engineer/references/incident-response.md`, `sre-engineer/references/incident-chaos.md`), `compatibility: opencode` e `plugin "terraform"` (upstream). Permanecem intactas.
  - `package-lock.json` da raiz: as 3 ocorrências de `V1` são fragmentos de hashes `integrity`, não código V1. Permanece intacto.
  - `docs/termux/termux-notification.md:79`: `pkill wget` é exemplo genérico de notificação, não `pkill -f "opencode web"`. Permanece intacto.
  - `AGENTS.md:177`: a negação intencional "Nenhum pacote `opencode-linux-arm64` e nenhum binário de túnel externo..." é proibitiva, não residual — doc de dependências escrita pela T07, sem task dona da linha, e falso positivo previsto do Gate 1 da T14 (OBS-001, review da T07B). Permanece intacta; a expectativa do gate trata a linha como exceção documentada, sem exclusão de arquivo do padrão do grep.
  - `opencode.json` (raiz) e `.config/opencode/opencode.jsonc`: não contêm termos V1; `permission.skill` com 50 chaves continua sendo lido pelo V2 quando `OPENCODE_CONFIG` é absoluto. Permanecem intactos.
  - Cutover de DB, E2E em dispositivo e rollback: device já está no V2.
  - Implementação, revisão de código e commit nesta sessão: task-planner apenas planeja.

## Assumptions

- Nenhum arquivo substituto histórico será criado (`*_legacy.md`, `docs/archive/` etc.); o histórico permanece apenas no git e é citado de forma mínima neste plano.
- `npm run lint:docs` é gate válido (baseline 28/11/2026: `Summary: 0 issues in 0 files`); markdownlint ignora `.opencode/plans/**`.
- `npm run test:secrets` **não é gate**: baseline 118 PASS / 2 FAIL, RC=1.
- A versão V2 a gravar/registrar é a resolvida por `@latest` na execução (baseline 2.2.6), nunca literal congelado.
- Os dois arquivos já modificados (`.opencode/plans/20261022_1023_migracao-opencode-2.0.md` e `bin/limpar-opencode.sh`) são preservados e ajustados; proibido `git checkout`/`stash`/`reset`.
- Convenções Termux/proot permanecem: shebang `#!/data/data/com.termux/files/usr/bin/bash` nos scripts Termux e `#!/usr/bin/env bash` dentro do proot; manter `--shared-tmp`, `exec` no `bash -c`, `stty sane` no stop e nunca `pkill -f` amplo.

## Contexto verificado em 28/11/2026 (varredura refeita)

- `opencode` 1.19.3 (V1, pacote `opencode-linux-arm64`) falha com `Database is not empty and has no session table`; `opencode2` 2.0.32; `opencode2-latest` 2.2.6; serviço em `http://127.0.0.1:49374`.
- Contagens de ocorrências V1 (excluindo `.git`, `node_modules`, skills, agents e este plano): plano antigo 167; `docs/SESSION_CONTEXT_20260618.md` 124; `AGENTS.md` 64; `docs/opencode-v2-facts-20261109.md` 63; `AI_HANDOVER.md` 55; `docs/tailscale/README.md` 43; `bin/limpar-opencode.sh` 43; `README.md` 36; `docs/opencode-v2-migration-notes.md` 34; `docs/cloudflare/run-parameters.md` 24; `bin/opencode-tailscale.sh` 24; plano arquivado 19; `run-opentunnel.sh` 14; `docs/MULTI_AGENT_ORCHESTRATION.md` 11; `scripts/setup.sh` 8; `bin/opencode-tunnel-stop.sh` 4; `.env.example` 7; `.config/opencode/package-lock.json` 7; `.opencode/package-lock.json` 7; `.config/opencode/package.json` 1; `.opencode/package.json` 1.
- Plugin: `.config/opencode/package.json` fixa `@opencode-ai/plugin: ^1.19.3`; `.opencode/package.json` fixa `1.17.9`; ambos os locks replicam as versões e o `@opencode-ai/sdk` correspondente.
- `run-opentunnel.sh` (1646 linhas) contém `V1_WEB_PORT="4096"`, comentários "antes do cutover (T24)" e a lógica de colisão de porta em ~1452–1463; a linha 1104 cita `pkill -f "opencode web"` como proibição (texto a generalizationsem nomear o comando V1).
- `bin/opencode-tunnel-stop.sh` (stop canônico) tem 4 comentários V1; contém `service stop`, `service.json`, `is_zombie()`, `kill_graceful()`, `kill -0`, `stty sane` e nenhum `pkill -f` executável.
- `bin/limpar-opencode.sh` tem 657 linhas (593 adições / 361 remoções), não executa `opencode db`, e contém 4 `opencode_web_stop` nas linhas 38, 529, 551, 644.

## Dependências

### Matriz de Dependências

| Task | Depende de | Premissa |
|------|-----------|----------|
| T01 | nenhuma | T18 já está no working tree |
| T02 | T01 | aliases/env referenciam o script ajustado em T01 |
| T03 | T02 | aliases legados removidos antes dos launchers |
| T03B | T03 | launcher canônico sobrevive à exclusão dos outros dois |
| T04 | T03B | wrappers apontam para o launcher já limpo |
| T05 | T04 | stops apontam para wrappers removidos |
| T06 | T05 | setup não pode instalar scripts excluídos |
| T06B | T06 | versão do plugin acompanha a versão V2 gravada |
| T06C | T06 | config local órfã é independente da config global |
| T07 | T06B, T06C | `AGENTS.md` descreve dependências já migradas |
| T07B | T07 | segunda metade do mesmo arquivo |
| T08 | T07B | README deriva do fluxo fixado em `AGENTS.md` |
| T09 | T08 | históricos citam comandos do README antigo |
| T09B | T08 | docs históricas são referenciadas pelo README/AGENTS antigos |
| T10 | T09 | decisão e SSH devem refletir a documentação já limpa |
| T13 | T06, T09B | plano antigo registra T19 e fatos já removidos; índice referencia o plano arquivado excluído em T09B |
| T13B | T13 | segunda metade do plano antigo; guarda anti-órfãs (Gate 3) exige T09B concluída (via T13) e T10 finalizada |
| T12 | T13B | plano antigo e notas não linkam mais `docs/tailscale/` |
| T11 | T12 | `docs/tailscale/README.md` (que linkava `docs/cloudflare/`) já removida |
| T14 | T01–T13B, T11, T12 | varredura final depende de todas as limpezas |

### Pré-requisitos

- Working tree com os dois arquivos modificados preservados.
- `bash`, `grep`, `git`, `npm` e `node_modules` disponíveis no ambiente proot.
- Nenhuma task pode usar `git checkout`/`stash`/`reset`.

### Ordem de Implementação

`T01 → T02 → T03 → T03B → T04 → T05 → T06 → (T06B ∥ T06C) → T07 → T07B → T08 → T09 → (T09B ∥ T10) → T13 → T13B → T12 → T11 → T14`

Tasks em paralelo não compartilham arquivos. T12 precede T11 porque `docs/tailscale/README.md:244` linkava `docs/cloudflare/quick-tunnel.md`. T14 é sempre a última.

## Tasks

### T01 — Remover todo o V1 de `bin/limpar-opencode.sh` (fecha T18)

- [x] T01: Remover as 43 ocorrências de termos V1 em `bin/limpar-opencode.sh`, incluindo as 4 de `opencode_web_stop` (linhas 38, 529, 551, 644), substituindo por `opencode_tunnel_stop` ou removendo quando históricas; reescrever a descrição de `--force-live-db` de forma genérica sem alterar a lógica de `service stop`, posse/segurança de `service.json`, preservação de `auth.json`/`account.json`, `--yes`/`--force-live-db`, `OPENCODE_DB` e `stats`. – Concluído em [28/11/2026:12:21]
  - Acceptance:
    - Given a reescrita da T18 está no working tree mas não commitada e contém 43 termos V1; When todos são removidos/reescritos sem alterar a lógica; Then `bash -n` passa, `opencode db` não é chamado, `service stop`/`service.json`/`auth.json`/`account.json`/`stats` permanecem e o arquivo continua modificado no `git diff`.
    - Given 4 ocorrências de `opencode_web_stop` em texto/comandos; When substituídas por `opencode_tunnel_stop` ou removidas quando históricas; Then nenhuma ocorrência de `opencode_web(_stop)?` permanece no arquivo e o Gate 1 da T14 não é bloqueado.
  - Files: `bin/limpar-opencode.sh` (alterado — pré-existente)
  - Estimativa: ~110 linhas · 2 bullets · 5 gates · ~9 min
  - Verification:
    - Run:
      - **Gate 1:** `bash -n bin/limpar-opencode.sh` → RC=0.
      - **Gate 2:** `grep -nE 'opencode[[:space:]]+(web|db|upgrade|version)|opencode_web(_stop)?|T24|V1[[:space:]]|1\.19\.3|opencode-linux-arm64|OPENCODE_PORT|OPENCODE_HOSTNAME' bin/limpar-opencode.sh` → sem saída no arquivo inteiro.
      - **Gate 3:** `grep -cE 'service stop|service\.json|auth\.json|account\.json|stats' bin/limpar-opencode.sh` → valor ≥ 5.
      - **Gate 4:** `git diff --stat -- bin/limpar-opencode.sh` → ainda lista o arquivo como modificado.
      - **Gate 5:** `grep -cE -- '--yes|--force-live-db|OPENCODE_DB' bin/limpar-opencode.sh` → valor ≥ 5.
    - Expected: T18 íntegra, V2-only, pronta para o commit final.

### T02 — Limpar aliases e variáveis V1

- [x] T02: Remover de `shell/aliases.sh`, `.env` e `.env.example` os aliases `opencode_web`, `opencode_web_stop`, `opencode_tailscale`, `opencode_tailscale_stop` e as variáveis `OPENCODE_PORT`, `OPENCODE_HOSTNAME`, `TAILSCALE_SERVE_HTTP`, `OPENCODE_PASSWORD`, além de comentários com `getifaddrs`, `cloudflare` e `tailscale`, preservando `NTFY_TOPIC`, `SSH_PORT`, `PROJECT_DIR` e os aliases `opencode_tunnel`, `opencode_tunnel_stop`, `termux_ssh`, `termux_ssh_stop`, `limpar_opencode`. – Concluído em [28/11/2026:14:36]
  - Acceptance: Given aliases/variáveis/comentários V1 ainda presentes; When removidos; Then nenhum termo V1 resta nos três arquivos e todos os nomes preservados continuam com os valores originais.
  - Files: `shell/aliases.sh`, `.env`, `.env.example` (3 alterados)
  - Estimativa: ~40 linhas · 1 bullet · 3 gates · ~5 min
  - Verification:
    - Run:
      - **Gate 1:** `grep -nE 'opencode_web(_stop)?|opencode_tailscale(_stop)?' shell/aliases.sh` → sem saída.
      - **Gate 2:** `grep -nE 'OPENCODE_PORT|OPENCODE_HOSTNAME|TAILSCALE_SERVE_HTTP|OPENCODE_PASSWORD|getifaddrs|cloudflare|tailscale|V1' .env .env.example` → sem saída.
      - **Gate 3:** `grep -cE 'NTFY_TOPIC|SSH_PORT|PROJECT_DIR|opencode_tunnel(_stop)?|termux_ssh(_stop)?|limpar_opencode' shell/aliases.sh .env .env.example` → todos os nomes preservados presentes.
    - Expected: apenas aliases e variáveis V2/SSH permanecem.

### T03 — Excluir launchers legados

- [x] T03: Excluir `run-cloudflare-tunnel.sh` e `run-opencode-tailscale.sh`. – Concluído em [28/11/2026:15:46]
  - Acceptance: Given os dois launchers legados existem; When excluídos; Then `test ! -e` vale para ambos e nenhum outro launcher V1 permanece na raiz.
  - Files: `run-cloudflare-tunnel.sh`, `run-opencode-tailscale.sh` (excluídos)
  - Estimativa: ~10 linhas · 1 bullet · 2 gates · ~3 min
  - Verification:
    - Run:
      - **Gate 1:** `test ! -e run-cloudflare-tunnel.sh` → RC=0.
      - **Gate 2:** `test ! -e run-opencode-tailscale.sh` → RC=0.
    - Expected: somente `run-opentunnel.sh` permanece como launcher.

### T03B — Remover o V1 de `run-opentunnel.sh`

- [x] T03B: Remover as 14 ocorrências V1 do launcher canônico, incluindo `V1_WEB_PORT="4096"`, os comentários "antes do cutover (T24)", a lógica de colisão de porta (~1452–1463) e a citação a `pkill -f "opencode web"` na linha 1104 (generalizando o texto sem nomear o comando V1), preservando `--shared-tmp`, `OPENCODE_CONFIG` absoluto, `OPENCODE_DB`, `chmod 600`, `service start`, `pair --remote --yes`, `disown`/PID file, o `exec` no `bash -c`, a higiene do `cleanup` e a proibição de `pkill -f` amplo. – Concluído em [28/11/2026:17:24]
  - Acceptance: Given o launcher contém 14 termos V1 e lógica de colisão com a porta do V1; When removidos sem tocar na lógica V2; Then `bash -n` passa, nenhum termo V1 permanece e todos os marcadores canônicos continuam presentes.
  - Files: `run-opentunnel.sh` (alterado)
  - Estimativa: ~90 linhas · 1 bullet · 5 gates · ~9 min
  - Verification:
    - Run:
      - **Gate 1:** `bash -n run-opentunnel.sh` → RC=0.
      - **Gate 2:** `grep -nE 'V1|T24|1\.19\.3|opencode[[:space:]]+web' run-opentunnel.sh` → sem saída.
      - **Gate 3:** `grep -cE -- '--shared-tmp|OPENCODE_CONFIG|OPENCODE_DB|chmod 600|service start|pair --remote --yes' run-opentunnel.sh` → valor ≥ 6.
      - **Gate 4:** `grep -cE 'trap cleanup|service set|stty sane|exec \./' run-opentunnel.sh` → valor ≥ 3.
      - **Gate 5:** `grep -qE 'pkill' run-opentunnel.sh && ! grep -qE 'pkill[[:space:]]+-f[[:space:]]+"opencode web"' run-opentunnel.sh` → RC=0 (proibição generalizada preservada; nenhuma proibição estreita/antiga restante).
    - Expected: launcher V2-only com comportamento inalterado e proibição de `pkill -f` amplo documentada.

### T04 — Excluir wrappers legados

- [x] T04: Excluir `bin/opencode-web.sh` e `bin/opencode-tailscale.sh`, preservando `bin/opencode-tunnel.sh` com `disown`, PID file e `exec ./run-opentunnel.sh`. – Concluído em [28/11/2026:18:01]
  - Acceptance: Given os wrappers legados existem; When excluídos; Then nenhum wrapper quebrado permanece e o wrapper canônico retém `disown`, PID e `exec`.
  - Files: `bin/opencode-web.sh`, `bin/opencode-tailscale.sh` (excluídos), `bin/opencode-tunnel.sh` (alterado apenas se necessário)
  - Estimativa: ~15 linhas · 1 bullet · 3 gates · ~4 min
  - Verification:
    - Run:
      - **Gate 1:** `test ! -e bin/opencode-web.sh && test ! -e bin/opencode-tailscale.sh` → RC=0.
      - **Gate 2:** `bash -n bin/opencode-tunnel.sh` → RC=0.
      - **Gate 3:** `grep -cE 'disown|PID|exec \./run-opentunnel\.sh' bin/opencode-tunnel.sh` → valor ≥ 3.
    - Expected: único wrapper de túnel restante é o canônico.

### T05 — Excluir stops legados e limpar o stop canônico

- [x] T05: Excluir `bin/opencode-web-stop.sh` e `bin/opencode-tailscale-stop.sh`, e remover os 4 comentários V1 de `bin/opencode-tunnel-stop.sh` preservando `service stop`, `service.json`, `is_zombie()`, `kill_graceful()`, `kill -0`, `stty sane` e a ausência de `pkill -f` executável. – Concluído em [28/11/2026:18:42]
  - Acceptance: Given stops legados e comentários V1 no stop canônico; When excluídos/limpos; Then `test ! -e` vale para os dois stops, `bash -n` passa no canônico e toda a lógica de zumbis/Termux permanece.
  - Files: `bin/opencode-web-stop.sh`, `bin/opencode-tailscale-stop.sh` (excluídos), `bin/opencode-tunnel-stop.sh` (alterado)
  - Estimativa: ~25 linhas · 1 bullet · 4 gates · ~5 min
  - Verification:
    - Run:
      - **Gate 1:** `test ! -e bin/opencode-web-stop.sh && test ! -e bin/opencode-tailscale-stop.sh` → RC=0.
      - **Gate 2:** `bash -n bin/opencode-tunnel-stop.sh` → RC=0.
      - **Gate 3:** `grep -nE 'V1|T24|1\.19\.3|opencode[[:space:]]+web' bin/opencode-tunnel-stop.sh` → sem saída.
      - **Gate 4:** `grep -cE 'service stop|service\.json|is_zombie|kill_graceful|kill -0|stty sane' bin/opencode-tunnel-stop.sh` → valor ≥ 6.
    - Expected: único stop restante é o canônico, V2-only.

### T06 — Concluir T19: setup V2 e versionamento

- [x] T06: Migrar `scripts/setup.sh` para instalação exclusivamente V2, removendo os 8 termos V1 (bloco `tailscale`, `opencode_tailscale`, `opencode-linux-arm64`) e gravando o semver resolvido por `@latest` em `.config/opencode/opencode-version.txt`. – Concluído em [28/11/2026:22:12]
  - Acceptance: Given o setup ainda trata canais V1 e o arquivo de versão não existe; When migrado; Then nenhum termo V1 permanece, `bash -n` passa, `OPENCODE_CONFIG` é absoluto e o semver gravado é o resolvido por `@latest`.
  - Files: `scripts/setup.sh` (alterado), `.config/opencode/opencode-version.txt` (novo)
  - Estimativa: ~90 linhas · 1 bullet · 4 gates · ~9 min
  - Verification:
    - Run:
      - **Gate 1:** `bash -n scripts/setup.sh` → RC=0.
      - **Gate 2:** `grep -nE 'tailscale|cloudflare|V1|1\.19\.3|opencode-linux-arm64|opencode[[:space:]]+web|OPENCODE_PORT|OPENCODE_HOSTNAME' scripts/setup.sh` → sem saída.
      - **Gate 3:** `grep -qE '^[0-9]+\.[0-9]+\.[0-9]+$' .config/opencode/opencode-version.txt` → RC=0 e valor igual ao `@latest` resolvido.
      - **Gate 4:** `grep -nE 'OPENCODE_CONFIG=' scripts/setup.sh` → caminho absoluto, sem `~` relativo.
    - Expected: setup instala somente V2 e deixa versão auditável.

### T06B — Migrar dependência de plugin para o pacote renomeado `@opencode/plugin` (V2)

- [x] T06B: Em `.config/opencode/package.json`, remover `"@opencode-ai/plugin": "^1.19.3"` e incluir `"@opencode/plugin": "^2.4.2"` (versão a re-resolver na execução — nunca literal congelado; alinhar com o semver já gravado em `.config/opencode/opencode-version.txt`: 2.4.2), e regenerar `.config/opencode/package-lock.json` incluindo o SDK renomeado (`@opencode/sdk`). O plugin foi renomeado no registry: `@opencode-ai/plugin` não tem nenhuma versão 2.x (latest 1.19.6); o pacote V2 é `@opencode/plugin`, hoje 2.4.2, em lockstep com `@opencode/cli@2.4.2` e `@opencode/sdk@2.4.2`. – Concluído em [29/11/2026:20:02]
  - Acceptance: Given o plugin global está fixado no pacote antigo `@opencode-ai/plugin` 1.19.3; When o pacote é trocado para o renomeado `@opencode/plugin` em 2.x e o lock é regenerado; Then nenhuma entrada V1 de plugin/SDK (nome antigo `@opencode-ai/(plugin|sdk)` ou nome novo em 1.x) permanece nos dois arquivos, o SDK no lock é `@opencode/sdk` em 2.x coerente com o plugin e o lock corresponde ao `package.json`.
  - Files: `.config/opencode/package.json`, `.config/opencode/package-lock.json` (2 alterados)
  - Estimativa: ~30 linhas · 1 bullet · 3 gates · ~6 min
  - Verification:
    - Run:
      - **Gate 1:** `grep -nE '"@opencode/plugin": "\^?2\.' .config/opencode/package.json` → uma linha **e** `grep -n '@opencode-ai/plugin' .config/opencode/package.json` → sem saída.
      - **Gate 2:** `grep -nE '@opencode-ai/(plugin|sdk)|1\.19\.3|1\.18\.' .config/opencode/package-lock.json` → sem saída; **e** `grep -nE '"@opencode/(plugin|sdk)": "\^?1\.' .config/opencode/package-lock.json` → sem saída; **e** `grep -A4 -E 'node_modules/@opencode/(plugin|sdk)"' .config/opencode/package-lock.json | grep -E '"version": "1\.'` → sem saída (zero entradas V1: nome antigo ausente e nome novo nunca em 1.x — tanto em declaração de dependência quanto em entrada `node_modules`; dependências transitivas 1.x alheias ao V1 não são afetadas).
      - **Gate 3:** `grep -nE '@opencode/sdk' .config/opencode/package-lock.json` → presente **e** `grep -A4 -E 'node_modules/@opencode/sdk"' .config/opencode/package-lock.json | grep -E '"version": "2\.'` → uma linha, coerente com a versão do `@opencode/plugin` registrada no lock.
    - Expected: plugin global alinhado ao V2 pelo pacote renomeado, em lockstep com CLI/SDK.

> **Nota histórica (Revisão 3 — OBS-002 Low do review da T06B):** `@opencode/sdk` foi adicionado como dependência **direta** em `.config/opencode/package.json` porque o plugin 2.x (`@opencode/plugin`) não depende mais do SDK — a premissa de lockstep por grafo de dependências da Revisão 2 ficou desatualizada; o lockstep real é de release. A T14 avalia se `@opencode/plugin`+`@opencode/sdk` permanecem (não há plugin custom ainda) ou viram follow-up de remoção.

### T06C — Excluir config local órfã de plugin V1

- [x] T06C: Excluir `.opencode/package.json` e `.opencode/package-lock.json`, que fixam `@opencode-ai/plugin` 1.17.9 em um diretório local sem uso (a config global em `.config/opencode/` é a canônica) – Concluído em [29/11/2026:21:19]
  - Acceptance: Given os dois arquivos fixam plugin/SDK 1.17.9; When excluídos; Then `test ! -e` vale para ambos e `.opencode/plans/` e `.opencode/.gitignore` permanecem intactos.
  - Files: `.opencode/package.json`, `.opencode/package-lock.json` (excluídos)
  - Estimativa: ~10 linhas · 1 bullet · 3 gates · ~3 min
  - Verification:
    - Run:
      - **Gate 1:** `test ! -e .opencode/package.json` → RC=0.
      - **Gate 2:** `test ! -e .opencode/package-lock.json` → RC=0.
      - **Gate 3:** `test -d .opencode/plans && test -e .opencode/.gitignore` → RC=0.
    - Expected: nenhuma dependência V1 fora da config global.

### T07 — Reescrever `AGENTS.md` (parte 1: estrutura, config, setup, scripts)

- [x] T07: Reescrever as seções iniciais de `AGENTS.md` (estrutura, arquitetura de config, setup, scripts de execução) para V2/OpenTunnel, removendo os termos V1 dessas seções e documentando `bin/limpar-opencode.sh`, `bin/opencode-tunnel.sh`, `bin/opencode-tunnel-stop.sh` e `run-opentunnel.sh`. – Concluído em [30/11/2026:08:27]
  - Acceptance: Given essas seções descrevem `run-cloudflare-tunnel.sh`, `opencode_web`, `OPENCODE_PORT`; When reescritas; Then nenhum termo V1 permanece na faixa 1–180 e os comandos listados existem no working tree.
  - Files: `AGENTS.md` (alterado)
  - Estimativa: ~180 linhas · 1 bullet · 3 gates · ~9 min
  - Verification:
    - Run:
      - **Gate 1:** `head -n 180 AGENTS.md | grep -E 'V1|1\.19|cloudflare|tailscale|opencode_web|opencode_tailscale|OPENCODE_PORT|OPENCODE_HOSTNAME'` → sem saída.
      - **Gate 2:** `head -n 180 AGENTS.md | grep -cE 'run-opentunnel\.sh|bin/opencode-tunnel\.sh|bin/opencode-tunnel-stop\.sh|bin/limpar-opencode\.sh|pair --remote'` → valor ≥ 5.
      - **Gate 3:** `npm run lint:docs` → `Summary: 0 issues in 0 files`.
    - Expected: primeira metade do guia V2-only.

### T07B — Reescrever `AGENTS.md` (parte 2: gotchas, workflow, referências)

- [x] T07B: Reescrever o restante de `AGENTS.md` removendo a seção "Melhorias Recentes" com as versões `1.18.x`/`1.19.3`, as tabelas de referência externa dos canais removidos, os comandos úteis V1 e as notas de `0.0.0.0`/`getifaddrs`, preservando as convenções Termux/proot (`--shared-tmp`, `exec`, `stty sane`, proibição de `pkill -f` amplo) e o workflow de agentes. – Concluído em [30/11/2026:17:57]
  - Acceptance: Given a segunda metade contém dezenas de versões V1 e referências a docs excluídas; When limpa; Then nenhum termo V1 resta na faixa 181+ e nenhum link aponta para arquivos removidos.
  - Files: `AGENTS.md` (alterado — mesmo arquivo de T07, em sequência)
  - Estimativa: ~180 linhas · 1 bullet · 3 gates · ~9 min
  - Verification:
    - Run:
      - **Gate 1:** `tail -n +181 AGENTS.md | grep -E 'V1|1\.18\.|1\.19\.|cloudflare|tailscale|opencode_web|opencode_tailscale|docs/cloudflare|docs/tailscale|getifaddrs'` → sem saída.
      - **Gate 2:** `tail -n +181 AGENTS.md | grep -cE -- '--shared-tmp|stty sane|exec|pkill'` → valor ≥ 3 (proibição de `pkill` documentada sem nomear comando V1).
      - **Gate 3:** `npm run lint:docs` → `Summary: 0 issues in 0 files`.
    - Expected: `AGENTS.md` completamente V2-only e sem links quebrados.

### T08 — Reescrever `README.md` para V2

- [x] T08: Reescrever as seções afetadas do tutorial (36 ocorrências V1) para o fluxo `opencode2`/OpenTunnel, substituindo `opencode web`/`opencode db`, aliases legados e links para docs excluídas; remover também as referências a `docs/SESSION_CONTEXT_20260618.md` (linhas 49 do diagrama de árvore e 442 — doc excluída integralmente na T09B; a linha 442 mantém apenas `opencode.json permission.skill`). – Concluído em [01/12/2026:07:29]
  - Acceptance: Given o README ensina comandos V1 e canais removidos; When reescrito; Then nenhum termo V1 permanece e todo comando/arquivo citado existe no working tree.
  - Files: `README.md` (alterado)
  - Estimativa: ~150 linhas · 1 bullet · 3 gates · ~9 min
  - Verification:
    - Run:
      - **Gate 1:** `grep -nE 'V1|1\.19\.3|opencode[[:space:]]+(web|db|upgrade)|opencode_web|opencode_tailscale|cloudflare|tailscale|OPENCODE_PORT|OPENCODE_HOSTNAME|docs/cloudflare|docs/tailscale|SESSION_CONTEXT_20260618' README.md` → sem saída.
      - **Gate 2:** `grep -oE '(bash[[:space:]]+)?(run-opentunnel\.sh|bin/[a-z-]+\.sh)' README.md | sort -u` → todos os arquivos existem (`test -e` para cada um).
      - **Gate 3:** `npm run lint:docs` → `Summary: 0 issues in 0 files`.
    - Expected: tutorial executável e V2-only.

### T09 — Limpar `AI_HANDOVER.md` e `docs/MULTI_AGENT_ORCHESTRATION.md`

- [x] T09: Remover 55 ocorrências V1 de `AI_HANDOVER.md` e 11 de `docs/MULTI_AGENT_ORCHESTRATION.md`, preservando o conteúdo de orquestração e substituindo fluxos antigos por `pair --remote`/service mode; remover também as referências a `docs/SESSION_CONTEXT_20260618.md` (linhas 20 e 217 do handover e linha 827 do guia de orquestração — doc excluída integralmente na T09B; não alterar a doc em si). – Concluído em [01/12/2026:11:35]
  - Acceptance: Given os dois documentos descrevem comandos/versões V1; When limpos; Then nenhum termo V1 permanece, nenhum arquivo fica zerado e a seção 9.5 de permissões continua legível.
  - Files: `AI_HANDOVER.md`, `docs/MULTI_AGENT_ORCHESTRATION.md` (2 alterados)
  - Estimativa: ~90 linhas · 1 bullet · 3 gates · ~9 min
  - Verification:
    - Run:
      - **Gate 1:** `grep -nE 'V1|1\.18\.|1\.19\.|opencode[[:space:]]+(web|db|upgrade)|opencode_web|opencode_tailscale|cloudflare|tailscale|OPENCODE_PORT|SESSION_CONTEXT_20260618|opencode-v2-facts' AI_HANDOVER.md docs/MULTI_AGENT_ORCHESTRATION.md` → sem saída.
      - **Gate 2:** `wc -l AI_HANDOVER.md docs/MULTI_AGENT_ORCHESTRATION.md` → nenhum arquivo zerado.
      - **Gate 3:** `npm run lint:docs` → `Summary: 0 issues in 0 files`.
    - Expected: históricos de orquestração legíveis e V2-only.

### T09B — Excluir documentação e plano históricos V1

- [x] T09B: Excluir integralmente `docs/SESSION_CONTEXT_20260618.md` (124 ocorrências), `docs/opencode-v2-facts-20261109.md` (63, é um comparativo V1→V2) e `.opencode/plans/archive/20261005_1338_resolver-dividas-agentes-docs.md` (19), sem criar substitutos — histórico permanece no git. – Concluído em [01/12/2026:13:04]
  - Acceptance: Given os três arquivos são majoritariamente V1; When excluídos; Then `test ! -e` vale para cada um e nenhum novo arquivo histórico é criado.
  - Files: `docs/SESSION_CONTEXT_20260618.md`, `docs/opencode-v2-facts-20261109.md`, `.opencode/plans/archive/20261005_1338_resolver-dividas-agentes-docs.md` (excluídos)
  - Estimativa: ~10 linhas · 1 bullet · 3 gates · ~3 min
  - Verification:
    - Run:
      - **Gate 1:** `test ! -e docs/SESSION_CONTEXT_20260618.md` → RC=0.
      - **Gate 2:** `test ! -e docs/opencode-v2-facts-20261109.md` → RC=0.
      - **Gate 3:** `test ! -e .opencode/plans/archive/20261005_1338_resolver-dividas-agentes-docs.md` → RC=0.
    - Expected: documentação morta removida sem perda de decision records ativos. **Guarda anti-referências-órfãs (FIND-001 High do review da T07) NÃO fica aqui**: nesta posição o grep pegaria refs ainda presentes no plano antigo e no índice (T13/T13B rodam DEPOIS), correria com T10 (stop canônico e ADR-009 em paralelo) e falharia no órfão permanente de `docs/decisions/ADR-008-adicao-skills-upstream.md` — movida para o Gate 3 da T13B (escopo integral, sem `--exclude-dir=plans`), com garantias upstream em T08/T09/T10/T13.

### T10 — Reescrever ADR-009, acesso SSH e comentário órfão do stop canônico

- [x] T10: Reescrever `docs/decisions/ADR-009-stop-script-limpeza-orfaos-zumbis.md` (8 ocorrências V1) de forma genérica sobre stop/limpeza de órfãos e zumbis, incluindo a remoção do link `[SESSION_CONTEXT_20260618.md](../SESSION_CONTEXT_20260618.md)` na seção Related (linha 57 — doc excluída integralmente na T09B; substituir por citação mínima ao histórico no git, como o padrão da linha 58 do próprio ADR); ajustar `docs/termux/ssh-sftp-access.md` para as variáveis/aliases remanescentes (`NTFY_TOPIC`, `SSH_PORT`, `PROJECT_DIR`, `termux_ssh`) e reescrever o comentário das linhas 12–13 de `bin/opencode-tunnel-stop.sh`, que cita `docs/opencode-v2-facts-20261109.md` (excluída integralmente na T09B) — manter apenas o fato medido, sem citar o doc (ex.: "MEDIDO na sessão da T15: o SIGTERM no PID do proot NAO propaga para o launcher interno"). – Concluído em [01/12/2026:14:31]
  - Acceptance: Given o ADR e o doc SSH citam V1/canais legados e o stop canônico referencia uma doc excluída na T09B; When reescritos/ajustados; Then a decisão continua registrada, nenhum termo V1 permanece, os aliases SSH estão corretos, nenhuma menção a `opencode-v2-facts` resta no stop e nenhum link para `SESSION_CONTEXT_20260618.md` resta no ADR-009.
  - Files: `docs/decisions/ADR-009-stop-script-limpeza-orfaos-zumbis.md`, `docs/termux/ssh-sftp-access.md`, `bin/opencode-tunnel-stop.sh` (3 alterados)
  - Estimativa: ~60 linhas · 1 bullet · 4 gates · ~8 min
  - Verification:
    - Run:
      - **Gate 1:** `grep -nE 'V1|1\.19\.3|cloudflare|tailscale|opencode_web|opencode_tailscale|OPENCODE_PORT' docs/decisions/ADR-009-stop-script-limpeza-orfaos-zumbis.md docs/termux/ssh-sftp-access.md` → sem saída.
      - **Gate 2:** `grep -cE 'service stop|is_zombie|kill_graceful|service\.json' docs/decisions/ADR-009-stop-script-limpeza-orfaos-zumbis.md` → valor ≥ 4.
      - **Gate 3:** `npm run lint:docs` → `Summary: 0 issues in 0 files`.
      - **Gate 4:** `grep -nE 'opencode-v2-facts|SESSION_CONTEXT_20260618' bin/opencode-tunnel-stop.sh docs/decisions/ADR-009-stop-script-limpeza-orfaos-zumbis.md` → sem saída **e** `bash -n bin/opencode-tunnel-stop.sh` → RC=0 (nenhuma referência órfã aos docs excluídos na T09B no stop canônico e no ADR-009).
    - Expected: decisão preservada, documentação V2-only, stop canônico e ADR-009 sem referência órfã.

### T13 — Redactar plano antigo (primeira metade), índice e notas de migração

- [x] T13: Nas linhas 1–600 de `.opencode/plans/20261022_1023_migracao-opencode-2.0.md`, marcar T18 como concluída/pronta para commit, T19 como concluída após T06 e T17 como dispensada, removendo os termos V1 dessa faixa; atualizar `.opencode/plans/README.md` com o novo plano ativo e remover a linha do plano arquivado `20261005_1338_resolver-dividas-agentes-docs.md` (excluído em T09B — referência órfã no índice); limpar `docs/opencode-v2-migration-notes.md` (34 ocorrências). – Concluído em [01/12/2026:17:35]
  - Acceptance: Given a primeira metade do plano antigo e as notas registram V1/T19 pendente e o índice referencia o plano arquivado excluído em T09B; When ajustadas; Then nenhum termo V1 permanece na faixa 1–600 nem no índice/notas, o índice aponta o novo plano e não referencia mais o plano arquivado.
  - Files: `.opencode/plans/20261022_1023_migracao-opencode-2.0.md`, `.opencode/plans/README.md`, `docs/opencode-v2-migration-notes.md` (3 alterados)
  - Estimativa: ~180 linhas · 1 bullet · 4 gates · ~10 min
  - Verification:
    - Run:
      - **Gate 1:** `head -n 600 .opencode/plans/20261022_1023_migracao-opencode-2.0.md | grep -E 'V1|1\.18\.|1\.19\.3|opencode[[:space:]]+(web|db|upgrade|version)|cloudflare|tailscale|opencode_web|opencode_tailscale|opencode-linux-arm64|OPENCODE_PORT|OPENCODE_HOSTNAME|opencode-v2-facts|facts [0-9]\.[0-9]'` → sem saída (FIND-002: a linha 577 do plano antigo tem a citação abreviada `facts 8.2 item 8` — reescrever sem a citação, inlinando o fato, para não bloquear o Gate 3 da T13B).
      - **Gate 2:** `grep -nE 'V1|1\.19\.3|cloudflare|tailscale|opencode[[:space:]]+(web|db)|20261005_1338_resolver-dividas|SESSION_CONTEXT_20260618|opencode-v2-facts' .opencode/plans/README.md docs/opencode-v2-migration-notes.md` → sem saída (índice sem a linha do plano arquivado excluído em T09B e sem refs órfãs aos docs excluídos).
      - **Gate 3:** `grep -n '20261128_0947_adaptar-scripts-v2-remover-canais-legados\.md' .opencode/plans/README.md` → uma linha.
      - **Gate 4:** `git diff --stat -- .opencode/plans/20261022_1023_migracao-opencode-2.0.md` → ainda modificado.
    - Expected: primeira metade do histórico de planejamento coerente e V2-only.

### T13B — Redactar plano antigo (segunda metade) e correções pontuais do review da T13

- [x] T13B: Remover os termos V1 restantes nas linhas 601–1209 de `.opencode/plans/20261022_1023_migracao-opencode-2.0.md` — incluindo as 19 citações `facts §N.N` da faixa e as formas capitalizadas `[Cc]loudflare|[Tt]ailscale` (títulos da seção T17 e nomes do Feature List) que escapavam dos gates case-sensitive — preservando a numeração das tasks e o registro de conclusão de T18/T19; inlinar/remover as 47 citações `facts §N.N` do arquivo INTEGRAL (as 28 da faixa 1–600 escaparam do Gate 1 da T13 porque o padrão não tem `§` — FIND-003 do review da T13, com fix aprovado para execução via esta spec); tornar T19 coerente nas três representações — L918 → `- [x] **Status:** concluído em [28/11/2026:22:12]` (data real da T06 do plano ativo — registro histórico, usar o literal), Feature List L1197 → `"status": "done"` e nota L1174 → "T1–T18 = `done` + T19 = `done` (T06 do plano ativo), T20–T27 = `pending`/obsoletos; **19 done / 8 pending**"; reescrever L14 (Escopo) no estilo da Premissa 4 (L34 do plano antigo) — canais legados dispensados por decisão do usuário em 25/11/2026, `pair --remote`/OpenTunnel como único canal, sem "Tailscale mantido como alternativa" — e redactar a L68 ("O V2 **não** embute Cloudflare" → alinhar com a Premissa 4, "não embute túneis de terceiros", sem a marca); e remover de `docs/decisions/ADR-008-adicao-skills-upstream.md` o link órfão `[SESSION_CONTEXT_20260618.md](../SESSION_CONTEXT_20260618.md)` na seção Related (linha 50 — doc excluída integralmente na T09B; substituir por citação mínima ao histórico no git, sem link e SEM repetir o literal do nome do arquivo — a própria guarda o captura; como o padrão da linha 58 do ADR-009). – Concluído em [02/12/2026:02:39]
  - Acceptance:
    - Given a segunda metade ainda contém termos V1, as 19 citações `facts §` da faixa 601+ e formas capitalizadas `[Cc]loudflare|[Tt]ailscale` (títulos T17, Feature List); When limpos/redactados; Then o Gate 1 (com `[Cc]loudflare|[Tt]ailscale` e `facts §?[0-9]`) não tem saída na faixa 601+ e a numeração das tasks e os registros de conclusão de T18/T19 permanecem.
    - Given as 28 citações `facts §` da faixa 1–600 escaparam do Gate 1 da T13 (padrão sem `§`), T19 está incoerente (L918 `- [ ] pendente`, L1197 `"status": "pending"`, L1174 "18 done / 9 pending") e L14/L68 mantêm canais legados; When todas são inlinadas e as três representações de T19 e L14/L68 são corrigidas; Then nenhuma citação `facts` (com ou sem `§`) resta no arquivo INTEGRAL, T19 está coerente nas três representações com a data `[28/11/2026:22:12]` e L14 segue o registro de 25/11/2026 (OpenTunnel único canal) sem "Tailscale mantido como alternativa".
    - Given o ADR-008 linka a doc excluída na T09B; When o link órfão é substituído por citação mínima ao git; Then o ADR-008 não referencia mais a doc excluída e o Gate 3 (case-insensitive, estendido com `facts §?[0-9]`, com as exclusões existentes de `run-opentunnel.sh`/`limpar-opencode.sh` mantidas — T14 trata os dois) passa sem saída em todo o repo.
  - Files: `.opencode/plans/20261022_1023_migracao-opencode-2.0.md` (alterado — mesmo arquivo de T13, em sequência), `docs/decisions/ADR-008-adicao-skills-upstream.md` (alterado)
  - Estimativa: ~250 linhas · 3 bullets · 3 gates · ~10 min (faixa 601+ + 47 inlinações `§` + 3 fixes pontuais; 250 ≤ 400 — dentro do budget por task, teto 2× de 800 nem alcançado)
  - Verification:
    - Run:
      - **Gate 1:** `tail -n +601 .opencode/plans/20261022_1023_migracao-opencode-2.0.md | grep -nE 'V1|1\.18\.|1\.19\.3|opencode[[:space:]]+(web|db|upgrade|version)|[Cc]loudflare|[Tt]ailscale|opencode_web|opencode_tailscale|OPENCODE_PORT|OPENCODE_HOSTNAME|opencode-linux-arm64|opencode-v2-facts|facts §?[0-9]'` → sem saída (case-insensitive para os canais — captura as formas capitalizadas dos títulos T17/nomes do Feature List; `facts §?[0-9]` captura as 19 variantes `§` da faixa — FIND-003 do review da T13).
      - **Gate 2:** `git diff --stat -- .opencode/plans/20261022_1023_migracao-opencode-2.0.md` → ainda lista o arquivo.
      - **Gate 3:** `grep -RInEi 'opencode-v2-facts|facts §?[0-9]|SESSION_CONTEXT_20260618|20261005_1338_resolver-dividas' --exclude-dir=.git --exclude-dir=node_modules --exclude-dir=skills --exclude-dir=agents --exclude=20261128_0947_adaptar-scripts-v2-remover-canais-legados.md --exclude=run-opentunnel.sh --exclude=limpar-opencode.sh .` → sem saída (guarda anti-referências-órfãs aos três itens excluídos na T09B — FIND-001 High do review da T07; movida da T09B, onde seria inexecutável: plano antigo e índice ainda não limpos e corrida com T10. Aqui T09B/T10/T13 já finalizaram e os resíduos conhecidos — plano antigo, índice, ADR-008, ADR-009, stop canônico, README, AI_HANDOVER, MULTI_AGENT_ORCHESTRATION — foram tratados por T08/T09/T10/T13/T13B. **FIND-002 (review da T07B) + FIND-003 (review da T13):** o padrão vira `facts §?[0-9]` e case-insensitive (`i`) — as 28 variantes `§` da faixa 1–600 escapavam porque o Gate 1 da T13 não tem `§`; `run-opentunnel.sh` (15 citações `facts`) e `bin/limpar-opencode.sh` (3) ficam EXCLUÍDOS temporariamente nesta posição porque suas citações só são reescritas no fluxo pré-varredura da T14 — a defesa final SEM essas exclusões é o Gate 1 da T14).
    - Expected: plano antigo integralmente V2-only e sem citações `facts` (faixas 1–600 e 601+, qualquer forma), T19 coerente nas três representações, L14/L68 sem canais legados como alternativa, ADR-008 sem link órfão e nenhuma referência residual aos docs/plano excluídos em T09B em todo o repo.

### T12 — Excluir documentação do canal legado `docs/tailscale/`

- [x] T12: Excluir integralmente `docs/tailscale/README.md` após T13B ter removido as referências do plano antigo e do índice. – Concluído em [02/12/2026:17:34]
  - Acceptance: Given o README ainda referencia `docs/cloudflare/quick-tunnel.md` e é o maior foco de menções (43); When excluído; Then `test ! -e` vale e nenhuma referência residual permanece fora deste plano.
  - Files: `docs/tailscale/README.md` (excluído)
  - Estimativa: ~10 linhas · 1 bullet · 2 gates · ~3 min
  - Verification:
    - Run:
      - **Gate 1:** `test ! -e docs/tailscale/README.md` → RC=0.
      - **Gate 2:** `grep -RInE 'docs/tailscale|tailscale|ts\.net' --exclude-dir=.git --exclude-dir=node_modules --exclude-dir=skills --exclude-dir=agents --exclude=20261128_0947_adaptar-scripts-v2-remover-canais-legados.md .` → sem saída.
    - Expected: pasta sem conteúdo e sem referências.

### T11 — Excluir documentação do canal legado `docs/cloudflare/`

- [x] T11: Excluir os quatro arquivos de `docs/cloudflare/` (`config-file.md`, `downloads.md`, `quick-tunnel.md`, `run-parameters.md`), agora sem links residuais porque T12 removeu `docs/tailscale/README.md`. – Concluído em [02/12/2026:18:48]
  - Acceptance: Given a pasta contém quatro documentos mortos; When excluída; Then `test ! -d docs/cloudflare` vale e nenhum `docs/cloudflare/` permanece no repo fora deste plano.
  - Files: `docs/cloudflare/config-file.md`, `docs/cloudflare/downloads.md`, `docs/cloudflare/quick-tunnel.md`, `docs/cloudflare/run-parameters.md` (excluídos)
  - Estimativa: ~10 linhas · 1 bullet · 2 gates · ~3 min
  - Verification:
    - Run:
      - **Gate 1:** `test ! -d docs/cloudflare` → RC=0.
      - **Gate 2:** `grep -RInE 'docs/cloudflare/' --exclude-dir=.git --exclude-dir=node_modules --exclude-dir=skills --exclude-dir=agents --exclude=20261128_0947_adaptar-scripts-v2-remover-canais-legados.md .` → sem saída.
    - Expected: documentação removida sem links órfãos.

### T14 — Varredura final, revisão e delegação de commit

- [x] T14: Antes da varredura final, remover o `node_modules` órfão de `.opencode/` (vestígio físico V1 não versionado — 62 MB, 24 pacotes, `@opencode-ai/plugin@1.17.9` e `@opencode-ai/sdk@1.17.9`; invisível à varredura porque os greps excluem `node_modules`), regravar `.config/opencode/opencode-version.txt` com o semver resolvido por `npm view @opencode/cli@latest version` na execução (mesma fonte do setup — nunca literal congelado; o snapshot 2.4.2 de 28/11 ficou defasado frente ao lock/registry 2.4.3) e reescrever SEM a citação as referências abreviadas `(facts N.N)` à `docs/opencode-v2-facts-20261109.md` (excluída integralmente na T09B): contagem verificada por grep — 15 menções em `run-opentunnel.sh` (14 na forma `facts N.N`, linhas 33, 38, 59, 89, 113, 116, 580, 724, 860, 1109, 1425, 1453, 1523, 1620, mais a variante `facts §4.7` na linha 731) e 3 em `bin/limpar-opencode.sh` (linhas 90, 114, 179) — os fatos medidos já estão autosscontidos no texto dos comentários: inlinar sem a citação (como a T07 fez em `AGENTS.md`), editando SOMENTE linhas de comentário, sem tocar em nenhuma linha de lógica; avaliar se `@opencode/plugin`+`@opencode/sdk` permanecem (não há plugin custom ainda) ou viram follow-up de remoção (nota histórica da T06B); então executar varredura única de todos os termos V1, validar sintaxe dos scripts restantes, rodar `npm run lint:docs`, conferir o diff consolidado e delegar revisão e commit — sem que o task-planner implemente ou commite. – Concluído em [02/12/2026:23:06]
  - Acceptance:
    - Given todas as tasks anteriores concluídas; When a varredura passa; Then zero ocorrências de V1 fora das exclusões documentadas, todos os scripts passam em `bash -n`, lint limpo e revisão/commit delegados a `code-review`/`git-commit`.
    - Given `.opencode/node_modules/` é vestígio físico V1 não versionado (62 MB, 24 pacotes, `@opencode-ai/plugin@1.17.9` e `@opencode-ai/sdk@1.17.9`) invisível à varredura porque os greps excluem `node_modules`; When removido antes da varredura final; Then `test ! -d .opencode/node_modules` → RC=0 e `.opencode/plans/` permanece intacto.
    - Given `.config/opencode/opencode-version.txt` registra 2.4.2 (snapshot de 28/11) enquanto o lock/registry estão em 2.4.3; When o semver é regravado com o valor de `npm view @opencode/cli@latest version` resolvido na execução (mesma fonte do setup); Then o conteúdo casa com `^[0-9]+\.[0-9]+\.[0-9]+$` e é igual ao semver resolvido — nunca literal congelado.
    - Given a nota histórica da T06B (`@opencode/sdk` é dependência direta porque o plugin 2.x não depende mais do SDK — lockstep real é de release); When avaliado na execução da T14; Then fica registrado se `@opencode/plugin`+`@opencode/sdk` permanecem (não há plugin custom ainda) ou viram follow-up de remoção.
    - Given `run-opentunnel.sh` contém 15 citações `facts` (14 na forma `facts N.N` — linhas 33, 38, 59, 89, 113, 116, 580, 724, 860, 1109, 1425, 1453, 1523, 1620 — e 1 variante `facts §4.7` na linha 731) e `bin/limpar-opencode.sh` contém 3 (linhas 90, 114, 179), todas apontando para a doc excluída integralmente na T09B; When os comentários são reescritos sem a citação, inlinando o fato medido e sem tocar na lógica; Then `grep -nE 'facts' run-opentunnel.sh bin/limpar-opencode.sh` → sem saída, `bash -n` passa nos dois (Gate 2) e o Gate 1 estendido com `facts [0-9]\.[0-9]` não é bloqueado (FIND-002 do review da T07B).
  - Files: `.config/opencode/opencode-version.txt` (alterado), `run-opentunnel.sh` (alterado — somente comentários `facts`, sem lógica), `bin/limpar-opencode.sh` (alterado — somente comentários `facts`, sem lógica), `.opencode/node_modules/` (removido — não versionado, sem entrada no `git diff`)
  - Estimativa: ~70 linhas · 5 bullets · 5 gates · ~10 min
  - Verification:
    - Run:
      - **Gate 1:** `grep -RInE 'opencode[[:space:]]+(web|db|upgrade|version)|opencode_web(_stop)?|opencode_tailscale(_stop)?|opencode-(web|tailscale)(-stop)?|1\.19\.3|1\.18\.[0-9]+|1\.17\.9|opencode-linux-arm64|"@opencode-ai/plugin"[[:space:]]*:[[:space:]]*"[\^~]?1\.|cloudflared|trycloudflare|cloudflare|tailscale|ts\.net|OPENCODE_PORT|OPENCODE_HOSTNAME|TAILSCALE_SERVE_HTTP|V1[[:space:]]|getifaddrs|opencode-v2-facts|facts [0-9]\.[0-9]|SESSION_CONTEXT_20260618|20261005_1338_resolver-dividas' --exclude-dir=.git --exclude-dir=node_modules --exclude-dir=skills --exclude-dir=agents --exclude=package-lock.json --exclude=20261128_0947_adaptar-scripts-v2-remover-canais-legados.md .` → sem saída **exceto a negação documentada em `AGENTS.md:177`** (OBS-001 do review da T07B: a linha 177 é a negação intencional "Nenhum pacote `opencode-linux-arm64` e nenhum binário de túnel externo..." — doc de dependências escrita pela T07; a menção é proibitiva, não residual, e nenhuma task é dona da linha; a exceção é documentada aqui e na seção "Fora", com o padrão do grep e as exclusões de arquivo inalterados) (defesa final anti-órfãs: os três nomes excluídos na T09B, já cobertos pelo Gate 3 da T13B; **FIND-002 do review da T07B:** a forma abreviada `facts [0-9]\.[0-9]` entra no padrão SEM exclusões de arquivo — valida que o fluxo pré-varredura limpou as citações de `run-opentunnel.sh` e `bin/limpar-opencode.sh`).
      - **Gate 2:** `for f in run-opentunnel.sh bin/opencode-tunnel.sh bin/opencode-tunnel-stop.sh bin/limpar-opencode.sh scripts/setup.sh shell/aliases.sh; do bash -n "$f" || exit 1; done` → RC=0.
      - **Gate 3:** `npm run lint:docs` → `Summary: 0 issues in 0 files`.
      - **Gate 4:** `git diff --stat` → apenas arquivos do escopo; sem remoção de `auth.json`/`account.json`.
      - **Gate 5:** `test ! -d .opencode/node_modules && grep -qE '^[0-9]+\.[0-9]+\.[0-9]+$' .config/opencode/opencode-version.txt && [ "$(cat .config/opencode/opencode-version.txt)" = "$(npm view @opencode/cli@latest version)" ]` → RC=0 (limpeza do `node_modules` órfão antes da varredura + semver regravado igual ao `@latest` resolvido — mesma fonte do setup).
      - **Registro (não gate):** `npm run test:secrets` (baseline 118 PASS / 2 FAIL) sem exigir RC=0.
    - Expected: workspace V2-only e sem vestígio físico V1, comentários do launcher e do limpar sem nenhuma citação `facts` (fatos inlinados — FIND-002), semver de auditoria igual ao `@latest` resolvido, avaliação plugin+SDK registrada, revisão feita e commit delegado.

## Checkpoints

### Checkpoint 1: scripts e ambiente limpos (após T06C)
- Verificar: T01–T06C concluídos; launcher, wrapper, stop, setup e dependências sem V1.
- Validação: gates de T01, T03B, T05, T06, T06B e T06C.

### Checkpoint 2: documentação principal V2 (após T08)
- Verificar: `AGENTS.md` e `README.md` integralmente V2-only.
- Validação: gates de T07/T07B/T08 e `npm run lint:docs`.

### Checkpoint 3: históricos e decisões (após T10)
- Verificar: T09, T09B e T10 concluídos; docs históricas excluídas e ADR genérico.
- Validação: gates de T09/T09B/T10.

### Checkpoint 4: plano antigo e docs externas (após T11)
- Verificar: T13, T13B, T12 e T11 concluídos; índice e plano antigo coerentes.
- Validação: gates de T13/T13B/T12/T11; ordem `T12 → T11` respeitada.

### Checkpoint Final: todas as tasks concluídas (após T14)
- Verificar: varredura final sem ocorrências, sintaxe OK, diff dentro do escopo.
- Validação: cinco gates de T14 + revisão `code-review` e delegação de `git-commit`.

## Riscos

| Risco | Probabilidade | Impacto | Mitigação |
|-------|--------------|---------|-----------|
| Regressão em `bin/limpar-opencode.sh` e `run-opentunnel.sh` (arquivos grandes, lógica de posse/DB/segredo) | Média | Alto | T01/T03B limitam-se a texto e à porta V1; `bash -n`, marcadores canônicos e revisão `code-review` obrigatória. |
| A remoção da lógica de colisão de porta mudar comportamento do launcher | Média | Médio | T03B valida `service start`, `pair --remote --yes`, `trap cleanup` e a proibição de `pkill -f` amplo após a edição. |
| Pacote do plugin V2 renomeado (`@opencode/plugin`) e versão não resolver no ambiente proot | Média | Médio | T06B usa o pacote renomeado com versão re-resolvida na execução (baseline `@opencode/plugin` 2.4.2, lockstep com `@opencode/cli`/`@opencode/sdk`), alinhada a `opencode-version.txt`, e confere plugin/SDK no lock; sem literal congelado. |
| Falso positivo/varredura incompleta (skills upstream, hashes `integrity`, `pkill wget`) | Alta | Médio | Exclusões explícitas em T14 e decisões documentadas em "Fora"; gates dedicados cobrem os lockfiles. |
| `npm run lint:docs` quebrar por links órfãos após exclusões | Média | Médio | Rodar em T07, T07B, T08, T09, T10 e T14; baseline `Summary: 0 issues in 0 files`. |
| Conflito com os dois arquivos pré-existentes no working tree | Baixa | Alto | Proibido `checkout`/`stash`/`reset`; T01 e T13/T13B preservam e ajustam; T14 confere `git diff --stat`. |
| `.opencode/node_modules/` órfão (vestígio físico V1 não versionado) escapar da varredura final | Média | Baixo | T14 remove o diretório antes da varredura (FIND-001 Medium do review da T06C) e valida com `test ! -d` no Gate 5. |

## Verificação Final

1. `git status --short` — alterações apenas do escopo; nada commitado antes da delegação em T14.
2. Gate 1 da T14 (grep V1 amplo com exclusões documentadas) — zero saídas.
3. `for f in run-opentunnel.sh bin/opencode-tunnel.sh bin/opencode-tunnel-stop.sh bin/limpar-opencode.sh scripts/setup.sh shell/aliases.sh; do bash -n "$f" || exit 1; done` — RC=0.
4. `npm run lint:docs` — `Summary: 0 issues in 0 files`.
5. `git diff --stat` — coerente com as Tasks; sem remoção de `auth.json`/`account.json`.
6. Gate 5 da T14 (espelho dos novos checks) — `test ! -d .opencode/node_modules` → RC=0 e `.config/opencode/opencode-version.txt` igual ao semver resolvido por `npm view @opencode/cli@latest version` (nunca literal congelado).
7. `npm run test:secrets` — apenas registro do baseline (118 PASS / 2 FAIL), sem bloqueio.
8. Delegar a `code-review` a revisão individual/consolidada e a `git-commit` o commit semântico em `feature/migracao-opencode-v2`.

> **Nota de papéis:** task-planner não implementa, não revisa código e não commita. `dev` executa as tasks; `code-review` revisa; `git-commit` cria o commit.

## Follow-ups (pós-build)

- **FU-01 — Revisar permissões git do agente `dev`**: o agente precisa de comandos git de CONSULTA (status, log, diff, show, ls-files, ls-tree, rev-parse, leitura de branch) mas NÃO pode executar mutações: commit, merge, push, PR, tag, checkout, reset, stash, rebase. Motivação registrada neste build: na T03 o `git rm` foi bloqueado pela política e o dev precisou de fallback `rm`; mutações git devem permanecer exclusivas do agente `git-commit`. Escopo futuro: `.config/opencode/agents/dev.md` e permissões em `opencode.json` (projeto/global). FORA do escopo deste plano — executar em sessão futura.

## Feature List

```json
{
  "features": [
    {"id": 1, "name": "T01 — Remover todo o V1 de bin/limpar-opencode.sh (fecha T18)", "status": "done", "acceptance": ["Given a reescrita da T18 está no working tree mas não commitada e contém 43 termos V1; When todos são removidos/reescritos sem alterar a lógica; Then `bash -n` passa, `opencode db` não é chamado, `service stop`/`service.json`/`auth.json`/`account.json`/`stats` permanecem e o arquivo continua modificado no `git diff`.", "Given 4 ocorrências de `opencode_web_stop` em texto/comandos; When substituídas por `opencode_tunnel_stop` ou removidas quando históricas; Then nenhuma ocorrência de `opencode_web(_stop)?` permanece no arquivo e o Gate 1 da T14 não é bloqueado."]},
    {"id": 2, "name": "T02 — Limpar aliases e variáveis V1", "status": "done", "acceptance": ["Given aliases/variáveis/comentários V1 ainda presentes; When removidos; Then nenhum termo V1 resta nos três arquivos e todos os nomes preservados continuam com os valores originais."]},
    {"id": 3, "name": "T03 — Excluir launchers legados", "status": "done", "acceptance": ["Given os dois launchers legados existem; When excluídos; Then `test ! -e` vale para ambos e nenhum outro launcher V1 permanece na raiz."]},
    {"id": 4, "name": "T03B — Remover o V1 de run-opentunnel.sh", "status": "done", "acceptance": ["Given o launcher contém 14 termos V1 e lógica de colisão com a porta do V1; When removidos sem tocar na lógica V2; Then `bash -n` passa, nenhum termo V1 permanece e todos os marcadores canônicos continuam presentes."]},
    {"id": 5, "name": "T04 — Excluir wrappers legados", "status": "done", "acceptance": ["Given os wrappers legados existem; When excluídos; Then nenhum wrapper quebrado permanece e o wrapper canônico retém `disown`, PID e `exec`."]},
    {"id": 6, "name": "T05 — Excluir stops legados e limpar o stop canônico", "status": "done", "acceptance": ["Given stops legados e comentários V1 no stop canônico; When excluídos/limpos; Then `test ! -e` vale para os dois stops, `bash -n` passa no canônico e toda a lógica de zumbis/Termux permanece."]},
    {"id": 7, "name": "T06 — Concluir T19: setup V2 e versionamento", "status": "done", "acceptance": ["Given o setup ainda trata canais V1 e o arquivo de versão não existe; When migrado; Then nenhum termo V1 permanece, `bash -n` passa, `OPENCODE_CONFIG` é absoluto e o semver gravado é o resolvido por `@latest`."]},
    {"id": 8, "name": "T06B — Migrar dependência de plugin para o pacote renomeado @opencode/plugin (V2)", "status": "done", "acceptance": ["Given o plugin global está fixado no pacote antigo `@opencode-ai/plugin` 1.19.3; When o pacote é trocado para o renomeado `@opencode/plugin` em 2.x e o lock é regenerado; Then nenhuma entrada V1 de plugin/SDK (nome antigo `@opencode-ai/(plugin|sdk)` ou nome novo em 1.x) permanece nos dois arquivos, o SDK no lock é `@opencode/sdk` em 2.x coerente com o plugin e o lock corresponde ao `package.json`."]},
    {"id": 9, "name": "T06C — Excluir config local órfã de plugin V1", "status": "done", "acceptance": ["Given os dois arquivos fixam plugin/SDK 1.17.9; When excluídos; Then `test ! -e` vale para ambos e `.opencode/plans/` e `.opencode/.gitignore` permanecem intactos."]},
    {"id": 10, "name": "T07 — Reescrever AGENTS.md (parte 1)", "status": "done", "acceptance": ["Given essas seções descrevem `run-cloudflare-tunnel.sh`, `opencode_web`, `OPENCODE_PORT`; When reescritas; Then nenhum termo V1 permanece na faixa 1–180 e os comandos listados existem no working tree."]},
    {"id": 11, "name": "T07B — Reescrever AGENTS.md (parte 2)", "status": "done", "acceptance": ["Given a segunda metade contém dezenas de versões V1 e referências a docs excluídas; When limpa; Then nenhum termo V1 resta na faixa 181+ e nenhum link aponta para arquivos removidos."]},
    {"id": 12, "name": "T08 — Reescrever README.md para V2", "status": "done", "acceptance": ["Given o README ensina comandos V1 e canais removidos e referencia a doc excluída na T09B; When reescrito; Then nenhum termo V1 permanece, nenhuma referência a `docs/SESSION_CONTEXT_20260618.md` resta e todo comando/arquivo citado existe no working tree."]},
    {"id": 13, "name": "T09 — Limpar AI_HANDOVER.md e MULTI_AGENT_ORCHESTRATION.md", "status": "done", "acceptance": ["Given os dois documentos descrevem comandos/versões V1 e referenciam a doc excluída na T09B; When limpos; Then nenhum termo V1 permanece, nenhuma referência a `docs/SESSION_CONTEXT_20260618.md` resta, nenhum arquivo fica zerado e a seção 9.5 de permissões continua legível."]},
    {"id": 14, "name": "T09B — Excluir documentação e plano históricos V1", "status": "done", "acceptance": ["Given os três arquivos são majoritariamente V1; When excluídos; Then `test ! -e` vale para cada um e nenhum novo arquivo histórico é criado."]},
    {"id": 15, "name": "T10 — Reescrever ADR-009, acesso SSH e comentário órfão do stop canônico", "status": "done", "acceptance": ["Given o ADR e o doc SSH citam V1/canais legados, o stop canônico referencia uma doc excluída na T09B e o ADR-009 linka `SESSION_CONTEXT_20260618.md` na seção Related; When reescritos/ajustados; Then a decisão continua registrada, nenhum termo V1 permanece, os aliases SSH estão corretos, nenhuma menção a `opencode-v2-facts` resta em `bin/opencode-tunnel-stop.sh` e nenhum link para `SESSION_CONTEXT_20260618.md` resta no ADR-009."]},
    {"id": 16, "name": "T13 — Redactar plano antigo (primeira metade), índice e notas", "status": "done", "acceptance": ["Given a primeira metade do plano antigo e as notas registram V1/T19 pendente e o índice referencia o plano arquivado excluído em T09B; When ajustadas; Then nenhum termo V1 permanece na faixa 1–600 nem no índice/notas, o índice aponta o novo plano e não referencia mais o plano arquivado."]},
    {"id": 17, "name": "T13B — Redactar plano antigo (segunda metade), corrigir ADR-008 e guardar anti-órfãs", "status": "done", "acceptance": ["Given a segunda metade ainda contém dezenas de versões/comandos V1 e o ADR-008 linka a doc excluída na T09B; When limpos; Then nenhum termo V1 permanece na faixa 601+, o plano antigo continua legível e modificado no `git diff`, o ADR-008 não referencia mais a doc excluída e o Gate 3 (guarda anti-órfãs movida da T09B) passa sem saída em todo o repo."]},
    {"id": 18, "name": "T12 — Excluir documentação do canal legado docs/tailscale/", "status": "done", "acceptance": ["Given o README ainda referencia `docs/cloudflare/quick-tunnel.md` e é o maior foco de menções (43); When excluído; Then `test ! -e` vale e nenhuma referência residual permanece fora deste plano."]},
    {"id": 19, "name": "T11 — Excluir documentação do canal legado docs/cloudflare/", "status": "done", "acceptance": ["Given a pasta contém quatro documentos mortos; When excluída; Then `test ! -d docs/cloudflare` vale e nenhum `docs/cloudflare/` permanece no repo fora deste plano."]},
    {"id": 20, "name": "T14 — Limpeza do node_modules órfão, regravação do semver de auditoria, reescrita das citações facts N.N (launcher + limpar), varredura final, revisão e delegação de commit", "status": "done", "acceptance": ["Given todas as tasks anteriores concluídas; When a varredura passa; Then zero ocorrências de V1 fora das exclusões documentadas, exceto a negação documentada em `AGENTS.md:177` (OBS-001 do review da T07B), todos os scripts passam em `bash -n`, lint limpo e revisão/commit delegados a `code-review`/`git-commit`.", "Given `.opencode/node_modules/` é vestígio físico V1 não versionado (62 MB, 24 pacotes, `@opencode-ai/plugin@1.17.9` e `@opencode-ai/sdk@1.17.9`) invisível à varredura porque os greps excluem `node_modules`; When removido antes da varredura final; Then `test ! -d .opencode/node_modules` → RC=0 e `.opencode/plans/` permanece intacto.", "Given `.config/opencode/opencode-version.txt` registra 2.4.2 (snapshot de 28/11) enquanto o lock/registry estão em 2.4.3; When o semver é regravado com o valor de `npm view @opencode/cli@latest version` resolvido na execução (mesma fonte do setup); Then o conteúdo casa com `^[0-9]+\\.[0-9]+\\.[0-9]+$` e é igual ao semver resolvido — nunca literal congelado.", "Given a nota histórica da T06B (`@opencode/sdk` é dependência direta porque o plugin 2.x não depende mais do SDK — lockstep real é de release); When avaliado na execução da T14; Then fica registrado se `@opencode/plugin`+`@opencode/sdk` permanecem (não há plugin custom ainda) ou viram follow-up de remoção.", "Given `run-opentunnel.sh` contém 15 citações `facts` (14 na forma `facts N.N` — linhas 33, 38, 59, 89, 113, 116, 580, 724, 860, 1109, 1425, 1453, 1523, 1620 — e 1 variante `facts §4.7` na linha 731) e `bin/limpar-opencode.sh` contém 3 (linhas 90, 114, 179), todas apontando para a doc excluída integralmente na T09B; When os comentários são reescritos sem a citação, inlinando o fato medido e sem tocar na lógica; Then `grep -nE 'facts' run-opentunnel.sh bin/limpar-opencode.sh` → sem saída, `bash -n` passa nos dois (Gate 2) e o Gate 1 estendido com `facts [0-9]\\.[0-9]` não é bloqueado (FIND-002 do review da T07B).", "Given a guarda final (Gate 1 da T14) cobria apenas as formas com underscore `opencode_web(_stop)?`/`opencode_tailscale(_stop)?`; When o padrão ganha a alternativa com hífen `opencode-(web|tailscale)(-stop)?` (FIND-001 do review da T13B); Then as formas com hífen `opencode-web`, `opencode-tailscale` e `opencode-web-stop` também são capturadas pela varredura final."]}
  ]
}
```
