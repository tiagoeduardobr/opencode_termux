# Plano: Migração OpenCode 1.19.3 → V2 (2.0.32 GA + última estável)

## Objetivo

Migrar o repositório `opencode_termux` e o device Termux/proot que o executa do OpenCode **1.19.3 (V1)** para o **V2** (2.0.32 GA + última estável, side-by-side → cutover), substituindo o canal remoto pelo **OpenTunnel nativo do V2** (`opencode pair --remote`) — com Tailscale mantido como alternativa — e preservando os 50 skills, os 5 agentes e as convenções do repositório, com validação **lado a lado** (sem tocar na instalação V1 até o cutover) e rollback testado.

## Escopo

**Dentro:**

- Instalação do V2 (2.0.32 GA + última estável, side-by-side → cutover), com degradação segura da sessão TUI ativa.
- Conversão de `opencode.json` (projeto) e `.config/opencode/opencode.jsonc` (global) para o schema V2.
- Adaptação de `run-*.sh` (proot), `bin/*.sh` (Termux) e `scripts/setup.sh`: `opencode web` → `opencode serve`, **senha do servidor**, `opencode pair`, `opencode service`.
- Canal remoto: migração do Cloudflare Quick Tunnel para o **OpenTunnel nativo do V2** (`opencode pair --remote`), com Tailscale mantido como alternativa.
- Política de versão: `scripts/setup.sh` resolve `@opencode/cli@latest` no install e **grava a versão resolvida**; nunca `opencode upgrade`/`update` no Termux.
- Mitigação da regressão de skills da 2.2.6 (array `skills` com path relativo + `~`) aplicada no repo.
- Resolução da dependência órfã `@opencode-ai/plugin` em `.config/opencode/package.json` **e** `.opencode/package.json`.
- Backup e migração do DB `~/.local/share/opencode/opencode.db` (~3,3 GB + WAL ~230 MB).
- Atualização de `AGENTS.md`, `README.md`, `docs/MULTI_AGENT_ORCHESTRATION.md`, `AI_HANDOVER.md`, novo ADR e novo SESSION_CONTEXT.
- Testes E2E no device e procedimento de rollback executável.

**Fora:**

- Conversão nativa completa das configs para o schema V2 (segue como follow-up; mantém-se shape V1 compatível).
- Novas capacidades V2 sem equivalente em V1 (ex.: permissões `ask` granulares) — apenas avaliadas, não implantadas.
- Mudanças de produto pendentes no V1 (ex.: Tailwind v4) — não são pré-requisito desta migração.
- Reescrita do conteúdo das 50 skills / 5 agentes — apenas validação de compatibilidade e correções mínima.

## Premissas

1. Escopo completo: CLI/instalação, config, scripts, plugin e docs.
2. Validar o V2 lado a lado antes do cutover; o V1 1.19.3 permanece instalado e funcional como fallback até o corte.
3. Manter shapes V1 de config (dual-compatible V1/V2); conversão nativa V2 fica como follow-up.
4. **Canal remoto = OpenTunnel nativo do V2** (`opencode pair --remote`), **não** Cloudflare Quick Tunnel; o Tailscale permanece como alternativa. O V2 não embute Cloudflare (0 ocorrências de `trycloudflare`/`cloudflared` no binário) — ver `docs/opencode-v2-facts-20261109.md` §5.
5. **Política de versão = sempre a última estável**: o `scripts/setup.sh` resolve `@opencode/cli@latest` no install e **grava a versão resolvida** (fixada explicitamente no install e registrada no repo); nunca `@latest` sem registrar a versão; nunca `opencode upgrade`/`opencode update` no Termux (reinstalariam sem o shim e sem o prefixo isolado).
6. **Mitigação da regressão de skills da 2.2.6 aplicada** no repo: array `skills` com path **relativo** + `~` (fallback absoluto) — ver T13 (a 2.2.6 não desce em diretório que já contém `SKILL.md`; não existe knob de config para scan recursivo) — ver `docs/opencode-v2-facts-20261109.md` §3.
7. A premissa original de reescrever `{action: external_directory, resource: "*", effect: "ask"}` **está errada**: essa regra **NÃO existe** no `opencode.json` deste repo (verificado em 08/11/2026). Não há nada a reescrever; a conversão nativa V2 fica como follow-up da T23.
8. Sem PR: branch local + merge fast-forward em `main`.
9. O usuário aceita mudança no formato das URLs de acesso (V2 exige senha no servidor).

## Contexto factual (consolidado em 10/11/2026)

> **Fonte canônica:** [`docs/opencode-v2-facts-20261109.md`](docs/opencode-v2-facts-20261109.md) — cada afirmação com o comando que a comprova. Este bloco é só o essencial para o leitor rápido; **não** substitui a fonte canônica. Reexecute os comandos antes de usar qualquer valor como base de decisão (PIDs, tamanhos de DB e versões publicadas mudam com o tempo).

### Instalações no device

| Binário | Versão | Origem | Caminho efetivo |
| --- | --- | --- | --- |
| `opencode` (V1, em produção) | 1.19.3 | npm global do Termux (`opencode-linux-arm64`) | `/data/data/com.termux/files/usr/lib/node_modules/opencode-linux-arm64/bin/opencode` |
| `opencode2` (V2 GA) | 2.0.32 | prefixo isolado | `/data/data/com.termux/files/usr/opt/opencode-v2` → `/usr/local/bin/opencode2` |
| `opencode2-latest` (V2 estável) | 2.2.6 | prefixo isolado | `/data/data/com.termux/files/usr/opt/opencode-v2-latest` → `/usr/local/bin/opencode2-latest` |

- `~/.config/opencode` → symlink para `/root/Projetos/opencode_termux/.config/opencode/` (50 skills + 5 agentes); `opencode.json` (projeto) usa shape V1 (`model`, `skills.paths`, `permission.skill`).
- Dependências: `.config/opencode/package.json` → `@opencode-ai/plugin: ^1.19.3`; `.opencode/package.json` → `@opencode-ai/plugin: 1.17.9` (divergente). **Nenhuma fonte de plugin, nenhuma pasta de plugin e nenhuma chave `plugin` nas configs** → dependência órfã nas duas árvores.
- Dados: `~/.local/share/opencode` ≈ 3,4 GB (PoC) → **3,8 GB** em 10/11/2026; `opencode.db` ≈ 3,1 GB (cresce com o uso); WAL ≈ 230 MB.
- `scripts/setup.sh` **não instala** o binário do opencode (apenas `npm install` em `.config/opencode` e imprime a versão detectada).
- **Canal npm volátil:** `latest` já derivou de 2.2.6 (09/11) para **2.2.7** (10/11/2026 10:33Z). Versão-alvo sempre fixada explicitamente no install e registrada; `opencode upgrade`/`update` **não** são usados no Termux.
- Receita de instalação no Termux (shim `os.platform`, `NODE_OPTIONS` escopado, `--force`, dep arm64 explícita): facts §1.3.

### Pontos que mudam o plano

| Tema | Fato essencial | Seção |
| --- | --- | --- |
| Colisão de DB | Sem `OPENCODE_DB`, V2 e V1 resolvem o **mesmo** `~/.local/share/opencode/opencode.db` → `OPENCODE_DB` **sempre prefixado por invocação** (isola o DB, **não** o log) | §6.4 |
| Auth | HTTP **Basic**, usuário fixo `opencode` + senha do servidor; `Bearer` → 401. API JSON sob `/api/*`; fora de `/api/*` → 200 `text/html` (fallback SPA). Health-check = rota conhecida `/api/agent` **+** `content-type: application/json` (status HTTP sozinho não basta) | §6.1–6.2 |
| Service mode | `opencode service start` → daemon em `127.0.0.1:49374` (canal `latest`; `OPENCODE_PORT` ignorado). O daemon faz `process.chdir($HOME)` → cwd `/root` → **o `opencode.json` do projeto nunca é descoberto**: `OPENCODE_CONFIG` com path **absoluto** é obrigatório. Ordem de merge: `global < OPENCODE_CONFIG < project-direct < .opencode/ < OPENCODE_CONFIG_CONTENT`. Senha **só** via `service.json.password` (`OPENCODE_PASSWORD`/`OPENCODE_SERVER_PASSWORD` são ignorados). `service set` tem allowlist de 7 chaves. `OPENCODE_CONFIG_DIR` **não** deve ser usado (move o dir global de config e o `service.json`) | §4.1–4.6 |
| Regressão de skills (2.2.6) | 2.2.6 entrega **83** skills vs 91 do 2.0.32 e 90 do V1: o scanner **não desce** em diretório que já contém `SKILL.md` (perde as 9 referências de `react-native-best-practices/references/`). **Não existe knob de config** para scan recursivo. Mitigação validada: `skills` como **array nativo** com paths **absolutos** → 92 skills, 9/9 restauradas, 0 duplicatas, path inexistente ignorado; a forma array é aceita pelo V1 (normaliza para `{paths, urls}`) | §3 |
| OpenTunnel (canal remoto nativo) | `opencode pair --remote --yes` expõe o serviço em URL pública `https://<route-hex>.<hostname>` + link one-time. SDK `@opentunnel/client` v0.6.1, relay `opentunnel.xyz`, ECDSA P-256, "blind TLS tunnel". Identidade persistida em `~/.local/share/opentunnel/<profile>/` (0600), route estável entre `service stop`/`start`. Já existia na 2.0.32. O V2 **não** embute Cloudflare. Latência: **1,329 s** via relay vs **0,027 s** local (~49×) | §5 |

## Dependências

### Matriz de Dependências

| Tarefa | Depende de | Premissa |
| --- | --- | --- |
| T1 Backup do ambiente V1 | — | Nada precisa existir ainda; é o pré-requisito de tudo |
| T2 Notas de breaking changes (docs) | — | Consolida o levantamento já feito nesta investigação |
| T3 Instalar V2 2.0.32 isolado | T1 | Backup precisa existir antes de tocar em `/usr/bin` e no npm global do Termux |
| T4 PoC V2 isolado | T3, T1 | Binário instalado + backup para testar `OPENCODE_DB` sem tocar no DB real |
| T5 Config global V2 (`opencode.jsonc`) | T2 | Decisões de breaking change documentadas |
| T6 Config do projeto V2 (`opencode.json`) | T2, T5 | Schema e regras de permissão definidos antes do schema do projeto |
| T7 Validar agents + skills no V2 | T4, T5, T6 | V2 rodando com as configs convertidas |
| T8 Instalar a última estável (2.2.6) side-by-side | T3 | Precisa do prefixo isolado e da receita de install já validados na T3 |
| T9 Auditar a CLI 2.2.6 contra a 2.0.32 | T8 | Diff de superfície exige os dois binários instalados |
| T10 PoC do canal OpenTunnel end-to-end | T8 | `pair --remote` exige o binário da última estável e o service mode |
| T11 Investigar o carregamento de config no service mode | T10 | O service mode é o mesmo daemon usado no PoC do OpenTunnel |
| T12 Mitigar a regressão de skills da 2.2.6 | T8 | A regressão só se manifesta na 2.2.6 (83 skills vs 91) |
| T13 Aplicar a mitigação de skills no repositório | T12 | A mitigação precisa estar validada antes de virar config do repo |
| T14 Launcher do proot do canal OpenTunnel (`run-opentunnel.sh`) | T13 | O launcher precisa da config do repo já mitigada (T13) para passar `OPENCODE_CONFIG` **absoluto** ao daemon; o PoC do OpenTunnel (T10) e o carregamento de config do service mode (T11) já estão validados |
| T15 Wrapper Termux (entrega da URL, do pairing link e da senha) (`bin/opencode-tunnel.sh`) | T14 | O wrapper consome o handoff (URL pública + pairing link + senha) gravado pelo launcher |
| T16 Stop scripts (service mode) (`bin/opencode-tunnel-stop.sh`) | T14, T15 | Precisa parar o serviço compartilhado do V2 e limpar o `service.json` sem `pkill -f "opencode web"` |
| T17 Definir o destino dos scripts Cloudflare/Tailscale | — (dispensada) | **Dispensada por decisão do usuário** (25/11/2026): os scripts Cloudflare/Tailscale **permanecem no V1**, sem migração; o OpenTunnel é o **único canal remoto em uso** |
| T18 `bin/limpar-opencode.sh` | T14 | `opencode db` não existe no V2 (confirmado também na 2.2.6 pela T9) |
| T19 `scripts/setup.sh` | T8 | Precisa do novo método de instalação e da política de versão (resolver `@latest` e registrar) |
| T20 Plugin (decisão + limpeza) | T12 | Só decidir após validar o que o V2 espera de plugins |
| T21 Docs principais (`AGENTS.md`, `README.md`) | T14, T15, T16, T18, T19 | Descrevem o comportamento real já implementado (a T17 foi dispensada e **não** é pré-requisito) |
| T22 Docs de orquestração (`MULTI_AGENT_ORCHESTRATION.md`, `AI_HANDOVER.md`) | T12, T21 | Precisam do inventário de agentes/skills validado |
| T23 ADR + índice de ADRs | T21, T22 | Registra as decisões já materializadas |
| T24 Cutover V1→V2 | T8, T13, T14, T15, T16, T19, T20, T21 | Só após tudo validado isolado, mitigado e documentado |
| T25 E2E no device | T24 | Só faz sentido no cutover |
| T26 Rollback testado | T24, T25 | Precisa do cutover feito para poder reverter |
| T27 Índice de planos + SESSION_CONTEXT | T23, T26 | Fechamento documental |

### Pré-requisitos

- Backup completo de `~/.local/share/opencode` (DB + WAL), `~/.config/opencode`, `~/.local/share/opencode/auth.json` e `account.json`.
- ~4 GB livres no `/data/data/com.termux/files/usr` (prefixos isolados do V2: 2.0.32 ≈ 199 MB + 2.2.6 ≈ 243 MB + cópia do DB ≈ 3,3 GB).
- Acesso ao registry npm (`@opencode/cli@2.0.32` e `@opencode/cli@2.2.6` já baixados e validados nos prefixos isolados).
- Sessão TUI ativa identificada: reiniciar o TUI é obrigatório em qualquer fase (o `run-cloudflare-tunnel.sh` é filho do TUI e morre junto).

### Ordem de Implementação

`T1 → T2 → T3 → T4 → T5 → T6 → T7 → T8 → T9 → T10 → T11 → T12 → T13 → (T14 → T15 → T16) , (T18), (T19), (T20) → T21 → T22 → T23 → T24 → T25 → T26 → T27`

**Nota:** a T17 foi **dispensada por decisão do usuário** (25/11/2026) e **não faz parte da sequência de execução** — os scripts Cloudflare/Tailscale permanecem no V1, sem migração; o OpenTunnel é o único canal remoto em uso.

Tarefas paralelizáveis: T19 e T20 podem ser executadas em paralelo após T8/T12; a T18 depende da T14.

## Tasks

### Checkpoint 0: Ambiente seguro e evidência registrada

### T1 — Backup integral do ambiente V1

- [x] **Status:** concluído em [08/11/2026:00:41]
- **Depende de:** —
- **Arquivos:** `/data/data/com.termux/files/usr/tmp/opencode-v1-backup-20261108_0017/` (+ cópia durável em `/root/backups/opencode-v1-backup-20261108_0017/`)
- **Complexidade:** média

**Acceptance (Given/When/Then):**

- Given o V1 rodando com ~3,1 GB de `opencode.db` em `~/.local/share/opencode/`, When a T1 é executada, Then existe uma cópia verbatim de `opencode.db`, `opencode.db-wal`, `opencode.db-shm`, `auth.json` e `account.json` num diretório de backup com checksum SHA-256 registrado.
- Given o diretório global `~/.config/opencode` (symlink para o repo), When a T1 é executada, Then existe um tarball do conteúdo resolvido de `.config/opencode/` (skills + agents + jsonc + package.json), sem seguir o symlink como link.

**Verification:**

- **Run:** `ls -lh /data/data/com.termux/files/usr/tmp/opencode-v1-backup-*/ && sha256sum /data/data/com.termux/files/usr/tmp/opencode-v1-backup-*/opencode.db | tee /data/data/com.termux/files/usr/tmp/opencode-v1-backup-*/opencode.db.sha256`
- **Expected:** arquivos `opencode.db` (~3,1 GB / 3.268.820.992 B), `opencode.db-wal` (~230 MB), `auth.json`, `account.json`, `config.tar.gz` presentes; checksum SHA-256 impresso e o arquivo `opencode.db.sha256` criado no diretório de backup.

### T2 — Consolidar as notas de breaking changes V1→V2

- [x] **Status:** concluído em [08/11/2026:01:42]
- **Depende de:** —
- **Arquivos:** `docs/opencode-v2-migration-notes.md` (novo)
- **Complexidade:** baixa

**Acceptance (Given/When/Then):**

- Given o levantamento empirico já feito (CLI, auth, DB, serviço compartilhado), When a T2 é executada, Then `docs/opencode-v2-migration-notes.md` documenta, com o comando que comprova cada um: remoção de `web`/`db`, `debug agent`→`debug agents`, API em `/api/*`, Basic auth `opencode:<senha>`, `OPENCODE_PASSWORD`, colisão de DB `opencode.db` nos 3 canais, autostart do `serve --service` e o fato de `latest` = 2.2.6 (2.1.3 em 22/10/2026).
- Given a nota de migração, When um leitor sem contexto busca "como o V2 exige senha do servidor", Then encontra a resposta com o trecho de código-fonte extraído do binário que a comprova.

**Verification:**

- **Run:** `grep -nE "OPENCODE_PASSWORD|opencode\.db|/api/|debug agents|2\.1\.3" docs/opencode-v2-migration-notes.md`
- **Expected:** pelo menos 8 linhas correspondentes, uma por item de breaking change, todas com o comando de verificação associado.

### T3 — Instalar o V2 2.0.32 em prefixo isolado (sem colisão com o V1)

- [x] **Status:** concluído em [08/11/2026:11:44]
- **Depende de:** T1
- **Arquivos:** `/data/data/com.termux/files/usr/opt/opencode-v2/` (novo, fora do repo); `/usr/local/bin/opencode2` (symlink no proot)
- **Complexidade:** média

**Acceptance (Given/When/Then):**

- Given o V1 instalado em `/data/data/com.termux/files/usr/lib/node_modules/opencode-linux-arm64` com bin `opencode`, When a T3 é executada, Then `opencode --version` continua retornando `1.19.3` e `opencode2 --version` retorna `2.0.32`, sem sobrescrever o binário V1.
- Given o prefixo isolado, When a T3 é executada, Then `npm ls --prefix <prefixo> @opencode/cli` mostra exatamente `2.0.32` e `npm view @opencode/cli@latest version` (2.2.6) **não** foi usado.

**Verification:**

- **Run:** `opencode --version; opencode2 --version; npm ls --prefix /data/data/com.termux/files/usr/opt/opencode-v2 --depth=0`
- **Expected:** `1.19.3` e `2.0.32` em linhas distintas; `@opencode/cli@2.0.32` listado como dependência direta, sem `2.2.6` (a versão de `@latest`).

### Receita de instalação no Termux/proot (obrigatória)

```bash
PREFIXO=/data/data/com.termux/files/usr/opt/opencode-v2
SHIM="$PREFIXO/.termux-os-linux-shim.cjs"
mkdir -p "$PREFIXO"

# 1) Shim: o postinstall de @opencode/cli usa os.platform() e o Node do Termux reporta "android".
#    O shim precisa existir ANTES do primeiro install.
printf '%s\n' 'const os = require("node:os")' 'os.platform = () => "linux"' > "$SHIM"

# 2) Install: --force é obrigatório (npm-install-checks usa process.platform === "android" → EBADPLATFORM);
#    a dep arm64 precisa ser pedida explicitamente (npm ignora --force para optionalDependencies).
#    NODE_OPTIONS é ESCOPO A ESTA INVOCAÇÃO — nunca exportar globalmente.
NODE_OPTIONS="--require $SHIM" npm install --force --prefix "$PREFIXO" \
  @opencode/cli@2.0.32 @opencode/cli-linux-arm64@2.0.32

# 3) Symlink: SOMENTE opencode2 (o pacote também publica "opencode" e sombrearia o V1 no PATH)
ln -sf "$PREFIXO/node_modules/.bin/opencode2" /usr/local/bin/opencode2
```

**Nunca** `export NODE_OPTIONS=...` no setup.sh/.bashrc: o shim faz monkeypatch global de `os.platform` e faria todo processo Node do device reportar `linux`, mascarando o gate EBADPLATFORM do npm.

### Checkpoint 1: V2 instalado lado a lado

- **Verificar:** V1 e V2 coexistem, com versões distintas e sem colisão de bin.
- **Validação:** `opencode --version && opencode2 --version` → `1.19.3` e `2.0.32`.

### T4 — PoC funcional do V2 com DB e senha isolados

- [x] **Status:** concluído em [08/11/2026:15:10]
- **Depende de:** T3, T1
- **Arquivos:** nenhum (PoC); artefatos em `/data/data/com.termux/files/usr/tmp/v2poc/`
- **Complexidade:** média

**Acceptance (Given/When/Then):**

- Given `OPENCODE_DB` apontando para um arquivo vazio isolado, When `opencode2 serve --hostname 127.0.0.1 --port 4097` é executado, Then o arquivo de DB criado fica no caminho isolado e o processo V2 **não tem NENHUM fd** para `~/.local/share/opencode/opencode.db` (verificado via `/proc/<pid>/fd`) — tem fds **apenas** para `$OPENCODE_DB{,-wal,-shm}`.
- Given o mesmo PoC, When se inspeciona `/proc/<pid>/fd`, Then o log do V2 aparece como fd para `~/.local/share/opencode/log/opencode.log` (**mesmo inode** do log do V1) — `OPENCODE_DB` isola o **DB**, **não** o log.
- Given `OPENCODE_PASSWORD=senha-de-teste-123`, When `curl -u opencode:senha-de-teste-123 http://127.0.0.1:4097/api/agent` é executado, Then a resposta é JSON HTTP 200; e sem `-u`, Then é HTTP 401 com `UnauthorizedError`.
- Given o `serve` do V2 rodando, When `opencode2 api --server http://127.0.0.1:4097 GET /api/agent` é executado, Then retorna JSON (sem `UnauthorizedError`), provando que `OPENCODE_PASSWORD` satisfaz o cliente oficial.

**Verification:**

- **Run:** `mkdir -p /data/data/com.termux/files/usr/tmp/v2poc; OPENCODE_DB=/data/data/com.termux/files/usr/tmp/v2poc/test.db OPENCODE_PASSWORD=senha-de-teste-123 opencode2 serve --hostname 127.0.0.1 --port 4097 & PID=$!; sleep 12; ls -l /proc/$PID/fd | grep -E '\.db'; ls -l /proc/$PID/fd | grep -c "$HOME/.local/share/opencode/opencode.db"; curl -s -o /dev/null -w '%{http_code}\n' -u opencode:senha-de-teste-123 http://127.0.0.1:4097/api/agent; curl -s -o /dev/null -w '%{http_code}\n' http://127.0.0.1:4097/api/agent; kill "$PID"; wait "$PID"; opencode2 service stop`
- **Expected:** `200` e `401` nessa ordem; os fds de DB listados são **apenas** `$OPENCODE_DB{,-wal,-shm}` (nenhum `~/.local/share/opencode/opencode.db`); `grep -c "$HOME/.local/share/opencode/opencode.db"` → `0` (zero fds para o DB real do V1); o cleanup é **obrigatório** (`kill "$PID"; wait "$PID"; opencode2 service stop`) e deixa `0` processos V2 residuais.

### Checkpoint 2: PoC validado — DB real intocado

- **Verificar:** o DB do V1 não foi tocado pelo PoC do V2.
- **Validação:** inspecionar `/proc/<pid>/fd` do processo V2 — **nenhum** fd para `~/.local/share/opencode/opencode.db`; fds apenas para `$OPENCODE_DB{,-wal,-shm}`.

### T5 — Validar a config global (shape V1 mantido) sob o V2

- [x] **Status:** concluído em [08/11/2026:19:31]
- **Depende de:** T2
- **Arquivos:** `.config/opencode/opencode.jsonc`
- **Complexidade:** baixa

**Acceptance (Given/When/Then):**

- Given a config global atual usa shape V1 (`mcp` como objeto, `RENDER_API_KEY` como `{env:RENDER_API_KEY}`), When a T5 é executada, Then o arquivo **mantém o shape V1** (o V1 1.19.3 está em produção e lê os mesmos arquivos — converter `mcp` → `mcp.servers` quebraria o V1) e **não** ganha paths absolutos de skills (a autodescoberta de `~/.config/opencode/skills` já cobre).
- Given a config global mantida em shape V1, When `opencode2 debug config` é executado, Then a saída lista a config global do repositório (`/root/.config/opencode/opencode.jsonc`) **e** a config do projeto (`/root/Projetos/opencode_termux/opencode.json`), o servidor MCP `render` aparece configurado (traduzido pelo V2 para `mcp.servers`), e **nenhum aviso de schema desconhecido** é emitido.
- Given a config global dual-compatible, When `opencode debug config` (V1) é executado, Then o mesmo arquivo é lido sem erro e o servidor MCP `render` aparece com o mesmo shape (`mcp.render`).

**Verification:**

- **Run:** `mkdir -p /data/data/com.termux/files/usr/tmp/v2poc; OPENCODE_DB=/data/data/com.termux/files/usr/tmp/v2poc/test.db opencode2 debug config | grep -nE "opencode.jsonc|opencode_termux/opencode.json|\"render\"|\"servers\""`; `opencode debug config | grep -nE "\"render\""`
- **Expected:** exit code 0; a config global do repo e a do projeto listadas; o servidor MCP `render` presente nas duas saídas; nenhum aviso em stderr.

### T6 — Validar a config do projeto (shape V1 mantido) sob o V2

- [x] **Status:** concluído em [08/11/2026:19:31]
- **Depende de:** T2, T5
- **Arquivos:** `opencode.json`
- **Complexidade:** média

**Acceptance (Given/When/Then):**

- Given o `opencode.json` usa shape V1 (`permission.skill`, `skills.paths`, `model`), When a T6 é executada, Then o arquivo **mantém o shape V1** (o V1 1.19.3 está em produção e lê os mesmos arquivos — converter para o shape nativo V2 quebraria as permissões de skill do V1).
- Given o shape V1 mantido, When `opencode2 debug config` é executado, Then o V2 interpreta corretamente: `model` → `{providerID, model}`, `skills.paths` → `skills`, `permission.skill` → array `permissions` com 50 entradas `{action: "skill", resource: "<nome>", effect: "allow"}`, e **nenhum aviso de schema desconhecido** é emitido.
- Given a regra `external_directory`, When a T6 é executada, Then fica registrado que essa regra **NÃO existe** no `opencode.json` deste repo (a premissa original do plano estava errada) e que a conversão nativa V2 fica como **follow-up** da T23.
- Given uma config dual-compatible, When `opencode debug config` (V1) é executado, Then a saída efetiva é equivalente: `model: opencode/big-pickle`, `skills.paths: [".config/opencode/skills"]` e 50 entradas em `permission.skill` com `allow`.

