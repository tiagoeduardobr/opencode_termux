# Notas de migração para o OpenCode V2 (breaking changes)

- **Data:** 08/11/2026
- **Versões:** da CLI anterior (1.x) → V2 `2.0.32` (V2 GA; versão **fixada**, não usar `@latest`)
- **Plano de origem:** `.opencode/plans/20261022_1023_migracao-opencode-2.0.md` (task T2)

> **Aviso:** os dados empíricos foram coletados no device (Termux + proot Ubuntu, arm64) e podem variar em outro ambiente. Valores como tamanho do DB/WAL, PID do serviço e a versão publicada em `@latest` mudam com o tempo — reexecute o comando antes de tomar decisão.

## Convenção de proveniência

- **“verificado em 22/10/2026 pelo levantamento do plano”** — evidência coletada na investigação que gerou o plano (binário extraído em `/tmp/opencode/v2inspect/` e PoC da T4), não reexecutada agora.
- **“revalidado em 08/11/2026”** — comando reexecutado neste device na data desta nota.
- **`opencode2`** — nome do binário V2 após a instalação side-by-side (T3). Antes da T3, use o caminho do binário extraído: `/tmp/opencode/v2inspect/package/bin/opencode`.

### Como reproduzir os comandos V2 antes da T3

```bash
# antes da T3 (opencode2 ainda não instalado):
V2=/tmp/opencode/v2inspect/package/bin/opencode
"$V2" --help
# depois da T3:
V2=opencode2
```

> Nos blocos **“Como comprovar”** das seções 1–10, substitua `opencode2` por `"$V2"` enquanto a T3 não tiver sido executada.

## Resumo

| # | Breaking change | Impacto |
| --- | --- | --- |
| 1 | Os subcomandos de servidor e de banco da CLI anterior foram removidos → `opencode serve` | Scripts `run-*.sh` e `limpar-opencode.sh` |
| 2 | `debug agent` → `debug agents` | Documentação e troubleshooting |
| 3 | API em `/api/*`; rota inexistente sob `/api/*` → 404; fora de `/api/*` → SPA (HTML 200) | Health-check: rota conhecida `/api/agent` + `content-type` |
| 4 | Basic auth com usuário fixo `opencode`; `Bearer` não funciona | Clientes, curl e tunnel |
| 5 | `OPENCODE_PASSWORD` (V2) vs. `OPENCODE_SERVER_PASSWORD` (CLI anterior) | Launchers e notificação |
| 6 | A instalação anterior, o beta e o GA compartilham `opencode.db` | Risco de quebrar o fallback |
| 7 | Serviço compartilhado `serve --service` autostarta | Stop scripts e portas |
| 8 | `@latest` ≠ `2.0.32`; dois bins (`opencode`, `opencode2`) | Instalação e colisão de bin |
| 9 | Pacotes `@opencode/cli` + `@opencode/cli-linux-arm64` | Instalação no Termux |
| 10 | DB de ~3,3 GB + WAL ~230 MB | Backup e espaço em disco |
| 11 | Instalação no Termux/proot: shim `os.platform` + `--force` + pin exato | `scripts/setup.sh` (T12) |
| 12 | `service.json` grava a senha do serviço em texto claro **dentro do repo** (via symlink) e `service stop` **não** o remove | `.gitignore` + limpeza manual obrigatória |
| 13 | O log do V2 é **compartilhado** com a instalação anterior (`~/.local/share/opencode/log/opencode.log`, mesmo inode) — `OPENCODE_DB` isola o DB, **não** o log | Diagnóstico e leitura de log |
| 14 | O serviço compartilhado roda como `/.l2s/.l2s.opencode0001.0002 serve --service` (proot `--link2symlink`) — não casa com `opencode serve` nem `opencode2` | Detecção de processos residuais |
| 15 | A senha do servidor vive **fora do repo**: persistida em `$SECRET_DIR/password` (chmod 600, recuperável) e efetivada via `service.json` dentro do repo (gitignored pela regra da **raiz**, removido no stop). O handoff pré-service mode `$PREFIX/tmp/opencode_password.txt` é **obsoleto** | `.env` versionado não a recebe |

---

## 1. Os subcomandos de servidor e de banco da CLI anterior foram removidos; `opencode serve --hostname --port` é o substituto

**O que muda:** a CLI anterior tinha um subcomando de servidor (servidor + UI) e um de banco (ferramentas de banco). No V2 ambos saíram da lista de subcomandos; o servidor HTTP/API + web passa a ser `opencode serve --hostname <host> --port <port>`.

**Como comprovar:**

```bash
# CLI anterior (1.x): os subcomandos de servidor e de banco existiam
# (comprovado em 22/10/2026 e revalidado em 08/11/2026, antes do cutover)

# V2 (2.0.32): não existem mais na lista de subcomandos
opencode2 --help | grep -E '^  (web|db)(,| )'
# esperado: nenhuma linha

opencode2 serve --help | head -3
```

**Resultado esperado:**

```text
# CLI anterior — os dois subcomandos apareciam na ajuda:
#   servidor: "start opencode server and open web interface"
#   banco:    "database tools"
#   ...

# V2 — nenhuma linha para web/db; e o serve existe:
Start the v2 API and web server
```

**Atenção:** no V2, um subcomando desconhecido **não retorna erro** — ele imprime a ajuda do comando pai com exit code `0`. Portanto, comprove a remoção pela lista `SUBCOMMANDS`, nunca pelo status de saída.

**Proveniência:** CLI anterior revalidada em 08/11/2026; V2 revalidado em 08/11/2026 com o binário em `/tmp/opencode/v2inspect/package/bin/opencode`; remoção também verificada em 22/10/2026 pelo levantamento do plano.

---

## 2. `debug agent` virou `debug agents` (plural)

**O que muda:** o subcomando de depuração que lista agentes passou de `debug agent` (singular, na CLI anterior) para `debug agents` (plural, V2).

**Como comprovar:**

```bash
# V2: o subcomando listado é "agents"
opencode2 debug --help | grep -E '^  agents'
# esperado: agents    List all agents

opencode2 debug agents | head
# esperado: lista/JSON dos agentes carregados
```

**Resultado esperado:**

```text
  agents    List all agents
  config    List configuration sources
  paths     Show global paths (data, config, cache, state)
```

**Atenção:** `opencode2 debug agent` (singular) cai no fallback de ajuda do `debug` (exit `0`), não em um erro explícito. Confirme o plural pela lista de subcomandos.

**Proveniência:** revalidado em 08/11/2026 (saída de `debug --help`).

---

## 3. API base em `/api/*`; rota inexistente sob `/api/*` → 404; fora de `/api/*` → SPA (HTML 200)

**O que muda:** a API JSON vive sob `/api/*` (além de `/auth/*` e `/openapi.json`). O roteamento é **duplo**:

- **Sob `/api/*`**: rota **inexistente** → **HTTP 404** (corpo vazio ou JSON de erro) — **nunca** cai no SPA.
- **Fora de `/api/*`**: qualquer path → **HTTP 200 `text/html`** (fallback do SPA, `index.html`).

Logo, “status 200” não prova que a API está saudável (fora de `/api/*` qualquer path devolve 200 do SPA). O health-check correto usa uma rota **conhecida** (`/api/agent`) **e** valida `content-type: application/json` — status HTTP sozinho não basta.

**Tabela real medida (08/11/2026, V2 2.0.32, `serve` em `127.0.0.1:4098`, DB isolado):**

| Rota | Credencial | HTTP | `content-type` | Corpo |
| --- | --- | --- | --- | --- |
| `/api/agent` | sim | `200` | `application/json` | 1ª requisição (cold start): `{"location":{"directory":"…"},"data":[]}`; após warm-up: `data` com 12 agentes |
| `/api/agent` | não | `401` | `application/json` | `{"_tag":"UnauthorizedError","message":"Authentication required"}` |
| `/api/rota-que-nao-existe` | sim | `404` | *(vazio)* | 0 bytes |
| `/api/rota-que-nao-existe` | não | `401` | `application/json` | `UnauthorizedError` |
| `/api` (raiz) | sim | `404` | *(vazio)* | 0 bytes |
| `/rota-que-nao-existe` (fora de `/api/*`) | não | `200` | `text/html` | `index.html` do SPA (≈ 7 KB) |

