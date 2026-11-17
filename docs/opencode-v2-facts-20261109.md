# Fatos OpenCode V1 → V2 — consolidado factual (09/11/2026)

> **Fonte única** para o replanejamento da migração OpenCode V1 → V2 e para o ADR-010.
> Documento factual: cada afirmação traz o comando que a comprova. O que não foi verificado está escrito **"não verificado"**.

| Campo | Valor |
| --- | --- |
| Data-base do levantamento | 09/11/2026 |
| Revalidação | 10/11/2026 (parcial — indicada item a item) |
| Ambiente | Termux arm64 + proot Ubuntu; prefixos em `/data/data/com.termux/files/usr` |
| Escopo | **Documento completo — seções 1 a 8** |
| Consolidação | 10/11/2026 — seções 6, 7 e 8 anexadas a este arquivo; seções 1 a 5 mantidas como na entrega anterior |

## Convenção de proveniência

| Marca | Significado |
| --- | --- |
| **verificado em 09/11/2026** | comando executado no device na data-base do levantamento |
| **revalidado em 10/11/2026** | comando reexecutado na data da consolidação; divergências estão marcadas no texto |
| **não verificado** | afirmação sem evidência reproduzida — não usar como base de decisão |

> **Registry volátil:** `dist-tags` e versões do npm mudam com o tempo. Todo valor de canal neste documento tem data de leitura. Releia antes de decidir.

---

## 1. Versões e binários

### 1.1 Canais publicados no registry npm (`@opencode/cli`)

| Canal | Versão em 09/11/2026 | Versão em 10/11/2026 | Timestamp de publicação | Verificação |
| --- | --- | --- | --- | --- |
| `latest` | **2.2.6** | **2.2.7** ⚠️ | 2.2.6 → `2026-11-06T23:33:40.086Z`; 2.2.7 → `2026-11-10T10:33:01.652Z` | `npm view @opencode/cli@latest version`; `npm view @opencode/cli time --json` |
| `beta` | `0.0.0-beta-19507` | `0.0.0-beta-19507` | `2026-09-12T01:25:32.594Z` | `npm view @opencode/cli@beta version` |
| `dev` | `0.0.0-dev-1035` | `0.0.0-dev-1111` | dev-1035 → `2026-11-09T15:21:12.786Z` | `npm view @opencode/cli@dev version` |

⚠️ **Divergência registrada em 10/11/2026.** Em 09/11/2026 não existia release estável acima de `2.2.6` — afirmação confirmada por `npm view @opencode/cli versions --json` (a maior estável era `2.2.6`). Em **10/11/2026 às 10:33:01Z** foi publicada a estável **`2.2.7`**, e o `dist-tag latest` passou a apontar para ela. O `dev` também derivou (`dev-1035` → `dev-1074` → `dev-1111`).

**Consequência para o replanejamento:** qualquer decisão que assuma "`latest` = 2.2.6" precisa ser revisada; a versão-alvo deve continuar **fixada explicitamente** (ver 1.4).

### 1.2 Instalações no device

| Binário | Versão | Origem | Caminho efetivo | Tamanho | Verificação |
| --- | --- | --- | --- | --- | --- |
| `opencode` (V1) | **1.19.3** | npm global do Termux — `opencode-linux-arm64` | `/data/data/com.termux/files/usr/lib/node_modules/opencode-linux-arm64/bin/opencode` | — | `opencode --version` → `1.19.3`; `readlink -f /usr/bin/opencode` |
| `opencode2` (V2) | **2.0.32** | prefixo isolado | `/data/data/com.termux/files/usr/opt/opencode-v2` (symlink `/usr/local/bin/opencode2` → `…/node_modules/.bin/opencode2`) | prefixo **199 MB**; binário `207.472.936 B` | `opencode2 --version` → `opencode v2.0.32`; `ls -la /usr/local/bin/opencode2`; `du -sh`; `stat -c '%s'` |
| `opencode2-latest` (V2) | **2.2.6** | prefixo isolado | `/data/data/com.termux/files/usr/opt/opencode-v2-latest` (symlink `/usr/local/bin/opencode2-latest` → `…/node_modules/.bin/opencode2`) | prefixo **243 MB**; binário `253.873.144 B` | `opencode2-latest --version` → `opencode v2.2.6`; `ls -la /usr/local/bin/opencode2-latest`; `du -sh`; `stat -c '%s'` |

| Fato | Verificação |
| --- | --- |
| O V1 `1.19.3` está **em produção** na porta 4096 | `ps -eo pid,args` → `25801 opencode web --hostname 127.0.0.1 --port 4096` |
| Os dois V2 convivem com o V1 sem colidir no `PATH` | `ls -la /usr/local/bin/` → `opencode2` e `opencode2-latest` apontam para prefixos distintos; o V1 segue em `/usr/bin/opencode` |

### 1.3 Receita de instalação no Termux (obrigatória)

O Node do Termux reporta `process.platform === "android"`. Sem o shim e sem as opções de `npm install` abaixo, a instalação falha.

```bash
PREFIXO=/data/data/com.termux/files/usr/opt/opencode-v2
SHIM="$PREFIXO/.termux-os-linux-shim.cjs"
mkdir -p "$PREFIXO"

# 1) Shim: precisa existir ANTES do primeiro install (o postinstall roda durante a instalação).
printf '%s\n' 'const os = require("node:os")' 'os.platform = () => "linux"' > "$SHIM"

# 2) Install: --force contorna o gate EBADPLATFORM; a dep arm64 é pedida explicitamente.
#    NODE_OPTIONS é ESCOPO A ESTA INVOCAÇÃO — nunca exportar.
NODE_OPTIONS="--require $SHIM" npm install --force --prefix "$PREFIXO" \
  @opencode/cli@2.0.32 @opencode/cli-linux-arm64@2.0.32

# 3) Symlink: SOMENTE opencode2 (o pacote também publica "opencode" e sombrearia o V1 no PATH).
ln -sf "$PREFIXO/node_modules/.bin/opencode2" /usr/local/bin/opencode2
```

| Armadilha | Mecanismo | Verificação |
| --- | --- | --- |
| `EBADPLATFORM` | `npm-install-checks` chama `checkPlatform(target, force)`; com `force` retorna cedo, sem `force` compara `process.platform` (`"android"`) com o `os: ["linux"]` do pacote arm64 e lança `code: 'EBADPLATFORM'` | `npm/node_modules/npm-install-checks/lib/index.js` → `checkPlatform`; `lib/current-env.js` → `os()` retorna `process.platform` |
| `OpenCode does not provide a binary for android-arm64` | o `postinstall` do `@opencode/cli` resolve `platform` por `os.platform()`; no Termux isso é `"android"`, e não existe pacote `android-arm64` → `throw new Error("OpenCode does not provide a binary for android-arm64")` | `…/node_modules/@opencode/cli/postinstall.mjs` (idêntico em 2.0.32 e 2.2.6) |
| O shim corrige o postinstall | `os.platform = () => "linux"` faz `platform` resolver para `"linux"` e o `base` casar com `@opencode/cli-linux-arm64` | mesmo `postinstall.mjs`; `npm view @opencode/cli@2.2.6 scripts --json` → `{"postinstall":"node ./postinstall.mjs"}` |
| O npm **ignora `--force`** para `optionalDependencies` | no `build-ideal-tree.js`, deps opcionais são checadas com `checkPlatform(node.package, false, …)` — o comentário do npm é literal: *"We ignore the --force and --engine-strict flags"*; a dep incompatível é marcada `inert` (ignorada) → a dep arm64 precisa ser pedida **explicitamente** | `npm/node_modules/@npmcli/arborist/lib/arborist/build-ideal-tree.js`, bloco `if (node.optional && !node.inert)` |
| `NODE_OPTIONS` **nunca** deve ser exportado | o shim faz monkeypatch global de `os.platform`; exportado, todo processo Node do device reportaria `linux` e mascararia o gate `EBADPLATFORM` do npm | regra do plano `.opencode/plans/20261022_1023_migracao-opencode-2.0.md` (T3) e de `docs/opencode-v2-migration-notes.md` §11 |
| No npm 11.17 o `postinstall` pode ser bloqueado por `allowScripts` | o npm 11.17.0 tem política de scripts: `allow-scripts`, `allow-scripts-pending`, `allow-scripts-pin`, `npm approve-scripts` / `npm deny-scripts`; se o `postinstall` do `@opencode/cli` for bloqueado, rodá-lo **manualmente com o shim** | `npm --version` → `11.17.0`; `npm config ls -l` → `allow-scripts`, `allow-scripts-pending`, `allow-scripts-pin`; `npm/lib/utils/allow-scripts-*.js` |

### 1.4 Regras de operação no Termux

| Regra | Verificação |
| --- | --- |
| `opencode upgrade` / `opencode update` **não** devem ser usados no Termux: reinstalariam pelo método errado (sem shim, sem prefixo isolado) e sobrescrevem o prefixo isolado | o subcomando existe no V2 (`opencode2-latest --help` → `upgrade, update  Upgrade OpenCode to the latest or a specific version`); a decisão de não usá-lo é do plano de migração |
| `OPENCODE_DISABLE_AUTOUPDATE` existe | `strings` do binário 2.2.6 → 2 ocorrências; idem no 2.0.32 e no V1 |
| Versão-alvo sempre fixada explicitamente; nunca `@latest` | ver 1.1 — `latest` já derivou de 2.2.6 para 2.2.7 em 10/11/2026 |

---

## 2. Diferenças de CLI 2.0.32 → 2.2.6

Comparação feita por `diff` das saídas de `--help` do binário raiz e de 13 subcomandos (`serve`, `pair`, `service`, `auth`, `mcp`, `plugin`, `session`, `stats`, `models`, `mini`, `acp`, `uninstall`, `api`), executados com `opencode2` (2.0.32) e `opencode2-latest` (2.2.6).

### 2.1 Novidades

| Item | 2.0.32 | 2.2.6 | Verificação |
| --- | --- | --- | --- |
| `debug heap-dump` | ausente | presente — *"Write a heap snapshot of the running server and print its path"*, flag `--directory` | `diff` de `debug --help`; `opencode2-latest debug heap-dump --help` → `--directory string` |
| `run --worktree, -w [=name]` | ausente | presente — *"Start a new session in a new git worktree, optionally with this name"* | `diff` de `run --help` |
| `run --archived` | ausente | presente — *"Create the session archived so it stays out of session lists"* | `diff` de `run --help` |
| `--completions` | `bash\|zsh\|fish\|sh` | `bash\|zsh\|fish\|powershell\|sh\|pwsh` | `diff` de `--help` (raiz e de todos os subcomandos) |
| `--standalone` / `--server` | flags **locais** do comando | **GLOBAL FLAGS** — passam a valer em qualquer subcomando | `diff` de `run --help`, `auth --help`, `session --help`, `stats --help`, `models --help`, `mini --help`, `api --help` |

### 2.2 Nenhuma flag removida

| Afirmação | Verificação |
| --- | --- |
| Nenhuma flag foi removida entre 2.0.32 e 2.2.6 | o `diff` de `--help` do binário raiz e dos 13 subcomandos **não** mostra nenhuma linha removida; as únicas diferenças são (a) acréscimo de `powershell`/`pwsh` em `--completions` e (b) a movimentação de `--standalone`/`--server` de `FLAGS` para `GLOBAL FLAGS` |

### 2.3 Comandos com conjunto de flags idêntico

| Comando | Flags / subcomandos (idênticos nas duas versões) | Verificação |
| --- | --- | --- |
| `serve` | `--hostname`, `--port`, `--cors`, `--service`, `--stdio` | `diff` de `serve --help` → só a linha de `--completions` difere |
| `pair` | `--url`, `--remote`, `--yes, -y` | `diff` de `pair --help` → só a linha de `--completions` difere |
| `service` | `start`, `restart`, `status`, `stop`, `get`, `set`, `unset` | `diff` de `service --help` → só a linha de `--completions` difere |
| `auth` | idêntico | `diff` de `auth --help` → só `--completions` e a promoção de `--standalone`/`--server` |
| `mcp` | idêntico | `diff` de `mcp --help` → só `--completions` |
| `plugin` | idêntico | `diff` de `plugin --help` → só `--completions` |
| `session` | idêntico | `diff` de `session --help` → só `--completions` e a promoção de `--standalone`/`--server` |
| `stats` | idêntico | `diff` de `stats --help` → só `--completions` e a promoção de `--standalone`/`--server` |
| `models` | idêntico | `diff` de `models --help` → só `--completions` e a promoção de `--standalone`/`--server` |
| `mini` | idêntico | `diff` de `mini --help` → só `--completions` e a promoção de `--standalone`/`--server` |
| `acp` | idêntico | `diff` de `acp --help` → só `--completions` |
| `uninstall` | idêntico | `diff` de `uninstall --help` → só `--completions` |
| `api` | idêntico | `diff` de `api --help` → só `--completions` e a promoção de `--standalone`/`--server` |