**Verification:**

- **Run:** `mkdir -p /data/data/com.termux/files/usr/tmp/v2poc; OPENCODE_DB=/data/data/com.termux/files/usr/tmp/v2poc/test.db opencode2 debug config | grep -c '"action": "skill"'` → `50`; `opencode debug config > /tmp/v1-config.json && python3 -c "import json; print(len(json.load(open('/tmp/v1-config.json'))['permission']['skill']))"` → `50`; `grep -nE '"permission"|"skills"|"model"' opencode.json`
- **Expected:** exit code 0; `50` permissões de skill traduzidas pelo V2 e `50` no V1 (equivalência); o arquivo do projeto **inalterado** no shape V1 (`permission.skill`, `skills.paths`, `model`).
- **Nota:** a saída do `opencode debug config` (V1) é **truncada quando encadeada por pipe** — redirecionar para arquivo antes de parsear com `python3`/`jq`.

### T7 — Validar agentes e skills sob o V2

- [x] **Status:** concluído em [08/11/2026:21:21]
- **Depende de:** T4, T5, T6
- **Arquivos:** `.config/opencode/agents/*.md`, `.config/opencode/skills/**/SKILL.md` (somente correções de compat, se houver)
- **Complexidade:** média

**Acceptance (Given/When/Then):**

- Given os 5 agentes e 50 skills instalados, When `opencode2 debug agents` é executado, Then a lista inclui `build`, `plan`, `task-build`, `task-planner`, `dev`, `code-review`, `git-commit` com `mode` e `permission` preenchidos.
- Given os 50 skills, When `opencode2 debug agents`/`debug config` são executados, Then nenhum skill aparece quebrado (frontmatter inválido) e a lista de skills continua com 50 entradas.
- Given a config do projeto convertida, When um comando não autorizado é simulado, Then a permissão é avaliada conforme o array `permissions` do V2 (não há bypass silencioso).

**Verification:**

- **Run (skills — servidor isolado, `OPENCODE_DB` prefixado):**

  ```bash
  mkdir -p /data/data/com.termux/files/usr/tmp/v2poc
  OPENCODE_DB=/data/data/com.termux/files/usr/tmp/v2poc/test.db OPENCODE_PASSWORD=senha-de-teste-123 \
    opencode2 serve --hostname 127.0.0.1 --port 4097 > /data/data/com.termux/files/usr/tmp/v2poc/serve.log 2>&1 &
  PID=$!
  for i in 1 2 3 4 5; do
    curl -s -u opencode:senha-de-teste-123 http://127.0.0.1:4097/api/skill > /data/data/com.termux/files/usr/tmp/v2poc/skill.json
    [ "$(grep -o '"id":' /data/data/com.termux/files/usr/tmp/v2poc/skill.json | wc -l)" -ge 91 ] && break
    sleep 3
  done
  grep -o '"id":' /data/data/com.termux/files/usr/tmp/v2poc/skill.json | wc -l   # esperado: 91 (50 do repo + 41 externas/built-in)
  kill "$PID"; wait "$PID" 2>/dev/null
  opencode2 service stop
  rm -f /root/.config/opencode/service.json
  ```

- **Run (agentes — `OPENCODE_DB` prefixado por invocação):**

  ```bash
  mkdir -p /data/data/com.termux/files/usr/tmp/v2poc
  OPENCODE_DB=/data/data/com.termux/files/usr/tmp/v2poc/test.db opencode2 debug agents | grep -c '"name"'
  # cleanup obrigatório (o serviço compartilhado persiste):
  opencode2 service stop
  rm -f /root/.config/opencode/service.json
  ```

- **Expected:** `91` skills no estado estável (50 do repo + 39 externas + 2 built-in do V2 `OpenCode`/`Report`; no V1 são 90, com `customize-opencode` no lugar de `OpenCode`); contagem de agentes ≥ 7 (**12** no device — facts §6.5); os **5** agentes de orquestração do repo (`task-build`, `task-planner`, `dev`, `code-review`, `git-commit`) presentes com `permission` não vazio. A 1ª requisição pode vir vazia (cold start) — por isso o retry no laço acima.
- **Nota:** `OPENCODE_DB` deve ser SEMPRE prefixado por invocação — nunca exportado no shell/`.env` (ver FIX-4).

### T8 — Instalar a última estável (2.2.6) side-by-side

- [x] **Status:** concluído em [10/11/2026:09:12]
- **Depende de:** T3
- **Arquivos:** `/data/data/com.termux/files/usr/opt/opencode-v2-latest/` (novo, fora do repo); `/usr/local/bin/opencode2-latest` (symlink no proot)
- **Complexidade:** média

**Acceptance (Given/When/Then):**

- Given o V1 1.19.3 em `/usr/bin/opencode` e o V2 GA 2.0.32 em `/usr/local/bin/opencode2`, When a T8 é executada, Then `opencode2-latest --version` retorna `opencode v2.2.6` e os três binários coexistem sem colisão no PATH (`opencode` → V1, `opencode2` → 2.0.32, `opencode2-latest` → 2.2.6).
- Given uma instalação no Termux, When a T8 é executada, Then o prefixo novo é `/data/data/com.termux/files/usr/opt/opencode-v2-latest` (≈ 243 MB), o shim `os.platform` foi aplicado **antes** do install, `NODE_OPTIONS` ficou **escopado** à invocação do npm (nunca exportado) e o V1 e o V2 GA seguem intactos.
- Given a política de versão "sempre a última estável", When a T8 é executada, Then a versão-alvo foi **fixada explicitamente** (`@opencode/cli@2.2.6` + `@opencode/cli-linux-arm64@2.2.6`) e a versão resolvida foi registrada — sem `@latest` sem registro e sem `opencode upgrade`/`update` no Termux.

**Verification:**

- **Run:** `opencode --version; opencode2 --version; opencode2-latest --version; ls -la /usr/local/bin/opencode2 /usr/local/bin/opencode2-latest; npm ls --prefix /data/data/com.termux/files/usr/opt/opencode-v2-latest --depth=0; du -sh /data/data/com.termux/files/usr/opt/opencode-v2-latest`
- **Expected:** `1.19.3`, `opencode v2.0.32` e `opencode v2.2.6` em linhas distintas; os dois symlinks apontam para prefixos **distintos**; `@opencode/cli@2.2.6` listado como dependência direta; prefixo com ≈ 243 MB.

### T9 — Auditar a CLI 2.2.6 contra a 2.0.32

- [x] **Status:** concluído em [10/11/2026:09:48]
- **Depende de:** T8
- **Arquivos:** nenhum (auditoria); evidência consolidada em `docs/opencode-v2-facts-20261109.md` §2
- **Complexidade:** média

**Acceptance (Given/When/Then):**

- Given o diff das saídas de `--help` do binário raiz e de 13 subcomandos (`serve`, `pair`, `service`, `auth`, `mcp`, `plugin`, `session`, `stats`, `models`, `mini`, `acp`, `uninstall`, `api`), When a T9 é executada, Then **nenhuma flag foi removida** entre 2.0.32 e 2.2.6 — as únicas diferenças são o acréscimo de `powershell`/`pwsh` em `--completions` e a promoção de `--standalone`/`--server` de `FLAGS` para `GLOBAL FLAGS`.
- Given a T9, When a superfície é comparada, Then os ganhos da 2.2.6 ficam registrados: `debug heap-dump` (com `--directory`), `run --worktree/-w`, `run --archived` e completions para PowerShell.
- Given a T9, When os comandos são conferidos, Then `db` está **ausente nas duas versões**, `debug agents` (plural) existe e `debug agent` (singular) falha com *"Unknown subcommand"*, e `pair` expõe `--url`, `--remote` e `--yes/-y`.

**Verification:**

- **Run (superfície):** `for c in "" serve pair service auth mcp plugin session stats models mini acp uninstall api; do diff <(opencode2 $c --help 2>&1) <(opencode2-latest $c --help 2>&1); done | grep -E '^[<>]' | grep -vE 'completions|standalone|server'`
- **Expected:** **nenhuma linha** fora de `completions`/`standalone`/`server` — nenhuma flag removida entre 2.0.32 e 2.2.6.
- **Run (ganhos e comandos):** `opencode2-latest debug heap-dump --help | grep -- '--directory'; opencode2-latest run --help | grep -E '\-\-worktree|\-\-archived'; opencode2-latest --help | grep -cE '^\s+db\b'; opencode2-latest debug agent; opencode2-latest pair --help | grep -E '\-\-url|\-\-remote|\-\-yes'`
- **Expected:** `--directory` presente em `debug heap-dump`; `--worktree` e `--archived` presentes em `run`; contagem de `db` = `0`; `debug agent` → stderr *"Unknown subcommand \"agent\" for \"opencode debug\""* + exit `1`; as três flags de `pair` listadas.

### T10 — PoC do canal OpenTunnel end-to-end

- [x] **Status:** concluído em [10/11/2026:10:05]
- **Depende de:** T8
- **Arquivos:** nenhum (PoC); artefatos em `~/.local/share/opentunnel/default/` e `~/.config/opencode/service.json`
- **Complexidade:** alta

**Acceptance (Given/When/Then):**

- Given `opencode2-latest service start`, When o daemon sobe, Then ele escuta em `http://127.0.0.1:49374` (porta do canal `latest`; `OPENCODE_PORT` é ignorado) e `service status` reporta o serviço ativo.
- Given o serviço ativo, When `opencode2-latest pair --remote --yes` é executado, Then o comando imprime a **URL pública** `https://<route-hex>.<hostname>` **e** o **pairing link** one-time `.../auth/connect/<token>` (expira em 5 min).
- Given a URL pública, When os checks HTTP são executados, Then `/api/agent` com Basic `opencode:<senha>` → **200** + `application/json`; sem credencial → **401**; rota inexistente sob `/api/*` com credencial → **404**; rota fora de `/api/*` → **200** + `text/html` (fallback SPA).
- Given o relay público, When a latência é medida, Then a resposta via OpenTunnel leva **1,329 s** contra **0,027 s** em loopback local (~49×).
- Given o PoC encerrado, When o cleanup é executado, Then `service stop` encerra o daemon, o `service.json` é removido e a identidade `~/.local/share/opentunnel/default/` (modo `0600`) permanece — a route persiste entre `service stop` e `service start`.

**Verification:**

- **Run (serviço + pairing):** `opencode2-latest service start && opencode2-latest service status; opencode2-latest pair --remote --yes | tee /tmp/opentunnel-pair.out`
- **Expected:** daemon em `http://127.0.0.1:49374`; a saída do `pair` contém a URL pública `https://<route-hex>.<hostname>` e o link `/auth/connect/<token>`.
- **Run (checks HTTP):** `SENHA=$(opencode2-latest service get password); URL=$(grep -oE 'https://[a-zA-Z0-9.-]+' /tmp/opentunnel-pair.out | head -1); curl -s -o /dev/null -w '%{http_code} %{content_type}\n' -u "opencode:$SENHA" "$URL/api/agent"; curl -s -o /dev/null -w '%{http_code}\n' "$URL/api/agent"; curl -s -o /dev/null -w '%{http_code}\n' -u "opencode:$SENHA" "$URL/api/rota-que-nao-existe"; curl -s -o /dev/null -w '%{http_code} %{content_type}\n' "$URL/rota-que-nao-existe"`
- **Expected:** `200 application/json`; `401`; `404`; `200 text/html` — nessa ordem.
- **Run (cleanup):** `opencode2-latest service stop; rm -f ~/.config/opencode/service.json; ls -la ~/.local/share/opentunnel/default/`
- **Expected:** daemon encerrado, `service.json` removido e a identidade presente com `tunnel.json`, `token`, `private-key.pem`, `certificate.pem` e `chain.pem` em modo `0600`.

### T11 — Investigar o carregamento de config no service mode

- [x] **Status:** concluído em [10/11/2026:10:21]
- **Depende de:** T10
- **Arquivos:** nenhum (investigação); evidência consolidada em `docs/opencode-v2-facts-20261109.md` §4
- **Complexidade:** média

**Acceptance (Given/When/Then):**

- Given o daemon do service mode, When se inspeciona `/proc/<pid>/cwd`, Then o cwd efetivo é `/root` (`process.chdir($HOME)`) e o `opencode.json` do projeto **nunca é descoberto** — a descoberta da config do projeto depende do cwd do processo.
- Given o service mode, When `OPENCODE_CONFIG` aponta para o `opencode.json` do repo com path **absoluto**, Then a config do projeto é aplicada ao daemon e a contagem **por slot** de permissões de skill sobe de **0** (sem config do projeto) para **50** (as 50 chaves de `permission.skill` do `opencode.json` do repo); sem `OPENCODE_CONFIG`, Then o daemon enxerga **0** — e a contagem **por linha** do `debug config` **duplica** o config do projeto em **2 slots** (`OPENCODE_CONFIG` + `project-direct`), dando **100** linhas para as mesmas **50** permissões (facts §8.5).
- Given a ordem de merge extraída do binário, When a T11 é executada, Then fica registrada a ordem `global < OPENCODE_CONFIG < project-direct < .opencode/ < OPENCODE_CONFIG_CONTENT` — `OPENCODE_CONFIG` **complementa** a config global, não a substitui (o MCP `render` da global permanece intacto).
- Given o service mode, When a senha é definida, Then ela vem **só** de `service.json.password` (`service set password`); `OPENCODE_PASSWORD` e `OPENCODE_SERVER_PASSWORD` são **ignorados** (requisição sem credencial → 401).
- Given a T11, When a superfície de `service set` é conferida, Then a allowlist tem **exatamente 7 chaves** (`disabled`, `remote`, `hostname`, `port`, `password`, `cors`, `env`) e qualquer outra é rejeitada com *"Unknown service config key"*; `OPENCODE_CONFIG_DIR` é **proibido** (move o dir global de config e o `service.json`).

**Verification:**

- **Run (cwd + permissões sem `OPENCODE_CONFIG`):**

  ```bash
  # Run da T11 — fixar o cwd e resolver o PID por comm
  # `pgrep -f 'serve --service'` casava com o subshell do `$(...)` (comm=bash),
  # cujo cmdline contém o literal do próprio comando — o PID capturado era o do
  # shell do operador, não o do daemon (comm=.l2s.opencode00).
  # `debug config` resolve a config no CLIENTE (cwd do processo), não no daemon:
  # do cwd do repo devolve 50 (config do projeto) em vez do 0 documentado —
  # por isso o `cd /root` explícito.
  # OPENCODE_DB prefixado por invocação (facts §6.4): sem ele o daemon do
  # service mode abriria o DB real do V1 (mesmo path) — o V1 em produção
  # (4096) não pode ser tocado.
  export OPENCODE_DB=/tmp/t11-probe.db
  opencode2-latest service stop; opencode2-latest service start; sleep 3
  PID=$(ps -eo pid,comm,args \
        | grep -vE '^[[:space:]]*[0-9]+[[:space:]]+(bash|sh|dash|zsh|ksh)[[:space:]]' \
        | grep '[s]erve --service' | head -n1 | cut -d' ' -f1)
  readlink /proc/$PID/cwd
  (cd /root && opencode2-latest debug config | python3 -c 'import json,sys; d=json.load(sys.stdin); print(max((len([p for p in (i.get("info") or {}).get("permissions",[]) if p.get("action")=="skill"]) for i in d), default=0))')   # esperado: 0
  ```

- **Expected:** `/root` (cwd do daemon) e `0` permissão de skill — nenhum config do projeto é carregado (a config global do repo não tem `permission.skill`).
- **Run (com `OPENCODE_CONFIG` absoluto):** `opencode2-latest service stop; OPENCODE_CONFIG=/root/Projetos/opencode_termux/opencode.json opencode2-latest service start; sleep 3; opencode2-latest debug config | python3 -c 'import json,sys; d=json.load(sys.stdin); print(max((len([p for p in (i.get("info") or {}).get("permissions",[]) if p.get("action")=="skill"]) for i in d), default=0))'`
- **Expected:** `50` (as 50 chaves de `permission.skill` do `opencode.json` do repo). **A contagem é por SLOT, não por linha**: o `grep -c '"action": "skill"'` conta **linhas** e **duplica** o config do projeto quando ele aparece em **2 slots** (`OPENCODE_CONFIG` + `project-direct`) — medido: **100** linhas para as mesmas **50** permissões (facts §8.5).
- **Run (senha + allowlist):** `opencode2-latest service set password senha-de-teste-123; opencode2-latest service get password; opencode2-latest service set chave-desconhecida valor`
- **Expected:** `service get password` devolve a senha em texto claro; `service set chave-desconhecida valor` → stderr *"Unknown service config key: chave-desconhecida"* e exit ≠ 0.

### T12 — Mitigar a regressão de skills da 2.2.6

- [x] **Status:** concluído em [10/11/2026:10:29]
- **Depende de:** T8
- **Arquivos:** nenhum no repo (PoC de mitigação); config de prova em `/tmp/opencode/config-mitigacao.json`; evidência consolidada em `docs/opencode-v2-facts-20261109.md` §3
- **Complexidade:** média

**Acceptance (Given/When/Then):**

- Given a 2.2.6, When as skills são contadas via `GET /api/skill`, Then ela entrega **83** skills contra **91** do 2.0.32 e **90** do V1 — as 9 perdidas são exatamente as referências de `react-native-best-practices/references/`.
- Given uma sonda com `p/SKILL.md` + `p/sub/SKILL.md` + `q/r/SKILL.md`, When a varredura roda, Then a 2.2.6 encontra `p` e `r` mas **não** `sub` — a causa raiz é que o scanner **não desce** em um diretório que já contém `SKILL.md` na própria raiz.
- Given a regressão, When se procura um knob de config (schema oficial, `debug config`, strings do binário, env vars), Then **não existe** knob de scan recursivo (`OPENCODE_DISABLE_EXTERNAL_SKILLS` nem existe na 2.2.6).
- Given a mitigação com `skills` como **array nativo** de paths **absolutos**, When a 2.2.6 carrega as skills, Then são **92** skills, as **9/9** referências estão restauradas, há **0** duplicatas e um path inexistente é **ignorado silenciosamente**; a mesma config é aceita pelo **V1 1.19.3** (normaliza para `{paths, urls}`) e pelo 2.0.32 (91 skills, 9/9).

**Verification:**

- **Run (contagem na 2.2.6, sem mitigação):**

  ```bash
  mkdir -p /data/data/com.termux/files/usr/tmp/v2poc
  OPENCODE_DB=/data/data/com.termux/files/usr/tmp/v2poc/test-226.db OPENCODE_PASSWORD=senha-de-teste-123 \
    opencode2-latest serve --hostname 127.0.0.1 --port 4099 > /data/data/com.termux/files/usr/tmp/v2poc/serve-226.log 2>&1 &
  PID=$!
  for i in 1 2 3 4 5; do
    curl -s -u opencode:senha-de-teste-123 http://127.0.0.1:4099/api/skill > /data/data/com.termux/files/usr/tmp/v2poc/skill-226.json
    [ "$(grep -o '"id":' /data/data/com.termux/files/usr/tmp/v2poc/skill-226.json | wc -l)" -ge 80 ] && break
    sleep 3
  done
  grep -o '"id":' /data/data/com.termux/files/usr/tmp/v2poc/skill-226.json | wc -l
  kill "$PID"; wait "$PID" 2>/dev/null
  opencode2-latest service stop
  ```

- **Expected:** `83` skills na 2.2.6 (a 1ª requisição pode vir vazia por cold start — por isso o retry no laço).

- **Run (mitigação):**

  ```bash
  mkdir -p /tmp/opencode
  printf '%s\n' '{' '  "$schema": "https://opencode.ai/config.json",' '  "skills": [' '    "/root/.agents/skills/react-native-best-practices/references",' '    "/tmp/opencode/nao-existe-xyz"' '  ]' '}' > /tmp/opencode/config-mitigacao.json
  OPENCODE_CONFIG=/tmp/opencode/config-mitigacao.json OPENCODE_DB=/data/data/com.termux/files/usr/tmp/v2poc/test-226m.db OPENCODE_PASSWORD=senha-de-teste-123 \
    opencode2-latest serve --hostname 127.0.0.1 --port 4099 > /data/data/com.termux/files/usr/tmp/v2poc/serve-226m.log 2>&1 &
  PID=$!
  for i in 1 2 3 4 5; do
    curl -s -u opencode:senha-de-teste-123 http://127.0.0.1:4099/api/skill > /data/data/com.termux/files/usr/tmp/v2poc/skill-226m.json
    [ "$(grep -o '"id":' /data/data/com.termux/files/usr/tmp/v2poc/skill-226m.json | wc -l)" -ge 90 ] && break
    sleep 3
  done
  grep -o '"id":' /data/data/com.termux/files/usr/tmp/v2poc/skill-226m.json | wc -l
  grep -o '"id":"animations"' /data/data/com.termux/files/usr/tmp/v2poc/skill-226m.json | wc -l
  kill "$PID"; wait "$PID" 2>/dev/null
  opencode2-latest service stop
  ```

- **Expected:** `92` skills e `1` ocorrência de `animations` (campo `id` — o V2 serializa `{"id":"animations","name":"animations"}`, então o literal sem o campo aparece 2×); nenhum aviso em stderr pelo path inexistente.

- **Run (compatibilidade com o V1):** `OPENCODE_CONFIG=/tmp/opencode/config-mitigacao.json opencode debug skill > /tmp/opencode/skill-v1.json; python3 -c "import json;d=json.load(open('/tmp/opencode/skill-v1.json'));print(len(d))"; grep -o '"name":"animations"' /tmp/opencode/skill-v1.json | wc -l`
- **Expected:** `90` skills no V1 (aceita a forma array e normaliza para `{paths, urls}`) e `1` ocorrência de `animations` (campo `name`).

### Checkpoint 3 — Ambiente V2 validado (T1–T12)

- **Verificar:** o ambiente V2 está validado de ponta a ponta — V1 e V2 coexistem, o DB real do V1 segue intocado, as configs/agents/skills carregam nos dois V2, a CLI da última estável foi auditada, o canal OpenTunnel funciona end-to-end, o service mode carrega a config do projeto e a regressão de skills da 2.2.6 está mitigada.
- **Validação:** `opencode --version` → `1.19.3`; `opencode2 --version` → `2.0.32`; `opencode2-latest --version` → `2.2.6`; `OPENCODE_CONFIG=/root/Projetos/opencode_termux/opencode.json opencode2-latest debug config | python3 -c 'import json,sys; d=json.load(sys.stdin); print(max((len([p for p in (i.get("info") or {}).get("permissions",[]) if p.get("action")=="skill"]) for i in d), default=0))'` → `50` (contagem **por slot**; o config do projeto aparece em **2 slots** — `OPENCODE_CONFIG` e `project-direct` — e a contagem **por linha** daria `100` para as mesmas 50 permissões); `GET /api/skill` na 2.2.6 com a config de mitigação → `92`.

### T13 — Aplicar a mitigação de skills no repositório

- [x] **Status:** concluído em [12/11/2026:15:11]
- **Depende de:** T12
- **Arquivos:** `opencode.json`
- **Complexidade:** baixa

**Acceptance (Given/When/Then):**

- Given `opencode.json` usa a forma objeto `"skills": { "paths": [...] }` (legacy/deprecated no V2), When a T13 é executada, Then o arquivo passa a usar a **forma array nativa** com os 2 paths `".config/opencode/skills"` e `"~/.agents/skills/react-native-best-practices/references"`, preservando `model` e as 50 entradas de `permission.skill` intactas. — validado no device: o path relativo resolve via o symlink `~/.config/opencode` → repo e a expansão de `~` **está confirmada** (fato consolidado nos facts §3.6), com **92** skills e **9/9** refs; a variante com paths absolutos (`/root/.config/opencode/skills` + `/root/.agents/skills/react-native-best-practices/references`) é o fallback determinístico caso o symlink global não exista.
- Given a mitigação aplicada, When o V2 2.2.6 carrega a config, Then a contagem de skills sobe de **83 → 92** e as **9/9** skills de `react-native-best-practices/references` aparecem (a 2.2.6 não desce em diretórios que contenham `SKILL.md` na raiz — ver T12).
- Given a mitigação aplicada, When o **V1 1.19.3** carrega a mesma config, Then `opencode debug skill` retorna **90** skills com as **9/9** refs presentes e **nenhum erro** (o V1 normaliza a forma array para `{paths, urls}` sem reclamar).
- Given a mitigação aplicada, When o V2 carrega a config, Then há **zero duplicatas** e um path **inexistente** é **ignorado silenciosamente** (device sem o install externo de `~/.agents/skills` não quebra).
- Given o service mode, When o daemon sobe com `OPENCODE_CONFIG` apontando para o `opencode.json` do repo, Then a mitigação vale — o config do projeto **não** é descoberto sozinho, porque o daemon faz `chdir($HOME)` (ver T11).

**Riscos registrados:**

- Path **relativo** resolve a partir do cwd do daemon (`/root`), não do dir do config → `.config/opencode/skills` só funciona porque `~/.config/opencode` é symlink para o repo. Fragilidade aceita: se o symlink global sumir, as skills do repo param de carregar em service mode.
- A expansão de `~` foi **verificada** (facts §3.6): o array com `~/.agents/skills/react-native-best-practices/references` é o **único** que restaura as 9 refs (83 → 92) — a forma array **sozinha** não basta, é o path `~` que as traz; se a expansão deixar de funcionar, o fallback é o path absoluto `/root/.agents/skills/react-native-best-practices/references`.
- `docs/opencode-v2-facts-20261109.md` está **untracked** no repo → deve ser versionado em **commit próprio** antes do commit da T13 (o orquestrador resolve isso no passo de commit).

**Verification:**