> **Cold start:** o `data:[]` da 1ª requisição a `/api/agent` **não** é o estado estável — é o cold start do processo. Após o warm-up, a mesma rota devolve `data` com 12 agentes. Qualquer verificação que conte agentes precisa de **retry** até o warm-up.

**Como comprovar:**

```bash
# Servidor V2 de teste (ver T4 do plano)
mkdir -p /data/data/com.termux/files/usr/tmp/v2poc
OPENCODE_DB="/data/data/com.termux/files/usr/tmp/v2poc/test.db" \
OPENCODE_PASSWORD=senha-de-teste-123 \
opencode2 serve --hostname 127.0.0.1 --port 4097 &

# Rota de API real (autenticada)
curl -s -o /dev/null -w '%{http_code} %{content_type}\n' \
  -u 'opencode:senha-de-teste-123' \
  http://127.0.0.1:4097/api/agent

# Rota inexistente SOB /api/* → 404 (nunca o SPA)
curl -s -o /dev/null -w '%{http_code} %{content_type}\n' \
  -u 'opencode:senha-de-teste-123' \
  http://127.0.0.1:4097/api/rota-que-nao-existe

# Rota inexistente FORA de /api/* → 200 text/html (fallback do SPA)
curl -s -o /dev/null -w '%{http_code} %{content_type}\n' \
  http://127.0.0.1:4097/rota-que-nao-existe
```

**Resultado esperado:**

```text
200 application/json     # /api/agent autenticado
404                      # /api/rota-que-nao-existe → 404, corpo vazio
200 text/html            # /rota-que-nao-existe → fallback do SPA
```

**Trecho extraído do binário (comprova o roteamento):**

```bash
strings "$(command -v opencode2)" \
  | grep -o 'pathname==="/api".\{0,200\}' | head -1
```

```text
pathname==="/api"||i.pathname.startsWith("/api/")||i.pathname.startsWith("/auth/")||i.pathname==="/openapi.json")return yield*n.pipe(wo(Se,()=>l(Pr({status:404}))));return yield*d.pipe(h((a)=>Oe(s,i,a.files,a.brotli))
```

**Proveniência:** comportamento e valores de `curl` verificados em 22/10/2026 pelo levantamento do plano (PoC da T4); trecho de código revalidado em 08/11/2026. A **tabela real medida** acima (incluindo o `404` sob `/api/*`) foi revalidada em 08/11/2026 com `serve` em `127.0.0.1:4098` e DB isolado em `/data/data/com.termux/files/usr/tmp/v2poc/routes.db`.

---

## 4. Basic auth com usuário fixo `opencode` + senha do servidor; `Bearer` NÃO é suportado

**O que muda:** a autenticação é **HTTP Basic**, com usuário **fixo `opencode`** e a senha do servidor. Sem credencial, a resposta é `401` com `UnauthorizedError`; `Authorization: Bearer <senha>` também retorna `401`.

**Como comprovar:**

```bash
# Com credencial correta
curl -s -o /dev/null -w '%{http_code}\n' \
  -u 'opencode:senha-de-teste-123' \
  http://127.0.0.1:4097/api/agent
# esperado: 200

# Sem credencial
curl -s -o /dev/null -w '%{http_code}\n' \
  http://127.0.0.1:4097/api/agent
# esperado: 401

# Bearer não é aceito
curl -s -o /dev/null -w '%{http_code}\n' \
  -H 'Authorization: Bearer senha-de-teste-123' \
  http://127.0.0.1:4097/api/agent
# esperado: 401

# Corpo do 401 sem credencial
curl -s http://127.0.0.1:4097/api/agent
# esperado: {"_tag":"UnauthorizedError","message":"Authentication required"}
```

**Trecho extraído do binário (comprova o usuário fixo):**

```bash
strings "$(command -v opencode2)" \
  | grep -o 'authorization:"Basic "[^,]*' | head -1
strings "$(command -v opencode2)" \
  | grep -o 'type:"basic",username:"opencode"[^}]*}' | head -1
```

```text
authorization:"Basic "+Buffer.from(`opencode:${i.password}`).toString("base64")}})
type:"basic",username:"opencode",password:e.password}
```

**Proveniência:** respostas `200`/`401` e rejeição de `Bearer` verificadas em 22/10/2026 pelo levantamento do plano; trechos de código revalidados em 08/11/2026.

---

## 5. `OPENCODE_PASSWORD` (V2) — se ausente, senha aleatória por start; na CLI anterior a variável é outra (`OPENCODE_SERVER_PASSWORD`)

**O que muda:** no V2, a senha do servidor vem de `OPENCODE_PASSWORD`. Se a variável **não** estiver definida, o `serve` gera uma senha aleatória de 32 bytes **a cada start** e a imprime no stdout (`server password <senha>`). Na CLI anterior, o servidor usava **`OPENCODE_SERVER_PASSWORD`** e avisava que o servidor está inseguro quando ela falta — **não confundir as duas variáveis**.

**Como comprovar (V2):**

```bash
# Sem OPENCODE_PASSWORD: senha aleatória impressa no start
mkdir -p /data/data/com.termux/files/usr/tmp/v2poc
OPENCODE_DB="/data/data/com.termux/files/usr/tmp/v2poc/test.db" \
opencode2 serve --hostname 127.0.0.1 --port 4097
# stdout esperado:
#   server listening on http://127.0.0.1:4097
#   server password <senha aleatória>

# Com OPENCODE_PASSWORD: a senha é estável e não é impressa
OPENCODE_DB="/data/data/com.termux/files/usr/tmp/v2poc/test.db" \
OPENCODE_PASSWORD=senha-de-teste-123 \
opencode2 serve --hostname 127.0.0.1 --port 4097
# esperado: só "server listening on ...", sem a linha "server password ..."
```

**Como comprovar (CLI anterior — antes do cutover):**

```bash
# Medido antes do cutover (08/11/2026), no binário da CLI anterior:
# o stderr do servidor, quando a variável faltava, era:
#   OPENCODE_SERVER_PASSWORD is not set; server is unsecured

# a variável da CLI anterior era OPENCODE_SERVER_PASSWORD, não OPENCODE_PASSWORD:
# a string de aviso acima aparecia 2 vezes no binário anterior, e a string
# "OPENCODE_PASSWORD" não aparecia nenhuma vez (0 ocorrências)
```

**Trecho extraído do binário V2 (senha aleatória + impressão condicional):**

```bash
strings "$(command -v opencode2)" \
  | grep -o 'e.mode==="service"?a.password||z(32).\{0,120\}' | head -1
strings "$(command -v opencode2)" \
  | grep -o 'server listening on \${F}`),s&&!O)console.log(`server password \${w}`)' | head -1
```

```text
e.mode==="service"?a.password||z(32).toString("base64url"):O?Fs(O):z(32).toString("base64url")
server listening on ${F}`),s&&!O)console.log(`server password ${w}`)
```

**Nota adicional (V2):** o código do V2 lê `OPENCODE_PASSWORD` e, como fallback, aceita `OPENCODE_SERVER_PASSWORD` (`U7("OPENCODE_PASSWORD").pipe(Jq(()=>U7("OPENCODE_SERVER_PASSWORD")))`). A variável canônica documentada continua sendo `OPENCODE_PASSWORD`.

**Proveniência:** saída do `serve` verificada em 22/10/2026 pelo levantamento do plano; presença/ausência das strings nos binários anterior e V2 revalidada em 08/11/2026.

---

## 6. Colisão de DB: a instalação anterior, o beta e o GA gravam no mesmo `opencode.db`; isolar com `OPENCODE_DB`

**O que muda:** o caminho padrão do banco é `~/.local/share/opencode/opencode.db` para a instalação anterior **e** para o V2 GA/beta (canais `latest`, `dev`, `beta`, `next`, `prod`). Não há isolamento por canal por padrão. Rodar o V2 sobre a instalação real pode migrar/alterar o DB em uso e quebrar o fallback. Isole com `OPENCODE_DB` até o cutover.