### 2.4 Comandos ausentes e erros de subcomando

| Fato | Verificação |
| --- | --- |
| `serve` **não** aceita `--standalone` — nas **duas** versões | `serve --help` → bloco `FLAGS` contém exatamente `--hostname`, `--port`, `--cors`, `--service`, `--stdio` em 2.0.32 e 2.2.6 |
| `db` **removido** — ausente nas **duas** versões | `opencode2 --help` e `opencode2-latest --help` → nenhuma linha `db` na lista de subcomandos |
| `debug agents` (plural) existe; `debug agent` (singular) **não** | `opencode2-latest debug agent` → stderr: `Unknown subcommand "agent" for "opencode debug"` + `Did you mean this?` / `agents`, exit `1`; stdout imprime a ajuda do pai `debug` |
| O V1 usa o singular | `opencode debug --help` → `opencode debug agent <name>  show agent configuration details`; `opencode debug agent build` devolve o JSON do agente |

### 2.5 Pacotes npm

| Item | 2.0.32 | 2.2.6 | Verificação |
| --- | --- | --- | --- |
| `optionalDependencies` | **12** pacotes, todos em `2.0.32` | **13** pacotes, todos em `2.2.6` | `npm view @opencode/cli@<ver> optionalDependencies --json` |
| Pacote arm64 | `@opencode/cli-linux-arm64@2.0.32` | `@opencode/cli-linux-arm64@2.2.6` | idem |
| `os` / `cpu` do pacote arm64 | `os: ["linux"]`, `cpu: ["arm64"]` | `os: ["linux"]`, `cpu: ["arm64"]` | `npm view @opencode/cli-linux-arm64@<ver> os cpu --json` |
| Pacote **novo** na 2.2.6 | — | `@opencode/cli-windows-x64-baseline@2.2.6` | `diff` das duas listas de `optionalDependencies` |
| `dependencies` (runtime) | **vazia** | **vazia** | `npm view @opencode/cli@<ver> dependencies --json` → sem saída |
| `bin` | `{ "opencode": "bin/opencode.exe", "opencode2": "bin/opencode.exe" }` | idêntico | `npm view @opencode/cli@<ver> bin --json` |
| `scripts` | `{"postinstall":"node ./postinstall.mjs"}` | idêntico | `npm view @opencode/cli@<ver> scripts --json` |

> O pacote publica **dois** bins (`opencode` e `opencode2`) apontando para o mesmo executável. Só `opencode2` deve ser exposto no `PATH`: o bin `opencode` colidiria com o V1 em produção.

### 2.6 Tamanho do binário

| Versão | Binário em disco | Prefixo instalado | `dist.unpackedSize` (npm) | Verificação |
| --- | --- | --- | --- | --- |
| 2.0.32 | `207.472.936 B` | 199 MB | `207.473.176 B` | `stat -c '%s' …/opencode-v2/node_modules/@opencode/cli-linux-arm64/bin/opencode`; `du -sh`; `npm view @opencode/cli-linux-arm64@2.0.32 dist.unpackedSize` |
| 2.2.6 | `253.873.144 B` | 243 MB | `253.873.383 B` | `stat -c '%s' …/opencode-v2-latest/node_modules/@opencode/cli-linux-arm64/bin/opencode`; `du -sh`; `npm view @opencode/cli-linux-arm64@2.2.6 dist.unpackedSize` |

---

## 3. Regressão de skills na 2.2.6 (CRÍTICA)

### 3.1 Contagens

| Versão | Total de skills | Verificação |
| --- | --- | --- |
| V1 `1.19.3` | **90** | `opencode debug skill > arq.json` → `len(json) == 90` |
| V2 `2.0.32` | **91** | `serve` em `127.0.0.1:4098` com `OPENCODE_DB` isolado → `GET /api/skill` → 91 itens |
| V2 `2.2.6` | **83** | `serve` em `127.0.0.1:4099` com `OPENCODE_DB` isolado → `GET /api/skill` → 83 itens |

> **Atenção ao medir:** a 1ª requisição a `/api/skill` pode vir vazia ou parcial (cold start). Repetir a requisição até a lista estabilizar antes de contar.

| Built-in | 2.0.32 | 2.2.6 | Verificação |
| --- | --- | --- | --- |
| `OpenCode` | sim (`/builtin/opencode.md`) | sim (`skill://opencode/SKILL.md`) | campo `path` de cada item de `/api/skill` |
| `Report` | sim (`/builtin/report.md`) | sim (`skill://report/SKILL.md`) | idem |
| `Browser` | **não** | **sim** (`skill://browser/SKILL.md`) | idem — é o `+1` built-in da 2.2.6 |

### 3.2 As 9 skills perdidas na 2.2.6

Todas são as referências de `/root/.agents/skills/react-native-best-practices/references/`. O V1 e o 2.0.32 as carregam; a 2.2.6 não.

| # | Skill | V1 1.19.3 | 2.0.32 | 2.2.6 |
| --- | --- | --- | --- | --- |
| 1 | `animations` | ✅ | ✅ | ❌ |
| 2 | `audio` | ✅ | ✅ | ❌ |
| 3 | `enable-worklets-bundle-mode` | ✅ | ✅ | ❌ |
| 4 | `gestures` | ✅ | ✅ | ❌ |
| 5 | `jsi` | ✅ | ✅ | ❌ |
| 6 | `multithreading` | ✅ | ✅ | ❌ |
| 7 | `on-device-ai` | ✅ | ✅ | ❌ |
| 8 | `rich-text` | ✅ | ✅ | ❌ |
| 9 | `svg` | ✅ | ✅ | ❌ |

**Verificação:** diferença de conjuntos entre as listas de `/api/skill` do 2.0.32 e do 2.2.6 → exatamente os 9 nomes acima; e o V1 (`opencode debug skill`) lista os mesmos 9 com `location` sob `…/react-native-best-practices/references/`.

### 3.3 Causa raiz (isolada e reproduzida)

**A 2.2.6 não desce em um diretório que contenha `SKILL.md` na própria raiz.** Não é específico de `references/`: vale para qualquer skill pai.

Sonda usada (árvore temporária, fora do repo):

```text
probe/
├── p/
│   ├── SKILL.md      ← skill "p" (SKILL.md na raiz do diretório)
│   └── sub/
│       └── SKILL.md  ← skill "sub" (aninhada sob um diretório que já tem SKILL.md)
└── q/
    └── r/
        └── SKILL.md  ← skill "r" (aninhada sob um diretório SEM SKILL.md na raiz)
```

| Versão | `p` | `sub` | `r` | Verificação |
| --- | --- | --- | --- | --- |
| V1 `1.19.3` | ✅ | ✅ | ✅ | `OPENCODE_CONFIG=<config com skills.paths=[…/probe]> opencode debug skill` → as 3 sondas |
| V2 `2.0.32` | ✅ | ✅ | ✅ | `serve` com o mesmo `OPENCODE_CONFIG` → `GET /api/skill` → as 3 sondas |
| V2 `2.2.6` | ✅ | **❌** | ✅ | idem → apenas `p` e `r` |

**Leitura:** a 2.2.6 para a descida ao encontrar um `SKILL.md` no diretório atual. `p/sub/SKILL.md` fica inalcançável porque `p/` já é uma skill; `q/r/SKILL.md` é encontrado porque `q/` não tem `SKILL.md`. V1 e 2.0.32 descem em ambos os casos.

### 3.4 Não existe knob de config para scan recursivo

| Via investigada | Resultado | Verificação |
| --- | --- | --- |
| Schema oficial | `skills` aceita `array<string>` **ou** `{paths: string[], urls: string[]}` — o objeto está marcado `deprecated: true`. Nenhum campo de profundidade/recursividade | `curl -s https://opencode.ai/config.json` → `properties.skills.anyOf[0]` = array de string; `anyOf[1]` = objeto `{paths, urls}` com `deprecated: true` |
| `debug config` | resolve `skills` para um **array plano** de paths; não há campo de controle de varredura | `GET /api/config` → `info.skills` = `["/tmp/opencode/probe"]` e `[".config/opencode/skills"]` |
| Strings do binário 2.2.6 | `scanDepth` = 0, `deepScan` = 0, `skillPaths` = 0, `recursiveScan` = 0. As 25 ocorrências de `maxDepth` pertencem a uma estrutura interna de *overlay-map* (`cacheRoot`/`base`/`overlay`/`depth`), **não** ao scan de skills | `strings` do binário 2.2.6 + inspeção do contexto das ocorrências |
| Variáveis de ambiente | `OPENCODE_DISABLE_CLAUDE_CODE_SKILLS` existe; **`OPENCODE_DISABLE_EXTERNAL_SKILLS` não existe** na 2.2.6 nem na 2.0.32 (existe no V1) | `strings` dos três binários → contagem `OPENCODE_DISABLE_EXTERNAL_SKILLS`: 2.2.6 = 0, 2.0.32 = 0, V1 = 2; `OPENCODE_DISABLE_CLAUDE_CODE_SKILLS`: 2 em todos |

### 3.5 Mitigação validada — `skills` como array nativo

Config usada (forma array nativa, com um path inexistente para testar tolerância):

```json
{
  "$schema": "https://opencode.ai/config.json",
  "skills": [
    "/root/.agents/skills/react-native-best-practices/references",
    "/tmp/opencode/nao-existe-xyz"
  ]
}
```

| Versão | Total de skills | 9 referências restauradas | Duplicatas | Verificação |
| --- | --- | --- | --- | --- |
| V1 `1.19.3` | **90** | 9/9 | 0 | `OPENCODE_CONFIG=<config array> opencode debug skill` |
| V2 `2.0.32` | **91** | 9/9 | 0 | `serve` com o mesmo `OPENCODE_CONFIG` → `GET /api/skill` |
| V2 `2.2.6` | **92** | 9/9 | 0 | idem |

| Fato | Verificação |
| --- | --- |
| Path inexistente é **ignorado silenciosamente** | `/tmp/opencode/nao-existe-xyz` no config → nenhum erro em stderr, nenhum aviso, contagem inalterada |
| A forma array é aceita pelo **V1 1.19.3** | `OPENCODE_CONFIG=<config array> opencode debug config` → exit `0`, stderr vazio, e `skills` normalizado para `{"paths": ["/root/.agents/skills/react-native-best-practices/references", "/tmp/opencode/nao-existe-xyz"], "urls": []}`; `opencode debug skill` → 90 skills com 9/9 |

### 3.6 Resolução de paths

| Fato | Verificação |
| --- | --- |
| Paths **relativos** resolvem do **cwd do daemon**, não do diretório do arquivo de config | config em `/tmp/opencode/probe/config-reltest.json` com `"skills": ["svc-cfg-reltest/skills"]`; daemon iniciado com cwd `/root` → a skill `reltest` foi carregada com `path` = `/root/svc-cfg-reltest/skills/reltest/SKILL.md` (não `/tmp/opencode/probe/svc-cfg-reltest/…`) |
| `~` expande para `$HOME` | **verificado** — o path `~/.agents/skills/react-native-best-practices/references` no array de `skills` restaura as **9/9** refs (83 → 92); a expansão só funciona se `~` resolver para `$HOME` |
| **Usar paths absolutos** | consequência direta do item anterior: um path relativo resolve em função de onde o daemon foi iniciado, não de onde o config está |

**Isolamento causal — a forma array sozinha não basta:** é o path `~` que restaura as refs, não a forma array. Medição (cada config carregada via `OPENCODE_CONFIG` e contada via `GET /api/skill`, mesmo método de 3.5):