- **Run:** `cd /root/Projetos/opencode_termux; grep -n '"skills"' opencode.json; echo "CWD=$(pwd)"; ls -ld ~/.config/opencode; readlink -f ~/.config/opencode; OPENCODE_DB=/tmp/t13probe.db OPENCODE_PASSWORD=senha-de-teste-123 opencode2-latest serve --hostname 127.0.0.1 --port 4098 >/tmp/t13.log 2>&1 & PID=$!; sleep 8; N=0; for i in $(seq 1 15); do N=$(curl -s -u opencode:senha-de-teste-123 http://127.0.0.1:4098/api/skill | grep -o '"id":' | wc -l); [ "$N" -ge 92 ] && break; sleep 3; done; echo "V2=$N"; kill $PID; wait $PID 2>/dev/null; opencode2-latest service stop; rm -f /root/.config/opencode/service.json; N=$(ps -eo pid,comm,args | grep -vE '^\s*[0-9]+\s+(bash|sh|dash|zsh|ksh)\s' | grep -cE "[s]erve --service|[o]pencode2 serve|[o]pencode2-latest serve"); echo "RESIDUAIS=$N"; [ "$N" -eq 0 ] || { echo "ERRO: processo residual"; exit 1; }; opencode debug skill > /tmp/t13-skill-v1.json; python3 -c "import json;d=json.load(open('/tmp/t13-skill-v1.json'));refs=('animations','audio','enable-worklets-bundle-mode','gestures','jsi','multithreading','on-device-ai','rich-text','svg');print('V1_skills=',len(d));print('V1_refs=',sum(1 for s in d if s.get('name') in refs))"`
- **Expected:** `opencode.json` mostra a forma array com os 2 paths; o `CWD` impresso é `/root/Projetos/opencode_termux` e `readlink -f ~/.config/opencode` aponta para o repo — o cwd é fixado explicitamente porque o path relativo `.config/opencode/skills` é resolvido a partir dele; `V2=92`; `V1_skills= 90`; `V1_refs= 9`; nenhum erro de schema; `RESIDUAIS=0` (o gate **aborta** se houver processo vivo); o gate filtra por `comm` (não por PID) — o filtro por PID não exclui os subshells do `$(...)`, cujo cmdline contém o literal do próprio comando, e produzia falso positivo não-determinístico; o gate é **restrito ao V2** — o V1 `opencode web` está **em produção** até a T24 e não pode ser contado como residual.

### T14 — Launcher do proot para o canal OpenTunnel (service mode)

- [x] **Status:** concluído em [16/11/2026:14:33] (14ª revisão: OBS-001 a OBS-006 aplicados — o cleanup não depende mais da escrita da route (FIND-012) e os `.tmp` órfãos são removidos; facts §8.6 — 14ª revisão registrada em [16/11/2026:16:57]; **15ª revisão** em [16/11/2026:18:43]: FIND-016 — vazamento de segredo no config global versionado corrigido (restauração + guarda de integridade fail-closed no launcher + gate [11] no bloco `Run`; facts §8.7); **16ª revisão** em [17/11/2026:14:28]: OBS-01 a OBS-07 da 16ª revisão aplicados — (i) o **snapshot aborta** (fail-closed) quando o saneamento não surtiu efeito, quando o config global está **ausente** ou quando ele existe mas **não é legível**; (ii) **validação pós-restauração** obrigatória (o conteúdo restaurado precisa estar limpo); (iii) o bloco de higiene do `cleanup` foi movido para o **início** e todos os `rm -f` foram protegidos com `|| log_warn` (o `exit "$exit_code"` nunca é perdido); (iv) o caminho do config global é **resolvido** (`os.path.realpath`) antes de escrever, para não substituir um symlink por um arquivo regular; (v) a mensagem de restauração omite o parêntese quando o hash original está vazio; (vi) a acceptance (a) foi reescrita para a formulação **atingível** ("nunca introduz" + "aborta se não conseguir remover") e a premissa do `.gitignore` foi corrigida (o snapshot é **sempre limpo**); facts §8.8)
- **Depende de:** T13
- **Arquivos:** `run-opentunnel.sh` (novo), `.gitignore` (raiz)
- **Complexidade:** alta

**Acceptance (Given/When/Then):**

- Given não existe launcher para o canal nativo do V2, When a T14 é executada, Then existe `run-opentunnel.sh` (executado dentro do proot via `exec`, nunca `bash -c` sem `exec`) que sobe o **serviço background** do V2 e abre o túnel OpenTunnel.
- Given o launcher roda, When ele inicia o serviço, Then executa nesta ordem: `OPENCODE_CONFIG` (path **absoluto** para o `opencode.json` do repo) → `service set password <senha>` → `service set env RENDER_API_KEY <valor>` → `service set remote true` → `service start` → `pair --remote --yes` (o separador `--` é obrigatório: sem ele, um valor iniciado por `-` é consumido como flag — facts §8.2 item 15).
- Given o serviço sobe, When o launcher captura a saída do `pair --remote --yes`, Then grava **3** artefatos de handoff com nomes **fixos**: `/tmp/opencode_tunnel_url.txt` (URL pública), `/tmp/opencode_tunnel_pair.txt` (pairing link) e `/tmp/opencode_tunnel_password.txt` (senha, chmod 600) — dentro do proot, `/tmp` é `$PREFIX/tmp` do Termux (via `--shared-tmp`), então o wrapper Termux lê `$PREFIX/tmp/opencode_tunnel_*.txt` — e notifica via ntfy.
- Given a senha do servidor, When o launcher a obtém, Then ela **não** vem do `.env` (historicamente versionado) e **não** de `OPENCODE_PASSWORD`/`OPENCODE_SERVER_PASSWORD` (ambos **ignorados** em service mode — ver T11); é gerada/persistida fora do repo e recuperável.
- Given o launcher roda, When ele é executado de verdade, Then os 3 arquivos de handoff existem e estão legíveis, `opencode2-latest service get password` devolve a senha do serviço (o subcomando `service` **não existe** no V1, que ainda é o binário `opencode` antes do cutover), e o `service.json` **não** contém a senha do `.env` (a senha do serviço é a do `service set password`).
- Given o launcher roda com o serviço já ativo, When é executado de novo, Then é **idempotente**: não duplica processo e reemite o pairing link — **verificado** (facts §8.2): `service start` com o serviço ativo retorna exit 0 e **não** reinicia o daemon (PID inalterado); a route persistida fora do repo é reaproveitada e a **URL pública é idêntica** entre execuções.
- Given o launcher usa `service set`, When configura o serviço, Then usa **apenas** as chaves aceitas (`disabled|remote|hostname|port|password|cors|env`), deixa `disabled=false` (senão o `pair` falha) e **nunca** usa `OPENCODE_CONFIG_DIR` (move o dir global e o `service.json`).
- Given o schema estrito do `service.json`, When o launcher o normaliza, Then preserva o `remoteAccepted` como **booleano** — a chave faz parte do schema do V2 (`disabled|remote{route}|remoteAccepted|hostname|port|password|cors|env`), embora a allowlist do `service set` aceite apenas **7** chaves (facts §5.8 e §8.5).
- Given o launcher é encerrado, When o `trap` dispara, Then encerra apenas o que iniciou, sem `pkill -f "opencode web"` (mata o TUI).
- Given o `RENDER_API_KEY` é injetado via `service set env`, When o launcher o obtém, Then a origem é explícita (`/root/.bashrc` ou `/root/.profile`, modo 600) — o launcher roda **dentro do proot**, onde o shell do Termux não é carregado — e o valor **não** é lido do `.env` do repo.
- Given o topic do **ntfy.sh é público**, When o launcher notifica, Then envia **somente** a URL pública + um ponteiro para o handoff local — **nunca** a senha nem o pairing link (facts §8.2 item 1: 18 mensagens públicas com a senha).
- Given o CLI do V2 **loga o próprio argv**, When o launcher roda, Then endurece `~/.local/share/opencode/log/opencode.log` para **600** antes de qualquer `service set`, **redige in-place** os valores de segredo (a senha e o `RENDER_API_KEY`) em qualquer linha do log — troca 1:1, preservando inode, tamanho e offset (o daemon continua escrevendo no mesmo fd) e **nunca** escreve senha/pairing link no log do launcher nem no stdout (facts §8.2 item 2 — CWE-214).
- Given o DB real do V1 está em produção, When o daemon do service mode sobe, Then usa `OPENCODE_DB` **isolado** por invocação — o daemon **não** abre `~/.local/share/opencode/opencode.db` (verificado: 0 fds para o DB real, 3 para o isolado).
- Given um SIGTERM chega durante a seção crítica, When o launcher o recebe, Then a sequência `service set → service start → pair` **não** é abortada no meio — a seção crítica roda sob `setsid --wait` (com fallback que espera) e os 3 handoffs são gravados antes de sair (facts §8.2 item 13).
- Given a route do OpenTunnel, When o launcher executa duas vezes, Then a **URL pública é idêntica**: a route é persistida fora do repo (600) e restaurada num `service.json` **válido no schema estrito do V2** antes de qualquer `service set` — com o arquivo inválido o V2 regenera a route (facts §8.2 itens 5, 6 e 11).
- Given 2 launchers concorrentes, When o segundo executa, Then ele **aborta sem tocar** no serviço do primeiro (lock `flock` + posse do daemon decidida por **PID**, nunca por snapshot) e o daemon do primeiro **continua vivo** (facts §8.2 item 4).
- Given um daemon do V2 em execução, When o launcher detecta se o serviço está ativo, Then usa o padrão **restrito ao service mode** (`serve --service`) — o padrão antigo casava com um servidor **standalone** e fazia o launcher concluir "já ativo" (facts §8.2 item 8).
- Given o serviço **já ativo**, When o launcher chama `service start`, Then tolera o "já ativo" (exit 0 + daemon vivo) — **não** duplica processo (facts §8.2 item 3).
- Given o `service.json` com a senha em **texto claro dentro do repo**, When o launcher é encerrado, Then o cleanup **remove** o `service.json` e a senha continua recuperável fora do repo (`$SECRET_DIR/password`, 600) — a route é persistida antes da remoção para a URL não mudar; a config preservada (`port`/`cors`/`hostname`/`env`) é **persistida** fora do repo em `$SECRET_DIR/service-config.json` (600) e **restaurada** na execução seguinte.
- Given qualquer arquivo criado pelo launcher, When ele nasce, Then nasce em modo **600** (`umask 077` + `chmod` explícito) — sem janela de criação em 644 para arquivo de segredo.
- Given o `service.json` e o `RENDER_API_KEY`, When o launcher os lê, Then usa um **parser JSON** (`python3`) — o `sed` anterior casava `remote.route` com `route` e quebrava em valores com aspas (facts §8.2 item 14).
- Given o status do `RENDER_API_KEY`, When o launcher termina, Then ele fica **consultável** em `$SECRET_DIR/status.txt` (600) — URL, porta, route, `render_api_key=present|missing` — e esse arquivo **não** é removido no cleanup (o `warn` sozinho degrada o MCP `render` em silêncio).
- Given o `status.txt` consultável, When o launcher o grava, Then a escrita é **atômica** (`> .tmp` → `chmod 600` → `mv -f`) — o redirect `>` puro preservaria o modo do arquivo pré-existente e deixaria uma janela de leitura parcial (facts §8.5).
- Given um `service.json` de **outro dono** (serviço iniciado fora do launcher), When o launcher aborta nas **pré-condições** (binário ausente, config inválida, `python3` ausente), Then o `trap cleanup` **não** está instalado e o `service.json` alheio **permanece intacto**; e, com o trap instalado, o cleanup só remove o arquivo quando o launcher o **escreveu/assumiu** (`SERVICE_JSON_OWNED`) — senão registra *"service.json nao e do launcher — preservado"* (facts §8.5).
- Given o `service.json` do V2, When o launcher o lê, Then usa **um único path** (`$SERVICE_JSON_FILE`) em todas as leituras — `current_service_route` e o `restore_route` não podem divergir (facts §8.5).
- Given a config normalizada do serviço, When o launcher a persiste, Then a config normalizada é persistida **antes** do `service.json` — uma falha na 2ª escrita não deixa a senha do servidor em claro dentro do repo (facts §8.6 item 1).
- Given um arquivo de segredo do launcher, When ele é gravado, Then todo arquivo de segredo com redirect direto usa escrita atômica `.tmp` → `chmod 600` → `mv -f` (facts §8.6 item 2).
- Given o config global versionado (`~/.config/opencode/opencode.jsonc`) guarda a `RENDER_API_KEY` como placeholder `{env:RENDER_API_KEY}`, When o launcher executa a seção crítica, Then ele registra o hash e uma cópia byte-exata do conteúdo **no momento do snapshot** (pós-saneamento, quando aplicável) **antes** da seção crítica, verifica ao final (e no `cleanup`) se a chave em claro foi introduzida — restaurando o conteúdo do snapshot e **abortando (exit ≠ 0)** se for o caso — e o launcher **nunca introduz** a chave em claro no config global versionado e **aborta** (exit ≠ 0) se não conseguir removê-la; no modo de falha de I/O o valor pré-existente permanece e depende de revisão manual (verificado por gate; facts §8.7 e §8.8).
- Given o config global versionado (`.config/opencode/opencode.jsonc`, dentro do repo) e seus arquivos temporários, When um SIGKILL deixa um `.tmp` órfão (o `.tmp` do restore é uma cópia do snapshot — **sempre limpo**, pois o snapshot só copia o arquivo **depois** do saneamento validado), Then o `.gitignore` da raiz do repo cobre `.config/opencode/opencode.jsonc*.tmp` — o `git add -A` nunca versiona o `.tmp` (nem o segredo que ele carrega); o `.gitignore` cobre os **dois** nomes (`.tmp` e `.sanitize.tmp`) por defesa em profundidade.

**Riscos registrados:**

- **CWE-214 (*Process argv disclosure*) — risco ACEITO (mitigado, não eliminado):** o CLI do V2 **sempre** loga o próprio `argv` (`args="[\"service\",\"set\",\"password\",\"<valor>\"]"`) e o `ps` expõe a linha de comando durante a chamada. O launcher **não pode eliminar** isso: `service set <chave> <valor>` é a **única** API do V2 para configurar o serviço e o valor **precisa** estar no argv. Mitigação aplicada: (a) o log do V2 é endurecido para **600** **antes** de qualquer `service set`; (b) os valores de segredo (a senha e o `RENDER_API_KEY`) são **redigidos in-place** (troca 1:1, preservando inode, tamanho e offset — o daemon continua escrevendo no mesmo fd); (c) a senha e o pairing link **nunca** vão para o stdout, para o log do launcher nem para o topic público do ntfy. **Resíduo aceito:** durante a janela de ~1–4 s da chamada `service set`, o valor é visível no `ps` de qualquer processo do mesmo UID (o proot é single-user, root) e o argv **já** foi gravado no log antes da redação. Aceito porque o custo fica restrito ao device local e não há API alternativa no V2.
- A senha do serviço fica em **texto claro** no `service.json` (`~/.config/opencode/service.json`, que resolve para **dentro do repo** pelo symlink global) enquanto o serviço roda — o V2 não oferece hash para a senha do service mode. Mitigação: o cleanup **remove** o `service.json` ao encerrar, a senha continua recuperável em `$SECRET_DIR/password` (600), **fora** do repo, e o path do `service.json` já é coberto pelo `.gitignore` da raiz do repo (`.gitignore:3` — confirmado por `git check-ignore`).
- A route persistida fora do repo (`$SECRET_DIR/route`, 600) torna a **URL pública estável por construção** (facts §8.2 itens 5, 6 e 11), mas isso significa que a route é um **identificador persistente** do device: quem tiver a route **e** a senha acessa o serviço. Risco aceito: route aleatória (16 hex), senha de 43 chars e topic do ntfy **aleatório por device (persistido fora do repo, 600)** (facts §8.2 item 1).
- **Risco aceito (CWE-214):** `service set password <valor>` e `service set env <valor>` passam o valor pelo **argv** — o CLI do V2 **não** aceita stdin nesses subcomandos, e o valor fica legível via `/proc/*/cmdline` durante a chamada (~1–3 s). Mitigações: a chamada ocorre **antes** de expor o túnel, o log do V2 é endurecido para `600` e redigido, e o valor deve ser **rotacionado** após qualquer exposição.
- O facts §8.5 e §8.6 são a fonte canônica desta task e está **untracked** → versionar em commit próprio antes do commit da T14 (o orquestrador resolve no passo de commit).
- **Risco pré-existente (NÃO é regressão da 14ª revisão):** se a escrita da route no `cleanup` falhar (ENOSPC/EACCES/...), o `set -e` abortaria o `trap cleanup` **antes** do `rm -f "$SERVICE_JSON_FILE"` e o `service.json` — com a senha do servidor em **texto claro** — permaneceria dentro da árvore do repo (symlink `~/.config/opencode`). Mitigações: (a) a escrita da route no cleanup é **isolada** (`persist_route ... || log_warn`), de modo que a remoção do `service.json` **nunca** depende dela; (b) o `.gitignore` **repo-wide** da raiz do repo (`.gitignore:3` — `.config/opencode/service.json`) impede que o arquivo entre no índice mesmo se ele sobreviver; (c) o stop script da **T16** remove o `service.json` de forma idempotente.
- **Risco registrado (FIND-016 — 15ª revisão):** o CLI do V2 **não** reescreve o config global (medido: hash **inalterado** nas 5 chamadas do launcher — `service set password`, `service set env`, `service set remote true`, `service start`, `pair --remote --yes` — probe com `HOME` isolado, `~/.config/opencode` como symlink e `OPENCODE_CONFIG` absoluto; facts §8.7), mas uma **sessão do V1** (`edit` + `formatting file=/root/.config/opencode/opencode.jsonc`, run `034b6fc9`, em `2026-11-16T19:27:37.584Z` = mtime 16/11/2026 16:27:37 local) **reescreveu** o arquivo com o valor **resolvido** de `{env:…}` → o launcher **restaura** o conteúdo do snapshot (cópia byte-exata; pós-saneamento, quando aplicável) e **aborta** (exit ≠ 0) se detectar a chave em claro (guarda de integridade **fail-closed**, antes e depois da seção crítica e no `cleanup`); a chave **nunca** é impressa no log, no stdout ou no relatório.

**Verification:**