**Como comprovar (caminho padrão):**

```bash
opencode2 debug paths | grep -E '^\s*db\s'
# esperado: db  /root/.local/share/opencode/opencode.db
```

**Como comprovar (regra de escolha do arquivo):**

```bash
strings "$(command -v opencode2)" \
  | grep -o 'OPENCODE_DB??(\[.\{0,260\}' | head -1
```

```text
OPENCODE_DB??(["latest","dev","beta","next","prod"].includes(Ul)||process.env.OPENCODE_DISABLE_CHANNEL_DB==="1"||process.env.OPENCODE_DISABLE_CHANNEL_DB==="true"?"opencode.db":`opencode-${Ul.replace(/[^a-zA-Z0-9._-]/g,"-")}.db`);return e===":memory:"?e:r.resolve(o,e)}
```

**Como comprovar (isolamento por fd — critério mais forte que mtime/tamanho):**

```bash
mkdir -p /data/data/com.termux/files/usr/tmp/v2poc
OPENCODE_DB="/data/data/com.termux/files/usr/tmp/v2poc/test.db" \
OPENCODE_PASSWORD=senha-de-teste-123 \
opencode2 serve --hostname 127.0.0.1 --port 4097 &
PID=$!
sleep 12

# fds de DB do processo V2: apenas $OPENCODE_DB{,-wal,-shm}
ls -l /proc/$PID/fd | grep -E 'opencode.*\.db'
# esperado: NENHUM fd para ~/.local/share/opencode/opencode.db

# Cleanup obrigatório
kill "$PID"; wait "$PID"; opencode2 service stop
```

> O critério por fd é mais forte que comparar mtime/tamanho: o processo do V2 **não tem handle nenhum** sobre o DB em uso anterior. `OPENCODE_DB` isola o **DB**, mas **não** o log (ver seção 12.2).

**Como comprovar (migração para o V2):**

```bash
strings "$(command -v opencode2)" \
  | grep -E 'opencode-next\.db|Migrating sessions|session_message' | head
```

**Resultado esperado:** as três strings aparecem. A migração lê um DB “next” (`opencode-next.db` por padrão, sobrescrevível por `nextDatabasePath`) e copia as sessões do formato anterior (`session`, `message`, `part`) para as tabelas V2 (`session_message`), em fases rotuladas `Migrating sessions`.

**Proveniência:** fato de GA e beta criarem o mesmo `opencode.db` verificado em 22/10/2026 pelo levantamento do plano; caminho padrão (`debug paths`) e trechos de código revalidados em 08/11/2026.

---

## 7. Autostart do serviço compartilhado (`serve --service`) e `opencode service start|restart|status`

**O que muda:** o V2 usa um **servidor de background compartilhado**. Rodar um cliente (ex.: `debug config`) já autostarta `opencode2 serve --service`; clientes (`run`, `api`, TUI) conectam-se a esse serviço. O ciclo de vida é gerenciado por `opencode service`.

**Como comprovar:**

```bash
# O modo serviço existe no serve
opencode2 serve --help | grep -E -- '--service|--stdio'
# esperado: --service e --stdio listados

# O comando service gerencia o servidor de background
opencode2 service --help | grep -E '^  (start|restart|status|stop)'
# esperado: start, restart, status, stop

# Observação do autostart (após rodar qualquer cliente V2)
ps -eo pid,comm,args | grep -vE '^\s*[0-9]+\s+(bash|sh|dash|zsh|ksh)\s' | grep -cE "[s]erve --service|[o]pencode2 serve|[o]pencode2-latest serve"
# esperado: 1 (o serviço compartilhado; cmdline: /.l2s/.l2s.opencode0001.0002 serve --service — ver seção 12.3)
```

**Resultado esperado:**

```text
  start      Start the background server
  restart    Restart the background server
  status     Show background server status
  stop       Stop the background server
```

**Atenção:** `--service` e `--stdio` não podem ser combinados (o binário contém `--service and --stdio cannot be combined`). O `serve` standalone (fora do serviço compartilhado) não atende os clientes que esperam o serviço.

**Proveniência:** autostart observado (PID) em 22/10/2026 pelo levantamento do plano; lista de subcomandos de `service` e `serve` revalidada em 08/11/2026.

---

## 8. `@opencode/cli@latest` = 2.2.6 (não 2.0.32) → fixar `2.0.32`; o bin publica `opencode` e `opencode2`

**O que muda:** o `@latest` **não** para no GA alvo. Em 22/10/2026 já apontava para **2.1.3**; em 08/11/2026 já estava em **2.2.6** — sempre mais novo que o GA alvo `2.0.32`. Instalar sem versão explícita traz breaking changes não testados. Além disso, o pacote publica **dois bins** (`opencode` e `opencode2`) apontando para o mesmo executável — o bin `opencode` colidia com o binário da CLI anterior do npm global do Termux (colisão resolvida no cutover).

**Como comprovar:**

```bash
npm view @opencode/cli@latest version
# esperado em 22/10/2026: 2.1.3
# esperado em 08/11/2026: 2.2.6
# o número muda com o tempo — por isso fixar a versão exata

npm view @opencode/cli@2.0.32 version
# esperado: 2.0.32

npm view @opencode/cli@2.0.32 bin --json
# esperado:
# {
#   "opencode": "bin/opencode.exe",
#   "opencode2": "bin/opencode.exe"
# }
```

**Proveniência:** valores de 22/10/2026 pelo levantamento do plano. Revalidado em 08/11/2026: `@latest` já estava em **2.2.6** e `@2.0.32` continuava em `2.0.32` — o valor de `latest` deriva com o tempo, a regra de fixar a versão exata `2.0.32` permanece.

---

## 9. Pacotes: `@opencode/cli@2.0.32` + optional dep `@opencode/cli-linux-arm64@2.0.32`

**O que muda:** no arm64, a instalação usa o pacote principal `@opencode/cli@2.0.32`, que resolve a dependência opcional de plataforma `@opencode/cli-linux-arm64@2.0.32` (o binário real).

**Como comprovar:**

```bash
npm view @opencode/cli@2.0.32 version
npm view @opencode/cli@2.0.32 optionalDependencies --json \
  | grep 'cli-linux-arm64'
npm view @opencode/cli-linux-arm64@2.0.32 version dist.unpackedSize --json
```

**Resultado esperado:**

```text
2.0.32
"@opencode/cli-linux-arm64": "2.0.32",
{
  "version": "2.0.32",
  "dist.unpackedSize": 207473176
}
```

São duas métricas distintas: `dist.unpackedSize` do npm = **207.473.176 B** (tamanho descompactado reportado pelo pacote); binário em disco = **207.472.936 B** (~198 MiB), medido em 08/11/2026. Reserve espaço para ele no prefixo isolado.

**Proveniência:** versões verificadas em 22/10/2026 pelo levantamento do plano; `bin`, `optionalDependencies` e `unpackedSize` revalidados em 08/11/2026.

---

## 10. Tamanho dos dados locais — snapshot do backup da T1 (08/11/2026 00:17)

**O que muda:** o DB é grande o suficiente para exigir backup e espaço livre antes de qualquer migração. O valor `3268820992` abaixo é o tamanho do **snapshot do backup da T1** (cópia feita em 08/11/2026 00:17), **não** o tamanho do DB ao vivo — o DB vivo já está em ~3,27 GB e cresce com o uso.

**Como comprovar (snapshot do backup da T1):**

```bash
stat -c '%s %n' \
  ~/.local/share/opencode/opencode.db \
  ~/.local/share/opencode/opencode.db-wal
du -sh ~/.local/share/opencode
```

**Resultado esperado — snapshot do backup da T1 (08/11/2026 00:17):**

```text
3268820992  /root/.local/share/opencode/opencode.db      # snapshot do backup da T1 — 3.268.820.992 B (~3,0 GiB)
240467952   /root/.local/share/opencode/opencode.db-wal  # ~230 MB (~229 MiB)
3.4G        /root/.local/share/opencode                  # total do diretório
```

**Como comprovar (tamanho atual do DB ao vivo):**

```bash
stat -c '%s' ~/.local/share/opencode/opencode.db
```