| Config | skills | refs |
| --- | --- | --- |
| sem chave `skills` | 83 | 0 |
| objeto `{"paths":[".config/opencode/skills"]}` | 83 | 0 |
| array `[".config/opencode/skills"]` | 83 | 0 |
| array `[..., path inexistente]` | 83 | 0 (ignorado, sem erro) |
| **array `[..., "~/.agents/skills/react-native-best-practices/references"]`** | **92** | **9** |

### 3.7 Deduplicação — medição desta rodada

Cenário: a mesma skill (`sameskill`) presente em dois diretórios distintos (`dupA/sameskill/SKILL.md` e `dupB/sameskill/SKILL.md`).

| Cenário | V1 `1.19.3` | V2 `2.0.32` | V2 `2.2.6` |
| --- | --- | --- | --- |
| `skills` array com 2 paths distintos | 1 ocorrência | 1 ocorrência | 1 ocorrência |
| `skills` array com o mesmo path repetido | 1 ocorrência | 1 ocorrência | 1 ocorrência |
| `skills.paths` (objeto) com 2 paths distintos | 1 ocorrência | 1 ocorrência | 1 ocorrência |
| `skills.paths` (objeto) com o mesmo path repetido | 1 ocorrência | 1 ocorrência | 1 ocorrência |
| 1 path contendo as duas cópias em subárvores (`a/`, `b/`) | 1 ocorrência | 1 ocorrência | 1 ocorrência |
| 2 paths em escopos de config diferentes (global × projeto) | — | — | 1 ocorrência |

**Verificação:** V1 via `opencode debug skill` (campo `location`); V2 via `GET /api/skill` (campo `path`), contando as entradas cujo `name` é `sameskill`.

⚠️ **Divergência em relação ao enunciado original desta tarefa.** A hipótese "a 2.2.6 **não** deduplica por nome (2 paths separados com a mesma skill → 2 ocorrências)" **não foi reproduzida**: em todos os seis cenários acima a 2.2.6 entregou **uma** ocorrência (na variante com 2 paths distintos, vence o **último** path). O comportamento observado é dedupe por nome, com o último caminho prevalecendo — o mesmo do V1 e do 2.0.32. A afirmação original permanece **não verificada** nesta rodada.

### 3.8 Resumo operacional da seção 3

| Item | Situação |
| --- | --- |
| Regressão de skills na 2.2.6 | **confirmada** — 83 skills contra 91 do 2.0.32 |
| Causa raiz | **confirmada e reproduzida** — a varredura não desce em diretório que já contém `SKILL.md` |
| Knob de config para scan recursivo | **não existe** (schema, `debug config`, strings e env vars verificados) |
| Mitigação por `skills` array nativo | **validada** — 92 skills na 2.2.6, 9/9 restauradas, zero duplicatas, path inexistente ignorado |
| Compatibilidade da mitigação com o V1 | **validada** — o V1 aceita a forma array e normaliza para `{paths, urls}` |
| Dedupe por nome na 2.2.6 | **não reproduzido** — ver 3.7 |

---

## 4. Service mode (arquitetura do canal remoto)

**Proveniência:** PoC executado no device (Termux arm64 + proot Ubuntu) na janela de levantamento deste documento. Cada linha traz o método de reprodução na coluna **Verificação**; afirmações sem método reproduzido constam como **não verificado**.

### 4.1 Porta e processo do daemon

| Fato | Verificação |
| --- | --- |
| `opencode service start` sobe um daemon escutando em `http://127.0.0.1:49374` | `opencode2-latest service start` → `service status` → `http://127.0.0.1:49374`; `ss -ltnp` → LISTEN em `127.0.0.1:49374` |
| A porta é calculada por canal de distribuição: `latest` → **49374**; `local` → **49375**; demais canais → `10000 + hash % 50000` | extração do cálculo de porta por canal do binário 2.2.6 (`strings`) |
| `OPENCODE_PORT` do shell é **ignorado** no service mode | PoC: `OPENCODE_PORT=4096 opencode2-latest service start` → o daemon subiu em **49374**, não em 4096 |
| O daemon executa `process.chdir($HOME)` → cwd efetivo `/root` | `readlink /proc/<pid>/cwd` do PID do daemon → `/root` |
| O cmdline real do daemon do service mode é `/.l2s/.l2s.opencode0001.0002 serve --service` | observado no device em 11/11/2026 via `ps -eo pid,args`; esse cmdline **não** casa com `opencode serve` nem com `opencode2` — por isso o gate de residuais usa o padrão `[s]erve --service` |

### 4.2 Descoberta de configuração no service mode

| Fato | Verificação |
| --- | --- |
| O `opencode.json` **do projeto nunca é descoberto** no service mode | o cwd do daemon é `/root` (4.1) e o `GET /api/config` do daemon não reflete o `opencode.json` do repo; a descoberta da config do projeto depende do cwd do processo |
| **Obrigatório**: `OPENCODE_CONFIG` com path **absoluto** | PoC: `OPENCODE_CONFIG=<path absoluto do opencode.json do repo>` → config do projeto aplicada ao daemon; um path relativo resolveria a partir do cwd do daemon (`/root`) — ver 3.6 |
| Sem `OPENCODE_CONFIG`, o daemon enxerga **0** permissões de skill — nenhum config do projeto é carregado (a config global do repo não tem `permission.skill`) | `opencode2-latest debug config --standalone` (servidor privado, sem autostart do serviço) com `HOME`/`OPENCODE_DB` temporários e cwd `/root` → contagem **por slot** = **0** |
| Com `OPENCODE_CONFIG` apontando para o `opencode.json` do repo, o daemon enxerga **50** permissões de skill (as 50 chaves de `permission.skill` do repo) | idem, com `OPENCODE_CONFIG` absoluto → contagem **por slot** = **50** |
| A contagem de permissões de skill do `debug config` é **por slot**, não por linha: o config do projeto aparece em **2 slots** (`OPENCODE_CONFIG` + `project-direct`) e a contagem por linha (`grep -c '"action": "skill"'`) devolve **100** para as mesmas **50** permissões | `opencode2-latest debug config --standalone` a partir do cwd do repo, com e sem `OPENCODE_CONFIG` → sem: **50** linhas / **50** por slot; com: **100** linhas / **50** por slot (facts §8.5) |

### 4.3 Ordem de merge das configurações

| Fato | Verificação |
| --- | --- |
| `OPENCODE_CONFIG` **complementa** a config global — não a substitui | ordem de merge extraída do binário 2.2.6: `global < OPENCODE_CONFIG < project-direct < .opencode/ < OPENCODE_CONFIG_CONTENT` |
| A config global `~/.config/opencode/opencode.jsonc` (symlink para o repo) é **sempre** carregada | `readlink -f ~/.config/opencode` → `/root/Projetos/opencode_termux/.config/opencode`; `GET /api/config` do daemon → MCP `render` presente |
| O MCP `render` permanece **intacto** no service mode | `GET /api/mcp` do daemon → servidor `render` registrado; a config global define `mcp.render` com `RENDER_API_KEY: {env:RENDER_API_KEY}` |

### 4.4 Senha de acesso

| Fato | Verificação |
| --- | --- |
| Em service mode a senha vem **só** de `service.json.password` (definida por `service set password`) | `service set password <senha>` → `service.json` → campo `password`; requisição sem credencial → **401** |
| `OPENCODE_PASSWORD` e `OPENCODE_SERVER_PASSWORD` são **ignorados** | PoC: daemon iniciado com `OPENCODE_PASSWORD` e `OPENCODE_SERVER_PASSWORD` no env → requisição sem credencial → **401** |
| `service get` **redige** a senha; `service get password` devolve o valor | `opencode2-latest service get` → campo `password` mascarado; `opencode2-latest service get password` → valor em texto claro |
| Sem senha definida, o daemon gera uma senha **aleatória** (32 bytes em base64url) e a grava no `service.json` | `service.json` após `service start` sem senha → `password` com 32 bytes em base64url; o binário contém a expressão `a.password` com fallback `z(32).toString("base64url")` |

### 4.5 `service set` — allowlist de chaves

| Chave | Efeito | Verificação |
| --- | --- | --- |
| `disabled` | `true` desliga o serviço background | `service set disabled true` → o cliente cai para standalone e `pair` falha com *"Pairing requires the background service; run `opencode service unset disabled` first"* |
| `remote` | `true` persiste `remote:{route:<8 hex aleatório>}` | `service set remote true` → `service.json` → `remote.route` com 8 caracteres hexadecimais |
| `hostname` | endereço de escuta — default `127.0.0.1` | `service get` → `hostname` = `127.0.0.1` por default |
| `port` | porta de escuta — default `49374` | `service get` → `port` = `49374` por default |
| `password` | senha de acesso do serviço | `service set password <senha>` → `service.json` → `password` |
| `cors` | origens permitidas, lista separada por vírgula | `service set cors 'https://a.example,https://b.example'` → `service.json` → `cors` com as duas origens, sem path e sem slash final; `service set cors '*'` → **rejeitado** |
| `env` | injeta variáveis no env do daemon | `service set env RENDER_API_KEY <valor>` → `/proc/<pid>/environ` do daemon → variável presente |

| Fato | Verificação |
| --- | --- |
| A allowlist tem **exatamente** 7 chaves; qualquer outra é **rejeitada** | `service set <chave-desconhecida>` → `Unknown service config key: <chave>`; allowlist no binário |
| `remote true` **não** abre o túnel sozinho | `service start` com `remote:true` → nenhuma URL pública; `pair --remote --yes` → URL pública |
| `env` é **necessário** para o MCP `render` | sem `RENDER_API_KEY` no env do daemon → MCP `render` → `RENDER_API_KEY environment variable is not set`; com `service set env RENDER_API_KEY <valor>` → OK |
| `disabled` deve permanecer `false` | `service unset disabled` → `pair` volta a funcionar |
| `service set env` **persiste** entre `service restart` | PoC: `service set env <NOME> <valor>` → `service restart` → `/proc/<pid>/environ` → variável presente |

### 4.6 `OPENCODE_CONFIG_DIR` e o `service.json`

| Fato | Verificação |
| --- | --- |
| `OPENCODE_CONFIG_DIR` **não** deve ser usado: move o dir global de config **e** o `service.json` | PoC: daemon com `OPENCODE_CONFIG_DIR=<dir>` → `service.json` criado no novo dir e a config global do repo não carregada |
| O `service.json` fica em `~/.config/opencode/service.json` → **dentro do repo** (symlink) | `readlink -f ~/.config/opencode` → repo; `ls -la ~/.config/opencode/service.json` |
| A senha fica em **texto claro** nesse arquivo | leitura do `service.json` → campo `password` em texto claro |
| O arquivo já é **ignorado** pelo git | `.gitignore` da raiz → `.config/opencode/service.json`; `git check-ignore -v .config/opencode/service.json` |
| `service stop` **não** remove o `service.json` | `service stop` → o arquivo permanece em disco |

### 4.7 `pair` local e `debug config` como proxy

| Fato | Verificação |
| --- | --- |
| `pair` (sem `--remote`) aponta para a porta **local** do serviço background (49374) | saída de `opencode2-latest pair` → URL `http://127.0.0.1:49374/...` |
| `pair` imprime um link **one-time** que expira em **5 min** | saída do comando → texto de expiração; o token é de uso único |
| `pair` imprime a dica `opencode service set hostname 0.0.0.0` para acesso por outros dispositivos | saída do comando |
| `pair` **autostarta** o serviço background se não estiver rodando | `service stop` → `pair` → daemon sobe (PID novo) e o link é emitido |
| `debug config` é um **proxy HTTP ao servidor** quando há serviço rodando | `debug config` com daemon ativo → saída equivalente ao `GET /api/config` do daemon (reflete o env do servidor, não o do CLI); sem daemon → config local do CLI |

### 4.8 Resumo operacional da seção 4

| Item | Situação |
| --- | --- |
| Porta do service mode | **confirmada** — 49374 no canal `latest`; `OPENCODE_PORT` ignorado |
| Descoberta do `opencode.json` do projeto | **não ocorre** — cwd do daemon = `/root`; `OPENCODE_CONFIG` absoluto é obrigatório |
| Merge de configs | **confirmado** — `OPENCODE_CONFIG` complementa a global; ordem extraída do binário |
| Senha | **só** `service.json.password`; `OPENCODE_PASSWORD` e `OPENCODE_SERVER_PASSWORD` ignorados (401) |
| `service set` | allowlist de 7 chaves; qualquer outra → `Unknown service config key: <chave>` |
| `service.json` | dentro do repo (symlink), senha em texto claro, já ignorado pelo `.gitignore` da raiz; `service stop` não remove |
| `OPENCODE_CONFIG_DIR` | **não usar** — move o dir global de config e o `service.json` |