- **Run (gates duros — executar DENTRO do proot Ubuntu; o launcher usa `/tmp` == `$PREFIX/tmp` do Termux):**

  ```bash
  set -uo pipefail

  REPO=/root/Projetos/opencode_termux
  LAUNCHER="$REPO/run-opentunnel.sh"
  SECRET_DIR=/root/.local/share/opencode-tunnel
  V2_LOG=/root/.local/share/opencode/log/opencode.log
  LAUNCHER_LOG="$SECRET_DIR/launcher.log"
  SERVICE_JSON=/root/.config/opencode/service.json
  REAL_DB=/root/.local/share/opencode/opencode.db
  ISO_DB="$SECRET_DIR/opencode.db"
  H_URL=/tmp/opencode_tunnel_url.txt
  H_PAIR=/tmp/opencode_tunnel_pair.txt
  H_PW=/tmp/opencode_tunnel_password.txt

  fail() { echo "ERRO: $*"; exit 1; }

  # Padrao RESTRITO ao service mode (facts 8.2 item 8): casa com o cmdline
  # canonico `serve --service` e NAO com um servidor standalone nem com o
  # `opencode web` do V1 (que esta em producao na 4096). O filtro e por `comm`
  # (nao por PID): o filtro por PID nao exclui os subshells do `$(...)`, cujo
  # cmdline contem o literal do proprio comando (falso positivo nao-deterministico).
  svc_pids() {
    ps -eo pid,comm,args \
      | grep -vE '^[[:space:]]*[0-9]+[[:space:]]+(bash|sh|dash|zsh|ksh)[[:space:]]' \
      | grep -E '[s]erve --service' \
      | awk '{print $1}'
  }
  svc_pid() { svc_pids | head -n1; }

  wait_handoffs() {
    local i
    for i in $(seq 1 90); do
      if [ -s "$H_URL" ] && [ -s "$H_PAIR" ] && [ -s "$H_PW" ]; then return 0; fi
      sleep 1
    done
    return 1
  }

  wait_no_daemon() {
    local i
    for i in $(seq 1 30); do
      if [ -z "$(svc_pid)" ]; then return 0; fi
      sleep 1
    done
    return 1
  }

  # --- 0) sanidade estatica ------------------------------------------------
  bash -n "$LAUNCHER" || fail "bash -n falhou"
  N_CFG=$(grep -vE '^[[:space:]]*#' "$LAUNCHER" | grep -cE 'OPENCODE_CONFIG_DIR' || true)
  [ "$N_CFG" -eq 0 ] || fail "OPENCODE_CONFIG_DIR executavel: $N_CFG (esperado 0)"
  N_CALLS=$(grep -vE '^[[:space:]]*#' "$LAUNCHER" \
    | grep -cE '^[[:space:]]*(if ! )?run_critical "\$OPENCODE_BIN" (service set password|service set env|service set remote true|service start|pair --remote --yes)' || true)
  [ "$N_CALLS" -eq 5 ] || fail "ocorrencias executaveis das 5 chamadas exigidas: $N_CALLS (esperado 5)"
  echo "OK [0] estatico: OPENCODE_CONFIG_DIR=0, chamadas exigidas=$N_CALLS"

  # --- 1) 1a execucao: os 3 handoffs ---------------------------------------
  rm -f "$H_URL" "$H_PAIR" "$H_PW" "$SERVICE_JSON"
  setsid bash "$LAUNCHER" > /tmp/t14-run1.log 2>&1 &
  LPID1=$!
  wait_handoffs || fail "os 3 handoffs nao apareceram na 1a execucao (ver /tmp/t14-run1.log)"
  URL1=$(cat "$H_URL"); PAIR1=$(cat "$H_PAIR"); PW1=$(cat "$H_PW")
  [ -n "$URL1" ] || fail "URL publica vazia"
  [ -n "$PAIR1" ] || fail "pairing link vazio"
  [ -n "$PW1" ] || fail "senha vazia"
  echo "OK [1] 1a execucao: URL=$URL1"

  # --- 2) modo 600 nos 7 arquivos ------------------------------------------
  for f in "$H_URL" "$H_PAIR" "$H_PW" "$V2_LOG" "$LAUNCHER_LOG" "$SECRET_DIR/route" "$SECRET_DIR/status.txt"; do
    [ -f "$f" ] || fail "arquivo ausente: $f"
    M=$(stat -c '%a' "$f")
    [ "$M" = "600" ] || fail "modo $M (esperado 600): $f"
  done
  echo "OK [2] modo 600 nos 7 arquivos"

  # --- 3) service get password == senha persistida == handoff --------------
  SVC_PW=$(opencode2-latest service get password 2>/dev/null | tr -d '\r\n')
  [ -n "$SVC_PW" ] || fail "service get password vazio"
  [ "$SVC_PW" = "$PW1" ] || fail "service get password != senha do handoff"
  [ "$SVC_PW" = "$(cat "$SECRET_DIR/password")" ] || fail "service get password != \$SECRET_DIR/password"
  echo "OK [3] service get password == senha persistida == handoff"

  # --- 4) service.json: NAO contem a senha do .env -------------------------
  [ -f "$SERVICE_JSON" ] || fail "service.json ausente"
  ENVPW=$(grep -E '^OPENCODE_PASSWORD=' "$REPO/.env" | head -n1 | cut -d= -f2- || true)
  if [ -n "$ENVPW" ]; then
    if grep -qF "$ENVPW" "$SERVICE_JSON"; then fail "service.json contem a senha do .env"; fi
    echo "OK [4] .env define senha e ela NAO esta no service.json"
  else
    echo "OK [4] .env nao define OPENCODE_PASSWORD (gate da senha do .env e vacuo por construcao)"
  fi
  JSON_PW=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("password",""))' "$SERVICE_JSON")
  [ "$JSON_PW" = "$SVC_PW" ] || fail "service.json.password != service get password"
  echo "OK [4] service.json.password == service get password"

  # --- 5) parser JSON: remote.route == route persistida --------------------
  ROUTE_PERSISTED=$(cat "$SECRET_DIR/route")
  [ -n "$ROUTE_PERSISTED" ] || fail "route persistida vazia"
  ROUTE_JSON=$(python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); r=d.get("remote"); print(r.get("route","") if isinstance(r,dict) else "")' "$SERVICE_JSON")
  [ "$ROUTE_JSON" = "$ROUTE_PERSISTED" ] || fail "remote.route ($ROUTE_JSON) != route persistida ($ROUTE_PERSISTED)"
  echo "OK [5] remote.route == route persistida ($ROUTE_PERSISTED)"

  # --- 6) padrao restrito: casa com serve --service, nao com standalone ----
  N_SVC=$(svc_pids | wc -l | tr -d ' ')
  [ "$N_SVC" -eq 1 ] || fail "daemons do service mode: $N_SVC (esperado 1 — nao duplica processo)"
  if printf '%s\n' 'opencode2 serve --port 4097' | grep -qE '[s]erve --service'; then
    fail "padrao restrito casou com um servidor standalone"
  fi
  if printf '%s\n' 'opencode web' | grep -qE '[s]erve --service'; then
    fail "padrao restrito casou com o opencode web do V1"
  fi
  echo "OK [6] padrao restrito: casa com serve --service, nao com standalone nem com opencode web"

  # --- 7) o daemon NAO abre o DB real do V1 --------------------------------
  DPID=$(svc_pid)
  [ -n "$DPID" ] || fail "daemon do service mode nao encontrado"
  N_REAL=$(ls -l /proc/"$DPID"/fd 2>/dev/null | grep -cF "$REAL_DB" || true)
  [ "$N_REAL" -eq 0 ] || fail "daemon abriu o DB real do V1 ($N_REAL fds)"
  N_ISO=$(ls -l /proc/"$DPID"/fd 2>/dev/null | grep -cF "$ISO_DB" || true)
  [ "$N_ISO" -ge 1 ] || fail "daemon nao abriu o DB isolado ($ISO_DB)"
  echo "OK [7] DB real nao aberto (0 fds) e DB isolado aberto ($N_ISO fds)"

  # --- 8) ntfy: topic publico recebe SO a URL publica ----------------------
  [ -s "$SECRET_DIR/ntfy-topic" ] || fail "topic do ntfy ausente"
  TOPIC=$(cat "$SECRET_DIR/ntfy-topic")
  NTFY_JSON=$(curl -s --max-time 20 "https://ntfy.sh/${TOPIC}/json?poll=1") || fail "poll do ntfy falhou"
  printf '%s' "$NTFY_JSON" | grep -qF "$URL1" || fail "ntfy nao contem a URL publica"
  if printf '%s' "$NTFY_JSON" | grep -qF "$PW1"; then fail "SENHA vazada no topic publico do ntfy"; fi
  if printf '%s' "$NTFY_JSON" | grep -qF "$PAIR1"; then fail "PAIRING LINK vazado no topic publico do ntfy"; fi
  if printf '%s' "$NTFY_JSON" | grep -qF '/auth/connect/'; then fail "pairing link vazado no topic publico do ntfy"; fi
  echo "OK [8] ntfy: URL publica presente, sem senha e sem pairing link"

  # --- 9) idempotencia: service start com o servico JA ATIVO --------------
  PID_A=$(svc_pid)
  opencode2-latest service start > /tmp/t14-servicestart.log 2>&1 || fail "service start com o servico ativo falhou"
  sleep 3
  PID_B=$(svc_pid)
  [ -n "$PID_B" ] || fail "daemon sumiu apos o service start idempotente"
  [ "$PID_A" = "$PID_B" ] || fail "service start reiniciou o daemon ($PID_A -> $PID_B)"
  echo "OK [9] idempotencia: service start com o servico ativo mantem o PID $PID_A"

  # --- 9b) GATES DE ASSERCAO (cada gate ABORTA com exit 1) -----------------
  # Bloco no FIM da fase com o servico ATIVO (logo apos o gate [9] e antes
  # do cleanup do gate [10]): os gates de DB real, padrao restrito,
  # idempotencia do `service start` e `remote.route` exigem daemon VIVO e
  # `service.json` PRESENTE — no fim do script o cleanup ja removeu o
  # `service.json` e derrubou o daemon, o que os tornaria vermelhos por
  # construcao (o gate passaria a medir o cleanup, nao a regressao).
  # Cada gate e uma linha e ABORTA (exit 1) — nao apenas imprime.

  # Gate 1: modo 600 dos 7 arquivos (um gate por arquivo)
  [ "$(stat -c %a "/tmp/opencode_tunnel_url.txt")" = "600" ] || { echo "ERRO: modo de /tmp/opencode_tunnel_url.txt != 600"; exit 1; }
  [ "$(stat -c %a "/tmp/opencode_tunnel_pair.txt")" = "600" ] || { echo "ERRO: modo de /tmp/opencode_tunnel_pair.txt != 600"; exit 1; }
  [ "$(stat -c %a "/tmp/opencode_tunnel_password.txt")" = "600" ] || { echo "ERRO: modo de /tmp/opencode_tunnel_password.txt != 600"; exit 1; }
  [ "$(stat -c %a "/root/.local/share/opencode/log/opencode.log")" = "600" ] || { echo "ERRO: modo de /root/.local/share/opencode/log/opencode.log != 600"; exit 1; }
  [ "$(stat -c %a "/root/.local/share/opencode-tunnel/launcher.log")" = "600" ] || { echo "ERRO: modo de /root/.local/share/opencode-tunnel/launcher.log != 600"; exit 1; }
  [ "$(stat -c %a "/root/.local/share/opencode-tunnel/route")" = "600" ] || { echo "ERRO: modo de /root/.local/share/opencode-tunnel/route != 600"; exit 1; }
  [ "$(stat -c %a "/root/.local/share/opencode-tunnel/status.txt")" = "600" ] || { echo "ERRO: modo de /root/.local/share/opencode-tunnel/status.txt != 600"; exit 1; }

  # Gate 2: o daemon do service mode NAO tem fd para o DB real (opencode/opencode.db)
  # Filtro por `comm` (como `svc_pids()`): o filtro por PID puro casaria com o
  # subshell do `$(...)`, cujo cmdline contem o literal do proprio comando
  # (falso positivo -> o gate viraria vazio e passaria como verde).
  DPID_G=$(ps -eo pid,comm,args | grep -vE '^[[:space:]]*[0-9]+[[:space:]]+(bash|sh|dash|zsh|ksh)[[:space:]]' | grep '[s]erve --service' | awk '{print $1}' | head -n1 || true); [ -n "$DPID_G" ] || { echo "ERRO: daemon do service mode nao encontrado"; exit 1; }; N_REAL_G=$(ls -l /proc/"$DPID_G"/fd 2>/dev/null | grep -cF "opencode/opencode.db" || true); [ "$N_REAL_G" -eq 0 ] || { echo "ERRO: DB real aberto"; exit 1; }

  # Gate 3: o padrao restrito `serve --service` NAO casa com um standalone `opencode2 serve`
  N_SVC_G=$(ps -eo pid,comm,args | grep -vE '^[[:space:]]*[0-9]+[[:space:]]+(bash|sh|dash|zsh|ksh)[[:space:]]' | grep -cE '[s]erve --service' || true); N_STD_G=$(ps -eo pid,comm,args | grep -vE '^[[:space:]]*[0-9]+[[:space:]]+(bash|sh|dash|zsh|ksh)[[:space:]]' | grep -cE '[o]pencode2 serve' || true); [ "$N_SVC_G" -eq 0 ] || [ "$N_STD_G" -eq 0 ] || { echo "ERRO: serve --service e opencode2 serve standalone coexistem"; exit 1; }

  # Gate 4: `service start` com o servico ATIVO -> exit 0 e PID do daemon inalterado
  # Mesmo filtro por `comm` do gate 2 (o PID tem de ser o do daemon, nao o de um shell).
  PID_A_G=$(ps -eo pid,comm,args | grep -vE '^[[:space:]]*[0-9]+[[:space:]]+(bash|sh|dash|zsh|ksh)[[:space:]]' | grep '[s]erve --service' | awk '{print $1}' | head -n1 || true); opencode2-latest service start > /tmp/t14-gate-servicestart.log 2>&1 || { echo "ERRO: service start com o servico ativo falhou"; exit 1; }; sleep 3; PID_B_G=$(ps -eo pid,comm,args | grep -vE '^[[:space:]]*[0-9]+[[:space:]]+(bash|sh|dash|zsh|ksh)[[:space:]]' | grep '[s]erve --service' | awk '{print $1}' | head -n1 || true); [ -n "$PID_B_G" ] && [ "$PID_A_G" = "$PID_B_G" ] || { echo "ERRO: service start reiniciou o daemon"; exit 1; }

  # Gate 5: `remote.route` do service.json (parser JSON) presente e == route persistida
  ROUTE_FILE_G=$(cat /root/.local/share/opencode-tunnel/route 2>/dev/null || true); ROUTE_JSON_G=$(python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); r=d.get("remote"); print(r.get("route","") if isinstance(r,dict) else "")' /root/.config/opencode/service.json 2>/dev/null || true); [ -n "$ROUTE_JSON_G" ] && [ "$ROUTE_JSON_G" = "$ROUTE_FILE_G" ] || { echo "ERRO: remote.route ausente ou divergente"; exit 1; }

  echo "OK [9b] gates de assercao: modo 600 nos 7 arquivos, DB real fechado, padrao restrito sem standalone, service start idempotente e remote.route == route persistida"

  # --- 10) SIGTERM: service.json removido, route persistida ---------------
  kill -TERM "$LPID1"
  for i in $(seq 1 30); do kill -0 "$LPID1" 2>/dev/null || break; sleep 1; done
  if kill -0 "$LPID1" 2>/dev/null; then fail "o launcher nao encerrou apos o SIGTERM"; fi
  [ ! -f "$SERVICE_JSON" ] || fail "service.json nao foi removido no cleanup"
  [ -s "$SECRET_DIR/route" ] || fail "route nao persistida fora do repo"
  echo "OK [10] SIGTERM: service.json removido e route persistida"

  # --- 11) o config global versionado NAO pode ficar com a chave em claro --
  # O launcher tem uma guarda de integridade FAIL-CLOSED (FIND-016): registra
  # o hash e uma copia byte-exata do conteudo do SNAPSHOT (pós-saneamento,
  # quando aplicável) ANTES da secao critica e, no fim (e no cleanup),
  # restaura esse conteudo e ABORTA (exit != 0) se a chave em claro tiver sido
  # introduzida. Este gate mede o ESTADO FINAL do config global depois da 1a
  # execucao completa (launcher encerrado + cleanup rodado). A deteccao e
  # ESTRUTURAL e usa a MESMA regra do launcher: so um valor LITERAL de
  # RENDER_API_KEY conta como vazamento (pega ate uma chave rotacionada); as
  # formas NAO-literal (`{env:...}`, `${VAR}`, `$VAR` e a string vazia) sao
  # LIMPOS — e a chave NUNCA e impressa.
  GLOBAL_CFG="$HOME/.config/opencode/opencode.jsonc"
  [ -f "$GLOBAL_CFG" ] || fail "config global ausente: $GLOBAL_CFG"
  CFG_CLEAR=$(python3 -c 'import re,sys; t=open(sys.argv[1],encoding="utf-8",errors="replace").read(); p=re.compile(r"\"RENDER_API_KEY\"\s*:\s*\"((?:[^\"\\]|\\.)*)\""); lit=lambda v: v!="" and not re.fullmatch(r"\{env:[^}]*\}",v) and not re.fullmatch(r"\$\{[A-Za-z_][A-Za-z0-9_]*\}",v) and not re.fullmatch(r"\$[A-Za-z_][A-Za-z0-9_]*",v); print("cleartext" if any(lit(m.group(1)) for m in p.finditer(t)) else "clean")' "$GLOBAL_CFG")
  [ "$CFG_CLEAR" = "clean" ] || fail "o config global versionado contem a RENDER_API_KEY em TEXTO CLARO (a chave nao e impressa)"
  echo "OK [11] config global versionado SEM a chave em claro (nenhum valor LITERAL de RENDER_API_KEY)"

  # --- 12) 2a execucao: MESMA URL publica, exatamente 1 daemon -------------
  rm -f "$H_URL" "$H_PAIR" "$H_PW"          # <- handoffs obsoletos da 1a execucao
  setsid bash "$LAUNCHER" > /tmp/t14-run2.log 2>&1 &
  LPID2=$!
  wait_handoffs || fail "os 3 handoffs nao apareceram na 2a execucao"
  URL2=$(cat "$H_URL")
  [ "$URL2" = "$URL1" ] || fail "URL publica mudou entre execucoes ($URL1 -> $URL2)"
  # o daemon da 2a execucao so sobe DEPOIS da secao critica (~19 s): esperar
  for i in $(seq 1 60); do
    if [ "$(svc_pids | wc -l | tr -d ' ')" -ge 1 ]; then break; fi
    sleep 1
  done
  N_SVC2=$(svc_pids | wc -l | tr -d ' ')
  [ "$N_SVC2" -eq 1 ] || fail "a 2a execucao duplicou o daemon ($N_SVC2)"
  echo "OK [12] 2a execucao: URL identica ($URL2) e exatamente 1 daemon"

  # --- 13) 2 launchers concorrentes: o 2o aborta sem tocar no 1o -----------
  kill -TERM "$LPID2"
  for i in $(seq 1 30); do kill -0 "$LPID2" 2>/dev/null || break; sleep 1; done
  wait_no_daemon || fail "o daemon da 2a execucao nao foi encerrado"
  setsid bash "$LAUNCHER" > /tmp/t14-conc1.log 2>&1 &
  LPIDC1=$!
  for i in $(seq 1 60); do
    if [ -n "$(svc_pid)" ]; then break; fi
    sleep 1
  done
  PIDC1=$(svc_pid)
  [ -n "$PIDC1" ] || fail "o 1o launcher concorrente nao subiu o daemon"
  timeout -s KILL 40 setsid bash "$LAUNCHER" > /tmp/t14-conc2.log 2>&1
  RC2=$?
  [ "$RC2" -ne 0 ] || fail "o 2o launcher concorrente NAO abortou (exit 0)"
  grep -qiE 'lock|Abortando' /tmp/t14-conc2.log || fail "o 2o launcher nao reportou lock"
  PIDC1B=$(svc_pid)
  [ "$PIDC1B" = "$PIDC1" ] || fail "o 2o launcher alterou o daemon do 1o ($PIDC1 -> $PIDC1B)"
  kill -0 "$PIDC1B" 2>/dev/null || fail "o daemon do 1o launcher morreu"
  echo "OK [13] concorrencia: o 2o abortou (exit $RC2) e o daemon do 1o segue vivo (PID $PIDC1B)"
  kill -TERM "$LPIDC1"
  for i in $(seq 1 30); do kill -0 "$LPIDC1" 2>/dev/null || break; sleep 1; done
  wait_no_daemon || fail "o daemon da execucao concorrente nao foi encerrado"

  # --- 14) SIGTERM na secao critica: os 3 handoffs ainda sao gravados ------
  rm -f "$H_URL" "$H_PAIR" "$H_PW"
  OFF=$(wc -c < "$LAUNCHER_LOG" 2>/dev/null || echo 0)
  setsid bash "$LAUNCHER" > /tmp/t14-sigterm.log 2>&1 &
  LPIDS=$!
  for i in $(seq 1 60); do
    if tail -c "+$((OFF + 1))" "$LAUNCHER_LOG" 2>/dev/null | grep -q 'Senha do servidor obtida'; then break; fi
    sleep 1
  done
  kill -TERM "$LPIDS"
  wait_handoffs || fail "os 3 handoffs NAO foram gravados apos o SIGTERM na secao critica"
  echo "OK [14] SIGTERM na secao critica: os 3 handoffs foram gravados"

  # --- 15) o V1 (opencode web na 4096) continua de pe ----------------------
  CODE=$(curl -s -o /dev/null -w '%{http_code}' --max-time 10 http://127.0.0.1:4096/)
  [ "$CODE" = "200" ] || fail "o V1 na 4096 respondeu $CODE (esperado 200)"
  echo "OK [15] V1 na 4096 continua respondendo 200"
  echo "T14: TODOS OS GATES PASSARAM"
  ```

- **Expected:** `bash -n` sem erro; **zero** ocorrências executáveis de `OPENCODE_CONFIG_DIR`; as 5 chamadas exigidas presentes (contagem executável **medida**: **5** — o gate [0] ancora o **início da linha** e o token `run_critical "$OPENCODE_BIN"`, então uma string de log que embuta o literal **não** satisfaz o gate: launcher sintético com 5 strings de log no formato `run_critical service set …` → contagem **0**); **contagem do bloco: 17 labels** (`0`–`15` + `9b`) / **18 statements `OK`** (gate `[4]` com **2** variantes executadas); os 3 handoffs existem com modo **600**; a URL pública é **não vazia**; `service get password` devolve uma senha **idêntica** à do handoff e à de `$SECRET_DIR/password`; o `service.json` **não** contém a senha do `.env` — o gate tem guarda `[ -n "$ENVPW" ]` porque o `.env` atual **não** define `OPENCODE_PASSWORD` (sem a guarda, `grep -qF ""` casaria com **tudo** e o gate seria um falso positivo permanente); o que amarra de fato a senha é `service.json.password == service get password`; `remote.route` (lido com **parser JSON**, nunca com `sed`) é **igual** à route persistida fora do repo; o daemon do service mode aparece em `ps` com `serve --service` e o padrão restrito **não** casa com `opencode2 serve --port 4097` nem com `opencode web`; o daemon tem **0** fds para o DB real do V1 e **≥1** para o DB isolado; o topic aleatório do ntfy **contém a URL pública** e **não** contém a senha nem o pairing link; `service start` com o serviço **já ativo** retorna exit 0 e mantém o **mesmo PID** do daemon; após o `SIGTERM` o `service.json` está **removido** e a route **persistida** fora do repo; o **config global versionado** (`~/.config/opencode/opencode.jsonc`) fica **sem a chave em claro** após a execução — o gate [11] detecta **estruturalmente** qualquer valor **literal** de `RENDER_API_KEY` (pega até uma chave rotacionada, sem precisar do valor em memória) — as formas **não-literal** (`{env:…}`, `${VAR}`, `$VAR` e `""`) são **limpas**, pela **mesma** regra do launcher — e **aborta** (exit 1) **sem imprimir a chave**; a **2ª execução produz a MESMA URL pública** e mantém **exatamente 1** daemon; o **2º launcher concorrente aborta** (exit ≠ 0, log com "lock") **sem tocar** no serviço do 1º, e o daemon do 1º **segue vivo** com o **mesmo PID**; um `SIGTERM` **durante a seção crítica** ainda resulta nos **3 handoffs gravados**; o V1 `opencode web` na **4096** continua respondendo **200** (o launcher não derruba o V1); os gates acima **abortam** (exit 1) em vez de apenas imprimir — o bloco de asserção roda no fim da fase com o serviço **ativo** (logo após o gate [9], antes do cleanup do gate [10]), porque os gates de DB real, padrão restrito, idempotência do `service start` e `remote.route` exigem daemon **vivo** e `service.json` **presente** (após o cleanup os dois não existem e os gates seriam vermelhos por construção — mediriam o cleanup, não a regressão); o gate [11] roda **depois** do gate [10] (launcher encerrado + `cleanup` executado) porque é a guarda de integridade **fail-closed** do launcher (FIND-016) que restaura o conteúdo original e aborta — medir o config global com o launcher ainda no ar mediria o meio da execução, não o estado final; os sub-gates 2, 3 e 4 do bloco [9b] filtram por `comm` (como `svc_pids()`) para não casar com o subshell do `$(...)`, cujo cmdline contém o literal do próprio comando — sem esse filtro o PID capturado seria o de um shell e o gate passaria como verde sem medir o daemon.

### T15 — Wrapper Termux (entrega da URL, do pairing link e da senha)

- [x] **Status:** concluído em [23/11/2026:09:30]
- **Depende de:** T14
- **Arquivos:** `bin/opencode-tunnel.sh` (novo), `shell/aliases.sh`
- **Estimativa:** ~175 linhas · 6 bullets · 2 arquivos (1 novo + 1 alterado) · ~8 min · Verification ~2 linhas / 5 gates · ~2 funções
- **Complexidade:** média

**Acceptance (Given/When/Then):**

- Given o canal nativo do V2 expõe o device via URL pública, When o wrapper `bin/opencode-tunnel.sh` é executado, Then ele sobe o proot com `--shared-tmp` e `exec ./run-opentunnel.sh`, mantém o padrão **fire-and-forget** (`disown` + PID file + wake lock) e registra o alias `opencode_tunnel` em `shell/aliases.sh`.
- Given o launcher gravou os handoffs, When o wrapper os lê, Then entrega ao usuário a **URL pública**, o **pairing link** e a **senha** — via `termux-notification` (botão "Abrir" para a URL, botão para copiar a senha) e via **ntfy** apenas a **URL pública** + um ponteiro para o handoff local (o topic do ntfy.sh é **público**: a senha e o pairing link **nunca** são enviados por ntfy — facts §8.2 item 1).
- Given a URL do tunnel é **pública**, When a notificação é montada, Then deixa explícito que o device está exposto à internet e que o acesso exige a senha ou o pairing link.
- Given o pairing link expira em 5 min, When a notificação é montada, Then informa a expiração e entrega também a senha (que é estável) como caminho alternativo.
- Given o wrapper carrega configuração, When lê o `.env`, Then o faz por `$SCRIPT_DIR` (raiz do repo), **nunca** pelo CWD, e mantém `PROJECT_DIR`, `LOG_FILE` e `PID_FILE` com os mesmos defaults atuais.
- Given o wrapper entrega a senha, When envia a notificação, Then a senha sai **apenas** pelo canal **local** (`termux-notification`, no próprio device) — o canal remoto (ntfy) recebe só a URL pública, porque o topic do ntfy.sh é legível por qualquer pessoa que conheça o nome (revisão de 13/11/2026 — FIND-001).

**Verification:**

- **Run:** `grep -nE "exec ./run-opentunnel.sh|disown|PID_FILE|termux-notification|ntfy|password|pair" bin/opencode-tunnel.sh; grep -n "opencode_tunnel" shell/aliases.sh; bash -n bin/opencode-tunnel.sh; rm -f /tmp/opencode_tunnel_url.txt /tmp/opencode_tunnel_pair.txt /tmp/opencode_tunnel_password.txt; PREFIX=/data/data/com.termux/files/usr PATH=/data/data/com.termux/files/usr/bin:$PATH /data/data/com.termux/files/usr/bin/bash /root/Projetos/opencode_termux/bin/opencode-tunnel.sh; sleep 45; ls -l /tmp/opencode_tunnel_url.txt /tmp/opencode_tunnel_pair.txt /tmp/opencode_tunnel_password.txt; [ -s /tmp/opencode_tunnel_url.txt ] || { echo "ERRO: handoff de URL ausente apos o wrapper"; exit 1; }; [ -s /tmp/opencode_tunnel_pair.txt ] || { echo "ERRO: handoff de pairing link ausente apos o wrapper"; exit 1; }; [ -s /tmp/opencode_tunnel_password.txt ] || { echo "ERRO: handoff de senha ausente apos o wrapper"; exit 1; }; cat /tmp/opencode_tunnel_url.txt; cat /tmp/opencode_tunnel_pair.txt; [ -s /tmp/opencode_tunnel_url.txt ] || { echo "ERRO: handoff ausente"; exit 1; }`
- **Expected:** `exec ./run-opentunnel.sh` presente; `disown` + PID file preservados; notificação com URL + senha + pairing link; alias `opencode_tunnel` registrado; `bash -n` sem erro; os 3 artefatos de handoff existem e a senha tem modo 600.; o wrapper **executado de verdade** entrega a URL pública e o pairing link (conteúdo não vazio) nos handoffs.; o wrapper roda **no Termux** (depende de `termux-notification` e do `proot-distro`) e é invocado pela forma **cross-shell** — o `bash` do proot ignoraria o shebang Termux e rodaria sem `$PREFIX`, o que invalidaria o falso-verde.; os 3 handoffs são **removidos ANTES** do wrapper (um handoff obsoleto de uma execução anterior produziria um **falso-verde** se o wrapper falhasse) e o `ls -l` + os gates `[ -s ... ]` rodam **DEPOIS** dele — o gate **aborta** se qualquer handoff ficar ausente ou vazio; a espera é de **45 s** (e não 15 s) porque a seção crítica do launcher faz ~5 chamadas à CLI do V2, de ~1–4 s cada, antes de gravar os handoffs; o gate exige handoff **não vazio** e a janela de 45 s cobre a seção crítica do launcher (~35–40 s).

### T16 — Stop scripts (service mode)

- [x] **Status:** concluído em [25/11/2026:00:22]
- **Depende de:** T14, T15
- **Arquivos:** `bin/opencode-tunnel-stop.sh` (novo), `shell/aliases.sh`
- **Estimativa:** ~525 linhas · 5 bullets · 3 arquivos (1 novo + 2 alterados) · ~10 min · Verification ~2 linhas / 5 gates · ~10 funções — **overrun do budget canônico (≤400 linhas)**, aceito pela regra do 2× (≤800) para planos com ≥4 tasks (este tem 27)
- **Complexidade:** alta

**Acceptance (Given/When/Then):**

- Given o serviço background do V2 está no ar, When o stop script é executado, Then a parada canônica é `<V2_BIN> service stop` → `rm -f ~/.config/opencode/service.json` → **preservação** da identidade em `~/.local/share/opentunnel` (**decisão**: preservar a route para mantê-la estável; a remoção só ocorre sob flag explícita, ex.: `--purge-identity`). — o binário do V2 é resolvido por variável (`OPENCODE_BIN`, default `opencode2-latest` **antes** do cutover e `opencode` **depois**): o subcomando `service` **não existe** no V1 1.19.3, que ainda é o binário `opencode` até a T24.
- Given o serviço compartilhado roda como `/.l2s/.l2s.opencode0001.0002 serve --service` (cmdline registrado nos facts §4.1), When o stop script procura residuais, Then usa o padrão `ps -eo pid,comm,args | grep -vE '^\s*[0-9]+\s+(bash|sh|dash|zsh|ksh)\s' | grep -cE "[s]erve --service|[o]pencode2 serve|[o]pencode2-latest serve|[o]pencode serve|[o]pencode web"` — **padrão amplo, só para contagem e só pós-cutover** (antes da T24 o V1 `opencode web` está **em produção** e contaria como residual); **pré-cutover** o gate é **restrito ao V2** (`[s]erve --service|[o]pencode2 serve|[o]pencode2-latest serve`, esperado `0`) e a identificação do processo do V1 é feita por **PID file / caminho do binário**, nunca por string genérica — o cmdline do serviço compartilhado (`/.l2s/.l2s.opencode0001.0002 serve --service`) **não** casa com `opencode serve` nem com `opencode2`, então um grep por esses nomes reportaria `0` falsos e deixaria o serviço vivo; o padrão inclui `opencode serve`/`opencode web` porque, **após** o cutover (T24), o binário `opencode` é o V2 e os canais standalone rodam `opencode serve`.
- Given a regra do ADR-009, When o stop script executa, Then a ordem kill graceful → kill -9 → `is_zombie()` → cleanup é preservada, e `stty sane` continua no final.
- Given o `opencode` do Termux é filho do TUI, When o stop script varre processos, Then identifica por PID file e/ou caminho do binário, **nunca** por string genérica — e **nunca** usa `pkill -f "opencode web"`.
- Given o stop script termina, When o usuário reexecuta o wrapper, Then o estado está limpo (sem `service.json`, sem processo residual) e o tunnel pode ser reaberto — **fato verificado** (facts §5.4): com a mesma route — a persistência da route em `~/.local/share/opentunnel/default/` foi confirmada entre stop/start.

**Riscos registrados:**

- Após o launcher encerrar (o cleanup remove o `service.json`), um **autostart** do serviço (facts §4.7) gera uma credencial **nova** — para usar as credenciais entregues, rodar o launcher de novo (ou reaplicar a persistida) antes.

**Verification:**

- **Run:** `grep -nE "service stop|service.json|opentunnel|is_zombie|stty sane|kill -0|pkill" bin/opencode-tunnel-stop.sh; grep -vE '^[[:space:]]*#' bin/opencode-tunnel-stop.sh | grep -cE 'pkill[^#]*-f[[:space:]]+"opencode web"'; bash -n bin/opencode-tunnel-stop.sh; rm -f /tmp/opencode_tunnel_url.txt /tmp/opencode_tunnel_pair.txt /tmp/opencode_tunnel_password.txt; PREFIX=/data/data/com.termux/files/usr PATH=/data/data/com.termux/files/usr/bin:$PATH /data/data/com.termux/files/usr/bin/bash /root/Projetos/opencode_termux/bin/opencode-tunnel.sh; sleep 45; PREFIX=/data/data/com.termux/files/usr PATH=/data/data/com.termux/files/usr/bin:$PATH /data/data/com.termux/files/usr/bin/bash /root/Projetos/opencode_termux/bin/opencode-tunnel-stop.sh; N=$(ps -eo pid,comm,args | grep -vE '^\s*[0-9]+\s+(bash|sh|dash|zsh|ksh)\s' | grep -cE "[s]erve --service|[o]pencode2 serve|[o]pencode2-latest serve"); echo "RESIDUAIS=$N"; [ "$N" -eq 0 ] || { echo "ERRO: processo residual"; exit 1; }; ls ~/.config/opencode/service.json 2>&1`
- **Expected:** presença de `service stop`, remoção de `service.json`, tratamento de `~/.local/share/opentunnel`, `is_zombie`, `stty sane` e `kill -0`; **zero** ocorrências **executáveis** de `pkill -f "opencode web"` (o grep ignora comentários — a regra pode ser citada em comentário); `bash -n` sem erro; após o stop, `RESIDUAIS=0` (o gate **aborta** se houver processo vivo) e `service.json` **ausente**; o gate filtra por `comm` (não por PID) — o filtro por PID não exclui os subshells do `$(...)`, cujo cmdline contém o literal do próprio comando, e produzia falso positivo não-determinístico; o TUI intacto; o wrapper e o stop são invocados pela forma **cross-shell** (aliases Termux não existem no shell do agente); o gate é **restrito ao V2** — o V1 `opencode web` está **em produção** até a T24 e não pode ser contado como residual; a janela de 45 s cobre a seção crítica do launcher (~35–40 s).