**Resultado esperado:** valor ≥ `3268820992` (cresce com o uso).

**Proveniência:** snapshot do backup da T1 em 08/11/2026 00:17. Reexecute `stat` para o valor atual — o DB cresce com o uso.

---

## 11. Instalação do V2 no Termux/proot

**O que muda:** o Node do Termux reporta `os.platform() === "android"` e `process.platform === "android"`. O `postinstall` de `@opencode/cli` usa `os.platform()` para escolher o pacote de plataforma, e o `npm-install-checks` do npm aborta a instalação com `EBADPLATFORM` quando `process.platform === "android"`. Instalar o V2 direto no Termux, sem shim e sem `--force`, falha.

**Como comprovar (receita de instalação):**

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

# 3) Symlink: SOMENTE opencode2 (o pacote também publica "opencode" e sombrearia o binário anterior no PATH)
ln -sf "$PREFIXO/node_modules/.bin/opencode2" /usr/local/bin/opencode2
```

**Armadilha 1 — `EBADPLATFORM`:** sem `--force`, o `npm-install-checks` aborta a instalação com `EBADPLATFORM`, porque `process.platform === "android"`. O `--force` contorna esse gate — mas o npm **ignora `--force` ao resolver `optionalDependencies`**, então a dep de plataforma (`@opencode/cli-linux-arm64@2.0.32`) precisa ser pedida **explicitamente** na mesma invocação.

**Armadilha 2 — `postinstall` resolve `android-arm64`:** o `postinstall` de `@opencode/cli` chama `os.platform()`; no Termux isso devolve `"android"`, e o pacote `android-arm64` correspondente não existe no registry. O shim (`os.platform = () => "linux"`) faz o postinstall escolher `linux-arm64`. O shim precisa existir **antes** do primeiro `npm install`, porque o postinstall roda durante a instalação.

**Regra do pin exato:** instalar sempre `@opencode/cli@2.0.32` **e** `@opencode/cli-linux-arm64@2.0.32`. Nunca `@latest` (ver seção 8 — o número deriva com o tempo) e nunca `@next` (beta mais antigo que o GA, sem `debug paths`).

**Atenção — escopo do `NODE_OPTIONS`:** `NODE_OPTIONS` é **escopo desta invocação** (`NODE_OPTIONS="--require $SHIM" npm install ...`). **Nunca** `export NODE_OPTIONS=...` no `setup.sh`/`.bashrc`: o shim faz monkeypatch global de `os.platform` e faria todo processo Node do device reportar `linux`, mascarando o gate `EBADPLATFORM` do npm.

**Proveniência:** receita executada e validada em 08/11/2026 na T3 (prefixo `/data/data/com.termux/files/usr/opt/opencode-v2/`); armadilhas `EBADPLATFORM` e `android-arm64` observadas durante a instalação.

---

## 12. Fatos operacionais do V2 no device: `service.json`, log compartilhado, cmdline do serviço e senha fora do repo

### 12.1 `service.json` grava a senha do serviço em texto claro **dentro do repo**

**O que muda:** ao autostartar o serviço compartilhado, o V2 grava `~/.config/opencode/service.json` contendo a senha do serviço em **texto claro**. Como `~/.config/opencode` é um **symlink** para `.config/opencode/` **dentro do repo**, esse arquivo cai **dentro do repositório versionado**. O `opencode2 service stop` **não** o remove — é preciso removê-lo manualmente.

**Como comprovar:**

```bash
# 1) Dispara o autostart do serviço compartilhado
mkdir -p /data/data/com.termux/files/usr/tmp/v2poc
OPENCODE_DB="/data/data/com.termux/files/usr/tmp/v2poc/test.db" opencode2 debug config > /dev/null

# 2) O arquivo existe dentro do repo (via symlink)
ls -la ~/.config/opencode/service.json
ls -la /root/Projetos/opencode_termux/.config/opencode/service.json

# 3) Conteúdo: senha em texto claro (NÃO imprimir em log público)
cat ~/.config/opencode/service.json
# esperado: {"password":"<senha de 32 bytes, texto claro>"}

# 4) O stop NÃO remove o arquivo
opencode2 service stop
ls -la ~/.config/opencode/service.json   # ainda existe

# 5) Limpeza manual obrigatória
rm -f ~/.config/opencode/service.json
```

**Mitigação no repo:** `.gitignore` **da raiz** contém `.config/opencode/service.json` (garantia repo-wide, inclusive em clone novo). O `.config/opencode/.gitignore` local (local-only, não versionado — ele se auto-ignora) tem 3 entradas: `node_modules`, `bun.lock` e o próprio `.gitignore`; o ignore de `service.json` **não** está nele — vem exclusivamente da regra da **raiz**, que é o que impede versionar a senha do servidor em texto claro num clone novo. Os stop scripts (T10) removem `rm -f "$CONFIG_DIR/service.json"` **após** `opencode2 service stop`.

**Proveniência:** verificado em 08/11/2026 — arquivo criado com `{"password":"…"}` (64 B), `opencode2 service stop` encerrou o serviço (0 processos residuais) e o arquivo **permaneceu**.

### 12.2 O log do V2 é compartilhado com a instalação anterior — `OPENCODE_DB` isola o DB, **não** o log

**O que muda:** `OPENCODE_DB` isola **apenas o banco**. O V2 continua escrevendo no **mesmo** arquivo de log da instalação anterior: `~/.local/share/opencode/log/opencode.log` (mesmo inode). Logo, durante o PoC lado a lado, o log do V2 aparece **misturado** com o log anterior.

**Como comprovar:**

```bash
# inode do log compartilhado
stat -c '%i %n' ~/.local/share/opencode/log/opencode.log

# fds do processo V2 (serve com OPENCODE_DB isolado)
ls -l /proc/<pid>/fd | grep -E 'opencode.*\.db|opencode\.log'
```

**Resultado esperado (medido em 08/11/2026):**

```text
# fds de DB: SOMENTE os do DB isolado — NENHUM fd para o DB real em uso
1 /data/data/com.termux/files/usr/tmp/v2poc/routes.db
1 /data/data/com.termux/files/usr/tmp/v2poc/routes.db-wal
1 /data/data/com.termux/files/usr/tmp/v2poc/routes.db-shm

# fd de log: o MESMO log anterior (inode compartilhado)
8 -> /root/.local/share/opencode/log/opencode.log
```

> **Nota de path:** dentro do proot, `/tmp` é o **mesmo arquivo** que
> `/data/data/com.termux/files/usr/tmp` no Termux — o bind `--shared-tmp` faz
> essa equivalência (`/tmp` do proot ≡ `$PREFIX/tmp` do Termux). Por isso os
> caminhos são canônicos no **Termux**: `/tmp/v2poc/...` e
> `/data/data/com.termux/files/usr/tmp/v2poc/...` são o **mesmo** arquivo, e
> `$TMPDIR` **não existe** dentro do proot (a variável não é exportada lá).
> Use sempre o path absoluto Termux nos comandos.

**Proveniência:** verificado em 08/11/2026 via `/proc/<pid>/fd` do `serve` do V2 com `OPENCODE_DB` isolado; o inode do log (`1176222`) é o mesmo do processo anterior.

### 12.3 O cmdline do serviço compartilhado não casa com `opencode serve` nem `opencode2`

**O que muda:** dentro do proot (que roda com `--link2symlink`), o serviço compartilhado do V2 aparece na tabela de processos como:

```text
/.l2s/.l2s.opencode0001.0002 serve --service
```

Esse cmdline **não** contém `opencode serve` nem `opencode2` — um `grep` por esses nomes reportaria `0` (falso negativo) e deixaria o serviço vivo. O padrão de detecção validado filtra por `comm` (executável) para excluir os subshells do `$(...)`:

```bash
ps -eo pid,comm,args | grep -vE '^\s*[0-9]+\s+(bash|sh|dash|zsh|ksh)\s' | grep -cE "[s]erve --service|[o]pencode2 serve|[o]pencode2-latest serve"
# esperado: 0 após o stop
```

> **Nota:** o filtro é por `comm` (executável), **não** por PID. O `$(...)` cria subshells cujo cmdline é herdado do shell pai e contém o literal do próprio comando — um filtro por PID (`grep -vE "^\s*$$\s"`) exclui só o shell pai e produz falso positivo **não-determinístico** (1, 2 ou 9 conforme quantos subshells estavam vivos). O `comm` do processo real (`opencode2-lates`, truncado a 15 chars) e o do daemon compartilhado (`.l2s.opencode0001.0002`) **não são shell**, então o filtro não os mascara.

**Como comprovar:**

```bash
# Com o serviço de pé
ps -eo pid,comm,args | grep -vE '^\s*[0-9]+\s+(bash|sh|dash|zsh|ksh)\s' | grep -cE "[s]erve --service|[o]pencode2 serve|[o]pencode2-latest serve"
# esperado: 1 (serviço de pé — cmdline: /.l2s/.l2s.opencode0001.0002 serve --service)