---

## 5. OpenTunnel (canal remoto nativo)

**Proveniência:** PoC executado no device na janela de levantamento deste documento; a coluna **Verificação** traz o método de reprodução de cada item.

### 5.1 `pair --remote --yes` — URL pública e pairing

| Fato | Verificação |
| --- | --- |
| `opencode pair --remote --yes` expõe o serviço numa URL pública `https://<route-hex>.<hostname>` | saída do comando → URL pública com o route hex e o hostname configurado |
| O mesmo comando imprime o **pairing link** `.../auth/connect/<token>` | saída do comando → link de pairing one-time |

### 5.2 SDK embutido e criptografia

| Item | Fato | Verificação |
| --- | --- | --- |
| SDK embutido | `@opentunnel/client` **v0.6.1** — *"OpenCode SDK for Bun: expose local services through a blind TLS tunnel"* | extração do SDK embutido do binário 2.2.6 (`strings` / bundle JS embutido) |
| API do relay | `https://opentunnel.xyz` | idem |
| Repositório | `github.com/anomalyco/opentunnel.git` | idem |
| Geração de chave | **ECDSA P-256** via `crypto.subtle.generateKey` | idem |
| Emissão de certificado | CSR → certificado emitido pelo relay (`tunnel.bindCertificate` → `tunnel.getCertificate`, polling de **2 s**) | idem |
| Transporte | **"blind TLS tunnel"** — o relay não vê o payload TLS, apenas metadata | idem (descrição do SDK) |

### 5.3 Protocolo do relay

| Item | Fato | Verificação |
| --- | --- | --- |
| Transporte | WebSocket | extração do SDK embutido do binário 2.2.6 |
| Protocolo | `BridgeProtocol` — mensagens `attach`, `attached`, `attach_error`, `open`, `end`, `reset`, `ping`, `pong`, `drain` | idem |
| Autenticação | `TunnelToken` (Bearer) + `AttachMessage.token` | idem |
| Rotas | `GET/POST /api/tunnel/:id` e `/api/tunnel/:id/connect` (WebSocket) | idem |
| Timeouts | heartbeat **15 s**, idle **45 s**, connect **10 s**, backoff **250 ms–30 s** | idem (constantes do SDK embutido) |

### 5.4 Identidade persistida e estabilidade da route

| Fato | Verificação |
| --- | --- |
| A identidade é persistida em `~/.local/share/opentunnel/<profile>/` com `tunnel.json`, `token`, `private-key.pem`, `certificate.pem`, `chain.pem` | `ls -l ~/.local/share/opentunnel/<profile>/` após o primeiro `pair --remote --yes` |
| Os arquivos são gravados em modo **0600** | `ls -l` → `-rw-------` |
| A **route persiste** entre `service stop` e `service start` → URL pública estável | `service stop` → `service start` → `pair --remote --yes` → mesma route na URL |

### 5.5 Antecedência (2.0.32) e ausência de Cloudflare

| Fato | Verificação |
| --- | --- |
| OpenTunnel **já existia na 2.0.32** (mesmo SDK e mesmo relay no binário) → **não** é novidade da 2.2.6 | `strings` do binário 2.0.32 → mesmas ocorrências de `@opentunnel/client` e `opentunnel.xyz` |
| O V2 **não embute Cloudflare** | `strings` do binário 2.2.6 → **0** ocorrências de `trycloudflare` e de `cloudflared` |

### 5.6 Aceite, modelo de confiança e camadas `pair` / `--remote`

| Fato | Verificação |
| --- | --- |
| A 1ª exposição exige **aceite explícito** (`--yes` quando não há TTY) | `pair --remote` sem TTY → prompt de aceite; sem `--yes` → aborta antes de abrir o túnel |
| O relay é de **terceiros** e **não** é auto-hospedado: o device é o client que mantém o WebSocket aberto | `pair --remote --yes` → conexão WS do device para `opentunnel.xyz`; o socket permanece aberto no device |
| `pair` = **autorização** (link one-time, expira em 5 min); `--remote` = **transporte** → camadas complementares | `pair --help` → `--remote` e `--yes` são flags de transporte; o link de pairing é emitido em ambos os modos |
| `pair --url` injeta uma URL HTTP(S) externa própria (uso complementar) | `pair --url https://exemplo.example` → o CLI usa a URL fornecida em vez do relay |

### 5.7 Latência medida

| Cenário | Tempo | Verificação |
| --- | --- | --- |
| Local — serviço background em `127.0.0.1:49374` | **0,027 s** | medição do tempo de resposta ao mesmo endpoint, em loopback |
| Via relay público — OpenTunnel | **1,329 s** | idem, medido pela URL pública |
| Razão | **~49×** | 1,329 / 0,027 |

### 5.8 Schema do `service.json` e erro embutido

| Fato | Verificação |
| --- | --- |
| Schema do `service.json` extraído do binário: `{ disabled, remote: {route}, remoteAccepted, hostname, port, password, cors, env }` | extração do schema do binário 2.2.6 (`strings`) |
| Erro embutido: ``"remote access tunnel stopped; run `opencode service set remote true` to retry"`` | `strings` do binário 2.2.6 → mensagem exata |

### 5.9 Resumo operacional da seção 5

| Item | Situação |
| --- | --- |
| Canal remoto nativo | **OpenTunnel** (`@opentunnel/client` v0.6.1), relay `opentunnel.xyz` |
| Criptografia | **ECDSA P-256** + certificado emitido pelo relay; transporte "blind TLS tunnel" |
| Identidade | persistida em `~/.local/share/opentunnel/<profile>/` (modo 0600); route estável entre `service stop`/`start` |
| Novidade da 2.2.6 | **não** — já presente na 2.0.32 |
| Cloudflare no V2 | **ausente** — 0 ocorrências de `trycloudflare`/`cloudflared` no binário |
| Latência | 1,329 s via relay vs 0,027 s local (~49×) |

---

## 6. API e autenticação (V2)

**Proveniência:** matriz de status / `content-type` / corpo medida no device contra os servidores de teste das duas versões — 2.0.32 em `127.0.0.1:4097` e 2.2.6 em `127.0.0.1:4099`, ambos com `OPENCODE_DB` isolado. O comportamento é **idêntico** nas duas versões. Revalidação em 10/11/2026 executada contra o servidor 2.0.32 (PID 32057, porta 4097).

### 6.1 Roteamento e fallback SPA

| Rota | Credencial | HTTP | `content-type` | Corpo | Verificação |
| --- | --- | --- | --- | --- | --- |
| `/api/agent` | sim (Basic) | `200` | `application/json` | `{"location":…,"data":[…]}` | `curl -s -o /dev/null -w '%{http_code} %{content_type}\n' -u 'opencode:<senha>' http://127.0.0.1:4097/api/agent` |
| `/api/agent` | não | `401` | `application/json` | `{"_tag":"UnauthorizedError","message":"Authentication required"}` | `curl -s -w '%{http_code} %{content_type}\n' http://127.0.0.1:4097/api/agent` |
| `/api/rota-que-nao-existe` | sim (Basic) | `404` | *(vazio)* | 0 bytes | `curl -s -o /dev/null -w '%{http_code} %{content_type}\n' -u 'opencode:<senha>' http://127.0.0.1:4097/api/rota-que-nao-existe` |
| `/api/rota-que-nao-existe` | não | `401` | `application/json` | `UnauthorizedError` | `curl -s -w '%{http_code} %{content_type}\n' http://127.0.0.1:4097/api/rota-que-nao-existe` |
| `/rota-que-nao-existe` (fora de `/api/*`) | não | `200` | `text/html` | `index.html` do SPA | `curl -s -o /dev/null -w '%{http_code} %{content_type}\n' http://127.0.0.1:4097/rota-que-nao-existe` |

| Fato | Verificação |
| --- | --- |
| A API JSON vive sob o **base path `/api/*`** | tabela acima — todas as rotas sob `/api/*` respondem JSON ou 404; nenhuma devolve HTML |
| Fora de `/api/*` → **200 `text/html`** (fallback do SPA) | rota inexistente fora de `/api/*` → `200 text/html` (SPA), com ou sem credencial |
| **A autenticação é avaliada ANTES do roteamento** | rota inexistente **sem** credencial → `401`; **com** credencial → `404` — o `404` só é alcançado depois da autenticação |

### 6.2 Autenticação

| Fato | Verificação |
| --- | --- |
| Auth = **HTTP Basic**, usuário **fixo `opencode`** + senha do servidor | `curl -u 'opencode:<senha>'` → `200`; `strings` do binário 2.2.6 → `type:"basic",username:"opencode",password:e.password}` (idêntico no binário 2.0.32) |
| Sem credencial → **401** com corpo `{"_tag":"UnauthorizedError","message":"Authentication required"}` | `curl -s http://127.0.0.1:4097/api/agent` → `401 application/json` + corpo exato |
| `Authorization: Bearer <senha>` → **401** (Bearer **não** é suportado) | `curl -s -o /dev/null -w '%{http_code}\n' -H 'Authorization: Bearer <senha>' http://127.0.0.1:4097/api/agent` → `401` |
| **Health-check confiável** = rota **conhecida** (`/api/agent`) **+** `content-type: application/json` | status HTTP sozinho **não** basta: fora de `/api/*` qualquer path devolve `200` do SPA (6.1) |
| A senha do servidor no modo `serve` vem de `OPENCODE_PASSWORD` | `OPENCODE_PASSWORD` presente no env do processo (7.1); `strings` do binário → `server password ${w}` impresso quando a variável falta |

### 6.3 Cliente oficial — `opencode2 api`

| Fato | Verificação |
| --- | --- |
| `opencode2 api --server <url> GET /api/agent` **funciona** (cliente oficial) | `OPENCODE_PASSWORD=<senha> opencode2 api --server http://127.0.0.1:4097 GET /api/agent` → exit `0`, JSON do endpoint no stdout, stderr vazio |
| Sem `OPENCODE_PASSWORD` no env do **CLI**, o comando falha | `opencode2 api --server http://127.0.0.1:4097 GET /api/agent` → `Error: Server at http://127.0.0.1:4097 requires a password; set OPENCODE_PASSWORD` (causa: `UnauthorizedError: Authentication required`) |
| O cliente usa a mesma autenticação Basic do servidor | `opencode2 api --help` → flag `--server string`; o erro acima mostra que a credencial é enviada pelo próprio CLI |

### 6.4 `OPENCODE_DB` — precedência, colisão com o V1 e isolamento

| Fato | Verificação |
| --- | --- |
| `OPENCODE_DB` tem **precedência máxima** sobre o caminho derivado do canal | `strings` do binário V1 → `OPENCODE_DB){if(…OPENCODE_DB===":memory:"\|\|WG(…))return …OPENCODE_DB`; V2 2.0.32 e 2.2.6 → `OPENCODE_DB??(["latest","dev","beta","next","prod"].includes(…)?…)` |
| Sem `OPENCODE_DB`, o caminho default é `~/.local/share/opencode/opencode.db` — **o mesmo do V1** (colisão) | `opencode2 debug paths` → `db /root/.local/share/opencode/opencode.db`; o V1 resolve o mesmo caminho |
| O **V1 também** honra `OPENCODE_DB` | `strings` do binário V1 → **2** ocorrências de `OPENCODE_DB` |
| V1 aberto sobre um DB do V2 → falha com `Database is not empty and has no session table` | `strings` do binário V1 → mensagem exata `Database is not empty and has no session table`; reprodução: `OPENCODE_DB=<db do V2> opencode debug skill` |
| **Consequência de operação:** `OPENCODE_DB` deve ser **sempre prefixado por invocação**, nunca exportado | mesma regra já aplicada a `NODE_OPTIONS` (1.3) — variável exportada vira estado global do shell e atinge processos não relacionados |
| `OPENCODE_DB` isola o **DB**, **não** o **log** | `stat -c '%i' ~/.local/share/opencode/log/opencode.log` → inode `1176222`; fd `8` do processo V2 → `/root/.local/share/opencode/log/opencode.log` (mesmo inode do V1) |
| **Cold start:** a 1ª requisição pode vir vazia → **retry** | 1ª `GET /api/agent` → `data: []`; requisições seguintes → `data` com 12 agentes (mesmo comportamento já registrado em 3.1 para `/api/skill`) |