### T17 — Definir o destino dos scripts Cloudflare/Tailscale

- [x] **Status:** concluído em [25/11/2026:20:01] — **DISPENSADA por decisão do usuário** (25/11/2026): usar apenas o canal OpenTunnel; os scripts Cloudflare/Tailscale permanecem no V1, sem migração para o V2.
- **Depende de:** T14, T15
- **Arquivos:** `run-cloudflare-tunnel.sh`, `run-opencode-tailscale.sh`, `bin/opencode-web.sh`, `bin/opencode-tailscale.sh`, `bin/opencode-web-stop.sh`, `bin/opencode-tailscale-stop.sh`
- **Complexidade:** média

**Decisão:**

A T17 está **dispensada por decisão do usuário** (25/11/2026): o **OpenTunnel** é o **único canal remoto em uso**. Os scripts Cloudflare/Tailscale **permanecem no V1**, sem migração para o V2; o `cloudflared` foi encerrado e o `opencode web` do V1 continua rodando localmente na porta 4096. A migração desses scripts fica para uma task futura, se o usuário quiser.

**Acceptance (Given/When/Then):**

- Given os aliases `opencode_web`, `opencode_tailscale`, `opencode_web_stop` e `opencode_tailscale_stop` são usados pelo usuário, When a T17 é avaliada, Then **nada é migrado**: os scripts Cloudflare/Tailscale **permanecem no V1**, com o comportamento atual preservado, e a T17 é registrada como **dispensada**.
- Given o modo standalone do V2, When `run-cloudflare-tunnel.sh` e `run-opencode-tailscale.sh` são avaliados, Then **nenhuma alteração** é aplicada — eles continuam usando `opencode web` do V1 e **não** definem `OPENCODE_PASSWORD`; a migração para `opencode serve` fica para uma task futura, se o usuário quiser.
- Given o binário `opencode` ainda é o V1 antes do cutover (T24), When os scripts Cloudflare/Tailscale são avaliados, Then fica registrado que **não há** resolução por `OPENCODE_BIN` nem teste com `OPENCODE_BIN=opencode2` — os scripts seguem apontando para o V1, e o `opencode web` do V1 continua rodando localmente na porta 4096.
- Given o `.env` é carregado, When os scripts Cloudflare/Tailscale rodam, Then o comportamento atual do V1 é **preservado** — o `.env` vem de `$SCRIPT_DIR` (raiz do repo), **nunca** do CWD, e a senha **não** é lida do `.env`; nenhuma mudança é feita pela T17.
- Given a decisão do usuário, When a T17 é encerrada, Then o plano registra explicitamente: o **OpenTunnel** é o **único canal remoto em uso**, o `cloudflared` foi **encerrado** e o `opencode web` do V1 continua rodando local na 4096; a migração dos scripts Cloudflare/Tailscale fica para uma task futura, se o usuário quiser.
- Given o stop script do canal legado precisa derrubar o `opencode web` do V1, When `bin/opencode-web-stop.sh` é avaliado, Then a **limpeza por porta** (`lsof -ti :<porta>` / `fuser -n tcp <porta>`) é **preservada** — o bloco Termux da T24 aborta com "porta 4096 ainda ocupada" se o V1 não for derrubado por porta (o PID file pode não existir).

**Verification:**

- **Run:** `grep -vE '^[[:space:]]*#' run-cloudflare-tunnel.sh | grep -nE "opencode (web|db)"; grep -vE '^[[:space:]]*#' run-opencode-tailscale.sh | grep -nE "opencode (web|db)"; grep -nE "opencode serve|OPENCODE_PASSWORD|OPENCODE_BIN" run-cloudflare-tunnel.sh run-opencode-tailscale.sh; grep -n "exec ./run-" bin/opencode-web.sh bin/opencode-tailscale.sh`
- **Expected:** os 2 launchers **mantêm** `opencode web` (V1) e **zero** ocorrências de `opencode serve`/`OPENCODE_PASSWORD`/`OPENCODE_BIN` — **nenhuma migração** foi aplicada; `exec ./run-*` preservado nos 2 wrappers. **Gate de conformidade documental** (a task foi **dispensada**, logo não exige migração): confirma que os scripts Cloudflare/Tailscale seguem no V1 e que o canal remoto em uso é **apenas o OpenTunnel**; o grep exclui linhas de comentário (a proibição pode ser citada em comentário).

### T18 — Migrar `bin/limpar-opencode.sh` (sem `opencode db`)

- [ ] **Status:** pendente
- **Depende de:** T14
- **Arquivos:** `bin/limpar-opencode.sh`
- **Complexidade:** média

**Acceptance (Given/When/Then):**

- Given `opencode db` foi removido no V2, When a T18 é executada, Then o script para de invocar `opencode db` e limpa o DB por **remoção do arquivo** (com o serviço parado), **preservando** `auth.json` e `account.json`.
- Given o serviço background do V2 pode estar rodando, When o script limpa, Then ele **para o serviço antes** (`opencode2-latest service stop` — o subcomando `service` **não existe** no V1, que ainda é o binário `opencode` antes do cutover; o script resolve o binário do V2 por variável, ex.: `OPENCODE_BIN`, default `opencode2-latest`) e **remove** `~/.config/opencode/service.json` (que contém a senha em texto claro dentro do repo).
- Given o script valida o ambiente, When o comando de teste é reescrito, Then usa um subcomando que existe no V2 (ex.: `opencode2 stats` ou `opencode2 api`) e falha com mensagem clara se a versão for < 2.
- Given o script é executado, When a limpeza termina, Then informa o que foi removido e o que foi preservado, e não apaga `auth.json`/`account.json` sem confirmação explícita.

**Verification:**

- **Run:** `grep -nE "opencode2? db|auth\.json|account\.json|service stop|service\.json|stats|api|opencode2-latest|OPENCODE_BIN" bin/limpar-opencode.sh; grep -vE '^[[:space:]]*#' bin/limpar-opencode.sh | grep -c "opencode db"; bash -n bin/limpar-opencode.sh`
- **Expected:** **zero** ocorrências de `opencode db`; presença das guardas de `auth.json`/`account.json`, de `service stop`, da remoção de `service.json` e de um subcomando V2 válido; `bash -n` sem erro; o grep exclui linhas de comentário (a proibição pode ser citada em comentário).

### T19 — Migrar `scripts/setup.sh` (instalação da última estável)

- [ ] **Status:** pendente
- **Depende de:** T8
- **Arquivos:** `scripts/setup.sh`, `.config/opencode/opencode-version.txt` (novo)
- **Complexidade:** média

**Acceptance (Given/When/Then):**

- Given o setup hoje só detecta a versão do opencode instalado, When a T19 é executada, Then ele **instala** o V2 resolvendo `@opencode/cli@latest` no momento da instalação e **grava a versão resolvida** em `.config/opencode/opencode-version.txt` (nunca `@latest` sem registro).
- Given a instalação no Termux, When o setup roda, Then usa a receita validada: shim `.termux-os-linux-shim.cjs` (`os.platform = () => "linux"`) criado **antes** do install, `NODE_OPTIONS="--require $SHIM"` **escopado à invocação** (nunca exportado), `npm install --force` e a dep arm64 pedida **explicitamente** (`@opencode/cli-linux-arm64@<versão>`).
- Given o setup roda em device novo, When executa, Then mantém o symlink de `~/.config/opencode` e o `npm install` em `.config/opencode` funcionando como antes, e **não** apaga `auth.json`/`account.json`.
- Given o setup imprime a versão, When termina, Then imprime a versão **resolvida** (a do arquivo de versão), e **nunca** invoca `opencode upgrade`/`update` (no Termux tentariam reinstalar pelo método errado e sobrescreveriam o prefixo isolado).
- Given o prefixo isolado do V2, When o setup instala, Then não colide com o binário `opencode` do V1 no PATH (o pacote publica `opencode` e `opencode2`; só o `opencode2` deve ser exposto).
- Given a política é "última estável", When o setup resolve `@opencode/cli@latest`, Then a versão resolvida é instalada **no prefixo `opencode-v2-latest`** (sobrescrevendo-o) e gravada em `.config/opencode/opencode-version.txt` — o alvo da promoção (T24) é sempre o prefixo `opencode-v2-latest`, e a T24 aborta se `opencode2-latest --version` não coincidir com a versão gravada.
- Given a versão resolvida é gravada em `.config/opencode/opencode-version.txt`, When o arquivo é lido, Then contém o **semver puro** (`2.2.6`, sem prefixo `@opencode/cli/`, sem sufixo, com newline final) — a T24 e a T22 comparam esse valor com `grep -qF` contra a saída de `--version` (`opencode v2.2.6`), e um formato diferente abortaria a promoção.

**Verification:**

- **Run:** `grep -nE "@opencode/cli@latest|opencode-version.txt|termux-os-linux-shim|cli-linux-arm64|NODE_OPTIONS|CONFIG_LINK|npm install|opencode-v2-latest" scripts/setup.sh; grep -vE '^[[:space:]]*#' scripts/setup.sh | grep -c "opencode upgrade"; grep -vE '^[[:space:]]*#' scripts/setup.sh | grep -c "export NODE_OPTIONS"; bash -n scripts/setup.sh; npm ls --prefix /data/data/com.termux/files/usr/opt/opencode-v2-latest --depth=0 2>&1 | head -5; cat .config/opencode/opencode-version.txt`
- **Expected:** resolução de `@opencode/cli@latest` + gravação da versão resolvida presentes; shim e dep arm64 explícita presentes; `NODE_OPTIONS` escopado (nunca `export`); symlink e `npm install` preservados; **zero** ocorrências de `opencode upgrade`; `bash -n` sem erro; **zero** ocorrências de `export NODE_OPTIONS` (a env var é escopada à invocação); o grep exclui linhas de comentário (a proibição pode ser citada em comentário); o prefixo `opencode-v2-latest` é o alvo da instalação e o `opencode-version.txt` contém o semver puro.

### T20 — Decidir e tratar a dependência de plugin órfã

- [ ] **Status:** pendente
- **Depende de:** T12
- **Arquivos:** `.config/opencode/package.json`, `.opencode/package.json`
- **Complexidade:** média

**Acceptance (Given/When/Then):**

- Given não existe nenhuma fonte de plugin no repositório e nenhuma chave `plugin` nas configs, When a T20 é executada, Then a decisão está registrada no ADR-010 (T23) e os dois `package.json` ficam coerentes entre si (mesma versão do `@opencode-ai/plugin`, ou ambos removidos).
- Given a dependência é mantida, When `npm install` roda em `.config/opencode`, Then a versão do plugin é compatível com o runtime do V2 e o `package-lock.json` é atualizado.
- Given a dependência é removida, When `npm install` roda, Then o setup continua funcionando (o `npm install` do setup já é `|| true`) e nenhuma skill/agent depende do pacote.

**Verification:**

- **Run:** `cat .config/opencode/package.json .opencode/package.json | grep -n "@opencode-ai/plugin"; V1=$(grep -o '"@opencode-ai/plugin": *"[^"]*"' .config/opencode/package.json | head -1); V2=$(grep -o '"@opencode-ai/plugin": *"[^"]*"' .opencode/package.json | head -1); echo "V1=$V1 V2=$V2"; [ "$V1" = "$V2" ] || [ -z "$V1" ] || [ -z "$V2" ] && echo "plugin: mesma versao ou ausente em um dos lados" || echo "ERRO: versoes divergentes do plugin"; git diff --stat -- .config/opencode/package.json .config/opencode/package-lock.json .opencode/package.json .opencode/package-lock.json`
- **Expected:** as duas árvores declaram a mesma versão (ou nenhuma), e o diff **escopado** mostra apenas os arquivos de package manifest/lock — o plano em si está modificado durante a execução e não conta; as duas versões do `@opencode-ai/plugin` são **iguais** ou uma das duas está **ausente** — o plugin órfão é removido de forma consistente.

### Checkpoint 4 — Scripts, setup e plugin prontos (T13–T20)

- **Verificar:** a mitigação de skills está aplicada no repo e nenhum script do repo referencia mais `opencode web` ou `opencode db`.
- **Validação:** `grep -rnE "opencode (web|db)" bin/ scripts/ run-*.sh` → nenhum resultado (exceto documentação histórica, que deve ser atualizada na T21).

### T21 — Atualizar a documentação principal

- [ ] **Status:** pendente
- **Depende de:** T14, T15, T16, T18, T19
- **Nota:** a T17 foi **dispensada por decisão do usuário** (25/11/2026) e, por isso, **não é pré-requisito** da T21.
- **Arquivos:** `AGENTS.md`, `README.md`, `docs/opencode-v2-migration-notes.md`
- **Complexidade:** média

**Acceptance (Given/When/Then):**