# Comando canônico de parada
opencode2 service stop
opencode2 service status
```

**Proveniência:** verificado em 08/11/2026 — PID 20984 com cmdline `/.l2s/.l2s.opencode0001.0002 serve --service`; `opencode2 service status` reportou `http://127.0.0.1:49374`.

### 12.4 Decisão: a senha do servidor vive **fora do repo**

**Decisão:** a senha do servidor do V2 **não** fica no repositório. No esquema vigente (service mode), ela é gerada pelo launcher, persistida **fora do repo** em `$SECRET_DIR/password` (chmod 600, recuperável) e efetivada via `service set password` no `service.json` dentro do repo — que é gitignored pela regra da **raiz** e removido no stop/cleanup. A senha **nunca sai por canal remoto** (o ntfy recebe só a URL; a entrega é só local). O único transporte é o handoff **local** `$PREFIX/tmp/opencode_tunnel_password.txt` (modo 600, escrita atômica, lido pelo botão "Copiar senha" do wrapper). O antigo `$PREFIX/tmp/opencode_password.txt` do esquema pré-service mode é obsoleto.

**Consequências:**

- O `.env` (versionado) **não** recebe a senha — `.env.example` declara `OPENCODE_PASSWORD=` **vazio**, apenas como placeholder documentado.
- O `.env` real passa a ser **ignorado** pelo git (o `.gitignore` da raiz contém `.env`); o `git rm --cached .env` é feito pelo agente `git-commit` no momento do commit.
- O `service.json` do V2 (seção 12.1) é a outra via de vazamento de segredo dentro do repo — precisa estar no `.gitignore` e ser removido no stop.

**Proveniência:** decisão do usuário em 08/11/2026; registrada no plano (T8/T10) e no ADR da T16.

### 12.5 Registro 02/12/2026 (T14): plugin/SDK permanecem como dependências diretas

Registro 02/12/2026 (T14): `@opencode/plugin` + `@opencode/sdk` 2.4.3 permanecem como dependências diretas da config global — não há plugin custom; remoção futura é follow-up.

### 12.6 Follow-ups pós-migração (04/12/2026)

Registro do lote consolidado de follow-ups dos reviews da migração (branch `fix/followups-pos-migracao`):

- **(A) Testes de launcher (2 FAILs)**: os testes de releitura pós-saneamento exigem que o binário do serviço NUNCA seja invocado quando o launcher aborta antes da seção crítica. Root cause: `DAEMON_PID_BEFORE` era capturado só DEPOIS do snapshot do config global; no caminho de abort, vazio, o cleanup adotava qualquer daemon pre-existente (`current_pid != ""`) e chamava `service stop` nele — violação de posse (FIND-001) que, em produção, derrubaria o serviço vivo de outra execução. Fix: captura do `DAEMON_PID_BEFORE` movida para antes do snapshot (`run-opentunnel.sh`). Suite: 120 PASS / 0 FAIL.
- **(B) Ponto cego `v1-`**: os paths `opencode-v1-backup-*` em `BACKUP_CANDIDATES` (`bin/limpar-opencode.sh`) são reais no device (sondagem de backup), não vestígio V1; as guardas de varredura têm ponto cego conhecido para a forma `v1-` — comentado no script como exceção documentada.
- **(C) Proveniência do timestamp da T18**: o literal `[28/11/2026:00:17]` no plano antigo entrou apenas no commit `190bfb0` (`git log -S` sem ocorrência anterior) — marcação em working tree pelo agente anterior, sem commit, absorvida pela migração. Corrigido para `[28/11/2026:12:21]` (validação T01 do plano ativo 20261128_0947) com anotação de proveniência.
- **(D) Correções de redação**: seção 12.1 — o `.gitignore` local (3 entradas: `node_modules`, `bun.lock`, `.gitignore`) não é "redundante"; o ignore de `service.json` vem da regra da RAIZ. Tabela 15 + seção 12.4 — o handoff pré-service mode `$PREFIX/tmp/opencode_password.txt` é obsoleto; a senha vive em `$SECRET_DIR/password` + `service.json` (gitignored pela raiz, removido no stop). A senha **nunca sai por canal remoto** (o ntfy recebe só a URL; a entrega é só local) — o único transporte é o handoff **local** `$PREFIX/tmp/opencode_tunnel_password.txt` (modo 600, escrita atômica, lido pelo botão "Copiar senha" do wrapper).
- **(E) Convenção de escape JSON**: bullet adicionado ao `AGENTS.md` ("JSON em plans": escapar `\.` como `\\.` dentro de strings JSON — regex em acceptance incluída).
- **(F) shellcheck instalado** (0.11.0, apt no proot — AMBIENTE, não repo): varredura dos 6 scripts canônicos retornou **14 findings** (1 error / 6 warnings / 7 info; RC=1) — apenas reportados como follow-up: `shell/aliases.sh` concentra 6 (SC2148 error por falta de shebang + 5× SC2139 de aliases que expandem na definição), `run-opentunnel.sh` 2 (SC2009, SC2034), `bin/opencode-tunnel.sh` 2 (SC1091, SC2016), `bin/opencode-tunnel-stop.sh` 2 (SC1091, SC2016), `bin/limpar-opencode.sh` 2 (SC2329, SC2016), `scripts/setup.sh` 0.

### 12.7 Shellcheck zerado (04/12/2026)

Resolução dos **14 findings** do item (F), sem alteração de comportamento em runtime — **2 fixes reais + 12 supressões justificadas** (directive `# shellcheck disable=` com comentário de uma linha):

| Script | Findings | Fixes reais | Supressões justificadas |
| --- | --- | --- | --- |
| `shell/aliases.sh` | 6 | 1 (SC2148) | 5 (SC2139 ×5, 1 directive block-level) |
| `run-opentunnel.sh` | 2 | 1 (SC2034) | 1 (SC2009) |
| `bin/opencode-tunnel.sh` | 2 | 0 | 2 (SC1091, SC2016) |
| `bin/opencode-tunnel-stop.sh` | 2 | 0 | 2 (SC1091, SC2016) |
| `bin/limpar-opencode.sh` | 2 | 0 | 2 (SC2329, SC2016) |
| `scripts/setup.sh` | 0 | 0 | 0 |

Casos mais relevantes:

- **SC2034 — única linha executável alterada**: `attempt` em `wait_for_daemon_pid` (`run-opentunnel.sh`) era contador de loop órfão — grep confirmou que só existia no `local` e no próprio `for` (nunca usada no corpo, nem exportada). Removida: `for attempt in $(seq 1 10)` → `for _ in $(seq 1 10)` (o loop de retry permanece idêntico). Nenhuma dependência de `$_` no launcher (grep vazio antes da troca).
- **SC2148 — fix canônico para arquivo sourced**: `shell/aliases.sh` é *sourced* (nunca executado), então a correção é a directive `# shellcheck shell=bash` na primeira linha — **não** um shebang.
- **SC2016/SC1091 — padrões intencionais verificados, não bugs**: os payloads em aspas simples (`bash -c 'cd "$1" && exec ./run-opentunnel.sh' _ "$SCRIPT_DIR"`, `INNER_PAYLOAD`, re-exec do limpar-opencode) expandem as variáveis DENTRO do proot — os args chegam após `_` como posicionais do `bash -c` interno; expandir no lado Termux seria o bug. O `.env` é opcional e específico do device (não existe em clone novo) — fora da análise estática. `cleanup` do limpar-opencode é invocada só via `trap cleanup EXIT` (SC2329). O `ps|grep` do launcher (SC2009) usa o padrão restrito `[s]erve --service` com exclusão prévia de shells (FIND-008) — `pgrep -f` tem semântica diferente.
- **Fato medido da ferramenta (shellcheck 0.11.0)**: uma directive `# shellcheck disable=` imediatamente antes de uma linha composta (`set -a; source ...; set +a`) **não** cobre o `source` — a annotation ancora no primeiro comando da linha (`set -a`). A posição correta é antes do `if` que envolve o bloco (a directive cobre o comando composto inteiro). Verificado com controle negativo/positivo e re-medido no arquivo real.
- **Gates pós-fix** (branch `fix/shellcheck-findings`): shellcheck nos 6 arquivos RC=0 (zero findings) · `bash -n` RC=0 nos 6 · `npm run test:secrets` 120 PASS / 0 FAIL · `lint:docs` sem issues · diff restrito aos arquivos do escopo.