### 6.5 Inventário de agentes e skills no V2

| Item | Valor | Verificação |
| --- | --- | --- |
| Agentes no V2 | **12** | `GET /api/agent` → `len(data) == 12` |
| Agentes built-in | `Build`, `Compaction`, `Explore`, `General`, `Plan`, `Summary`, `Title` | campo `name` de cada item de `data` |
| Agentes do repo | `code-review`, `dev`, `git-commit`, `task-build`, `task-planner` | idem — os 5 agentes de `.config/opencode/agents/` |
| Skills | **91** (2.0.32) / **83** (2.2.6) / **90** (V1) | ver 3.1 — contagem por `GET /api/skill` (V2) e `opencode debug skill` (V1) |

### 6.6 `pair` local — saída do comando

| Fato | Verificação |
| --- | --- |
| `opencode2 pair` (local) imprime um **link one-time** | saída do comando (ver 4.7 — expira em 5 min) |
| Dica de SSH: `Over SSH? Forward the port, then open the link on your machine:` + `ssh -L 49374:127.0.0.1:49374 <host>` | `strings` do binário 2.2.6 → `Over SSH? Forward the port, then open the link on your machine:` e o template `ssh -L ${c.port}:${c.hostname}:${c.port} <host>` (porta 49374 = porta do service mode, ver 4.1) |
| Dica de acesso por outros dispositivos: `To connect from other devices, run \`opencode service set hostname 0.0.0.0\`.` | `strings` do binário 2.2.6 → texto exato |

### 6.7 Resumo operacional da seção 6

| Item | Situação |
| --- | --- |
| Base path | `/api/*` (JSON); fora de `/api/*` → `200 text/html` (fallback SPA) |
| Autenticação | HTTP Basic, usuário fixo `opencode`; `Bearer` → `401` |
| Ordem de avaliação | **auth antes do roteamento** — rota inexistente sem credencial → `401`, com credencial → `404` |
| Health-check | rota conhecida `/api/agent` **+** `content-type: application/json`; status HTTP sozinho não basta |
| Cliente oficial | `opencode2 api --server <url> GET /api/agent` funciona com `OPENCODE_PASSWORD` no env do CLI |
| `OPENCODE_DB` | precedência máxima; default colide com o DB do V1; isola o **DB**, não o **log** |
| V1 sobre DB do V2 | falha — `Database is not empty and has no session table` |
| Agentes / skills | 12 agentes; 91 / 83 / 90 skills (2.0.32 / 2.2.6 / V1) |

---

## 7. Estado do device e artefatos

**Proveniência:** estado do device Termux arm64 + proot Ubuntu na janela de levantamento (09/11/2026) e revalidado em 10/11/2026 por inspeção direta de processos, `/proc/<pid>/environ`, sistema de arquivos e Git.

### 7.1 Processos em execução

| Processo | PID | Comando | Verificação |
| --- | --- | --- | --- |
| V1 `1.19.3` — **em produção** | `25801` | `opencode web --hostname 127.0.0.1 --port 4096` | `ps -eo pid,args` |
| V2 `2.0.32` — servidor de **teste** do usuário | `32057` | `opencode2 serve --hostname 127.0.0.1 --port 4097` | idem |

| Item | Valor | Verificação |
| --- | --- | --- |
| Env do servidor V2 de teste | `OPENCODE_DB=/data/data/com.termux/files/usr/tmp/v2poc/test.db` e `OPENCODE_PASSWORD=senha-de-teste-123` | `tr '\0' '\n' < /proc/32057/environ` |
| Env do processo V1 | `OPENCODE_PORT=4096`, `OPENCODE_HOSTNAME=127.0.0.1` | `tr '\0' '\n' < /proc/25801/environ` |
| O V2 de teste **não** toca o DB do V1 | nenhum fd do processo 32057 para `~/.local/share/opencode/opencode.db` | `ls -l /proc/32057/fd` |

### 7.2 Tamanho dos dados locais

| Item | Valor | Verificação |
| --- | --- | --- |
| DB real do V1 | `~/.local/share/opencode/opencode.db` = **3.293.020.160 B** (3,1 GB) | `stat -c '%s' ~/.local/share/opencode/opencode.db` |
| WAL do V1 | `opencode.db-wal` = **240.467.952 B** (~230 MB) na janela do PoC; **257.957.352 B** em 10/11/2026 | `stat -c '%s' ~/.local/share/opencode/opencode.db-wal` |
| Diretório de dados (total) | **~3,4 GB** na janela do PoC; **3,8 GB** em 10/11/2026 | `du -sh ~/.local/share/opencode` |
| Maiores consumidores em 10/11/2026 | `opencode.db` 3,1 G · `tool-output/` 394 M · `opencode.db-wal` 247 M · `log/` 30 M · `snapshot/` 6,7 M | `du -sh ~/.local/share/opencode/*` |

> **Divergência registrada em 10/11/2026:** o diretório de dados cresceu de ~3,4 GB para **3,8 GB** desde a janela do PoC — o WAL e `tool-output/` crescem com o uso. O DB do V1 **continua crescendo**; reexecute `stat` antes de dimensionar espaço.

### 7.3 Backup verificado (T1)

| Item | Valor | Verificação |
| --- | --- | --- |
| Cópia **durável** | `/root/backups/opencode-v1-backup-20261108_0017/` — **3,3 GB** | `du -sh /root/backups/opencode-v1-backup-20261108_0017/` |
| Cópia **volátil** | `/data/data/com.termux/files/usr/tmp/opencode-v1-backup-20261108_0017/` — **3,3 GB** | `du -sh` no mesmo caminho |
| Conteúdo do backup | `opencode.db` (3.268.820.992 B), `opencode.db-wal` (240.467.952 B), `opencode.db-shm`, `config.tar.gz`, `account.json`, `auth.json`, `README.txt`, `opencode.db.sha256` | `ls -l` do diretório |
| **SHA-256 do DB** | `a84aeabcf07fe94f604268c75ea58684404222de65e3aa55655dbaf334bfadbd` | `cat …/opencode-v1-backup-20261108_0017/opencode.db.sha256` |
| Snapshot do DB no backup | 3.268.820.992 B (08/11/2026 00:17) — **menor** que o DB ao vivo (3.293.020.160 B) | `stat -c '%s'` do `opencode.db` do backup |

> O backup é um **snapshot de 08/11/2026 00:17**: o DB ao vivo já cresceu desde então. A cópia durável (`/root/backups`) sobrevive à limpeza do `$TMPDIR` do Termux; a cópia volátil, não.

### 7.4 `.env` do repo (untracked)

| Item | Valor | Verificação |
| --- | --- | --- |
| Tamanho e modo | **167 B**, `-rw-------` (**600**) | `ls -l .env` |
| Conteúdo | `OPENCODE_PORT=4096`, `OPENCODE_HOSTNAME=127.0.0.1`, `NTFY_TOPIC=opencode-tunnel`, `PROJECT_DIR=/root/Projetos/parecer_descritivo`, `SSH_PORT=8022` | `cat .env` |
| Estado no Git | **untracked** (ignorado) — não versionado | `.gitignore` da raiz contém `.env`; `git status --porcelain` não lista `.env` |
| Não contém senha de servidor | nenhum `OPENCODE_PASSWORD` / `OPENCODE_SERVER_PASSWORD` no arquivo | `cat .env` (5 variáveis, todas de infraestrutura) |

### 7.5 Segredos — `RENDER_API_KEY`

| Fato | Verificação |
| --- | --- |
| A config global referencia a chave por **variável de ambiente**, sem valor em texto claro | `.config/opencode/opencode.jsonc` → `"RENDER_API_KEY": "{env:RENDER_API_KEY}"` |
| O valor vive **fora do repo**, em `/root/.bashrc` e `/root/.profile` | `grep -c 'RENDER_API_KEY' /root/.bashrc /root/.profile` → **3** ocorrências em cada arquivo |
| Ambos os arquivos de shell têm modo **600** | `ls -l /root/.bashrc /root/.profile` → `-rw-------` |
| **Rotação da chave pelo usuário** | **pendente** — ação do usuário, fora do escopo desta consolidação; o valor atual **não** foi lido nem reproduzido aqui |

### 7.6 Artefatos do PoC — OpenTunnel e `service.json`

| Fato | Verificação |
| --- | --- |
| `~/.local/share/opentunnel/default/` **existe** — identidade do PoC OpenTunnel | `ls -la ~/.local/share/opentunnel/default/` → `tunnel.json`, `token`, `private-key.pem`, `certificate.pem`, `chain.pem` |
| Todos os arquivos da identidade têm modo **0600** | `ls -l` → `-rw-------` (inclusive o diretório `default/`) |
| **Decisão pendente:** preservar (route estável, ver 5.4) ou remover | **não verificado** — decisão do usuário |
| `~/.config/opencode/service.json` foi **removido** no cleanup do PoC | `ls -l ~/.config/opencode/service.json` → `No such file or directory` |
| O `.gitignore` da raiz já protege `service.json` (**garantia repo-wide**) e `.env` | `cat .gitignore` → `node_modules`, `.env`, `.config/opencode/service.json` |

### 7.7 Resumo operacional da seção 7

| Item | Situação |
| --- | --- |
| V1 em produção | PID `25801`, `opencode web --hostname 127.0.0.1 --port 4096` |
| V2 de teste | PID `32057`, `opencode2 serve --hostname 127.0.0.1 --port 4097`, DB isolado em `$PREFIX/tmp/v2poc/test.db` |
| DB real do V1 | 3.293.020.160 B + WAL ~230 MB; diretório 3,4 GB (PoC) → 3,8 GB (10/11/2026) |
| Backup T1 | 2 cópias (durável + volátil), 3,3 GB cada, SHA-256 conferido |
| `.env` | untracked, 167 B, modo 600, sem senha de servidor |
| `RENDER_API_KEY` | valor fora do repo (`~/.bashrc`, `~/.profile`, modo 600); **rotação pendente** |
| `~/.local/share/opentunnel/default/` | existe (0600); **decisão pendente** — preservar ou remover |
| `service.json` | removido no cleanup; `.gitignore` da raiz já protege o caminho |

---

## 8. Itens pendentes de verificação

**Proveniência:** itens levantados na janela do PoC que **não** foram reproduzidos até o fechamento deste documento. Todos estão marcados **não verificado** — não usar como base de decisão sem reexecutar o método indicado.

| # | Item pendente | Por que importa | Como verificar | Estado |
| --- | --- | --- | --- | --- |
| 1 | Se o `pair --remote` **reutiliza** a route do PoC (`~/.local/share/opentunnel/default/`) ou **gera nova** | route estável = URL pública persistente entre exposures; route nova = URL muda a cada exposição | `pair --remote --yes` → comparar a route impressa com `remote.route` do `service.json` e com o `tunnel.json` da identidade | **não verificado** |
| 2 | Comportamento do `pair --remote` quando o serviço **já está exposto** (`remoteAccepted`) | define se há re-prompt, reuso silencioso ou erro | `service set remote true` → `pair --remote --yes` duas vezes → observar o campo `remoteAccepted` do `service.json` (schema em 5.8) | **não verificado** |
| 3 | **Latência real da UI** (SPA com polling) pelo relay — não só de uma requisição de API | os 1,329 s de 5.7 são de uma requisição isolada; a UI faz polling e carrega assets | abrir a UI pela URL pública do relay e medir o tempo de carga inicial e o intervalo de polling | **não verificado** |
| 4 | Se o `service.json` pode ser **configurado fora do repo** | a senha em texto claro dentro do repo é o risco de 4.6 | testar `OPENCODE_CONFIG_DIR` (desaconselhado em 4.6 — move config e `service.json`) ou apontar `~/.config/opencode` para fora do repo | **não verificado** |
| 5 | Se a **2.2.7** (publicada em 10/11/2026 10:33Z) mantém a regressão de skills e se a mitigação via `skills` array continua válida | a versão-alvo pode derivar; a regressão da 2.2.6 pode ter sido corrigida, ampliada ou mantida | instalar **side-by-side** em prefixo novo (como a 2.2.6 em 1.3), `serve` com `OPENCODE_DB` isolado, `GET /api/skill` → contar; repetir com o config de mitigação de 3.5 | **não verificado** |