- Given o `AGENTS.md` documenta `npm install -g opencode-linux-arm64 --force` e a seção "Scripts de Execução" descreve `opencode web`, When a T21 é executada, Then as instruções passam a documentar a instalação do V2 (receita do Termux com shim + `npm install --force` + dep arm64 explícita + `NODE_OPTIONS` escopado) e o uso de `opencode serve` / `opencode service`.
- Given o V2 exige senha, When a T21 é executada, Then o `AGENTS.md` e o `README.md` documentam `OPENCODE_PASSWORD` (standalone), `service set password` (service mode), a necessidade de entregar a senha/link `pair` ao usuário e o comportamento do serviço compartilhado.
- Given o canal remoto mudou, When a T21 é executada, Then os docs descrevem o **OpenTunnel** (`opencode pair --remote`) como **único canal remoto em uso**, registram que o Cloudflare/Tailscale **permanecem no V1** (scripts **não migrados** — T17 dispensada) e devem ser documentados como tal, e mantêm o registro de que a URL pública expõe o device à internet.
- Given as convenções do repo, When a T21 é executada, Then as convenções ainda válidas (`--shared-tmp`, `exec`, `fire-and-forget` #21505, `0.0.0.0` crasha no proot, `stty sane`, `.env` via `$SCRIPT_DIR`, nunca `pkill -f "opencode web"`) permanecem intactas.
- Given a regressão de skills da 2.2.6, When a T21 é executada, Then os docs registram a mitigação (`skills` array — path relativo + `~`, **verificada na T13**; fallback com paths absolutos) e o fato de que o V2 não desce em diretórios que contenham `SKILL.md` na raiz.
- Given `docs/opencode-v2-migration-notes.md` afirma "instalar sempre `@opencode/cli@2.0.32` … Nunca `@latest`", When a T21 é executada, Then o documento passa a refletir a política **última estável** (resolver `@latest` no install + gravar a versão resolvida) e a apontar para `docs/opencode-v2-facts-20261109.md` como fonte factual, mantendo o histórico do que foi verificado em 2.0.32.

**Riscos registrados:**

- Após o launcher encerrar (o cleanup remove o `service.json`), um **autostart** do serviço (facts §4.7) gera uma credencial **nova** — para usar as credenciais entregues, rodar o launcher de novo (ou reaplicar a persistida) antes.

**Verification:**

- **Run:** `grep -nE "opencode-linux-arm64|opencode web" AGENTS.md README.md | grep -v 'pkill -f "opencode web"'; grep -nE "opencode serve|opencode service|OPENCODE_PASSWORD|service set password|pair --remote|termux-os-linux-shim" AGENTS.md README.md`
- **Expected:** nenhuma ocorrência **viva** do binário/uso V1 antigo — as ocorrências remanescentes devem ser **menções históricas** (ex.: a regra `nunca pkill -f "opencode web"`, a nota de que `0.0.0.0` crasha no proot) ou ter sido **migradas** para `serve`/`service`; o filtro do Run exclui apenas a linha do `pkill`, então cada ocorrência remanescente precisa ser revisada individualmente; o novo método de instalação, `serve`/`service`, a senha e o OpenTunnel documentados em ambos.

### T22 — Atualizar a documentação de orquestração

- [ ] **Status:** pendente
- **Depende de:** T12, T21
- **Arquivos:** `docs/MULTI_AGENT_ORCHESTRATION.md`, `AI_HANDOVER.md`
- **Complexidade:** média

**Acceptance (Given/When/Then):**

- Given `docs/MULTI_AGENT_ORCHESTRATION.md` referencia `opencode debug agent` e a versão 1.19.3, When a T22 é executada, Then passa a referenciar `opencode debug agents` e a versão **2.2.6** (ou a versão resolvida registrada em `.config/opencode/opencode-version.txt`), com as permissões descritas no schema V2.
- Given `AI_HANDOVER.md` é um snapshot histórico, When a T22 é executada, Then ele é atualizado com um bloco "Migração V2" datado e um link para o ADR-010, preservando o histórico anterior.
- Given o service mode não descobre o config do projeto, When a T22 é executada, Then os docs registram que `OPENCODE_CONFIG` (path absoluto) é obrigatório no service mode e que `OPENCODE_PASSWORD` é ignorado nesse modo.

**Verification:**

- **Run:** `grep -nE "debug agent\b|1\.19\.3" docs/MULTI_AGENT_ORCHESTRATION.md AI_HANDOVER.md; grep -nE "debug agents|2\.2\.[0-9]+|OPENCODE_CONFIG" docs/MULTI_AGENT_ORCHESTRATION.md AI_HANDOVER.md; grep -qF "$(cat .config/opencode/opencode-version.txt)" docs/MULTI_AGENT_ORCHESTRATION.md AI_HANDOVER.md && echo "versao resolvida presente" || echo "versao resolvida ausente"`
- **Expected:** o comando no singular e a versão 1.19.3 só aparecem em contexto explicitamente histórico; `debug agents`, a versão do V2 e `OPENCODE_CONFIG` presentes; a versão **resolvida** (de `.config/opencode/opencode-version.txt`) aparece nos docs — o check aceita qualquer `2.2.x`, não só a validada em 2.2.6.

### T23 — Registrar o ADR da migração

- [ ] **Status:** pendente
- **Depende de:** T21, T22
- **Arquivos:** `docs/decisions/ADR-010-migracao-opencode-v2-ga.md` (novo), `docs/decisions/README.md` (índice, se existir)
- **Complexidade:** média

**Acceptance (Given/When/Then):**

- Given o formato dos ADR-008 e ADR-009 existentes, When a T23 é executada, Then o ADR-010 segue o mesmo template (Status / Date / Context / Decision / Alternatives Considered / Consequences / Related) e, **se** o repo tiver um índice de ADRs, ele passa a referenciar o ADR-010 — o repo hoje tem ADR-001..ADR-009 e **não** tem índice, então a task deve **criar** `docs/decisions/README.md` com a lista ou registrar explicitamente a decisão de não criá-lo.
- Given as decisões tomadas, When a T23 é executada, Then o ADR registra: target **última estável** (2.2.6) e por que não fixar 2.0.32; `web`→`serve`; Basic auth `opencode:<senha>` + `OPENCODE_PASSWORD` (standalone) vs `service set password` (service mode); isolamento do DB via `OPENCODE_DB` prefixado por invocação; `debug agent`→`debug agents`; `opencode db` removido; serviço compartilhado; **OpenTunnel** como canal principal (e por que não Cloudflare/Tailscale); a decisão sobre o plugin.
- Given o V1 1.19.3 **também** honra `OPENCODE_DB` (verificado: falha com `Database is not empty and has no session table`), When a T23 é executada, Then o ADR registra que `OPENCODE_DB` deve ser **sempre** scoped ao processo do V2 (prefixo por invocação), nunca exportado no shell/`.env`.
- Given a regressão de skills da 2.2.6, When a T23 é executada, Then o ADR registra a causa raiz (o scanner não desce em diretórios com `SKILL.md` na raiz), a ausência de knob de config e a mitigação (`skills` array — path relativo + `~`, **verificada na T13**; fallback com paths absolutos), com o **follow-up** de reportar upstream.
- Given a forma nativa equivalente extraída do output efetivo do V2, When a T23 é executada, Then o ADR registra o **follow-up** de conversão nativa V2 — `mcp` → `mcp.servers`, `model` → `{providerID, model}`, `skills.paths` → `skills`, `permission.skill` → `permissions: [{action, resource, effect}]` — **sem** converter os arquivos agora (shape V1 dual-compatible mantido).

**Verification:**

- **Run:** `ls docs/decisions/; head -20 docs/decisions/ADR-010-migracao-opencode-v2-ga.md; grep -nE "^## " docs/decisions/ADR-010-migracao-opencode-v2-ga.md; { test -f docs/decisions/README.md && grep -q "ADR-010" docs/decisions/README.md && echo "índice referencia o ADR-010"; } || { grep -q "índice" docs/decisions/ADR-010-migracao-opencode-v2-ga.md && echo "decisão de não criar índice registrada no ADR"; } || echo "ERRO: nem o índice nem o ADR registram a decisão"`
- **Expected:** o arquivo ADR-010 existe com as seções do template real do repo (Status / Date / Context / Decision / Alternatives Considered / Consequences / Related) visíveis no `grep -nE "^## "`; o índice de ADRs referencia o ADR-010 — ou, se o repo não tiver índice, o ADR registra explicitamente essa decisão.

### Checkpoint 5 — Documentação e ADR alinhados com o código

- **Verificar:** a documentação descreve o comportamento real já implementado nos scripts.
- **Validação:** `grep -rnE "opencode (web|db)" AGENTS.md README.md docs/ AI_HANDOVER.md` → apenas menções históricas marcadas como tal. **Isenção:** snapshots datados e docs externas não são reescritas — `docs/SESSION_CONTEXT_*.md`, `docs/decisions/ADR-00[1-9]-*.md` (registro histórico de decisões) e `docs/tailscale/README.md` (doc externa do Tailscale) podem conter as ocorrências, desde que marcados como históricos. **Isenção adicional:** `docs/opencode-v2-migration-notes.md` e `docs/opencode-v2-facts-20261109.md` são snapshots factuais datados — **não** reescrever (reescrever o doc canônico de fatos seria grave); a T21 atualiza o `migration-notes` de forma **pontual** (política de versão), não por reescrita.

### T24 — Cutover: promover o V2 e migrar o DB com backup verificado

- [ ] **Status:** pendente
- **Depende de:** T8, T13, T14, T15, T16, T19, T20, T21
- **Arquivos:** `/data/data/com.termux/files/usr/lib/node_modules/` (npm global do Termux), `/usr/bin/opencode`, `/usr/local/bin/opencode2`
- **Complexidade:** alta

**Acceptance (Given/When/Then):**

- Given o backup da T1 verificado por SHA-256 e o TUI ativo identificado, When a T24 é executada, Then o `opencode web` do V1 é parado **antes** de qualquer escrita no DB, e o binário V1 (`opencode-linux-arm64`) é preservado para rollback.
- Given o V2 é promovido, When `opencode --version` é executado, Then retorna a versão **última estável** (a registrada em `.config/opencode/opencode-version.txt`) e `opencode2 --version` retorna a mesma, com `opencode` e `opencode2` apontando para o mesmo binário V2.
- Given o DB do V1 tem ~3,1 GB, When o V2 é iniciado **sem** `OPENCODE_DB` para forçar a migração nativa, Then o processo termina sem erro e `opencode2 debug paths` mostra o DB no caminho padrão; se a migração nativa falhar, Then o operator restaura o backup da T1 e usa `OPENCODE_DB` apontando para uma cópia isolada, sem perda de dados.
- Given `OPENCODE_DB` **não** exportado no ambiente do Termux, When o V1 é reiniciado, Then o V1 **não** é afetado — o `OPENCODE_DB` fica no prefixo do comando do V2, nunca no shell/`.env` (o V1 **também** honra `OPENCODE_DB` e falha com `Database is not empty and has no session table`).
- Given o cutover, When o serviço background sobe, Then ele é iniciado com `OPENCODE_CONFIG` absoluto (o config do projeto não é descoberto sozinho, porque o daemon faz `chdir($HOME)`) e com a senha definida via `service set password`.
- Given a versão resolvida em `.config/opencode/opencode-version.txt` é **diferente** da versão validada em T8–T12 (ex.: 2.2.7 vs 2.2.6), When o cutover é executado, Then a versão resolvida é instalada **side-by-side** e **revalidada** antes da promoção — contagem de skills (≥ 92 com a mitigação), auth Basic, service mode + `OPENCODE_CONFIG` e `pair --remote` — e só então é promovida a `opencode`.
- Given o DB do V1 tem ~3,1 GB, When o cutover é executado, Then a migração nativa é **primeiro testada numa cópia** do DB real (com `OPENCODE_DB` apontando para a cópia) antes de ser aplicada in-place, e o espaço livre é ≥ 4 GB no momento do cutover.
- Given o DB real continuou crescendo desde o snapshot da T1 (08/11), When o cutover é executado, Then um **snapshot fresco** é gerado em `/root/backups/opencode-v2-cutover-<data>/` (data do cutover) contendo `.db` + `.db-wal` + `.sha256`, **antes** da migração in-place, e passa a ser a fonte **primária** do rollback (T26); o backup da T1 fica como último recurso.

**Verification:**

> **Dois shells:** o agente roda **dentro do proot** (`HOME=/root`, sem `PREFIX`, `/tmp` = `$PREFIX/tmp` compartilhado, repo em `/root/Projetos/opencode_termux`, binários V2 em `/usr/local/bin`); os wrappers `bin/*.sh` são **Termux** (shebang Termux, dependem de `$PREFIX`) e **não** são aliases disponíveis dentro do proot. Invocação de um script Termux a partir do proot: `PREFIX=/data/data/com.termux/files/usr PATH=/data/data/com.termux/files/usr/bin:$PATH /data/data/com.termux/files/usr/bin/bash /root/Projetos/opencode_termux/bin/<script>.sh`.

- **Run (bloco Termux — para o V1):** `command -v lsof >/dev/null || { echo "ERRO: lsof ausente"; exit 1; }; PREFIX=/data/data/com.termux/files/usr PATH=/data/data/com.termux/files/usr/bin:$PATH /data/data/com.termux/files/usr/bin/bash /root/Projetos/opencode_termux/bin/opencode-web-stop.sh; sleep 2; P=$(lsof -ti :4096 2>/dev/null || true); [ -z "$P" ] || { echo "ERRO: porta 4096 ainda ocupada por $P"; exit 1; }`
- **Run (bloco proot — para o V2, tira o snapshot e ensaia a migração):** `command -v opencode2-latest >/dev/null || { echo "ERRO: opencode2-latest ausente"; exit 1; }; opencode2-latest service stop; rm -f ~/.config/opencode/service.json; sleep 3; N=$(ps -eo pid,comm,args | grep -vE '^\s*[0-9]+\s+(bash|sh|dash|zsh|ksh)\s' | grep -cE "[s]erve --service|[o]pencode2 serve|[o]pencode2-latest serve|[o]pencode serve|[o]pencode web"); echo "RESIDUAIS=$N"; [ "$N" -eq 0 ] || { echo "ERRO: servidor ainda vivo — snapshot abortado"; exit 1; }; BK=/root/backups/opencode-v2-cutover-$(date +%Y%m%d_%H%M); df -h /root | tail -1; df -h /tmp | tail -1; [ "$(df -BM --output=avail /root | tail -1 | tr -dc '0-9')" -ge 4096 ] || { echo "ERRO: menos de 4 GB livres em /root"; exit 1; }; [ "$(df -BM --output=avail /tmp | tail -1 | tr -dc '0-9')" -ge 4096 ] || { echo "ERRO: menos de 4 GB livres em /tmp"; exit 1; }; mkdir -p "$BK"; cp ~/.local/share/opencode/opencode.db "$BK"/; cp ~/.local/share/opencode/opencode.db-wal "$BK"/ 2>/dev/null || true; sha256sum "$BK"/opencode.db > "$BK"/opencode.db.sha256; if [ -f "$BK"/opencode.db-wal ]; then sha256sum "$BK"/opencode.db-wal > "$BK"/opencode.db-wal.sha256; fi; diff <(sha256sum "$BK/opencode.db" | cut -d' ' -f1) <(cut -d' ' -f1 "$BK/opencode.db.sha256"); mkdir -p /tmp/cutover-probe; cp "$BK"/opencode.db /tmp/cutover-probe/; [ -f "$BK"/opencode.db-wal ] && cp "$BK"/opencode.db-wal /tmp/cutover-probe/; OPENCODE_PASSWORD=senha-de-teste-123 OPENCODE_DB=/tmp/cutover-probe/opencode.db opencode2-latest serve --hostname 127.0.0.1 --port 4098 >/tmp/cutover-probe.log 2>&1 & PID=$!; sleep 10; curl -s -o /dev/null -w '%{http_code}\n' -u "opencode:senha-de-teste-123" http://127.0.0.1:4098/api/agent; kill $PID; wait $PID 2>/dev/null; rm -rf /tmp/cutover-probe; opencode --version; opencode2-latest --version; opencode2-latest --version | grep -qF "$(cat /root/Projetos/opencode_termux/.config/opencode/opencode-version.txt)" || { echo "ERRO: opencode-v2-latest nao corresponde a versao resolvida — revalide antes de promover"; exit 1; }; ln -sf /data/data/com.termux/files/usr/opt/opencode-v2-latest/node_modules/.bin/opencode2 /usr/bin/opencode; ln -sf /data/data/com.termux/files/usr/opt/opencode-v2-latest/node_modules/.bin/opencode2 /usr/local/bin/opencode2; opencode --version | grep -qF "$(cat /root/Projetos/opencode_termux/.config/opencode/opencode-version.txt)" || { echo "ERRO: V2 nao promovido — in-place abortado"; exit 1; }; opencode2 --version | grep -qF "$(cat /root/Projetos/opencode_termux/.config/opencode/opencode-version.txt)" || { echo "ERRO: opencode2 nao aponta para a versao promovida"; exit 1; }; OPENCODE_PASSWORD=senha-de-teste-123 opencode serve --hostname 127.0.0.1 --port 4099 >/tmp/cutover-inplace.log 2>&1 & PID2=$!; sleep 15; curl -s -o /dev/null -w '%{http_code}\n' -u "opencode:senha-de-teste-123" http://127.0.0.1:4099/api/agent; kill $PID2; wait $PID2 2>/dev/null; opencode2-latest debug paths | grep -i db; ls -lh ~/.local/share/opencode/`
- **Expected:** o bloco Termux para o `opencode web` do V1; no bloco proot, `RESIDUAIS=0` **antes** do `cp` (o V1 foi parado pelo bloco Termux e o daemon do V2 por `opencode2-latest service stop` — **não** por `opencode service stop`, que no V1 é um subcomando **inexistente**; o snapshot **não** é tirado de um DB vivo, o que produziria um par `.db`/`.db-wal` misto); o gate filtra por `comm` (não por PID) — o filtro por PID não exclui os subshells do `$(...)`, cujo cmdline contém o literal do próprio comando, e produzia falso positivo não-determinístico; espaço livre ≥ 4 GB em `/root` **e** em `/tmp` (a cópia descartável do probe fica em `/tmp` = `$PREFIX/tmp`); o snapshot fresco é criado em `/root/backups/opencode-v2-cutover-<data>/` com `.db`, `.db.sha256` e — **se** o WAL existir — `.db-wal` + `.db-wal.sha256` (após uma parada limpa o SQLite pode ter checkpointado e removido o `-wal`); o `diff` **não** produz saída; o probe out-of-place roda contra uma **cópia descartável** em `/tmp/cutover-probe/` (o V2 migra **sobre a cópia**, nunca sobre o snapshot — se o probe usasse o próprio `$BK/opencode.db`, a migração reescreveria o arquivo, o SHA-256 do snapshot deixaria de valer, o `diff` da T26 seria inatingível e o rollback restauraria um DB do V2, que o V1 não abre) e responde `200` em `/api/agent`; a cópia é removida ao final; o probe usa **`opencode2-latest`** (o binário da última estável, o mesmo que será promovido) para que out-of-place e in-place usem o **mesmo** motor de migração; após a promoção, o `opencode serve` **sem** `OPENCODE_DB` (migração nativa **in-place** contra o DB padrão) sobe e responde `200` em `/api/agent`; `debug paths` mostra o DB no caminho padrão (`~/.local/share/opencode/opencode.db`); o backup da T1 permanece intacto; a asserção de promoção **aborta** o passo in-place se `opencode --version` não for a versão registrada em `.config/opencode/opencode-version.txt` — o V1 1.19.3 **também** tem `opencode serve`, então sem essa checagem o probe in-place subiria o V1 contra o DB real e o Expected seria exercitado **sem** a migração nativa acontecer (falso-verde silencioso); a porta 4096 fica **sem processo** após o bloco Termux (o `ps` do proot enxerga os processos do Termux, mas a checagem por porta é a asserção direta); a promoção é **explícita**: `/usr/bin/opencode` passa a apontar para o binário do V2 (o symlink do V1 é preservado para o rollback); a guarda usa `df -BM` (MB) contra o threshold `4096` — `-BG` devolveria o valor em GB e abortaria indevidamente; a promoção re-aponta **os dois** symlinks (`/usr/bin/opencode` e `/usr/local/bin/opencode2`) para o binário do V2 — sem isso, `opencode`=2.2.6 e `opencode2`=2.0.32 e o gate final falharia; a promoção re-aponta `/usr/bin/opencode` **e** `/usr/local/bin/opencode2` — nenhum symlink `/usr/local/bin/opencode` é criado (o PATH do proot tem `/usr/local/bin` antes de `/usr/bin`, então ele sombrearia o V1 restaurado no rollback).

### T25 — Testes E2E no device

- [ ] **Status:** pendente
- **Depende de:** T24
- **Arquivos:** nenhum (teste); evidência em `docs/SESSION_CONTEXT_<data>.md` (T27)
- **Complexidade:** alta

**Acceptance (Given/When/Then):**

- Given o cutover feito, When `opencode_tunnel` é executado, Then o serviço background sobe, o túnel OpenTunnel abre, a **URL pública** e o **pairing link** são entregues via ntfy + notificação Termux, e a UI V2 responde pelo túnel — o health-check usa a rota **conhecida** `/api/agent` autenticada **e** valida `content-type: application/json` (status HTTP sozinho não basta: rota inexistente sob `/api/*` devolve 401 **sem** credencial e 404 **com** credencial, e qualquer path fora de `/api/*` devolve 200 text/html do SPA).
- Given o cutover feito, When `opencode_web` (Cloudflare) e `opencode_tailscale` são avaliados, Then **ambos permanecem no V1** (scripts **não migrados** — T17 dispensada) e **não** são exigidos como canais remotos em modo standalone V2: o **único canal remoto em uso** é o **OpenTunnel**; o `opencode web` do V1 segue servindo localmente na 4096 e o `cloudflared` permanece encerrado.
- Given o `serve` do V2, When `opencode2 api --server http://127.0.0.1:49374 GET /api/agent` é executado com a senha, Then retorna JSON 200 sem `UnauthorizedError`.
- Given os scripts de stop, When `opencode_tunnel_stop`, `opencode_web_stop` e `opencode_tailscale_stop` são executados, Then nenhum processo `opencode` sobra (verificado por `ps`) e o TUI **não** foi morto.
- Given o canal público, When a UI é usada, Then a latência pelo relay é aceitável para a UX (medir e registrar — o relay mediu 1.329 s vs 0.027 s local).

**Verification:**

> **Dois shells:** ver a nota da T24. O `opencode2 api` roda **no proot** (o cliente oficial do V2); os wrappers `opencode_tunnel*` / `opencode_web_stop` / `opencode_tailscale_stop` são **Termux**.

- **Run (bloco Termux — sobe o canal e valida pelo túnel):** `PREFIX=/data/data/com.termux/files/usr PATH=/data/data/com.termux/files/usr/bin:$PATH /data/data/com.termux/files/usr/bin/bash /root/Projetos/opencode_termux/bin/opencode-tunnel.sh; sleep 20; URL=$(cat /tmp/opencode_tunnel_url.txt); SENHA=$(cat /tmp/opencode_tunnel_password.txt); curl -s -o /dev/null -w '%{http_code} %{content_type}\n' -u "opencode:$SENHA" "$URL/api/agent"`
- **Run (bloco proot — probe do cliente oficial, com o serviço ainda vivo):** `SENHA=$(cat /tmp/opencode_tunnel_password.txt); OPENCODE_PASSWORD="$SENHA" opencode2-latest api --server http://127.0.0.1:49374 GET /api/agent`
- **Run (bloco Termux — stop dos 3 canais):** `PREFIX=/data/data/com.termux/files/usr PATH=/data/data/com.termux/files/usr/bin:$PATH /data/data/com.termux/files/usr/bin/bash /root/Projetos/opencode_termux/bin/opencode-tunnel-stop.sh; PREFIX=/data/data/com.termux/files/usr PATH=/data/data/com.termux/files/usr/bin:$PATH /data/data/com.termux/files/usr/bin/bash /root/Projetos/opencode_termux/bin/opencode-web-stop.sh; PREFIX=/data/data/com.termux/files/usr PATH=/data/data/com.termux/files/usr/bin:$PATH /data/data/com.termux/files/usr/bin/bash /root/Projetos/opencode_termux/bin/opencode-tailscale-stop.sh`
- **Run (bloco proot — residuais, última asserção):** `N=$(ps -eo pid,comm,args | grep -vE '^\s*[0-9]+\s+(bash|sh|dash|zsh|ksh)\s' | grep -cE "[s]erve --service|[o]pencode2 serve|[o]pencode2-latest serve|[o]pencode serve|[o]pencode web"); echo "RESIDUAIS=$N"; [ "$N" -eq 0 ] || { echo "ERRO: processo residual"; exit 1; }`
- **Expected:** `200 application/json` no túnel; o `opencode2 api` contra o serviço em `127.0.0.1:49374` devolve JSON `200` sem `UnauthorizedError` — o probe roda **antes** dos stop scripts, porque o `opencode_tunnel_stop` derruba o daemon do service mode e o autostart do `api` **não** está verificado (facts §4.7 registra o autostart apenas do `pair`); após os 3 stop scripts, `RESIDUAIS=0` (padrão que inclui `opencode serve` e `opencode web`) — a checagem de residuais é a **última** asserção e **aborta** se houver processo vivo; o gate filtra por `comm` (não por PID) — o filtro por PID não exclui os subshells do `$(...)`, cujo cmdline contém o literal do próprio comando, e produzia falso positivo não-determinístico; **pré-condição**: o TUI está fechado durante a janela (qualquer comando de cliente autostarta o serviço compartilhado, que reabre o DB e quebraria o gate final de `RESIDUAIS=0`).

### T26 — Rollback testado

- [ ] **Status:** pendente
- **Depende de:** T24, T25
- **Arquivos:** `docs/rollback-opencode-v2.md` (novo)
- **Complexidade:** média

**Acceptance (Given/When/Then):**

- Given o cutover feito, When o procedimento de rollback é executado num ambiente de teste (restore do DB + reativação do V1), Then o V1 volta a servir a UI em `http://127.0.0.1:4096` e `opencode --version` volta a `1.19.3`.
- Given o rollback, When o DB é restaurado, Then o checksum SHA-256 do DB restaurado é **igual** ao registrado no **snapshot fresco** da T24 (ou ao da T1, se o fresco não existir) — o snapshot fresco é a fonte **primária**, para não descartar o que foi gravado entre o snapshot da T1 e o cutover.
- Given o rollback, When o V1 é reativado, Then o binário V1 (`opencode-linux-arm64`) segue preservado e o `opencode` volta a apontar para ele, sem reinstalar do zero.
- Given o restore do DB, When o `.db` é copiado de volta, Then o `.db` e o `.db-wal` do backup são restaurados **juntos** e o `.db-shm` vivo (derivado, de outra geração) é removido antes — o WAL vivo pertence a outra geração do DB (salt e `page_count` divergentes) e, se deixado no lugar, seria reaplicado sobre o `.db` restaurado (estado misto), enquanto os frames commitados do backup (não checkpointados) seriam perdidos — com o **servidor em produção (V2, service mode) parado antes** do swap e o **V1 reiniciado depois**.
- Given o rollback devolve o V1 para produção, When o `opencode_web` é reiniciado, Then a senha é definida via **`OPENCODE_SERVER_PASSWORD`** (o V1 1.19.3 **ignora** `OPENCODE_PASSWORD` — sem essa variável o V1 sobe **desprotegido** e o `cloudflared` o expõe publicamente; facts §8.1); o `docs/rollback-opencode-v2.md` documenta essa diferença entre V1 e V2.

**Verification:**

> **Dois shells:** ver a nota da T24. O swap do DB e o `service stop` rodam **no proot**; os wrappers `opencode_*_stop` e `opencode_web` são **Termux**.

- **Run (bloco Termux — stop dos 3 canais):** `PREFIX=/data/data/com.termux/files/usr PATH=/data/data/com.termux/files/usr/bin:$PATH /data/data/com.termux/files/usr/bin/bash /root/Projetos/opencode_termux/bin/opencode-tunnel-stop.sh; PREFIX=/data/data/com.termux/files/usr PATH=/data/data/com.termux/files/usr/bin:$PATH /data/data/com.termux/files/usr/bin/bash /root/Projetos/opencode_termux/bin/opencode-web-stop.sh; PREFIX=/data/data/com.termux/files/usr PATH=/data/data/com.termux/files/usr/bin:$PATH /data/data/com.termux/files/usr/bin/bash /root/Projetos/opencode_termux/bin/opencode-tailscale-stop.sh`
- **Run (bloco proot — para o serviço do V2 e troca o DB):** `command -v opencode2-latest >/dev/null || { echo "ERRO: opencode2-latest ausente"; exit 1; }; opencode2-latest service stop; rm -f ~/.config/opencode/service.json; sleep 3; N=$(ps -eo pid,comm,args | grep -vE '^\s*[0-9]+\s+(bash|sh|dash|zsh|ksh)\s' | grep -cE "[s]erve --service|[o]pencode2 serve|[o]pencode2-latest serve|[o]pencode serve|[o]pencode web"); echo "RESIDUAIS=$N"; [ "$N" -eq 0 ] || { echo "ERRO: servidor ainda vivo — swap abortado"; exit 1; }; BK=$(ls -dt /root/backups/opencode-v2-cutover-* 2>/dev/null | head -1); [ -n "$BK" ] || BK=/root/backups/opencode-v1-backup-20261108_0017; echo "BACKUP USADO: $BK"; ls -l "$BK"/opencode.db "$BK"/opencode.db.sha256; [ -f "$BK"/opencode.db-wal ] && ls -l "$BK"/opencode.db-wal; rm -f ~/.local/share/opencode/opencode.db-wal ~/.local/share/opencode/opencode.db-shm; cp "$BK"/opencode.db ~/.local/share/opencode/; [ -f "$BK"/opencode.db-wal ] && cp "$BK"/opencode.db-wal ~/.local/share/opencode/ || true; diff <(sha256sum ~/.local/share/opencode/opencode.db | cut -d' ' -f1) <(cut -d' ' -f1 "$BK/opencode.db.sha256"); ln -sf /data/data/com.termux/files/usr/lib/node_modules/opencode-linux-arm64/bin/opencode /usr/bin/opencode; opencode --version`
- **Run (bloco Termux — sobe o V1 com senha):** `export OPENCODE_SERVER_PASSWORD=senha-de-teste-123; PREFIX=/data/data/com.termux/files/usr PATH=/data/data/com.termux/files/usr/bin:$PATH /data/data/com.termux/files/usr/bin/bash /root/Projetos/opencode_termux/bin/opencode-web.sh; sleep 10; curl -s -o /dev/null -w '%{http_code}\n' http://127.0.0.1:4096/; curl -s -o /dev/null -w '%{http_code}\n' http://127.0.0.1:4096/api/agent; curl -s -o /dev/null -w '%{http_code}\n' -u "opencode:senha-de-teste-123" http://127.0.0.1:4096/api/agent`
- **Expected:** o Run **imprime** `BACKUP USADO: <path>` — o backup **durável** usado é o **snapshot fresco** da T24 (o diretório `/root/backups/opencode-v2-cutover-*` mais recente) ou, se nenhum existir, o da T1 (`/root/backups/opencode-v1-backup-20261108_0017/`) — o `.db` e o `.sha256` **sempre**; o `.db-wal` (e o `.db-wal.sha256`) **só se existirem** (após uma parada limpa o SQLite pode ter checkpointado e removido o `-wal` — a restauração do par é condicional); `RESIDUAIS=0` **antes** do swap (o V1 foi parado pelo bloco Termux e o daemon do V2 por `opencode2-latest service stop` — **não** por `opencode service stop`, que no V1 é um subcomando **inexistente**; pós-cutover o binário `opencode` é o V2 e os canais standalone rodam `opencode serve`); o gate filtra por `comm` (não por PID) — o filtro por PID não exclui os subshells do `$(...)`, cujo cmdline contém o literal do próprio comando, e produzia falso positivo não-determinístico; **pré-condição**: o TUI está fechado durante a janela do swap (qualquer comando de cliente autostarta o serviço compartilhado, que reabre o DB); o `diff` **não** produz saída (hash do `.db` restaurado == hash registrado); `opencode --version` volta a `1.19.3`; a UI do V1 responde `200` em `http://127.0.0.1:4096/`; e em `/api/agent` **registrar o status real** do V1 — o esperado é `401` **sem** credencial e `200` **com** `-u "opencode:<senha>"`, mas o V1 1.19.3 foi observado respondendo `200 application/json` **sem** credencial no device em 11/11/2026 (facts §8.1 item 3 — facts §6.1 cobriu só as versões V2); a asserção é **condicional**: o que **não** pode acontecer é o V1 responder `200` **sem** credencial **e** sem `OPENCODE_SERVER_PASSWORD` definido (o V1 **ignora** `OPENCODE_PASSWORD`; sem ela o V1 ficaria desprotegido atrás do túnel público). **Integridade:** o snapshot fresco da T24 grava `.db.sha256` **e** `.db-wal.sha256` — o par `.db`/`.db-wal` é verificado pelos dois hashes; o backup da T1 (08/11) cobre o `.db` **e** o `.db-wal`, mas **só** o `.db` tem checksum (limitação registrada no ADR-010, T23).; o rollback **restaura o symlink** `/usr/bin/opencode` → binário do V1 (sem isso, `opencode --version` continuaria retornando o V2); o rollback **não** precisa remover nada em `/usr/local/bin`, porque a T24 nunca cria `/usr/local/bin/opencode` — apenas re-aponta `/usr/local/bin/opencode2`.

### T27 — Fechamento documental e índice de planos

- [ ] **Status:** pendente
- **Depende de:** T23, T26
- **Arquivos:** `.opencode/plans/README.md`, `docs/SESSION_CONTEXT_<data>.md` (novo)
- **Complexidade:** baixa

**Acceptance (Given/When/Then):**

- Given o plano concluído, When a T27 é executada, Then `.opencode/plans/README.md` lista o plano em "Ativos" (ou "Arquivados", se já movido para `archive/`) com o commit de referência e o **status atualizado** (a linha atual diz "execução não iniciada" e está desatualizada).
- Given a migração concluída, When a T27 é executada, Then o novo `docs/SESSION_CONTEXT_<data>.md` documenta o estado final (versões instaladas, caminhos de config, formato do DB, auth por senha, canal remoto OpenTunnel, comandos operacionais e lições aprendidas).
- Given o plano concluído, When a T27 é executada, Then o Feature List JSON do plano tem todas as features com `status: "done"` e os checkboxes de todas as tasks marcados `[x]` com o timestamp de conclusão.

**Verification:**

- **Run:** `grep -n "20261022_1023_migracao-opencode-2.0" .opencode/plans/README.md .opencode/plans/archive/README.md 2>/dev/null; ls docs/SESSION_CONTEXT_*.md; grep -cE "^- \[ \]" .opencode/plans/20261022_1023_migracao-opencode-2.0.md .opencode/plans/archive/20261022_1023_migracao-opencode-2.0.md 2>/dev/null; grep -o '"status": "do[n]e"' .opencode/plans/20261022_1023_migracao-opencode-2.0.md | wc -l; grep -cE "^- \[x\].*[Cc]oncluído em \[[0-9]{2}/[0-9]{2}/[0-9]{4}:[0-9]{2}(:[0-9]{2})?\]" .opencode/plans/20261022_1023_migracao-opencode-2.0.md .opencode/plans/archive/20261022_1023_migracao-opencode-2.0.md 2>/dev/null`
- **Expected:** o plano aparece no índice (ativo ou arquivado) com status coerente; o novo SESSION_CONTEXT existe com o padrão de nome do repositório; **zero** checkboxes pendentes no plano, seja na pasta ativa ou em `archive/` (o plano pode ser movido no fechamento); **27** features do Feature List JSON marcadas como concluídas (a contagem é feita sobre o literal de status das features — o Expected **não** o repete literalmente, para não se auto-contar); **27** checkboxes `[x]` com timestamp de conclusão no formato `[DD/MM/YYYY:HH:MM]` ou `[DD/MM/YYYY:HH:MM:SS]` (qualquer capitalização).

### Checkpoint Final — Migração concluída e reversível (T24–T27)

- **Verificar:** todas as tasks acima concluídas, cutover validado E2E, rollback testado e fechamento documental feito.
- **Validação:** `opencode --version` → a versão-alvo registrada no install; `opencode2 debug agents` → 5 agentes do repo + `build`/`plan`; E2E do canal remoto respondendo JSON autenticado; `opencode_web_stop` sem órfãos; checksum do DB de rollback idêntico ao do **snapshot fresco** da T24 (fallback: o backup da T1, se o fresco não existir).

## Riscos

> **Nota de replanejamento (10/11/2026):** tabela reescrita no replanejamento — o conteúdo reflete o canal **OpenTunnel nativo do V2**, a política de versão "última estável" e a numeração T1–T27.

| Risco | Probabilidade | Impacto | Mitigação |
| --- | --- | --- | --- |
| A 2.2.6+ **regressou o carregamento de skills** (não desce em diretórios que contenham `SKILL.md` na raiz) → perde as 9 refs de RN/Expo | **Alta** | **Alto** | Mitigação via `skills` array com path relativo + `~` (T13) → 92 skills; não existe knob de config (verificado); follow-up: reportar upstream (T23) |
| O service mode **não descobre o `opencode.json` do projeto** (o daemon faz `chdir($HOME)`) → perde `model`, `permission.skill` × 50 e `skills.paths` | **Alta** | **Alto** | `OPENCODE_CONFIG` com path **absoluto** em todo start do serviço (T14); verificado: skill-perms 0 → 50 (contagem por slot; facts §8.5) |
| `OPENCODE_PASSWORD` / `OPENCODE_SERVER_PASSWORD` são **ignorados** em service mode → o tunnel abre mas a API devolve 401 | **Alta** | **Alto** | Senha só via `service set password` (T14); health-check por rota conhecida + `content-type` (T25) |
| `service.json` grava a senha em **texto claro dentro do repo** (via symlink `~/.config/opencode`) | **Média** | **Alto** | Já ignorado pela regra `.config/opencode/service.json` na raiz do `.gitignore`; removido no stop (T16) e no cleanup (T18); o `service set env` também persiste o `RENDER_API_KEY` **em texto claro** no mesmo arquivo → a origem do valor deve ser explícita (`/root/.bashrc`/`/root/.profile`, modo 600) e a rotação da chave segue pendente com o usuário |
| O topic do **ntfy.sh é público** → a senha do servidor e o pairing link vazam para qualquer pessoa que conheça o nome do topic | **Alta** | **Alto** | Medido: **18** mensagens públicas com a senha (facts §8.2 item 1). O launcher envia **só** a URL pública + ponteiro para o handoff local (T14); a senha sai apenas pelo canal **local** `termux-notification` (T15). **Rotacionar** a senha exposta e usar topic aleatório por device (persistido fora do repo, 600) |
| O CLI do V2 **loga o próprio argv** → `service set <chave> <valor>` grava o **valor** no `~/.local/share/opencode/log/opencode.log` (nascido em modo 644) e no `ps` durante a chamada (CWE-214) | **Alta** | **Alto** | Medido: **41** linhas com `service set password` e **39** com `service set env` (facts §8.2 item 2). Mitigação: log endurecido para **600** antes de qualquer `service set` + limpeza das linhas expostas com backup; a senha **não** é impressa no stdout/log do launcher. Correção de raiz depende do upstream |
| O `service.json` fora do schema **estrito** do V2 faz o CLI **regenerar** `remote.route` → a URL pública muda a cada exposição | **Média** | **Médio** | Medido: com o arquivo válido a route é preservada; com `remote: true` legado ela é regenerada (facts §8.2 itens 5 e 6). A route é persistida fora do repo (600) e restaurada num `service.json` válido antes de qualquer `service set` (T14) |
| Um filho em background herda o fd do `flock` → o lock fica retido **para sempre** e nenhum launcher volta a rodar | **Média** | **Médio** | Medido: `sleep` órfão (PPID 1) mantinha o lock após o launcher morrer (facts §8.2 item 12). O fd 9 é fechado em **todos** os filhos (`run_critical` e o `sleep` do loop) |
| O relay do OpenTunnel (`opentunnel.xyz`) é de **terceiro** e sem SLA → canal público indisponível | **Média** | **Médio** | Cloudflare/Tailscale **permanecem no V1** (não migrados — T17 dispensada); o `cloudflared` foi **encerrado** e o V1 local segue na 4096; a migração fica para task futura, se o usuário quiser; `pair` local disponível para acesso na rede local |
| Latência do relay **~49×** a local (1.329 s vs 0.027 s) → UX degradada | **Média** | **Médio** | Medir no E2E (T25); Tailscale como alternativa de baixa latência |
| `pair` gera link **one-time com expiração de 5 min** → notificação com link morto | **Alta** | **Baixo** | A notificação entrega também a senha (estável) e a URL pública (T15) |
| `opencode upgrade`/`update` no Termux tentam reinstalar pelo método errado e **sobrescrevem o prefixo isolado** | **Média** | **Médio** | Proibido no setup (T19) e documentado (T21); `OPENCODE_DISABLE_AUTOUPDATE` disponível |
| `@opencode/cli@latest` evolui com **breaking changes** não testados — entre 2.0.32 e 2.2.6 já houve: `opencode db` removido, `debug agent` → `debug agents`, regressão de skills e mudança do schema de `model`/`permission`) | **Alta** | **Médio** | Política "última estável" com a **versão resolvida gravada** (T19); revalidação por task (T8–T12) antes do cutover |
| O V2 **altera/migra o DB `opencode.db` do V1** in-place (mesmo caminho nos 3 canais), quebrando o fallback | **Alta** | **Alto** | Isolar com `OPENCODE_DB` prefixado por invocação (T4, T11) até o cutover; no cutover, a mitigação real é o **restore do backup durável** da T1 (T24, T26); o V1 **também** honra `OPENCODE_DB` → nunca exportar no shell/`.env` |
| Migração nativa de ~3,1 GB de sessões excede o espaço em disco ou demora excessivamente | **Média** | **Alto** | Confirmar espaço livre ≥ 4 GB antes do cutover; testar a migração numa **cópia** do DB real; fallback: `OPENCODE_DB` apontando para cópia isolada (T24) |
| O serviço compartilhado é **sticky** e autostarta → processos órfãos e portas ocupadas, confundidos com o TUI | **Média** | **Médio** | Stop scripts param o `serve` **e** o `service` (T16); verificação por `ps -eo pid,comm,args \| grep -vE '^\s*[0-9]+\s+(bash\|sh\|dash\|zsh\|ksh)\s' \| grep -cE "[s]erve --service\|[o]pencode2 serve\|[o]pencode2-latest serve"` (T25); nunca `pkill -f "opencode web"` |
| `run-cloudflare-tunnel.sh` morrer junto com o TUI (é filho do processo do TUI) durante o cutover | **Média** | **Médio** | Identificar e reiniciar o TUI explicitamente antes do cutover; o wrapper fire-and-forget (com `disown`) é o ponto de entrada suportado (T24/T25) |
| Dependência de plugin `@opencode-ai/plugin` órfã quebrar o `npm install` do setup | **Média** | **Baixo** | Decidir e registrar no ADR antes do cutover (T20, T23); o `npm install` do setup já é `\|\| true` |
| Loss de funcionalidade: algum comando V1 removido ainda referenciado por scripts ou docs | **Média** | **Médio** | Varredura `grep -rnE "opencode (web\|db)"` (Checkpoint 4/5); `debug agent`→`debug agents` (T22) |