### 12.8 Setup registra aliases no bashrc correto (04/12/2026)

**Problema:** o §3 do `scripts/setup.sh` registrava a linha `source .../shell/aliases.sh` em `$HOME/.bashrc`. Rodando **dentro do proot** (o cenário real do device), `$HOME=/root` → a linha ia para o `/root/.bashrc` — o shell errado: os wrappers `bin/*` são entry points do Termux (shebang Termux) e executá-los de dentro do proot aninharia proot; o `/root/.bashrc` só é lido por shells do proot.

**Achado do ambiente (medido):** o proot enxerga o home do Termux em `/data/data/com.termux/files/home` (bind do proot-distro) — o `.bashrc` do Termux é acessível de dentro, modo 600. O caminho inverso é parcial: `files/usr` **não** é visível de dentro do proot, logo o path do repo no lado Termux (rootfs do proot-distro) não é computável de dentro.

**Decisão:** quando `HOME=/root` **e** o home do Termux existe, o alvo do §3 passa a ser `$TERMUX_HOME/.bashrc` (o bashrc do usuário do Termux). O override `SETUP_BASHRC_TARGET` tem prioridade máxima e serve a testes/validação controlada — o harness `secret-scan.test.sh` já isolava HOME em todas as invocações de setup (`env HOME="$WORK/home-*"`, linhas 611/639/716/719/755), então os testes nunca tocaram nem tocarão o bashrc real. Idempotência `grep -qF` inalterada.

**Nota device:** o `.bashrc` do Termux contém um bloco V1 obsoleto (`OPENCODE_TERMUX_DIR` com rootfs `containers/ubuntu/rootfs` — layout defasado — e aliases `opencode_web*` de scripts removidos). O setup agora emite `[WARN]` quando detecta esses padrões no bashrc-alvo; a limpeza é **manual** (o setup não edita o bashrc do usuário). **Correção do path (mesmo dia):** a limitação acima foi resolvida — a linha registrada pela branch in-proot não congela mais o path proot-interno (`/root/Projetos/...`, que não resolve no shell do Termux) e passou a ser **auto-resolvente no lado Termux**: `source "$PREFIX/var/lib/proot-distro/installed-rootfs/<distro>/root$SCRIPT_DIR/shell/aliases.sh"` — o shell do Termux resolve `$PREFIX` no `source`, e `<distro>` é detectado do `/etc/os-release` (ID canônico, já minúsculo; fallback NAME→minúsculo; último recurso `ubuntu`). O fato medido que motiva o formato: de dentro do proot, `/data/data/com.termux/files/usr/var/lib/...` **não** é visível (o subtree do rootfs não resolve de dentro — bind seletivo do `files/usr`), logo o setup não consegue computar o path Termux-visível — por isso a linha é `$PREFIX`-relativa em vez de um absoluto. `$SCRIPT_DIR` entra integralmente na linha (in-proot o repo vive sob `/root`; o rootfs espelha o `/` inteiro do proot). Idempotência `grep -qF` preservada (literal estável entre execuções). **Caveat de rot de layout:** o path de rootfs já mudou uma vez (`containers/` → `installed-rootfs/`); se o layout mudar de novo, basta re-rodar o setup — ele regenera a linha. O `[WARN]` de bloco V1 obsoleto e o override `SETUP_BASHRC_TARGET` seguem valendo; o bashrc real do Termux (com o bloco V1) continua sem edição pelo setup.

**Correção do layout (05/12/2026 — branch `fix/setup-bashrc-target`):** o registro acima continha um erro de device, corrigido com medição de dentro do proot deste device: (1) o fato "`files/usr` **não** é visível de dentro do proot" **não vale** neste device — `/data/data/com.termux/files/usr/var/lib/proot-distro/` **é** listável de dentro (contém apenas `cache`, `containers`, `locks`); (2) o layout `installed-rootfs` foi **chute errado**: este device usa proot-distro com layout **antigo** — `containers/<distro>/rootfs` — e `installed-rootfs/` **nem existe** nele; a linha gravada apontava para path inexistente no host e o `source` falhava no shell do Termux (o usuário confirmou: "Não estão lá os alias", com o erro literal no bashrc dele). O §3 agora **detecta** o layout listando o dir base do proot-distro em vez de chutar: `containers` → rootfs interno `rootfs`; `installed-rootfs` → rootfs interno `root`; sem layout detectável → `[WARN]` e **nenhuma linha gravada** (nunca mais gravar path morto no bashrc do usuário). Linha gravada neste device, com o caminho `containers/` validado pelo usuário (aliases.sh alcançável em `containers/ubuntu/rootfs/root/Projetos/opencode_termux/shell/aliases.sh`): `source "$PREFIX/var/lib/proot-distro/containers/ubuntu/rootfs/root/Projetos/opencode_termux/shell/aliases.sh"`. O `[WARN]` de bloco obsoleto ficou layout-aware — com `containers` detectado, o marcador de path morto é `installed-rootfs/` (pega a linha morta deixada pelo setup anterior, que chutava o layout); com `installed-rootfs` detectado, o marcador é `containers/<distro>/rootfs` (o congelado do bloco V1); `opencode_web` segue como marcador V1 universal. Override `SETUP_BASHRC_TARGET` e idempotência `grep -qF` inalterados.

**Follow-ups do review (05/12/2026 — branch `fix/setup-bashrc-target`):** (1) testes de regressão da lógica de layout no `secret-scan.test.sh` (§38, 12 casos) via os overrides `SETUP_PD_BASE`/`SETUP_TERMUX_HOME` — a branch in-proot é **simulada** com `HOME` isolado em sandbox (os testes NUNCA rodam o setup inteiro com `HOME=/root` real, que tocaria o symlink global `~/.config/opencode`); (2) convenção de precedência: com **AMBOS** os layouts presentes, `containers` vence (layout antigo — o que o proot-distro instalado usa neste device) e o setup emite `[WARN]` de ambiguidade (fim da precedência silenciosa — 2º `if` virou `elif`); (3) no modo **nativo** (sem proot), o `[WARN]` de obsoletos volta a cobrir `containers/<distro>/rootfs` (cobertura pré-diff restaurada — no modo nativo nenhuma linha válida contém path de rootfs).

**Nota de versão (04/12/2026):** `.config/opencode/opencode-version.txt` driftou — o Gate 3 de uma validação anterior persistiu 2.4.4 — e foi regravado com a resolução real do registry: `npm view @opencode/cli@latest version` → **2.4.5**, mesma fonte do §4 do setup; o arquivo nunca carrega literal congelado.

[12/12/2026: superado — hoje a fonte preferencial é o binário/prefixo; ver §12.15]

### 12.9 Prompt do pair (08/12/2026)