| Fato | Verificação |
| --- | --- |
| A 2.2.7 foi publicada em **10/11/2026 10:33Z** | `npm view @opencode/cli time --json` → `2.2.7` = `2026-11-10T10:33:01.652Z` (ver 1.1) |
| A 2.2.7 **não** foi instalada nem medida até o fechamento deste documento | nenhum prefixo novo criado; as contagens de skills de 3.1 continuam sendo 91 (2.0.32) e 83 (2.2.6) |

### 8.1 — Fatos verificados após a revisão do plano (11/11/2026)

**Proveniência:** medidos no device em **11/11/2026** contra o binário **V1 1.19.3** (`/usr/bin/opencode`) e o servidor do V1 na porta 4096. **Não** são pendências: são fatos **verificados**, com o comando que os comprova. Complementam a §8 (pendências) e a §6.1 (que mediu **só** as versões V2).

| # | Fato verificado | Comando que comprova | Resultado medido |
| --- | --- | --- | --- |
| 1 | O **V1 1.19.3** usa `OPENCODE_SERVER_PASSWORD` e **ignora** `OPENCODE_PASSWORD` | `strings /usr/bin/opencode \| grep -c OPENCODE_SERVER_PASSWORD` e `strings /usr/bin/opencode \| grep -c OPENCODE_PASSWORD` | `7` e `0` — a variável do V1 é `OPENCODE_SERVER_PASSWORD`; `OPENCODE_PASSWORD` não aparece no binário do V1 |
| 2 | O V1 1.19.3 **também** tem o subcomando `serve` | `opencode --help` | "starts a headless opencode server" — por isso o gate da T24 exige a **versão promovida** antes do passo in-place (o V1 também tem `opencode serve`) |
| 3 | O V1 1.19.3, **sem senha configurada**, responde `200 application/json` em `/api/agent` | `curl -s -o /dev/null -w '%{http_code} %{content_type}\n' http://127.0.0.1:4096/api/agent` (verificado em 11/11/2026 na porta 4096) | `200 application/json` — a rota `/api/agent` do V1 **não** está coberta pela §6.1 (que mediu só as versões V2) |

### 8.2 — Fatos verificados na correção da T14 (13/11/2026)

**Proveniência:** medidos no device em **13/11/2026** contra o binário **V2** (`/usr/local/bin/opencode2-latest`) em **service mode**, dentro do proot. Todos reproduzíveis com o comando indicado. Complementam a §8 (pendências) e a §8.1.

| # | Fato verificado | Comando que comprova | Resultado medido |
| --- | --- | --- | --- |
| 1 | O topic do **ntfy.sh é público**: qualquer pessoa que conheça o nome lê as mensagens | `curl -s "https://ntfy.sh/<topic>/json?poll=1"` | **18** mensagens no topic `opencode-tunnel` contendo a senha do servidor (43 chars) e o pairing link, em **15** prefixes de route distintos. **Medido em 13/11/2026** — as mensagens **expiraram** (o ntfy.sh expira em ~12 h; medido no payload: `expires - time = 43200 s`): o poll hoje devolve **0 bytes**. O fato é **histórico**, não reproduzível; a exposição foi real e a mitigação (topic aleatório por device, persistido fora do repo) está aplicada e verificada. |
| 2 | O CLI do V2 **loga o próprio argv** — `service set <chave> <valor>` vaza o **valor** no log | `grep -c 'args="\[[^]]*\\"service\\",\\"set\\",\\"password\\"' /root/backups/opencode-v2-log-20261112_223851.log` | **41** linhas com `service set password` e **39** com `service set env` — medido no **snapshot** `/root/backups/opencode-v2-log-20261112_223851.log` (o log vivo já teve **80** dessas linhas removidas por uma purga manual entre 12/11 22:35 e 22:56; o código atual **não** reproduz a remoção — verificado em 3 execuções: 192302 → 192308 linhas). O log nasce em modo **644** (CWE-214 — *Process argv disclosure*). Mitigação verificada: `chmod 600` + **redação in-place** (o valor é trocado por `X` do **mesmo tamanho** — inode, tamanho e offset preservados, o daemon continua escrevendo no mesmo fd) → **0** linhas com o valor real após a execução |
| 3 | `service start` com o serviço **já ativo** é **idempotente**: exit 0, imprime a URL e **não** reinicia o daemon | `opencode2-latest service start` com o daemon no ar | exit `0`, imprime `http://127.0.0.1:49374`, **PID do daemon inalterado** |
| 4 | `service set <chave> <valor>` **derruba o daemon** em execução (SIGTERM) e o `service start` seguinte sobe um **PID novo** | `opencode2-latest service set password <v>` → `ps -eo pid,args \| grep '[s]erve --service'` | PID **muda** a cada `service set` + `service start` — a posse do daemon tem de ser decidida por **PID**, não por snapshot |
| 5 | O schema **estrito** do `service.json` é `disabled\|remote{route}\|remoteAccepted\|hostname\|port\|password\|cors\|env` | `strings /usr/local/bin/opencode2-latest \| grep -E 'remoteAccepted\|cli.service-config'` | `remote` é **objeto** `{route: string}`; `port` é **número**; `disabled` e `remoteAccepted` são **booleanos** |
| 6 | Com o `service.json` **válido**, `service set remote true` **preserva** a route; com o arquivo **violando** o schema, o V2 **regenera** a route (a URL pública muda) | `opencode2-latest service set remote true` → ler `remote.route` antes e depois | válido: `1d5533a32bf15ac6` → `1d5533a32bf15ac6` (preservada); inválido (`remote: true` legado): route nova |
| 7 | O `service.json` do V2 fica em `~/.config/opencode/service.json` — **dentro do repo** (symlink), com a senha em **texto claro** | `ls -l ~/.config/opencode/service.json` | modo `600`, mas o path resolve para `/root/Projetos/opencode_termux/.config/opencode/service.json` |
| 8 | O cmdline canônico do daemon do service mode é `/.l2s/.l2s.opencode0002.0002 serve --service` | `ps -eo pid,args \| grep '[s]erve --service'` | o padrão `[o]pencode2 serve` casaria também com um servidor **standalone** (`opencode2 serve --port 4097`) |
| 9 | A saída do `pair --remote --yes` contém o **pairing link** (`https://<route>.<host>/auth/connect/<token>`) | `opencode2-latest pair --remote --yes` | o link é de uso único e expira em 5 min — não pode ir para o stdout nem para o log do launcher |
| 10 | `service get password` devolve a senha **do serviço** (a do `service set password`) | `opencode2-latest service get password` | 43 chars, idêntica ao handoff `/tmp/opencode_tunnel_password.txt` |
| 11 | A route **sobrevive** a execuções sucessivas se for persistida fora do repo e o `service.json` for reescrito no schema válido | 2 execuções do launcher → comparar as URLs | URL **idêntica** (`https://ab33c211f1d545ae.kifzxk23xudk.opentunnel.xyz`) — route `ab33c211f1d545ae` restaurada do arquivo de 600 |
| 12 | Um filho em background (`sleep`) **herda** o fd do `flock` e retém o **lock para sempre** se o launcher morrer com SIGKILL | `ls -l /proc/<pid>/fd \| grep launcher.lock` | `sleep 3600` órfão (PPID 1) mantinha o lock → nenhum launcher voltava a rodar; corrigido fechando o fd 9 nos filhos |
| 13 | `setsid --wait` existe no proot | `setsid --wait true` | exit `0` (util-linux 2.41.3-3ubuntu2) — sem `--wait`, o `setsid` pode forkar e devolver antes do `service start`/`pair` |
| 14 | O parser anterior por `sed` casava `remote.route` com `route` e quebrava em valores com aspas — o `python3` + `json.load` lê o campo aninhado corretamente | `python3 -c "import json; d=json.load(open('/root/.config/opencode/service.json')); print(d['remote']['route'])"` | o campo aninhado `remote.route` é lido **exatamente** (16 hex, igual à route persistida em `$SECRET_DIR/route`); o `sed` anterior casaria `route` solto e falharia com aspas no valor |
| 15 | O parser de flags do CLI do V2 consome o **valor posicional** quando ele começa com `-` — `service set password "-x"` falha (exit 1, `Unrecognized flag`) e `service set env K "-x"` sai 0 **sem gravar nada** (no-op silencioso) | `opencode2-latest service set password -- "-teste-abc123"; opencode2-latest service get password` | o separador `--` resolve: exit 0 e o valor é gravado **exatamente** (funciona também no 2.0.32 GA). Sem `--`, a senha gerada pelo launcher (base64 com `-` no alfabeto) tem **1/64 ≈ 1,56%** de chance de começar com `-` → o device fica travado, porque a senha é persistida e reutilizada |

### 8.3 — Fatos verificados nas 7ª e 8ª revisões da T14 (14/11/2026)

**Proveniência:** medidos no device em **14/11/2026**, depois da correção do parser de argv e antes/depois do `Run` completo da T14. As linhas 1–5 documentam a 7ª revisão; as linhas 6–10 documentam a 8ª revisão (FIND-001 e FIND-002). Os testes com CLI usaram `HOME` e `OPENCODE_DB` temporários; o V1 em produção na porta 4096 e o DB real não foram tocados.

| # | Fato verificado | Comando que comprova | Resultado medido |
| --- | --- | --- | --- |
| 1 | O argv do V2 usa aspas JSON escapadas e o **valor é o último token** do payload `args=`; `password` pode ter `--` antes do valor e `env` tem nome + `--` + valor | `HOME=$(mktemp -d) OPENCODE_DB=$(mktemp) opencode2 service set password -- "GA-password-value"`; o mesmo com `service set env RENDER_API_KEY -- "GA-env-value"`; repetir com `opencode2-latest` | **2.0.32 GA** (`opencode2`) e **2.2.6** (`opencode2-latest`) registram o mesmo formato; o nome `RENDER_API_KEY` e `--` são tokens estruturais, não o valor |
| 2 | A redação genérica agora redige o **último token** de `service set password`/`env`, preservando o nome da env e o separador | Teste sintético com as duas formas + cópia do log vivo; a função foi executada sobre a cópia | Antes: **13** payloads de valor em claro; depois: **0**; tamanho e inode da cópia permaneceram iguais; o teste RED contra o parser anterior falhou porque o valor permaneceu claro |
| 3 | As **13 linhas históricas** remanescentes foram purgadas do log vivo, com backup durável antes da purga | `stat`/`python3` sobre `/root/.local/share/opencode/log/opencode.log` e `/root/backups/opencode-v2-log-20261114_210749-pre-purge.log` | Backup criado com modo **600**; **13** linhas removidas; log vivo com modo **600**, inode preservado e **0** payloads de valor em claro |
| 4 | O contador do launcher conta substituições de **valor**, não matches do regex | `redact_v2_log_secrets` + mensagem `linhas de argv saneadas` no `launcher.log` | Após a purga, o contador reportou **0**; após a seção crítica, reportou **0**; não contou o nome da env nem `--` |
| 5 | O bloco `Run` completo da T14 passou com os gates de segurança e de regressão | Bloco bash extraído da seção **Verification** da T14, executado no proot | **16 labels distintos (18 statements `OK`; o gate [4] tem 3 variantes)**, `T14: TODOS OS GATES PASSARAM`, exit **0**; DB real com **0 fds**, DB isolado com **3 fds**, V1 na 4096 respondeu **200**, `service.json` removido no cleanup |
| 6 | O merge do launcher normaliza o `service.json` para o schema estrito do V2 e persiste a configuração normalizada fora do repo | Semear `service.json` inválido (`port` string, `disabled` string e chave desconhecida), executar `setsid bash run-opentunnel.sh` e inspecionar os JSONs | Controle **pré-correção** (mesmo arquivo inválido entregue ao CLI real): `port_type=NoneType` e `remote=None` — o V2 descartou a route. **Pós-correção**: `service_port_type=int`; `service_disabled_type=bool`; `service_unknown_key_present=False`; `service_route_matches_persisted=True`; `config_port_type=int`; `config_disabled_type=bool`; `config_unknown_key_present=False`; route persistida inalterada |
| 7 | O guard de route aborta quando um `service set` descarta ou regenera `remote.route` | Probe com `OPENCODE_BIN` fake que reescreve o `service.json` sem `remote.route` após `service set password` | `GUARD_EXIT=1`; mensagem `Route descartada/regenerada pelo V2` presente; cleanup removeu o `service.json`; o launcher não seguiu reportando route preservada |
| 8 | A redação por valor passa os segredos por stdin/arquivo temporário 600, nunca pelo argv do Python | Probe com wrapper Python que captura o argv e delega ao interpretador real | Variante adotada: **arquivo temporário 600** em `$SECRET_DIR` (o pipe + heredoc é inviável — o heredoc ocupa o stdin do interpretador); o Python lê e apaga o arquivo. `REDACTION_ARGV_LINES=3`; `REDACTION_ARGV_HAS_SECRET=False`; `REDACTION_COUNT=1`; segredo ausente do log; `REDACTION_TEMP_FILES_LEFT=[]` |
| 9 | O backup pré-purga continua disponível e o log vivo não contém os valores em claro | `stat` do backup pré-purga e contagem por Python da senha/RENDER_API_KEY no log vivo | Backup presente, modo **600**, **44.174.341 B**; `password_clear_occurrences=0`; `render_key_clear_occurrences=0` |
| 10 | A 8ª revisão preserva a route e a URL em duas execuções, sem tocar o V1 nem o DB real | Bloco `Run` completo da T14 extraído do plano, executado novamente após a correção | **16 labels distintos (18 statements `OK`; o gate [4] tem 3 variantes)**, `T14: TODOS OS GATES PASSARAM`, exit **0**; URL idêntica (`https://ab33c211f1d545ae.kifzxk23xudk.opentunnel.xyz`); DB real com **0 fds**, DB isolado com **3 fds**, V1 na 4096 respondeu **200**, `service.json` removido no cleanup |