## Verificação Final

> **Nota de replanejamento (10/11/2026):** lista alinhada à política de versão (última estável resolvida e registrada) e ao canal OpenTunnel.

1. `opencode --version` → a versão **última estável** registrada em `.config/opencode/opencode-version.txt`; `opencode2 --version` → a mesma.
2. `opencode2 debug agents` → inclui `task-build`, `task-planner`, `dev`, `code-review`, `git-commit`.
3. `opencode2 debug config` → lista a config global do repo e a do projeto, sem warnings de schema.
4. `grep -rnE "opencode (web|db)" bin/ scripts/ run-*.sh` → **nenhuma** ocorrência.
5. `URL=$(cat "$PREFIX/tmp/opencode_tunnel_url.txt"); SENHA=$(cat "$PREFIX/tmp/opencode_tunnel_password.txt"); curl -s -o /dev/null -w '%{http_code} %{content_type}\n' -u "opencode:$SENHA" "$URL/api/agent"` → `200` + `application/json`; sem `-u` → `401`.
6. `opencode_tunnel_stop` → `ps -eo pid,comm,args | grep -vE '^\s*[0-9]+\s+(bash|sh|dash|zsh|ksh)\s' | grep -cE "[s]erve --service|[o]pencode2 serve|[o]pencode2-latest serve|[o]pencode serve|[o]pencode web"` → `0` e TUI intacto.
7. Checksum SHA-256 do DB de rollback idêntico ao do **snapshot fresco** da T24 (fallback: o backup da T1, se o fresco não existir).
8. `git status` limpo no commit final; plano arquivado e índice `.opencode/plans/README.md` atualizado.

## Feature List

> **Nota de replanejamento (10/11/2026; estado do Feature List atualizado em 25/11/2026):** `id`/`name`/`status` ajustados para a nova numeração (T1–T17 = `done`, T18–T27 = `pending`; **17 done / 10 pending**); `name` = título exato da task e `acceptance` = um item por bullet do bloco **Acceptance** da task correspondente.