O `pair --remote --yes` era reemitido a cada execução do launcher e o pairing link é **one-time** (expira em 5 min) — o link novo a cada restart confundia o usuário. O wrapper `bin/opencode-tunnel.sh` passou a perguntar `Executar pair --remote? [S/n]` antes de lançar (default **S**; stdin não-terminal não pergunta e não pula) e repassa a resposta via `OPENCODE_SKIP_PAIR=1`: o launcher pula o `pair` e, mesmo assim, grava o handoff do pair com nota explicativa — contrato dos 3 handoffs preservado (a URL pública vem do `status.txt` da execução anterior, com guard de consistência `<route>.<dominio>`; o wrapper não valida a nota como URL). A validação funcional é de device: o usuário responde `n` no próximo restart (o launcher não é re-executado para teste — reiniciaria o daemon da sessão ativa).

### 12.10 Pairing link no ntfy (09/12/2026)

A pedido do usuário, o corpo da notificação ntfy passou a incluir também o pairing link (antes: URL + senha + um ponteiro para o handoff local). O link é **one-time** e expira em ~5 min — é útil se lido imediatamente; se expirar, re-rodar `opencode_tunnel` respondendo S. O modelo de ameaça não muda: o tópico aleatório continua sendo a credencial (decisão 07/12/2026) — quem o conhece já lia tudo, inclusive o link.

### 12.11 Ambiente não propaga pelo proot-distro; launcher carrega .env (08/12/2026)

**Fato medido (08/12/2026):** `OPENCODE_TEST=123 proot-distro login ubuntu -- env | grep OPENCODE_TEST` não imprimiu nada — o `proot-distro login` **descarta** o ambiente do Termux. **Sintoma:** o `OPENCODE_TUNNEL_DB` definido no `.env` do repo (ex.: apontando para o DB padrão, decisão 07/12/2026) nunca chegou ao launcher/daemon — o wrapper até carregava o `.env` e exportava a variável, mas o export morria no login do proot; sem a variável, o daemon abriu o DB isolado do túnel (`$SECRET_DIR/opencode.db`) em vez do padrão configurado. **Fix:** o `run-opentunnel.sh` passou a carregar o `.env` de `$SCRIPT_DIR` no startup (restaurando a convenção do repo — scripts carregam `.env` de `$SCRIPT_DIR`), e a decisão interativa `OPENCODE_SKIP_PAIR` — que **não** vem do `.env` — passou a ser injetada explicitamente na linha do proot pelo wrapper (`env OPENCODE_SKIP_PAIR=...` antes do `bash -c`), único canal garantido até o launcher.

### 12.12 limpar-opencode: gate cmdline-aware + alvo pelo .env (10/12/2026)

**Fato medido (10/12/2026):** o `bin/limpar-opencode.sh` usava `pgrep -x opencode` no gate do "servidor em produção" — no device retornava **rc=1 (nada)** mesmo com o daemon do túnel **VIVO**: o `comm` do processo é `.l2s.opencode00` (farm `/.l2s/` do V2, truncado pelo `comm`) e o cmdline é `/.l2s/.l2s.opencode0002.0002 serve --service`. O `pgrep -x opencode` nunca casa com esse processo (o nome não é `opencode`).

**Fix (gate):** a detecção passou a ser uma varredura `ps -eo pid,args` — a mesma via do `stop_service`, que já funcionava porque o cmdline contém `serve --service`. O padrão é **ancorado no campo de comando**: casa qualquer processo cujo primeiro token seja o binário do V2/V1 (path terminando em `.l2s.opencode*`, ou `opencode2`/`opencode2-latest`, ou o legado `opencode` — que usa o MESMO `opencode.db`, §6) **ou** cujo cmdline contenha `serve --service`. O primeiro token é **ancorado** (evita falso positivo por substring solta, ex.: `tail -f /root/Projetos/opencode_termux/...`); a alternativa `serve --service` é **intencionalmente por substring** — um abort espúrio do gate (fail-closed) não causa dano: basta rodar de novo. As validações fail-closed foram mantidas (`ps` ausente/rc!=0/saída vazia → aborta rc=1) e `--force-live-db` continua prosseguindo com **WARN**. A varredura foi extraída no helper `scan_procs`, usado pelo gate e pelo `stop_service` (mensagens e exclusão de shells/proot preservadas).

**Fix (alvo):** o script passou a carregar o `.env` de `$REPO_DIR` no startup (convenção do repo — §12.11: o `proot-distro login` não propaga o ambiente; `OPENCODE_BIN` é resolvido depois do `.env`). O DB efetivo passou a ser `OPENCODE_DB > OPENCODE_TUNNEL_DB > DB padrão` e a **remoção** (`remove_db`, com `-wal`/`-shm` derivados do path efetivo) e o **teste funcional** operam sobre esse path: o `stats` é invocado com `OPENCODE_DB="$DB_EFFECTIVE"` só nessa chamada (o CLI real lê `OPENCODE_DB`, **não** lê `OPENCODE_TUNNEL_DB`), então o DB vazio é recriado no MESMO path removido. Com o `OPENCODE_TUNNEL_DB` apontando para o DB padrão (decisão 07/12/2026 — túnel e TUI compartilham o DB), o comportamento do device não muda.

**Testes:** §39 do `scripts/secret-scan.test.sh` — T1 alvo pelo `.env`; T2 gate dispara (rc=1, `--yes` não tem efeito); T3 gate passa no fluxo sandbox (DB efetivo removido/recriado pelo stub que imita o CLI); T4 fail-closed com `ps` falhando; T5 gate cobre o legado `opencode` (V1) e `opencode2-latest`, sem casar falsos positivos de substring; T6 fail-closed com `ps` ausente do PATH. Tudo com `ps` falso e `HOME`/ambiente isolados (`env -i`): o daemon real do device nunca é consultado nem tocado.

**Proveniência:** medição de 10/12/2026 no device — `ps -eo pid,args` com o daemon vivo mostra PID 6512 `/.l2s/.l2s.opencode0002.0002 serve --service` enquanto `pgrep -x opencode` retorna 1; validação controlada do script sandbox (HOME isolado) aborta rc=1 no gate antes de qualquer remoção.

### 12.13 opencode-update: EBADPLATFORM no npm do Termux (11/12/2026)

**Fato medido (11/12/2026):** o update real (`opencode_update`) falhou no `npm install` com `EBADPLATFORM` (rc=1): `Unsupported platform for @opencode/cli@2.5.1: wanted {"os":"darwin,linux,win32"} (current: {"os":"android"})`. Dentro do proot **não existe npm linux**: o PATH inclui `/data/data/com.termux/files/usr/bin` e o `npm`/`node` resolvidos são os do Termux (android arm64, node v26.2.0/npm 11.17.0) — todo check de plataforma do npm vê `android`.

**Mecânica do pacote (medida):** o `@opencode/cli` tem `postinstall: node ./postinstall.mjs`, que resolve `os.platform()` e materializa o binário (hardlink de `@opencode/cli-linux-arm64/bin/opencode` → `bin/opencode.exe`, chmod 755, valida `--version`). Sem o shim, o postinstall procura `@opencode/cli-android-arm64` e aborta com `OpenCode does not provide a binary for android-arm64`; o prefixo tem `.termux-os-linux-shim.cjs` (`os.platform = () => "linux"`) — é o que faz o postinstall resolver linux-arm64. O npm 11.17 tem o gate `allowScripts`: postinstall não roda sem aprovação ("not yet covered by allowScripts") — por isso o fluxo usa `--ignore-scripts` + execução manual do postinstall.

**Fix:** o `npm install` no prefixo passou a usar `--force --ignore-scripts` (mantendo `--no-fund --no-audit`) e um passo novo roda `( cd node_modules/@opencode/cli && NODE_OPTIONS="--require <prefix>/.termux-os-linux-shim.cjs" node ./postinstall.mjs )` antes da verificação pelo binário. Guards: prefixo sem o shim ou sem `node` no PATH → aborta rc=1 antes do install; `postinstall.mjs` ausente → WARN e segue (a verificação decide); postinstall rc≠0 → `[ERRO] postinstall falhou (rc=N)` + tail e aborta rc=1 sem gravar o `opencode-version.txt`.

**Pin da versão resolvida:** o install pina os DOIS pacotes na mesma versão resolvida por `latest_version()` (`@opencode/cli@$LATEST @opencode/cli-linux-arm64@$LATEST`) — não `@latest` independente. O `resolveBinary()` do postinstall exige versão idêntica; tags divergentes (lag de registry) fariam o fallback interno do postinstall rodar npm SEM `--force` → EBADPLATFORM. Se a plataforma ainda não tem a versão, o npm falha na RESOLUÇÃO (ETARGET) ANTES de tocar o prefixo — falha limpa.