### 8.4 — Fatos verificados na 10ª revisão da T14 (15/11/2026)

**Proveniência:** medidos no device em **15/11/2026**, dentro do proot, depois da correção dos 4 achados da 10ª revisão (FIND-004, FIND-005, FIND-006 e FIND-007). O V1 em produção na porta 4096 e o DB real do V1 **não** foram tocados; o DB do service mode foi o isolado (`$SECRET_DIR/opencode.db`).

| # | Fato verificado | Comando que comprova | Resultado medido |
| --- | --- | --- | --- |
| 1 | A escrita dos **3 handoffs é atômica** e o modo **600** é garantido no arquivo final — o redirect `>` puro preservaria o modo do arquivo pré-existente (o `umask 077` só vale para arquivos novos) | `stat -c %a /tmp/opencode_tunnel_url.txt /tmp/opencode_tunnel_pair.txt /tmp/opencode_tunnel_password.txt` | `600`, `600`, `600` — o padrão `escrever .tmp → chmod 600 → mv` substitui o inode e não deixa janela de leitura em 644 |
| 2 | O **fallback de daemon órfão** funciona: a posse do daemon é decidida pelo **PID ATUAL** (o snapshot do estado inicial **não** decide), e o cleanup encerra o daemon e remove o `service.json` | `ps -eo pid,comm,args \| grep -vE '^\s*[0-9]+\s+(bash\|sh\|dash\|zsh\|ksh)\s' \| grep -cE '[s]erve --service'`; `test -f /root/.config/opencode/service.json` | `daemons_serve_service=0` e `service.json` **ausente** — nenhum daemon órfão ficou segurando a porta 49374 depois do encerramento do launcher |
| 3 | O topic do ntfy é gerado com **entropia alta** e **nunca** fica vazio nem com menos de 20 chars (a versão anterior, `head -c 6 \| base64 \| tr -dc 'a-z0-9'`, tinha ~23 bits e ~0,14% de chance de topic vazio) | Extração da função `generate_ntfy_topic` do `run-opentunnel.sh` + 1000 chamadas em loop, contando tamanho e unicidade | `AMOSTRAS=1000`, `VAZIOS=0`, `MENOR_20_CHARS=0`, `MIN_LEN=42`, `MAX_LEN=48`, `DISTINTOS=1000` — 24 bytes → 32 chars base64 filtrados por `[A-Za-z0-9]` (62 de 64), com fallback em hex quando o topic fica com menos de 20 chars |
| 4 | O `status.txt` reporta o **valor EFETIVO** da `RENDER_API_KEY`, não o da fonte: com a chave **ausente** em `/root/.bashrc` e `/root/.profile` mas **presente** no `service-config.json` (reaplicado pelo `restore_route` via `data.setdefault`), o status é `stale` — e **não** `missing` | Probe: esvaziar `/root/.bashrc` e `/root/.profile` (backup + restauração por SHA-256), executar o launcher e ler `grep '^render_api_key=' /root/.local/share/opencode-tunnel/status.txt` | `render_api_key=stale (persistido em /root/.local/share/opencode-tunnel/service-config.json; ausente em /root/.bashrc /root/.profile)` — o `service set env` foi **pulado**, mas o daemon subiu com a chave obsoleta; `bashrc_sha_igual=sim` e `profile_sha_igual=sim` na restauração |

### 8.5 — Fatos verificados na 11ª revisão da T14 (15/11/2026)

**Proveniência:** medidos no device em **15/11/2026**, dentro do proot, depois da correção dos 7 achados da 11ª revisão (FIND-001 a FIND-007). O V1 em produção na porta 4096 e o DB real do V1 **não** foram tocados; o DB do service mode foi o isolado (`$SECRET_DIR/opencode.db`). As medições de config usaram `debug config --standalone` (servidor privado) com `HOME`/`OPENCODE_DB` temporários, para não fazer autostart do serviço em produção nem depender do proxy do daemon.

| # | Fato verificado | Comando que comprova | Resultado medido |
| --- | --- | --- | --- |
| 1 | O cleanup **só remove** o `service.json` que o launcher **escreveu/assumiu** (`SERVICE_JSON_OWNED`); um `service.json` de **outro dono** sobrevive intacto | `HOME=<tmp> OPENCODE_BIN=binario-que-nao-existe bash run-opentunnel.sh` com um `service.json` alheio semeado | `RED_RC=1`; `RED_SERVICE_JSON_SURVIVED=yes`; SHA-256 **inalterado** (`b5cc470f…c2bed` antes e depois) — antes da correção o arquivo era **removido** (`SURVIVED=no`) |
| 2 | O `trap cleanup EXIT` é instalado **depois** das pré-condições: um `exit 1` nas pré-condições (binário ausente, config inválida, `python3` ausente) **não** executa o cleanup | `grep -n 'trap cleanup EXIT'` vs. a linha da pré-condição do `python3` | `trap` na **L861**, pré-condição na **L854** — o `trap request_shutdown INT TERM` permanece antes delas |
| 3 | Com o trap instalado e o launcher **sem** posse do arquivo, o cleanup **preserva** o `service.json` alheio e registra a decisão | Probe com `OPENCODE_BIN` fake que falha em `service set password` e um `service.json` alheio **sem** `remote.route` (o `restore_route` não escreve nesse caso) | `GATE_RC=7`; `GATE_SERVICE_JSON_SURVIVED=yes`; conteúdo **inalterado**; log: `service.json nao e do launcher — preservado (o launcher nao tocou no servico.)` |
| 4 | O `status.txt` é escrito de forma **atômica** (`> .tmp` → `chmod 600` → `mv -f`), como os 3 handoffs — o redirect `>` puro preservaria o modo do arquivo pré-existente | `grep -n 'STATUS_FILE.tmp' run-opentunnel.sh` | `} > "$STATUS_FILE.tmp"` + `chmod 600 "$STATUS_FILE.tmp"` + `mv -f "$STATUS_FILE.tmp" "$STATUS_FILE"` presentes; o redirect direto `> "$STATUS_FILE"` **não** existe mais |
| 5 | Todas as leituras do `service.json` usam **um único path** (`$SERVICE_JSON_FILE`) — `current_service_route` e o `restore_route` não podem divergir | `grep -n 'service.json' run-opentunnel.sh` | `current_service_route()` → `read_service_json_field remote.route "$SERVICE_JSON_FILE"`; o `restore_route` recebe `"$SERVICE_JSON_FILE"`; **nenhuma** ocorrência do literal `$HOME/.config/opencode/service.json` fora da definição da variável |
| 6 | A contagem de permissões de skill do `debug config` é **por slot**: o config do projeto aparece em **2 slots** (`OPENCODE_CONFIG` + `project-direct`) e a contagem **por linha** devolve **100** para as mesmas **50** permissões | `opencode2-latest debug config --standalone` a partir do cwd do repo, com e sem `OPENCODE_CONFIG` | Sem env: **4** slots, **50** linhas, **50** por slot. Com env: **5** slots, **100** linhas, **50** por slot. No service mode (cwd `/root`): sem env **0**, com env **50**. O comando do Checkpoint 3 (max por slot) devolve **50** contra o daemon vivo |
| 7 | `remoteAccepted` faz parte do **schema estrito** do `service.json` (8 chaves), mas **não** da allowlist de 7 chaves do `service set` — o launcher o preserva e o normaliza para **booleano** | `strings` do binário 2.2.6 + leitura do `service.json` pelo launcher | Schema: `disabled\|remote{route}\|remoteAccepted\|hostname\|port\|password\|cors\|env`; allowlist do `service set`: `disabled\|remote\|hostname\|port\|password\|cors\|env` — `remoteAccepted` é escrita pelo launcher, nunca pelo `service set` |
| 8 | O bloco `Run` completo da T14 passou com os gates de segurança e de regressão **após** as correções da 11ª revisão | Bloco bash extraído da seção **Verification** da T14, executado no proot | **16 labels distintos (18 statements `OK`; o gate [4] tem 3 variantes)**, `T14: TODOS OS GATES PASSARAM`, exit **0**; URL idêntica (`https://ab33c211f1d545ae.kifzxk23xudk.opentunnel.xyz`); daemon do service mode com **0** fds para o DB real (os **5** fds restantes são do V1 `opencode web` em produção na 4096) e **3** fds para o DB isolado; V1 na 4096 respondeu **200**; `service.json` removido no cleanup; **0** daemon residual |

### 8.6 — Fatos verificados na 13ª revisão da T14 (16/11/2026)

**Proveniência:** medidos no device em **16/11/2026**, dentro do proot, depois da correção dos achados da 13ª revisão (FIND-010 e FIND-011). O V1 em produção na porta 4096 e o DB real do V1 **não** foram tocados; o DB do service mode foi o isolado (`$SECRET_DIR/opencode.db`).

| # | Fato verificado | Comando que comprova | Resultado medido |
| --- | --- | --- | --- |
| 1 | A ordem no `restore_route` foi invertida: a config normalizada é persistida **antes** do `service.json`, então uma falha na 2ª escrita **não** deixa a senha do servidor em claro dentro do repo | Harness A/B com o launcher real, HOME/SECRET_DIR isolados e CLI stub, forçando `IsADirectoryError` na escrita do `service-config.json` | **BEFORE**: `exit_code=1` → `service.json` **EXISTE** (modo 600) com `"password": "..."` **em claro** → `RESULTADO: FALHA`. **AFTER**: mesmo `IsADirectoryError` → `exit_code=1` → `service.json` **NAO EXISTE** → `RESULTADO: OK — nada de senha em claro no repo apos a falha da 2a escrita` |
| 2 | Todos os arquivos de segredo com redirect direto passaram a usar escrita atômica (`.tmp` → `chmod 600` → `mv -f`) via helper `write_secret()` — são **11** arquivos: **8** em `$SECRET_DIR` (`password`, `route`, `ntfy-topic`, `status.txt`, `service-config.json`, `launcher.log`, `pair-output.txt`, `service-start.txt`) + **3** handoffs em `/tmp` (`opencode_tunnel_url.txt`, `opencode_tunnel_pair.txt`, `opencode_tunnel_password.txt`) | (a) 11 arquivos de segredo pré-existentes em 644, escrevendo por cima; (b) wrapper de `chmod` que dorme 3 s no alvo, para medir a janela de exposição | (a) modo final **600** em 11/11, `arquivos com modo != 600: 0` (re-medido na 14ª revisão: os 2 transitorios `pair-output.txt`/`service-start.txt` são medidos **durante** o run — o cleanup os remove — e os 9 sobreviventes **após** o cleanup). (b) **BEFORE**: `JANELA_DETECTADA: senha do servidor em arquivo de modo 644`; **AFTER**: `NENHUMA_JANELA_COM_SENHA_EM_644` |