```json
{
  "features": [
    { "id": 1, "name": "T1 — Backup integral do ambiente V1", "status": "done", "acceptance": ["Given o V1 rodando com ~3,1 GB de `opencode.db` em `~/.local/share/opencode/`, When a T1 é executada, Then existe uma cópia verbatim de `opencode.db`, `opencode.db-wal`, `opencode.db-shm`, `auth.json` e `account.json` num diretório de backup com checksum SHA-256 registrado.", "Given o diretório global `~/.config/opencode` (symlink para o repo), When a T1 é executada, Then existe um tarball do conteúdo resolvido de `.config/opencode/` (skills + agents + jsonc + package.json), sem seguir o symlink como link."] },
    { "id": 2, "name": "T2 — Consolidar as notas de breaking changes V1→V2", "status": "done", "acceptance": ["Given o levantamento empirico já feito (CLI, auth, DB, serviço compartilhado), When a T2 é executada, Then `docs/opencode-v2-migration-notes.md` documenta, com o comando que comprova cada um: remoção de `web`/`db`, `debug agent`→`debug agents`, API em `/api/*`, Basic auth `opencode:<senha>`, `OPENCODE_PASSWORD`, colisão de DB `opencode.db` nos 3 canais, autostart do `serve --service` e o fato de `latest` = 2.2.6 (2.1.3 em 22/10/2026).", "Given a nota de migração, When um leitor sem contexto busca \"como o V2 exige senha do servidor\", Then encontra a resposta com o trecho de código-fonte extraído do binário que a comprova."] },
    { "id": 3, "name": "T3 — Instalar o V2 2.0.32 em prefixo isolado (sem colisão com o V1)", "status": "done", "acceptance": ["Given o V1 instalado em `/data/data/com.termux/files/usr/lib/node_modules/opencode-linux-arm64` com bin `opencode`, When a T3 é executada, Then `opencode --version` continua retornando `1.19.3` e `opencode2 --version` retorna `2.0.32`, sem sobrescrever o binário V1.", "Given o prefixo isolado, When a T3 é executada, Then `npm ls --prefix <prefixo> @opencode/cli` mostra exatamente `2.0.32` e `npm view @opencode/cli@latest version` (2.2.6) **não** foi usado."] },
    { "id": 4, "name": "T4 — PoC funcional do V2 com DB e senha isolados", "status": "done", "acceptance": ["Given `OPENCODE_DB` apontando para um arquivo vazio isolado, When `opencode2 serve --hostname 127.0.0.1 --port 4097` é executado, Then o arquivo de DB criado fica no caminho isolado e o processo V2 **não tem NENHUM fd** para `~/.local/share/opencode/opencode.db` (verificado via `/proc/<pid>/fd`) — tem fds **apenas** para `$OPENCODE_DB{,-wal,-shm}`.", "Given o mesmo PoC, When se inspeciona `/proc/<pid>/fd`, Then o log do V2 aparece como fd para `~/.local/share/opencode/log/opencode.log` (**mesmo inode** do log do V1) — `OPENCODE_DB` isola o **DB**, **não** o log.", "Given `OPENCODE_PASSWORD=senha-de-teste-123`, When `curl -u opencode:senha-de-teste-123 http://127.0.0.1:4097/api/agent` é executado, Then a resposta é JSON HTTP 200; e sem `-u`, Then é HTTP 401 com `UnauthorizedError`.", "Given o `serve` do V2 rodando, When `opencode2 api --server http://127.0.0.1:4097 GET /api/agent` é executado, Then retorna JSON (sem `UnauthorizedError`), provando que `OPENCODE_PASSWORD` satisfaz o cliente oficial."] },
    { "id": 5, "name": "T5 — Validar a config global (shape V1 mantido) sob o V2", "status": "done", "acceptance": ["Given a config global atual usa shape V1 (`mcp` como objeto, `RENDER_API_KEY` como `{env:RENDER_API_KEY}`), When a T5 é executada, Then o arquivo **mantém o shape V1** (o V1 1.19.3 está em produção e lê os mesmos arquivos — converter `mcp` → `mcp.servers` quebraria o V1) e **não** ganha paths absolutos de skills (a autodescoberta de `~/.config/opencode/skills` já cobre).", "Given a config global mantida em shape V1, When `opencode2 debug config` é executado, Then a saída lista a config global do repositório (`/root/.config/opencode/opencode.jsonc`) **e** a config do projeto (`/root/Projetos/opencode_termux/opencode.json`), o servidor MCP `render` aparece configurado (traduzido pelo V2 para `mcp.servers`), e **nenhum aviso de schema desconhecido** é emitido.", "Given a config global dual-compatible, When `opencode debug config` (V1) é executado, Then o mesmo arquivo é lido sem erro e o servidor MCP `render` aparece com o mesmo shape (`mcp.render`)."] },
    { "id": 6, "name": "T6 — Validar a config do projeto (shape V1 mantido) sob o V2", "status": "done", "acceptance": ["Given o `opencode.json` usa shape V1 (`permission.skill`, `skills.paths`, `model`), When a T6 é executada, Then o arquivo **mantém o shape V1** (o V1 1.19.3 está em produção e lê os mesmos arquivos — converter para o shape nativo V2 quebraria as permissões de skill do V1).", "Given o shape V1 mantido, When `opencode2 debug config` é executado, Then o V2 interpreta corretamente: `model` → `{providerID, model}`, `skills.paths` → `skills`, `permission.skill` → array `permissions` com 50 entradas `{action: \"skill\", resource: \"<nome>\", effect: \"allow\"}`, e **nenhum aviso de schema desconhecido** é emitido.", "Given a regra `external_directory`, When a T6 é executada, Then fica registrado que essa regra **NÃO existe** no `opencode.json` deste repo (a premissa original do plano estava errada) e que a conversão nativa V2 fica como **follow-up** da T23.", "Given uma config dual-compatible, When `opencode debug config` (V1) é executado, Then a saída efetiva é equivalente: `model: opencode/big-pickle`, `skills.paths: [\".config/opencode/skills\"]` e 50 entradas em `permission.skill` com `allow`."] },
    { "id": 7, "name": "T7 — Validar agentes e skills sob o V2", "status": "done", "acceptance": ["Given os 5 agentes e 50 skills instalados, When `opencode2 debug agents` é executado, Then a lista inclui `build`, `plan`, `task-build`, `task-planner`, `dev`, `code-review`, `git-commit` com `mode` e `permission` preenchidos.", "Given os 50 skills, When `opencode2 debug agents`/`debug config` são executados, Then nenhum skill aparece quebrado (frontmatter inválido) e a lista de skills continua com 50 entradas.", "Given a config do projeto convertida, When um comando não autorizado é simulado, Then a permissão é avaliada conforme o array `permissions` do V2 (não há bypass silencioso)."] },
    { "id": 8, "name": "T8 — Instalar a última estável (2.2.6) side-by-side", "status": "done", "acceptance": ["Given o V1 1.19.3 em `/usr/bin/opencode` e o V2 GA 2.0.32 em `/usr/local/bin/opencode2`, When a T8 é executada, Then `opencode2-latest --version` retorna `opencode v2.2.6` e os três binários coexistem sem colisão no PATH (`opencode` → V1, `opencode2` → 2.0.32, `opencode2-latest` → 2.2.6).", "Given uma instalação no Termux, When a T8 é executada, Then o prefixo novo é `/data/data/com.termux/files/usr/opt/opencode-v2-latest` (≈ 243 MB), o shim `os.platform` foi aplicado **antes** do install, `NODE_OPTIONS` ficou **escopado** à invocação do npm (nunca exportado) e o V1 e o V2 GA seguem intactos.", "Given a política de versão \"sempre a última estável\", When a T8 é executada, Then a versão-alvo foi **fixada explicitamente** (`@opencode/cli@2.2.6` + `@opencode/cli-linux-arm64@2.2.6`) e a versão resolvida foi registrada — sem `@latest` sem registro e sem `opencode upgrade`/`update` no Termux."] },
    { "id": 9, "name": "T9 — Auditar a CLI 2.2.6 contra a 2.0.32", "status": "done", "acceptance": ["Given o diff das saídas de `--help` do binário raiz e de 13 subcomandos (`serve`, `pair`, `service`, `auth`, `mcp`, `plugin`, `session`, `stats`, `models`, `mini`, `acp`, `uninstall`, `api`), When a T9 é executada, Then **nenhuma flag foi removida** entre 2.0.32 e 2.2.6 — as únicas diferenças são o acréscimo de `powershell`/`pwsh` em `--completions` e a promoção de `--standalone`/`--server` de `FLAGS` para `GLOBAL FLAGS`.", "Given a T9, When a superfície é comparada, Then os ganhos da 2.2.6 ficam registrados: `debug heap-dump` (com `--directory`), `run --worktree/-w`, `run --archived` e completions para PowerShell.", "Given a T9, When os comandos são conferidos, Then `db` está **ausente nas duas versões**, `debug agents` (plural) existe e `debug agent` (singular) falha com *\"Unknown subcommand\"*, e `pair` expõe `--url`, `--remote` e `--yes/-y`."] },
    { "id": 10, "name": "T10 — PoC do canal OpenTunnel end-to-end", "status": "done", "acceptance": ["Given `opencode2-latest service start`, When o daemon sobe, Then ele escuta em `http://127.0.0.1:49374` (porta do canal `latest`; `OPENCODE_PORT` é ignorado) e `service status` reporta o serviço ativo.", "Given o serviço ativo, When `opencode2-latest pair --remote --yes` é executado, Then o comando imprime a **URL pública** `https://<route-hex>.<hostname>` **e** o **pairing link** one-time `.../auth/connect/<token>` (expira em 5 min).", "Given a URL pública, When os checks HTTP são executados, Then `/api/agent` com Basic `opencode:<senha>` → **200** + `application/json`; sem credencial → **401**; rota inexistente sob `/api/*` com credencial → **404**; rota fora de `/api/*` → **200** + `text/html` (fallback SPA).", "Given o relay público, When a latência é medida, Then a resposta via OpenTunnel leva **1,329 s** contra **0,027 s** em loopback local (~49×).", "Given o PoC encerrado, When o cleanup é executado, Then `service stop` encerra o daemon, o `service.json` é removido e a identidade `~/.local/share/opentunnel/default/` (modo `0600`) permanece — a route persiste entre `service stop` e `service start`."] },
    { "id": 11, "name": "T11 — Investigar o carregamento de config no service mode", "status": "done", "acceptance": ["Given o daemon do service mode, When se inspeciona `/proc/<pid>/cwd`, Then o cwd efetivo é `/root` (`process.chdir($HOME)`) e o `opencode.json` do projeto **nunca é descoberto** — a descoberta da config do projeto depende do cwd do processo.", "Given o service mode, When `OPENCODE_CONFIG` aponta para o `opencode.json` do repo com path **absoluto**, Then a config do projeto é aplicada ao daemon e a contagem **por slot** de permissões de skill sobe de **0** (sem config do projeto) para **50** (as 50 chaves de `permission.skill` do `opencode.json` do repo); sem `OPENCODE_CONFIG`, Then o daemon enxerga **0** — e a contagem **por linha** do `debug config` **duplica** o config do projeto em **2 slots** (`OPENCODE_CONFIG` + `project-direct`), dando **100** linhas para as mesmas **50** permissões (facts §8.5).", "Given a ordem de merge extraída do binário, When a T11 é executada, Then fica registrada a ordem `global < OPENCODE_CONFIG < project-direct < .opencode/ < OPENCODE_CONFIG_CONTENT` — `OPENCODE_CONFIG` **complementa** a config global, não a substitui (o MCP `render` da global permanece intacto).", "Given o service mode, When a senha é definida, Then ela vem **só** de `service.json.password` (`service set password`); `OPENCODE_PASSWORD` e `OPENCODE_SERVER_PASSWORD` são **ignorados** (requisição sem credencial → 401).", "Given a T11, When a superfície de `service set` é conferida, Then a allowlist tem **exatamente 7 chaves** (`disabled`, `remote`, `hostname`, `port`, `password`, `cors`, `env`) e qualquer outra é rejeitada com *\"Unknown service config key\"*; `OPENCODE_CONFIG_DIR` é **proibido** (move o dir global de config e o `service.json`)."] },
    { "id": 12, "name": "T12 — Mitigar a regressão de skills da 2.2.6", "status": "done", "acceptance": ["Given a 2.2.6, When as skills são contadas via `GET /api/skill`, Then ela entrega **83** skills contra **91** do 2.0.32 e **90** do V1 — as 9 perdidas são exatamente as referências de `react-native-best-practices/references/`.", "Given uma sonda com `p/SKILL.md` + `p/sub/SKILL.md` + `q/r/SKILL.md`, When a varredura roda, Then a 2.2.6 encontra `p` e `r` mas **não** `sub` — a causa raiz é que o scanner **não desce** em um diretório que já contém `SKILL.md` na própria raiz.", "Given a regressão, When se procura um knob de config (schema oficial, `debug config`, strings do binário, env vars), Then **não existe** knob de scan recursivo (`OPENCODE_DISABLE_EXTERNAL_SKILLS` nem existe na 2.2.6).", "Given a mitigação com `skills` como **array nativo** de paths **absolutos**, When a 2.2.6 carrega as skills, Then são **92** skills, as **9/9** referências estão restauradas, há **0** duplicatas e um path inexistente é **ignorado silenciosamente**; a mesma config é aceita pelo **V1 1.19.3** (normaliza para `{paths, urls}`) e pelo 2.0.32 (91 skills, 9/9)."] },
    { "id": 13, "name": "T13 — Aplicar a mitigação de skills no repositório", "status": "done", "acceptance": ["Given `opencode.json` usa a forma objeto `\"skills\": { \"paths\": [...] }` (legacy/deprecated no V2), When a T13 é executada, Then o arquivo passa a usar a **forma array nativa** com os 2 paths `\".config/opencode/skills\"` e `\"~/.agents/skills/react-native-best-practices/references\"`, preservando `model` e as 50 entradas de `permission.skill` intactas. — validado no device: o path relativo resolve via o symlink `~/.config/opencode` → repo e a expansão de `~` **está confirmada** (fato consolidado nos facts §3.6), com **92** skills e **9/9** refs; a variante com paths absolutos (`/root/.config/opencode/skills` + `/root/.agents/skills/react-native-best-practices/references`) é o fallback determinístico caso o symlink global não exista.", "Given a mitigação aplicada, When o V2 2.2.6 carrega a config, Then a contagem de skills sobe de **83 → 92** e as **9/9** skills de `react-native-best-practices/references` aparecem (a 2.2.6 não desce em diretórios que contenham `SKILL.md` na raiz — ver T12).", "Given a mitigação aplicada, When o **V1 1.19.3** carrega a mesma config, Then `opencode debug skill` retorna **90** skills com as **9/9** refs presentes e **nenhum erro** (o V1 normaliza a forma array para `{paths, urls}` sem reclamar).", "Given a mitigação aplicada, When o V2 carrega a config, Then há **zero duplicatas** e um path **inexistente** é **ignorado silenciosamente** (device sem o install externo de `~/.agents/skills` não quebra).", "Given o service mode, When o daemon sobe com `OPENCODE_CONFIG` apontando para o `opencode.json` do repo, Then a mitigação vale — o config do projeto **não** é descoberto sozinho, porque o daemon faz `chdir($HOME)` (ver T11)."] },
    { "id": 14, "name": "T14 — Launcher do proot para o canal OpenTunnel (service mode)", "status": "done", "acceptance": ["Given não existe launcher para o canal nativo do V2, When a T14 é executada, Then existe `run-opentunnel.sh` (executado dentro do proot via `exec`, nunca `bash -c` sem `exec`) que sobe o **serviço background** do V2 e abre o túnel OpenTunnel.", "Given o launcher roda, When ele inicia o serviço, Then executa nesta ordem: `OPENCODE_CONFIG` (path **absoluto** para o `opencode.json` do repo) → `service set password <senha>` → `service set env RENDER_API_KEY <valor>` → `service set remote true` → `service start` → `pair --remote --yes` (o separador `--` é obrigatório: sem ele, um valor iniciado por `-` é consumido como flag — facts §8.2 item 15).", "Given o serviço sobe, When o launcher captura a saída do `pair --remote --yes`, Then grava **3** artefatos de handoff com nomes **fixos**: `/tmp/opencode_tunnel_url.txt` (URL pública), `/tmp/opencode_tunnel_pair.txt` (pairing link) e `/tmp/opencode_tunnel_password.txt` (senha, chmod 600) — dentro do proot, `/tmp` é `$PREFIX/tmp` do Termux (via `--shared-tmp`), então o wrapper Termux lê `$PREFIX/tmp/opencode_tunnel_*.txt` — e notifica via ntfy.", "Given a senha do servidor, When o launcher a obtém, Then ela **não** vem do `.env` (historicamente versionado) e **não** de `OPENCODE_PASSWORD`/`OPENCODE_SERVER_PASSWORD` (ambos **ignorados** em service mode — ver T11); é gerada/persistida fora do repo e recuperável.", "Given o launcher roda, When ele é executado de verdade, Then os 3 arquivos de handoff existem e estão legíveis, `opencode2-latest service get password` devolve a senha do serviço (o subcomando `service` **não existe** no V1, que ainda é o binário `opencode` antes do cutover), e o `service.json` **não** contém a senha do `.env` (a senha do serviço é a do `service set password`).", "Given o launcher roda com o serviço já ativo, When é executado de novo, Then é **idempotente**: não duplica processo e reemite o pairing link — **verificado** (facts §8.2): `service start` com o serviço ativo retorna exit 0 e **não** reinicia o daemon (PID inalterado); a route persistida fora do repo é reaproveitada e a **URL pública é idêntica** entre execuções.", "Given o launcher usa `service set`, When configura o serviço, Then usa **apenas** as chaves aceitas (`disabled|remote|hostname|port|password|cors|env`), deixa `disabled=false` (senão o `pair` falha) e **nunca** usa `OPENCODE_CONFIG_DIR` (move o dir global e o `service.json`).", "Given o schema estrito do `service.json`, When o launcher o normaliza, Then preserva o `remoteAccepted` como **booleano** — a chave faz parte do schema do V2 (`disabled|remote{route}|remoteAccepted|hostname|port|password|cors|env`), embora a allowlist do `service set` aceite apenas **7** chaves (facts §5.8 e §8.5).", "Given o launcher é encerrado, When o `trap` dispara, Then encerra apenas o que iniciou, sem `pkill -f \"opencode web\"` (mata o TUI).", "Given o `RENDER_API_KEY` é injetado via `service set env`, When o launcher o obtém, Then a origem é explícita (`/root/.bashrc` ou `/root/.profile`, modo 600) — o launcher roda **dentro do proot**, onde o shell do Termux não é carregado — e o valor **não** é lido do `.env` do repo.", "Given o topic do **ntfy.sh é público**, When o launcher notifica, Then envia **somente** a URL pública + um ponteiro para o handoff local — **nunca** a senha nem o pairing link (facts §8.2 item 1: 18 mensagens públicas com a senha).", "Given o CLI do V2 **loga o próprio argv**, When o launcher roda, Then endurece `~/.local/share/opencode/log/opencode.log` para **600** antes de qualquer `service set`, **redige in-place** os valores de segredo (a senha e o `RENDER_API_KEY`) em qualquer linha do log — troca 1:1, preservando inode, tamanho e offset (o daemon continua escrevendo no mesmo fd) e **nunca** escreve senha/pairing link no log do launcher nem no stdout (facts §8.2 item 2 — CWE-214).", "Given o DB real do V1 está em produção, When o daemon do service mode sobe, Then usa `OPENCODE_DB` **isolado** por invocação — o daemon **não** abre `~/.local/share/opencode/opencode.db` (verificado: 0 fds para o DB real, 3 para o isolado).", "Given um SIGTERM chega durante a seção crítica, When o launcher o recebe, Then a sequência `service set → service start → pair` **não** é abortada no meio — a seção crítica roda sob `setsid --wait` (com fallback que espera) e os 3 handoffs são gravados antes de sair (facts §8.2 item 13).", "Given a route do OpenTunnel, When o launcher executa duas vezes, Then a **URL pública é idêntica**: a route é persistida fora do repo (600) e restaurada num `service.json` **válido no schema estrito do V2** antes de qualquer `service set` — com o arquivo inválido o V2 regenera a route (facts §8.2 itens 5, 6 e 11).", "Given 2 launchers concorrentes, When o segundo executa, Then ele **aborta sem tocar** no serviço do primeiro (lock `flock` + posse do daemon decidida por **PID**, nunca por snapshot) e o daemon do primeiro **continua vivo** (facts §8.2 item 4).", "Given um daemon do V2 em execução, When o launcher detecta se o serviço está ativo, Then usa o padrão **restrito ao service mode** (`serve --service`) — o padrão antigo casava com um servidor **standalone** e fazia o launcher concluir \"já ativo\" (facts §8.2 item 8).", "Given o serviço **já ativo**, When o launcher chama `service start`, Then tolera o \"já ativo\" (exit 0 + daemon vivo) — **não** duplica processo (facts §8.2 item 3).", "Given o `service.json` com a senha em **texto claro dentro do repo**, When o launcher é encerrado, Then o cleanup **remove** o `service.json` e a senha continua recuperável fora do repo (`$SECRET_DIR/password`, 600) — a route é persistida antes da remoção para a URL não mudar; a config preservada (`port`/`cors`/`hostname`/`env`) é **persistida** fora do repo em `$SECRET_DIR/service-config.json` (600) e **restaurada** na execução seguinte.", "Given qualquer arquivo criado pelo launcher, When ele nasce, Then nasce em modo **600** (`umask 077` + `chmod` explícito) — sem janela de criação em 644 para arquivo de segredo.", "Given o `service.json` e o `RENDER_API_KEY`, When o launcher os lê, Then usa um **parser JSON** (`python3`) — o `sed` anterior casava `remote.route` com `route` e quebrava em valores com aspas (facts §8.2 item 14).", "Given o status do `RENDER_API_KEY`, When o launcher termina, Then ele fica **consultável** em `$SECRET_DIR/status.txt` (600) — URL, porta, route, `render_api_key=present|missing` — e esse arquivo **não** é removido no cleanup (o `warn` sozinho degrada o MCP `render` em silêncio).", "Given o `status.txt` consultável, When o launcher o grava, Then a escrita é **atômica** (`> .tmp` → `chmod 600` → `mv -f`) — o redirect `>` puro preservaria o modo do arquivo pré-existente e deixaria uma janela de leitura parcial (facts §8.5).", "Given um `service.json` de **outro dono** (serviço iniciado fora do launcher), When o launcher aborta nas **pré-condições** (binário ausente, config inválida, `python3` ausente), Then o `trap cleanup` **não** está instalado e o `service.json` alheio **permanece intacto**; e, com o trap instalado, o cleanup só remove o arquivo quando o launcher o **escreveu/assumiu** (`SERVICE_JSON_OWNED`) — senão registra *\"service.json nao e do launcher — preservado\"* (facts §8.5).", "Given o `service.json` do V2, When o launcher o lê, Then usa **um único path** (`$SERVICE_JSON_FILE`) em todas as leituras — `current_service_route` e o `restore_route` não podem divergir (facts §8.5).", "Given a config normalizada do serviço, When o launcher a persiste, Then a config normalizada é persistida **antes** do `service.json` — uma falha na 2ª escrita não deixa a senha do servidor em claro dentro do repo (facts §8.6 item 1).", "Given um arquivo de segredo do launcher, When ele é gravado, Then todo arquivo de segredo com redirect direto usa escrita atômica `.tmp` → `chmod 600` → `mv -f` (facts §8.6 item 2).", "Given o config global versionado (`~/.config/opencode/opencode.jsonc`) guarda a `RENDER_API_KEY` como placeholder `{env:RENDER_API_KEY}`, When o launcher executa a seção crítica, Then ele registra o hash e uma cópia byte-exata do conteúdo **no momento do snapshot** (pós-saneamento, quando aplicável) **antes** da seção crítica, verifica ao final (e no `cleanup`) se a chave em claro foi introduzida — restaurando o conteúdo do snapshot e **abortando (exit ≠ 0)** se for o caso — e o config global versionado **nunca fica com a chave em claro** (verificado por gate; facts §8.7).", "Given o config global versionado (`.config/opencode/opencode.jsonc`, dentro do repo) e seus arquivos temporários, When um SIGKILL deixa um `.tmp` órfão (o `.tmp` do restore pode ser uma cópia do backup **contaminado**), Then o `.gitignore` da raiz do repo cobre `.config/opencode/opencode.jsonc*.tmp` — o `git add -A` nunca versiona o `.tmp` (nem o segredo que ele carrega)."] },
    { "id": 15, "name": "T15 — Wrapper Termux (entrega da URL, do pairing link e da senha)", "status": "done", "acceptance": ["Given o canal nativo do V2 expõe o device via URL pública, When o wrapper `bin/opencode-tunnel.sh` é executado, Then ele sobe o proot com `--shared-tmp` e `exec ./run-opentunnel.sh`, mantém o padrão **fire-and-forget** (`disown` + PID file + wake lock) e registra o alias `opencode_tunnel` em `shell/aliases.sh`.", "Given o launcher gravou os handoffs, When o wrapper os lê, Then entrega ao usuário a **URL pública**, o **pairing link** e a **senha** — via `termux-notification` (botão \"Abrir\" para a URL, botão para copiar a senha) e via **ntfy** apenas a **URL pública** + um ponteiro para o handoff local (o topic do ntfy.sh é **público**: a senha e o pairing link **nunca** são enviados por ntfy — facts §8.2 item 1).", "Given a URL do tunnel é **pública**, When a notificação é montada, Then deixa explícito que o device está exposto à internet e que o acesso exige a senha ou o pairing link.", "Given o pairing link expira em 5 min, When a notificação é montada, Then informa a expiração e entrega também a senha (que é estável) como caminho alternativo.", "Given o wrapper carrega configuração, When lê o `.env`, Then o faz por `$SCRIPT_DIR` (raiz do repo), **nunca** pelo CWD, e mantém `PROJECT_DIR`, `LOG_FILE` e `PID_FILE` com os mesmos defaults atuais.", "Given o wrapper entrega a senha, When envia a notificação, Then a senha sai **apenas** pelo canal **local** (`termux-notification`, no próprio device) — o canal remoto (ntfy) recebe só a URL pública, porque o topic do ntfy.sh é legível por qualquer pessoa que conheça o nome (revisão de 13/11/2026 — FIND-001)."] },
    { "id": 16, "name": "T16 — Stop scripts (service mode)", "status": "done", "acceptance": ["Given o serviço background do V2 está no ar, When o stop script é executado, Then a parada canônica é `<V2_BIN> service stop` → `rm -f ~/.config/opencode/service.json` → **preservação** da identidade em `~/.local/share/opentunnel` (**decisão**: preservar a route para mantê-la estável; a remoção só ocorre sob flag explícita, ex.: `--purge-identity`). — o binário do V2 é resolvido por variável (`OPENCODE_BIN`, default `opencode2-latest` **antes** do cutover e `opencode` **depois**): o subcomando `service` **não existe** no V1 1.19.3, que ainda é o binário `opencode` até a T24.", "Given o serviço compartilhado roda como `/.l2s/.l2s.opencode0001.0002 serve --service` (cmdline registrado nos facts §4.1), When o stop script procura residuais, Then usa o padrão `ps -eo pid,comm,args | grep -vE '^\\s*[0-9]+\\s+(bash|sh|dash|zsh|ksh)\\s' | grep -cE \"[s]erve --service|[o]pencode2 serve|[o]pencode2-latest serve|[o]pencode serve|[o]pencode web\"` — **padrão amplo, só para contagem e só pós-cutover** (antes da T24 o V1 `opencode web` está **em produção** e contaria como residual); **pré-cutover** o gate é **restrito ao V2** (`[s]erve --service|[o]pencode2 serve|[o]pencode2-latest serve`, esperado `0`) e a identificação do processo do V1 é feita por **PID file / caminho do binário**, nunca por string genérica — o cmdline do serviço compartilhado (`/.l2s/.l2s.opencode0001.0002 serve --service`) **não** casa com `opencode serve` nem com `opencode2`, então um grep por esses nomes reportaria `0` falsos e deixaria o serviço vivo; o padrão inclui `opencode serve`/`opencode web` porque, **após** o cutover (T24), o binário `opencode` é o V2 e os canais standalone rodam `opencode serve`.", "Given a regra do ADR-009, When o stop script executa, Then a ordem kill graceful → kill -9 → `is_zombie()` → cleanup é preservada, e `stty sane` continua no final.", "Given o `opencode` do Termux é filho do TUI, When o stop script varre processos, Then identifica por PID file e/ou caminho do binário, **nunca** por string genérica — e **nunca** usa `pkill -f \"opencode web\"`.", "Given o stop script termina, When o usuário reexecuta o wrapper, Then o estado está limpo (sem `service.json`, sem processo residual) e o tunnel pode ser reaberto — **fato verificado** (facts §5.4): com a mesma route — a persistência da route em `~/.local/share/opentunnel/default/` foi confirmada entre stop/start."] },
    { "id": 17, "name": "T17 — Definir o destino dos scripts Cloudflare/Tailscale", "status": "done", "acceptance": ["Given os aliases `opencode_web`, `opencode_tailscale`, `opencode_web_stop` e `opencode_tailscale_stop` são usados pelo usuário, When a T17 é executada, Then **todos continuam funcionando** e passam a usar o V2.", "Given o modo standalone do V2, When `run-cloudflare-tunnel.sh` e `run-opencode-tailscale.sh` sobem o servidor, Then usam `opencode serve` (nunca `opencode web`) e definem `OPENCODE_PASSWORD` **antes** do start, persistindo a senha em `$PREFIX/tmp/opencode_password.txt` (chmod 600, fora do repo).", "Given o binário `opencode` ainda é o V1 antes do cutover (T24), When os launchers são testados, Then eles resolvem o binário por variável (`OPENCODE_BIN`, default `opencode`) e podem ser apontados para `opencode2` explicitamente — **no período T17→T24, os launchers são testados com `OPENCODE_BIN=opencode2`** (o binário `opencode` ainda é o V1) e, após o cutover (T24), o default `opencode` passa a ser o V2; o plano registra que, em modo standalone, `OPENCODE_PASSWORD` **funciona**, ao contrário do service mode.", "Given o `.env` é carregado, When os launchers rodam, Then o `.env` vem de `$SCRIPT_DIR` (raiz do repo), **nunca** do CWD, e a senha **não** é lida do `.env`.", "Given o custo de manter 3 canais, When a T17 é executada, Then o plano registra explicitamente: 3 wrappers + 3 stop scripts + 3 launchers, e o `cloudflared` permanece como dependência **opcional**.", "Given o stop script do canal legado precisa derrubar o `opencode web` do V1, When `bin/opencode-web-stop.sh` é migrado, Then a **limpeza por porta** (`lsof -ti :<porta>` / `fuser -n tcp <porta>`) é **preservada** — o bloco Termux da T24 aborta com \"porta 4096 ainda ocupada\" se o V1 não for derrubado por porta (o PID file pode não existir)."] },
    { "id": 18, "name": "T18 — Migrar `bin/limpar-opencode.sh` (sem `opencode db`)", "status": "pending", "acceptance": ["Given `opencode db` foi removido no V2, When a T18 é executada, Then o script para de invocar `opencode db` e limpa o DB por **remoção do arquivo** (com o serviço parado), **preservando** `auth.json` e `account.json`.", "Given o serviço background do V2 pode estar rodando, When o script limpa, Then ele **para o serviço antes** (`opencode2-latest service stop` — o subcomando `service` **não existe** no V1, que ainda é o binário `opencode` antes do cutover; o script resolve o binário do V2 por variável, ex.: `OPENCODE_BIN`, default `opencode2-latest`) e **remove** `~/.config/opencode/service.json` (que contém a senha em texto claro dentro do repo).", "Given o script valida o ambiente, When o comando de teste é reescrito, Then usa um subcomando que existe no V2 (ex.: `opencode2 stats` ou `opencode2 api`) e falha com mensagem clara se a versão for < 2.", "Given o script é executado, When a limpeza termina, Then informa o que foi removido e o que foi preservado, e não apaga `auth.json`/`account.json` sem confirmação explícita."] },
    { "id": 19, "name": "T19 — Migrar `scripts/setup.sh` (instalação da última estável)", "status": "pending", "acceptance": ["Given o setup hoje só detecta a versão do opencode instalado, When a T19 é executada, Then ele **instala** o V2 resolvendo `@opencode/cli@latest` no momento da instalação e **grava a versão resolvida** em `.config/opencode/opencode-version.txt` (nunca `@latest` sem registro).", "Given a instalação no Termux, When o setup roda, Then usa a receita validada: shim `.termux-os-linux-shim.cjs` (`os.platform = () => \"linux\"`) criado **antes** do install, `NODE_OPTIONS=\"--require $SHIM\"` **escopado à invocação** (nunca exportado), `npm install --force` e a dep arm64 pedida **explicitamente** (`@opencode/cli-linux-arm64@<versão>`).", "Given o setup roda em device novo, When executa, Then mantém o symlink de `~/.config/opencode` e o `npm install` em `.config/opencode` funcionando como antes, e **não** apaga `auth.json`/`account.json`.", "Given o setup imprime a versão, When termina, Then imprime a versão **resolvida** (a do arquivo de versão), e **nunca** invoca `opencode upgrade`/`update` (no Termux tentariam reinstalar pelo método errado e sobrescreveriam o prefixo isolado).", "Given o prefixo isolado do V2, When o setup instala, Then não colide com o binário `opencode` do V1 no PATH (o pacote publica `opencode` e `opencode2`; só o `opencode2` deve ser exposto).", "Given a política é \"última estável\", When o setup resolve `@opencode/cli@latest`, Then a versão resolvida é instalada **no prefixo `opencode-v2-latest`** (sobrescrevendo-o) e gravada em `.config/opencode/opencode-version.txt` — o alvo da promoção (T24) é sempre o prefixo `opencode-v2-latest`, e a T24 aborta se `opencode2-latest --version` não coincidir com a versão gravada.", "Given a versão resolvida é gravada em `.config/opencode/opencode-version.txt`, When o arquivo é lido, Then contém o **semver puro** (`2.2.6`, sem prefixo `@opencode/cli/`, sem sufixo, com newline final) — a T24 e a T22 comparam esse valor com `grep -qF` contra a saída de `--version` (`opencode v2.2.6`), e um formato diferente abortaria a promoção."] },
    { "id": 20, "name": "T20 — Decidir e tratar a dependência de plugin órfã", "status": "pending", "acceptance": ["Given não existe nenhuma fonte de plugin no repositório e nenhuma chave `plugin` nas configs, When a T20 é executada, Then a decisão está registrada no ADR-010 (T23) e os dois `package.json` ficam coerentes entre si (mesma versão do `@opencode-ai/plugin`, ou ambos removidos).", "Given a dependência é mantida, When `npm install` roda em `.config/opencode`, Then a versão do plugin é compatível com o runtime do V2 e o `package-lock.json` é atualizado.", "Given a dependência é removida, When `npm install` roda, Then o setup continua funcionando (o `npm install` do setup já é `|| true`) e nenhuma skill/agent depende do pacote."] },
    { "id": 21, "name": "T21 — Atualizar a documentação principal", "status": "pending", "acceptance": ["Given o `AGENTS.md` documenta `npm install -g opencode-linux-arm64 --force` e a seção \"Scripts de Execução\" descreve `opencode web`, When a T21 é executada, Then as instruções passam a documentar a instalação do V2 (receita do Termux com shim + `npm install --force` + dep arm64 explícita + `NODE_OPTIONS` escopado) e o uso de `opencode serve` / `opencode service`.", "Given o V2 exige senha, When a T21 é executada, Then o `AGENTS.md` e o `README.md` documentam `OPENCODE_PASSWORD` (standalone), `service set password` (service mode), a necessidade de entregar a senha/link `pair` ao usuário e o comportamento do serviço compartilhado.", "Given o canal remoto mudou, When a T21 é executada, Then os docs descrevem o **OpenTunnel** (`opencode pair --remote`) como canal principal, o Cloudflare/Tailscale como alternativas, e o fato de que a URL pública expõe o device à internet.", "Given as convenções do repo, When a T21 é executada, Then as convenções ainda válidas (`--shared-tmp`, `exec`, `fire-and-forget` #21505, `0.0.0.0` crasha no proot, `stty sane`, `.env` via `$SCRIPT_DIR`, nunca `pkill -f \"opencode web\"`) permanecem intactas.", "Given a regressão de skills da 2.2.6, When a T21 é executada, Then os docs registram a mitigação (`skills` array — path relativo + `~`, **verificada na T13**; fallback com paths absolutos) e o fato de que o V2 não desce em diretórios que contenham `SKILL.md` na raiz.", "Given `docs/opencode-v2-migration-notes.md` afirma \"instalar sempre `@opencode/cli@2.0.32` … Nunca `@latest`\", When a T21 é executada, Then o documento passa a refletir a política **última estável** (resolver `@latest` no install + gravar a versão resolvida) e a apontar para `docs/opencode-v2-facts-20261109.md` como fonte factual, mantendo o histórico do que foi verificado em 2.0.32."] },
    { "id": 22, "name": "T22 — Atualizar a documentação de orquestração", "status": "pending", "acceptance": ["Given `docs/MULTI_AGENT_ORCHESTRATION.md` referencia `opencode debug agent` e a versão 1.19.3, When a T22 é executada, Then passa a referenciar `opencode debug agents` e a versão **2.2.6** (ou a versão resolvida registrada em `.config/opencode/opencode-version.txt`), com as permissões descritas no schema V2.", "Given `AI_HANDOVER.md` é um snapshot histórico, When a T22 é executada, Then ele é atualizado com um bloco \"Migração V2\" datado e um link para o ADR-010, preservando o histórico anterior.", "Given o service mode não descobre o config do projeto, When a T22 é executada, Then os docs registram que `OPENCODE_CONFIG` (path absoluto) é obrigatório no service mode e que `OPENCODE_PASSWORD` é ignorado nesse modo."] },
    { "id": 23, "name": "T23 — Registrar o ADR da migração", "status": "pending", "acceptance": ["Given o formato dos ADR-008 e ADR-009 existentes, When a T23 é executada, Then o ADR-010 segue o mesmo template (Status / Date / Context / Decision / Alternatives Considered / Consequences / Related) e, **se** o repo tiver um índice de ADRs, ele passa a referenciar o ADR-010 — o repo hoje tem ADR-001..ADR-009 e **não** tem índice, então a task deve **criar** `docs/decisions/README.md` com a lista ou registrar explicitamente a decisão de não criá-lo.", "Given as decisões tomadas, When a T23 é executada, Then o ADR registra: target **última estável** (2.2.6) e por que não fixar 2.0.32; `web`→`serve`; Basic auth `opencode:<senha>` + `OPENCODE_PASSWORD` (standalone) vs `service set password` (service mode); isolamento do DB via `OPENCODE_DB` prefixado por invocação; `debug agent`→`debug agents`; `opencode db` removido; serviço compartilhado; **OpenTunnel** como canal principal (e por que não Cloudflare/Tailscale); a decisão sobre o plugin.", "Given o V1 1.19.3 **também** honra `OPENCODE_DB` (verificado: falha com `Database is not empty and has no session table`), When a T23 é executada, Then o ADR registra que `OPENCODE_DB` deve ser **sempre** scoped ao processo do V2 (prefixo por invocação), nunca exportado no shell/`.env`.", "Given a regressão de skills da 2.2.6, When a T23 é executada, Then o ADR registra a causa raiz (o scanner não desce em diretórios com `SKILL.md` na raiz), a ausência de knob de config e a mitigação (`skills` array — path relativo + `~`, **verificada na T13**; fallback com paths absolutos), com o **follow-up** de reportar upstream.", "Given a forma nativa equivalente extraída do output efetivo do V2, When a T23 é executada, Then o ADR registra o **follow-up** de conversão nativa V2 — `mcp` → `mcp.servers`, `model` → `{providerID, model}`, `skills.paths` → `skills`, `permission.skill` → `permissions: [{action, resource, effect}]` — **sem** converter os arquivos agora (shape V1 dual-compatible mantido)."] },
    { "id": 24, "name": "T24 — Cutover: promover o V2 e migrar o DB com backup verificado", "status": "pending", "acceptance": ["Given o backup da T1 verificado por SHA-256 e o TUI ativo identificado, When a T24 é executada, Then o `opencode web` do V1 é parado **antes** de qualquer escrita no DB, e o binário V1 (`opencode-linux-arm64`) é preservado para rollback.", "Given o V2 é promovido, When `opencode --version` é executado, Then retorna a versão **última estável** (a registrada em `.config/opencode/opencode-version.txt`) e `opencode2 --version` retorna a mesma, com `opencode` e `opencode2` apontando para o mesmo binário V2.", "Given o DB do V1 tem ~3,1 GB, When o V2 é iniciado **sem** `OPENCODE_DB` para forçar a migração nativa, Then o processo termina sem erro e `opencode2 debug paths` mostra o DB no caminho padrão; se a migração nativa falhar, Then o operator restaura o backup da T1 e usa `OPENCODE_DB` apontando para uma cópia isolada, sem perda de dados.", "Given `OPENCODE_DB` **não** exportado no ambiente do Termux, When o V1 é reiniciado, Then o V1 **não** é afetado — o `OPENCODE_DB` fica no prefixo do comando do V2, nunca no shell/`.env` (o V1 **também** honra `OPENCODE_DB` e falha com `Database is not empty and has no session table`).", "Given o cutover, When o serviço background sobe, Then ele é iniciado com `OPENCODE_CONFIG` absoluto (o config do projeto não é descoberto sozinho, porque o daemon faz `chdir($HOME)`) e com a senha definida via `service set password`.", "Given a versão resolvida em `.config/opencode/opencode-version.txt` é **diferente** da versão validada em T8–T12 (ex.: 2.2.7 vs 2.2.6), When o cutover é executado, Then a versão resolvida é instalada **side-by-side** e **revalidada** antes da promoção — contagem de skills (≥ 92 com a mitigação), auth Basic, service mode + `OPENCODE_CONFIG` e `pair --remote` — e só então é promovida a `opencode`.", "Given o DB do V1 tem ~3,1 GB, When o cutover é executado, Then a migração nativa é **primeiro testada numa cópia** do DB real (com `OPENCODE_DB` apontando para a cópia) antes de ser aplicada in-place, e o espaço livre é ≥ 4 GB no momento do cutover.", "Given o DB real continuou crescendo desde o snapshot da T1 (08/11), When o cutover é executado, Then um **snapshot fresco** é gerado em `/root/backups/opencode-v2-cutover-<data>/` (data do cutover) contendo `.db` + `.db-wal` + `.sha256`, **antes** da migração in-place, e passa a ser a fonte **primária** do rollback (T26); o backup da T1 fica como último recurso."] },
    { "id": 25, "name": "T25 — Testes E2E no device", "status": "pending", "acceptance": ["Given o cutover feito, When `opencode_tunnel` é executado, Then o serviço background sobe, o túnel OpenTunnel abre, a **URL pública** e o **pairing link** são entregues via ntfy + notificação Termux, e a UI V2 responde pelo túnel — o health-check usa a rota **conhecida** `/api/agent` autenticada **e** valida `content-type: application/json` (status HTTP sozinho não basta: rota inexistente sob `/api/*` devolve 401 **sem** credencial e 404 **com** credencial, e qualquer path fora de `/api/*` devolve 200 text/html do SPA).", "Given o cutover feito, When `opencode_web` (Cloudflare) e `opencode_tailscale` são executados, Then os dois canais alternativos respondem autenticados (modo standalone, com `OPENCODE_PASSWORD`).", "Given o `serve` do V2, When `opencode2 api --server http://127.0.0.1:49374 GET /api/agent` é executado com a senha, Then retorna JSON 200 sem `UnauthorizedError`.", "Given os scripts de stop, When `opencode_tunnel_stop`, `opencode_web_stop` e `opencode_tailscale_stop` são executados, Then nenhum processo `opencode` sobra (verificado por `ps`) e o TUI **não** foi morto.", "Given o canal público, When a UI é usada, Then a latência pelo relay é aceitável para a UX (medir e registrar — o relay mediu 1.329 s vs 0.027 s local)."] },
    { "id": 26, "name": "T26 — Rollback testado", "status": "pending", "acceptance": ["Given o cutover feito, When o procedimento de rollback é executado num ambiente de teste (restore do DB + reativação do V1), Then o V1 volta a servir a UI em `http://127.0.0.1:4096` e `opencode --version` volta a `1.19.3`.", "Given o rollback, When o DB é restaurado, Then o checksum SHA-256 do DB restaurado é **igual** ao registrado no **snapshot fresco** da T24 (ou ao da T1, se o fresco não existir) — o snapshot fresco é a fonte **primária**, para não descartar o que foi gravado entre o snapshot da T1 e o cutover.", "Given o rollback, When o V1 é reativado, Then o binário V1 (`opencode-linux-arm64`) segue preservado e o `opencode` volta a apontar para ele, sem reinstalar do zero.", "Given o restore do DB, When o `.db` é copiado de volta, Then o `.db` e o `.db-wal` do backup são restaurados **juntos** e o `.db-shm` vivo (derivado, de outra geração) é removido antes — o WAL vivo pertence a outra geração do DB (salt e `page_count` divergentes) e, se deixado no lugar, seria reaplicado sobre o `.db` restaurado (estado misto), enquanto os frames commitados do backup (não checkpointados) seriam perdidos — com o **servidor em produção (V2, service mode) parado antes** do swap e o **V1 reiniciado depois**.", "Given o rollback devolve o V1 para produção, When o `opencode_web` é reiniciado, Then a senha é definida via **`OPENCODE_SERVER_PASSWORD`** (o V1 1.19.3 **ignora** `OPENCODE_PASSWORD` — sem essa variável o V1 sobe **desprotegido** e o `cloudflared` o expõe publicamente; facts §8.1); o `docs/rollback-opencode-v2.md` documenta essa diferença entre V1 e V2."] },
    { "id": 27, "name": "T27 — Fechamento documental e índice de planos", "status": "pending", "acceptance": ["Given o plano concluído, When a T27 é executada, Then `.opencode/plans/README.md` lista o plano em \"Ativos\" (ou \"Arquivados\", se já movido para `archive/`) com o commit de referência e o **status atualizado** (a linha atual diz \"execução não iniciada\" e está desatualizada).", "Given a migração concluída, When a T27 é executada, Then o novo `docs/SESSION_CONTEXT_<data>.md` documenta o estado final (versões instaladas, caminhos de config, formato do DB, auth por senha, canal remoto OpenTunnel, comandos operacionais e lições aprendidas).", "Given o plano concluído, When a T27 é executada, Then o Feature List JSON do plano tem todas as features com `status: \"done\"` e os checkboxes de todas as tasks marcados `[x]` com o timestamp de conclusão."] }
  ]
}
```