**Auto-reparo:** o tarball do `@opencode/cli` NÃO contém o executável (unpackedSize ~8KB) — quem o materializa é o postinstall. Se um update falha no meio, o prefixo fica sem binário e `--version` quebra. Por isso o `read_version` inicial trata instalação ilegível com prefixo VÁLIDO como reparável: `[WARN] Versao instalada ilegivel ... — o update vai reparar`, `CURRENT=0.0.0` e o fluxo prossegue (`--check` reporta `Reparo disponivel: ilegivel -> vX` sem instalar; prefixo inválido — sem `package.json` — continua abortando rc=1). O abort do postinstall avisa que a instalação pode ter ficado SEM binário e que rodar `opencode_update` de novo repara, com os comandos manuais equivalentes.

**Fluxo validado em prefixo temp (/tmp, medição real ~43s):** `npm install --force --ignore-scripts --no-fund --no-audit @opencode/cli@2.5.1 @opencode/cli-linux-arm64@2.5.1` (rc=0) → postinstall com shim (rc=0) → `node_modules/.bin/opencode2 --version` → `opencode v2.5.1`.

**Proveniência:** medição de 11/12/2026 no device (prefixo temp em `/tmp`, update real no prefixo real NÃO executado); testes herméticos §40 do `scripts/secret-scan.test.sh` (T7 postinstall com shim + pin da versão, T8 falha do postinstall, T9 prefixo sem shim, T10/T11 reparo de instalação ilegível, T12 prefixo inválido, T13 guard node, T14 postinstall.mjs ausente).

### 12.14 RENDER_API_KEY em arquivo dedicado (11/12/2026)

**Motivação:** a rotação da chave exigia editar blocos em DOIS shell rc (`/root/.bashrc` L107-109 e `/root/.profile` L11-13, bloco `if [ -z ... ]` + `export`) — e esses arquivos são **sourced em TODO shell interativo**, enquanto o launcher precisa da chave em UMA execução. A origem preferencial passou a ser um **arquivo dedicado fora do repo**: `$OPENCODE_TUNNEL_SECRET_DIR/render-api-key` (mesmo `SECRET_DIR` da senha/route/status, diretório `700`, arquivo `600`) — rotação da chave = editar esse 1 arquivo.

**Precedência (11/12/2026):** `RENDER_KEY_FILES=("$RENDER_KEY_FILE" "/root/.bashrc" "/root/.profile")` — o primeiro arquivo que produzir valor vence. O `extract_render_api_key` lida com os dois formatos: linha `export RENDER_API_KEY=...` (rc, regex inalterado) e conteúdo CRU (arquivo dedicado — linha inteira trimada; vazio/só-whitespace ou multi-linha = ausente, com log informativo sem expor valor). A origem é reportada sem expor o valor (`RENDER_KEY_SOURCE`: `arquivo dedicado <path>` vs `shell rc <path>`), no log, no `$SERVICE_START_FILE` e no relatório; os warns `stale`/`missing` mencionam o arquivo dedicado + rc files.

**Formato do arquivo:** a chave CRUA em UMA linha — sem `export`, sem aspas, sem comentário. Se o conteúdo casar o regex de atribuição, o formato rc é aceito (robustez), mas o contrato é cru. Aspas externas **casadas** copiadas dos rc são removidas também no arquivo dedicado (incidente 11/12/2026; só-aspas = ausente, com fallback rc).

**NÃO-migração automática:** o launcher NUNCA cria, move nem apaga o arquivo dedicado (nenhum segredo é migrado dos rc files pelo launcher) — a criação/rotação é do usuário. Os blocos nos rc files **permanecem**: eles resolvem o placeholder `{env:RENDER_API_KEY}` do config global para shells interativos (TUI direto no terminal) e seguem como fallback do launcher.

**Testes:** §41 do `scripts/secret-scan.test.sh` (T-A..T-F; T-F cobre as aspas do incidente) — herméticos via shim de python3 que reescreve os paths fixos `/root/.*` para o sandbox (os rc REAIS nunca são abertos) e stub do binário que captura o valor de `service set env` por igualdade (NUNCA impresso); cobre precedência, fallback, vazio→ausente, rc nem consultado (probe) e `missing` com `service set env` pulado.

### 12.15 opencode-update: criação do script/alias e precedência de 3 níveis no setup (10/12/2026)

**Criação do script/alias:** o `/update` do TUI não funciona dentro do proot (não atualiza o prefixo npm do V2, que vive no filesystem do Termux). O `bin/opencode-update.sh` + alias `opencode_update` passaram a fazer o update via `npm install` no prefixo npm do V2 (`$OPENCODE_V2_PREFIX`, default `/data/data/com.termux/files/usr/opt/opencode-v2-latest`), com verificação da versão **efetiva** do binário e gravação da versão **instalada** (nunca a do registry) em `.config/opencode/opencode-version.txt`. Commit `162d7ea` (11/12/2026).

**Fix do drift version.txt (medido 10/12/2026):** o setup gravou **2.4.5** (registry, `npm view`) em `opencode-version.txt` com o binário instalado em **2.2.6** — o arquivo versionado passou a mentir. A resolução da versão no `scripts/setup.sh` passou a ser de **3 níveis**, lendo a versão REAL instalada:

1. **Binário no PATH** (`opencode2-latest --version`) — fonte de verdade quando o setup roda dentro do proot (onde node/npm vivem);
2. **`package.json` do prefixo npm do V2** — path do Termux, legível do Termux **nativo**: é o nível que corrige o fluxo documentado de device novo, onde o setup roda no Termux e o binário NÃO está no PATH;
3. **`npm view`** — último fallback (o registry deriva com o tempo; nunca congelar um literal).

**Fixes subsequentes** (EBADPLATFORM do npm do Termux, pin da MESMA versão resolvida nos dois pacotes, postinstall com shim `.termux-os-linux-shim.cjs`, auto-reparo de instalação ilegível): §12.13. Chave Render em arquivo dedicado (mesma leva de fixes): §12.14.

### 12.16 Mitigação DNS do proot: getaddrinfo/AAAA (14/12/2026)

**Fato medido (14/12/2026):** o `git push` falhava 2× com `ssh: Could not resolve hostname github.com: Temporary failure in name resolution` (EAI_AGAIN). Diagnóstico: `getent hosts`/`gethostbyname` (só A) FUNCIONAVA; `getaddrinfo` (A+AAAA em paralelo, path do SSH) FALHAVA; probe python isolado: `AF_INET` OK (`4.228.31.150`), `AF_INET6` FALHAVA `[Errno -3]` — o resolver (`8.8.8.8`/`8.8.4.4`) entregava A mas a resposta AAAA se perdia.

**Mitigação aplicada (device, fora do repo):** backup `/etc/resolv.conf.bak-20261212`; `options single-request-reopen timeout:2 attempts:3` no `/etc/resolv.conf` (append); `/root/.ssh/config` criado (`600`) com `Host github.com` + `AddressFamily inet` (força só-A no ssh, contorna o AAAA perdido).

**Verificação:** `AF_UNSPEC` passou a retornar o A; `ssh -T git@github.com` autenticou (`Hi tiagoeduardobr!`); o `git push` pendente (`3be7419`+`f8de249`) subiu sem erros.

**Rollback:** `cp /etc/resolv.conf.bak-20261212 /etc/resolv.conf` (o `AddressFamily inet` pode permanecer).

**Nota:** mudança de SISTEMA do device (não versionada no repo) — registrada aqui por ser condição de rede do fluxo git dos agentes.

---

## Referências

- Plano: `.opencode/plans/20261022_1023_migracao-opencode-2.0.md`
- Evidência do binário V2 extraído: `/tmp/opencode/v2inspect/` (`strings.txt`, `package/bin/opencode`)
- ADR da migração: `docs/decisions/ADR-010-migracao-opencode-v2-ga.md` (backfill 12/12/2026 — reconstruído destas notas; a T16 não o materializou)