### 8.7 — Fatos verificados na 15ª revisão da T14 (16/11/2026) — vazamento de segredo no config global versionado

**Proveniência:** medidos no device em **16/11/2026**, depois da descoberta de um **vazamento de segredo** no config global **versionado** (`.config/opencode/opencode.jsonc`, dentro do repo): a `RENDER_API_KEY` estava em **texto claro** no arquivo. O V1 em produção na porta 4096 e o DB real do V1 **não** foram tocados; todos os probes de CLI rodaram com `HOME` **isolado**, `~/.config/opencode` como **symlink** para uma cópia do config global, `OPENCODE_CONFIG` **absoluto** e `OPENCODE_DB` **isolado**. A chave **nunca** é impressa: os resultados abaixo usam a forma mascarada `rnd_EC…jk59O` e hashes SHA-256.

| # | Fato verificado | Comando que comprova | Resultado medido |
| --- | --- | --- | --- |
| 1 | **Nenhum** dos 4 comandos do CLI do V2 testados reescreve o config global: `debug config`, `service set env RENDER_API_KEY -- <valor>`, `service start` e `pair --remote --yes` | Probe com `HOME` isolado (`/tmp/opencode/cfgprobe/home/.config/opencode/opencode.jsonc` = cópia do config global), `RENDER_API_KEY` exportada e `OPENCODE_DB` isolado; SHA-256 antes/depois de cada comando | **4/4** com `REESCREVEU: NAO` — SHA-256 antes = depois = `813cc14fb55cc7c457c7355f6a982317152d7bee4c2ebb533f71b11f9240347f`; a linha permaneceu `"RENDER_API_KEY": "{env:RENDER_API_KEY}"` (sem valor em claro) em todos |
| 2 | A reprodução **fiel ao launcher** (as 5 chamadas na ordem exata, `~/.config/opencode` como symlink, `OPENCODE_CONFIG` absoluto, DB isolado) também **não** reescreve o config global | Probe 2: `service set password` → `service set env` → `service set remote true` → `service start` → `pair --remote --yes` | **5/5** com `REESCREVEU: NAO` — mesmo SHA-256 `813cc14f…0347f` antes e depois de cada chamada; o `debug config` do **V1** (`opencode debug config`) também **não** reescreveu |
| 3 | O culpado real foi uma **sessão do V1** (não um comando do CLI do V2): o `edit` do agente + o **formatador JSONC do V1** reescreveram o config global com o valor **resolvido** de `{env:…}` | Log do CLI (`~/.local/share/opencode/log/opencode.log`), janela `2026-11-16T19:26`–`19:28Z` | `19:27:37.568Z evaluated permission=edit pattern=../../.config/opencode/opencode.jsonc` → `19:27:37.574Z formatting file=/root/.config/opencode/opencode.jsonc` → `19:27:37.584Z "touching file" file=/root/.config/opencode/opencode.jsonc` — o **mtime** do arquivo era `16/11/2026 16:27:37` local (UTC-3) = `19:27:37Z` (**match exato**); a sessão era o subagente `dev` *"Configurar chave no MCP render"* (run `034b6fc9`, V1 1.19.3) no projeto `parecer_descritivo` |
| 4 | A chave **nunca** foi commitada — o **working tree** estava contaminado, o histórico não | `git log --all -S 'rnd_EC…jk59O'`; `git diff .config/opencode/opencode.jsonc` | `git log --all -S` **vazio** (nenhum commit contém a chave); após a restauração via `edit`, `git diff` **vazio** e `git hash-object` = `git rev-parse HEAD:…` (`77860c523fa4f6f98890be94947231cb750ab984`) |
| 5 | A **proteção fail-closed** aplicada no launcher: hash + cópia byte-exata do conteúdo **no momento do snapshot** (pós-saneamento, quando aplicável) **antes** da seção crítica; detecção **estrutural** de chave em claro (valor **literal** — `{env:…}`, `${VAR}`, `$VAR` e `""` são **limpos**) **depois** da seção crítica e no `cleanup`; restauração do conteúdo do snapshot e **aborto (exit ≠ 0)** — a chave nunca é impressa | `run-opentunnel.sh`: `snapshot_global_config`, `global_config_state`, `sanitize_global_config`, `restore_global_config`, `verify_global_config_integrity` | **RED** (launcher sem a guarda, com um reescritor externo simulado): o launcher **não abortou** (ficou em foreground; exit 124 sob `timeout`, 143 após SIGTERM) e o arquivo **permaneceu como estava** (o launcher **não o restaurou**): config global **CONTAMINADO** (SHA-256 `c3ea1b96773a852ca663345216e944b90b3c35b719fbe80cc54f1439d0e1a811`, chave em claro = `yes`). **GREEN** (launcher com a guarda): exit **1** (abortou sozinho), config global **restaurado byte-idêntico** (SHA-256 `813cc14f…0347f`), chave em claro = `no`, **nenhuma** ocorrência do padrão da chave no log do launcher |
| 6 | O gate novo do bloco `Run` da T14 mede o **estado final** do config global e **aborta** (exit 1) se a chave em claro estiver presente | Bloco bash da seção **Verification** da T14, gate `[11]` | **17 labels / 18 statements `OK`** (gate `[4]` com 2 variantes executadas), `T14: TODOS OS GATES PASSARAM`, exit **0**; URL idêntica (`https://ab33c211f1d545ae.kifzxk23xudk.opentunnel.xyz`); daemon do service mode com **0** fds para o DB real e **3** fds para o DB isolado; V1 na 4096 respondeu **200**; `service.json` removido no cleanup; **0** daemon residual; `git diff .config/opencode/opencode.jsonc` **vazio** |

### 8.8 — Fatos verificados na 16ª revisão da T14 (17/11/2026) — fail-closed do snapshot, validação pós-restauração e config global ausente

**Proveniência:** medidos no device em **17/11/2026**, depois da correção dos 7 achados da 16ª revisão (OBS-01 a OBS-07). Todos os probes rodaram com `HOME` e `OPENCODE_TUNNEL_SECRET_DIR` **isolados** (`/tmp/opencode/t14obs16.*`) e um `OPENCODE_BIN` **stub** — o config global **real** (`.config/opencode/opencode.jsonc`) e o DB real do V1 **não** foram tocados. A chave **nunca** é impressa: os resultados usam hashes SHA-256 e contagens de ocorrência.

| # | Fato verificado | Comando que comprova | Resultado medido |
| --- | --- | --- | --- |
| 1 | O **snapshot aborta (fail-closed)** quando o saneamento **não surtiu efeito**: um config global contaminado cujo saneamento falha **não** é copiado para o backup (um snapshot contaminado seria restaurado no fim, devolvendo o segredo ao arquivo versionado) | `run-opentunnel.sh`: `snapshot_global_config` — o retorno do saneamento e normalizado (saída não numérica = 0) e a checagem `fixed <= 0` **ou** `global_config_state` ainda "yes" aborta com `return 1` | `snapshot_global_config` retorna **1** e o launcher sai com **exit 1** antes da seção crítica; o `GLOBAL_CONFIG_BACKUP` **não** é publicado (nenhum backup contaminado é criado) |
| 2 | A **validação pós-restauração** é obrigatória: o conteúdo restaurado tem de estar **limpo** — um snapshot contaminado **não** é aceito como restauração válida (vale para os **dois** caminhos: cópia byte-exata e fallback por linha) | `run-opentunnel.sh`: `restore_global_config` — após o `mv -f` e após o saneamento de fallback, `global_config_state \| cut -d'\|' -f2` tem de ser "no", senão `return 1` | **2/2** caminhos com a checagem `= "no"`; a restauração que devolve um estado "yes" faz a função retornar **1** e o `verify_global_config_integrity` aborta o launcher (**exit ≠ 0**) |
| 3 | O **config global ausente** aborta o launcher **antes** da seção crítica (o config global versionado é **obrigatório**): o `return 0` antigo ("nada a guardar") deixava o launcher prosseguir e terminar **sempre** com exit 1 | Probe com `HOME` isolado **sem** `.config/opencode/opencode.jsonc` e `OPENCODE_BIN` stub que grava um marcador a cada invocação | `EXIT=1`; marcador do stub **vazio** (a CLI **nunca** foi chamada — a seção crítica não foi alcançada); log: `config global versionado (...) NAO existe — ABORTANDO (o config global versionado e obrigatorio para o launcher; a chave nao e impressa)`; **nenhum** erro fatal de `set -e` no output |
| 4 | O config global que **existe mas não é legível** também aborta (fail-closed), antes da seção crítica | Probe com `HOME` isolado, config global em modo **000** (dono root) e o launcher executado como **uid 65534** (`setpriv --reuid=65534 --regid=65534 --clear-groups`) | `EXIT=1`; marcador do stub **vazio**; log: `config global (...) NAO pode ser lido — ABORTANDO (a guarda de integridade e fail-closed; a chave nao e impressa)` — o mesmo caminho fail-closed do `cleanup` |
| 5 | O bloco de **higiene do `cleanup`** roda **primeiro** (logo após a guarda de integridade) e **todos** os `rm -f` são protegidos com `\|\| log_warn`: uma falha de remoção **não** aborta o `trap cleanup` sob `set -e` e **não** perde o `exit "$exit_code"` | Probe com `HOME`/`SECRET_DIR` isolados, `pair-output.txt` como **diretório** (`rm -f` falha com "Is a directory"), `service.json` substituído por um diretório pelo stub e `.tmp` órfãos do config global semeados; o stub falha em `service set env` com **exit 9** | `EXIT=9` — **exit code preservado** (não virou 0 nem 1); os `.tmp` do config global (`opencode.jsonc.tmp` e `opencode.jsonc.sanitize.tmp`) foram **removidos**; o backup `global-config.backup` foi removido; 2 warns emitidos (`nao foi possivel remover os arquivos brutos/.tmp do launcher` e `nao foi possivel remover o service.json`); **nenhum** erro fatal de `set -e` |
| 6 | O caminho do config global é **resolvido** (`os.path.realpath`) antes de escrever: um `os.replace`/`mv -f` no path literal **substituiria** um symlink por um arquivo regular | Probe com `HOME` isolado e `.config/opencode/opencode.jsonc` como **symlink** para `real/opencode.jsonc` | Após o launcher, `.config/opencode/opencode.jsonc` **continua sendo symlink** (`-L` verdadeiro) e o alvo real `real/opencode.jsonc` **existe** — o symlink **não** foi substituído por um arquivo regular |
| 7 | A mensagem de restauração **omite o parêntese** quando o hash original está vazio (o snapshot abortou antes de computá-lo e o `cleanup` restaurou via fallback) | `grep -n 'config global restaurado (hash original )' run-opentunnel.sh` | **0 ocorrências** do padrão com hash vazio; o ramo sem hash emite `config global restaurado. ABORTANDO: ...` |

> **Nota de encerramento:** este documento está **completo** (seções 1 a 8). As seções 1 a 5 descrevem o levantamento de 09/11/2026; as seções 6 a 8 consolidam o comportamento de API/auth, o estado do device e as pendências em 10/11/2026; a §8.1 registra fatos **verificados** em 11/11/2026, a §8.2 registra os fatos da correção da T14 em 13/11/2026, a §8.3 registra as 7ª e 8ª revisões em 14/11/2026, a §8.4 registra a 10ª revisão em 15/11/2026, a §8.5 registra a 11ª revisão em 15/11/2026, a §8.6 registra a 13ª revisão em 16/11/2026, a §8.7 registra a 15ª revisão em 16/11/2026 — o **vazamento de segredo** no config global versionado, o culpado medido (a sessão do V1, **não** o CLI do V2) e a proteção fail-closed aplicada no launcher (complementos da §8, não pendências) — e a §8.8 registra a 16ª revisão em 17/11/2026: o **snapshot fail-closed** (aborta quando o saneamento não surtiu efeito, quando o config global está **ausente** ou quando existe mas **não é legível**), a **validação pós-restauração**, o **abort** quando o config global está ausente, a **ordem do bloco de higiene** no `cleanup` (com todos os `rm -f` protegidos) e a **resolução do symlink** antes de escrever (complementos da §8, não pendências). Reexecute os comandos antes de usar qualquer valor como base de decisão — PIDs, tamanhos de DB e versões publicadas mudam com o tempo.
