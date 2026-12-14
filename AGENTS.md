# opencode_termux — Guia para Agentes de IA

Repositório auto-contido que centraliza scripts Termux + config OpenCode global (skills, agentes) + setup.sh.

## Estrutura

```text
opencode_termux/
├── .config/opencode/                  ← GLOBAL: skills, agentes, config (symlink de ~/.config/opencode)
│   ├── opencode.jsonc                 ← config global do opencode
│   ├── package.json                   ← dependências de skills (npm)
│   ├── opencode-version.txt           ← versão do CLI gravada pelo setup (auditável)
│   ├── skills/                        ← 50 skills (24 globais + 14 do obra/superpowers + 10 upstream + 2 unificadas)
│   └── agents/                        ← subagentes (git-commit, code-review, task-planner, dev, task-build)
├── opencode.json                      ← config DO PROJETO (skills path, permissions)
├── run-opentunnel.sh                  ← launcher OpenTunnel — executado dentro do proot
├── bin/
│   ├── opencode-tunnel.sh             ← wrapper Termux fire-and-forget (sobe proot + launcher)
│   ├── opencode-tunnel-stop.sh        ← stop canônico (service stop + cleanup zombie-aware)
│   ├── termux-ssh.sh                  ← inicia sshd + notifica IP
│   ├── termux-ssh-stop.sh             ← para sshd
│   ├── limpar-opencode.sh             ← limpeza manual do DB/cache do opencode
│   └── opencode-update.sh             ← atualiza o OpenCode V2 (npm) e grava a versão instalada
├── shell/
│   └── aliases.sh                     ← aliases bash (opencode_tunnel, opencode_tunnel_stop, termux_ssh, termux_ssh_stop, limpar_opencode, opencode_update)
├── scripts/
│   ├── setup.sh                       ← setup em device novo (backup, symlink, npm install)
│   ├── secret-scan.sh                 ← scanner de segredos do pre-commit (fonte da verdade; hook é wrapper fino)
│   └── secret-scan.test.sh            ← testes herméticos dos scripts (scanner, setup, limpar, update, launcher)
├── docs/                              ← documentação de referência
│   ├── AGENTS_TEMPLATE.md             ← template de AGENTS.md para projetos
│   ├── MULTI_AGENT_ORCHESTRATION.md   ← orquestração multi-agente
│   ├── opencode-v2-migration-notes.md ← notas da migração para o OpenCode 2
│   ├── decisions/                     ← ADRs (decisões arquiteturais, ADR-001 a ADR-010)
│   ├── brainstorming/                 ← registros de brainstorming (ex.: design dos agentes V2)
│   ├── proot-distro/
│   │   └── README.md                  ← docs completas do proot-distro
│   └── termux/
│       ├── filesystem-layout.md       ← paths, $PREFIX, $TMPDIR
│       ├── termux-notification.md     ← API de notificações
│       └── ssh-sftp-access.md         ← referência SSH/SFTP
├── AI_HANDOVER.md                     ← handover entre sessões
├── .env                               ← config real (NTFY_TOPIC, PROJECT_DIR, SSH_PORT)
├── .env.example                       ← template
├── README.md                          ← tutorial completo
└── AGENTS.md                          ← guia para agentes de IA
```

## Arquitetura de Config

- **`~/.config/opencode/`** é um **symlink** apontando para `opencode_termux/.config/opencode/`
- Todos os projetos enxergam skills e agentes automaticamente via `~/.config/opencode/`
- `opencode_termux/opencode.json` usa paths relativos (`.config/opencode/...`)
- `parecer_descritivo/opencode.json` NÃO precisa ser alterado — skills/agentes chegam via symlink global
- **`OPENCODE_CONFIG` com path ABSOLUTO**: o daemon do service mode faz `process.chdir($HOME)` e o
  cwd vira `/root`; o `run-opentunnel.sh` define `OPENCODE_CONFIG="$SCRIPT_DIR/opencode.json"`.
- **`OPENCODE_DB` prefixado por invocação**: sem ele o daemon resolve o DB padrão (`~/.local/share/opencode/opencode.db`),
  compartilhado com o TUI; o launcher usa `OPENCODE_TUNNEL_DB` (default: `$SECRET_DIR/opencode.db`) — o DB efetivo vive no path de `OPENCODE_DB`.
  Para túnel e TUI compartilharem as MESMAS sessões, aponte `OPENCODE_TUNNEL_DB` para o DB padrão via `.env` (contenção SQLite mitigada por WAL — decisão do device 07/12/2026).
- **Senha do serviço**: gerada e persistida via `service set password` no `service.json`
  (`~/.config/opencode/service.json`) — NUNCA no `.env`, NUNCA via `OPENCODE_PASSWORD`/
  `OPENCODE_SERVER_PASSWORD` (ambos são ignorados em service mode); o `service.json`
  é removido no cleanup (guarda a senha em texto claro no repo).
- **`.env` loading**: os scripts carregam `.env` de `$SCRIPT_DIR` (raiz do repo), não do CWD
- Plans específicos de projeto (ex: `parecer_descritivo/.opencode/plans/`) permanecem no projeto

## Setup em Device Novo

Para instruções detalhadas de setup, veja `docs/MULTI_AGENT_ORCHESTRATION.md` (seção 4.2).

Resumo rápido:

```bash
git clone <url> opencode_termux
cd opencode_termux
bash scripts/setup.sh
source shell/aliases.sh        # ou adicionar ao ~/.bashrc
cp .env.example .env           # e editar
```

O `scripts/setup.sh` é V2-only: instala as dependências de skills (`npm install`), grava
a versão do CLI em `.config/opencode/opencode-version.txt` e registra o `source` acima no `~/.bashrc`.

## Scripts de Execução

### `run-opentunnel.sh`

Launcher canônico do canal OpenTunnel (service mode do V2), executado **dentro do proot**
(`proot-distro login ubuntu --shared-tmp`). Contrato de invocação: `exec` — nunca `bash -c`
sem `exec`. Fluxo:

1. `umask 077` — todo arquivo criado nasce em modo `600`
2. Define `OPENCODE_CONFIG` absoluto e `OPENCODE_DB` isolado por invocação
3. Persiste o segredo do serviço fora do repo — escrita atômica `.tmp` → `chmod 600` → `mv -f`
4. `service set password`/`env`/`remote true` → `service start` — sobe o daemon
5. `pair --remote --yes` — gera o pairing link e a senha estável (pulável via `OPENCODE_SKIP_PAIR=1`; o wrapper pergunta [S/n] antes de lançar)
6. Handoff dos 3 arquivos em `/tmp` (== `$PREFIX/tmp` do Termux, via `--shared-tmp`):
   `/tmp/opencode_tunnel_url.txt`, `/tmp/opencode_tunnel_pair.txt`,
   `/tmp/opencode_tunnel_password.txt` — todos `600`, escrita atômica
7. Notificação ntfy com a URL pública + a senha + o pairing link (one-time, expira ~5 min — útil se lido imediatamente; se expirar, re-rodar `opencode_tunnel` respondendo S) (tópico aleatório persistido em `$SECRET_DIR/ntfy-topic` — o tópico é a credencial; decisão 07/12/2026)
8. Route persistida fora do repo (`$SECRET_DIR/route`): a URL pública não muda entre execuções; o `service.json` (senha em texto claro) é removido no cleanup

A `RENDER_API_KEY` é lida preferencialmente do **arquivo dedicado** `$OPENCODE_TUNNEL_SECRET_DIR/render-api-key` (`600`, chave crua em uma linha — rotação da chave = editar esse 1 arquivo); fallback: `/root/.bashrc`/`/root/.profile` (permanecem para shells interativos). Aspas externas **casadas** copiadas dos rc para o arquivo dedicado são removidas na extração (incidente 11/12/2026; só-aspas = ausente). O launcher NUNCA cria/move o arquivo dedicado. O valor NUNCA é impresso — a origem vai no status (`present (arquivo dedicado …)` / `present (shell rc …)`).

Variáveis (via `.env` ou env var):

| Variável | Default | Descrição |
| --- | --- | --- |
| `OPENCODE_BIN` | `opencode2-latest` | Binário do V2 (canal `latest` tem o subcomando `service`) |
| `OPENCODE_TUNNEL_SECRET_DIR` | `/root/.local/share/opencode-tunnel` | Segredos, route, status e log do launcher (fora do repo, `600`) |
| `OPENCODE_TUNNEL_DB` | `$SECRET_DIR/opencode.db` | DB isolado por invocação (`OPENCODE_DB` do daemon) |

### `bin/opencode-tunnel.sh`

Wrapper Termux fire-and-forget: valida pré-requisitos, remove handoffs de execuções
anteriores (evita falso-verde), adquiri wake lock, sobe o proot com o launcher
(`disown` + PID file), espera os 3 handoffs (até 90s, modo `600`) em paths fixos
(`$PREFIX/tmp/opencode_tunnel_{url,pair,password}.txt`) e entrega a notificação local —
o botão "Copiar senha" lê o handoff no toque; a senha TAMBÉM vai no corpo da notificação ntfy (tópico aleatório = credencial — decisão 07/12/2026, ver `run-opentunnel.sh`).

Variáveis (via `.env` ou env var):

| Variável | Default | Descrição |
| --- | --- | --- |
| `PID_FILE` | `$PREFIX/tmp/opencode_tunnel.pid` | PID do processo proot |
| `LOG_FILE` | `$PREFIX/tmp/opencode_tunnel.log` | Log da execução no proot |
| `PROJECT_DIR` | diretório do script | Projeto exibido no log de inicialização (informativo) |

### `bin/opencode-tunnel-stop.sh`

Stop canônico, em dois shells: a parada canônica (`service stop`) e a varredura de
residuais rodam DENTRO do proot (o SIGTERM no PID do proot não propaga para o
launcher interno); o cleanup dos artefatos compartilhados (`service.json`, handoffs,
PID file) roda no Termux. Kill zombie-aware (`kill -0` + `is_zombie()` + `kill_graceful`:
SIGTERM → espera → SIGKILL) e `stty sane` no fim (reset pós-proot). Route e identidade
são preservadas (URL estável); `--purge-identity` remove a identidade dentro do proot.

Variáveis (via `.env` ou env var):

| Variável | Default | Descrição |
| --- | --- | --- |
| `OPENCODE_BIN` | `opencode2-latest` | Binário do V2 usado no `service stop` |
| `PID_FILE` | `$PREFIX/tmp/opencode_tunnel.pid` | PID do processo proot |
| `LOG_FILE` | `$PREFIX/tmp/opencode_tunnel.log` | Log da execução no proot |

### `bin/limpar-opencode.sh`

Limpeza manual do DB/cache do V2 — uso: `limpar-opencode.sh [--yes] [--force-live-db]`.
O subcomando `db` não existe no V2: a limpeza é por REMOÇÃO DO ARQUIVO, com o serviço
parado antes (`service stop`), o `service.json` removido e o teste funcional via `stats`
(que autostarta o serviço — o trap remove o `service.json` de novo). O alvo é o DB
**efetivo** (precedência: `OPENCODE_DB` exportado > `OPENCODE_TUNNEL_DB` do `.env` >
DB padrão). Preserva
`auth.json`/`account.json`, o config versionado, `~/.cache/opencode` e `/tmp/opencode/`.
Gate fail-closed (rc=1) com servidor em produção segurando o DB — só `--force-live-db` assume o risco.

Variáveis (via `.env` ou env var):

| Variável | Default | Descrição |
| --- | --- | --- |
| `OPENCODE_BIN` | `opencode2-latest` | Binário do V2 (`service` só existe a partir da versão 2) |
| `OPENCODE_BACKUP_FILE` | — | Caminho do backup citado no relatório (override) |
| `LIMPAR_SNAPSHOTS` | `0` | `1` = também remove os snapshots |
| `OPENCODE_DB` | — | DB efetivo quando exportado dentro do proot (maior precedência: vence o `OPENCODE_TUNNEL_DB`) |
| `OPENCODE_TUNNEL_DB` | — | Lido do `.env` do repo; define o DB alvo quando o túnel compartilha o DB (default: DB padrão) |

### `bin/opencode-update.sh`

Atualiza o OpenCode V2 para a versão `@latest` do npm — uso:
`opencode-update.sh [--check] [--yes]`. O `/update` do TUI **não funciona dentro
do proot** (não atualiza o prefixo npm do V2, que vive no filesystem do Termux):
o script roda `npm install @opencode/cli@$LATEST @opencode/cli-linux-arm64@$LATEST`
(versão resolvida por `latest_version()` — não `@latest` independente) no prefixo
do V2 (o symlink `/usr/local/bin/opencode2-latest` permanece válido após
o update). Invocado direto do Termux, re-executa dentro do proot. Verifica a versão
**efetiva** do binário após instalar e grava a versão **instalada** (nunca a do
registry) em `.config/opencode/opencode-version.txt` — atualize o arquivo versionado
(commit). O daemon vivo mantém o binário antigo até reiniciar o túnel
(`opencode_tunnel_stop && opencode_tunnel`). O `npm install` usa `--force --ignore-scripts`
e pina a **mesma versão resolvida** nos dois pacotes (não `@latest` independente); o
postinstall roda **manualmente** com `.termux-os-linux-shim.cjs` — dentro do proot o
npm é o do Termux (os=android) e rejeitaria o pacote com `EBADPLATFORM`; o npm 11 tem o
gate `allowScripts` (postinstall não roda sozinho). Se o postinstall falhar, a instalação
pode ficar sem binário — rodar `opencode_update` de novo **repara** (o script não aborta
por versão instalada ilegível).

Variáveis (via `.env` ou env var):

| Variável | Default | Descrição |
| --- | --- | --- |
| `OPENCODE_BIN` | `opencode2-latest` | Binário do V2 (versão instalada lida via `--version`) |
| `OPENCODE_V2_PREFIX` | `/data/data/com.termux/files/usr/opt/opencode-v2-latest` | Prefixo npm do V2 (onde o `npm install` roda; override para testes) |

### `bin/termux-ssh.sh`

Gerencia o serviço SSH do Termux para acesso remoto via SFTP/SSH.

Variáveis (via `.env` ou env var):

| Variável | Default | Descrição |
| --- | --- | --- |
| `NTFY_TOPIC` | `opencode-tunnel` | Tópico ntfy.sh para notificação |
| `SSH_PORT` | `8022` | Porta do sshd |
| `SSHD_PID_FILE` | `$PREFIX/tmp/termux_sshd.pid` | Arquivo do PID |

### `bin/termux-ssh-stop.sh`

Para o serviço sshd: kill graceful → kill -9 → cleanup.

## Skills e Subagentes

50 skills em `.config/opencode/skills/` (24 globais + 14 do obra/superpowers + 10 upstream + 2 unificadas), além de `customize-opencode` (built-in do opencode, sem diretório).
Subagentes: `git-commit`, `code-review`, `task-planner`, `dev`, `task-build` (prompts em `.config/opencode/agents/`).
Lista completa: `opencode.json` permission.skill.

## Dependências (device)

- `@opencode/cli` via npm (V2), dentro do proot Ubuntu — o canal `latest` fornece o binário `opencode2-latest` (versão instalada registrada em `.config/opencode/opencode-version.txt`)
- `proot-distro` + distro ubuntu (`--shared-tmp` nos logins que compartilham `/tmp`)
- Termux:API (app `com.termux.api`) — sem ele a notificação local fica degradada (a URL pública continua chegando pelo ntfy)
- Nenhum pacote `opencode-linux-arm64` e nenhum binário de túnel externo: o túnel é o service mode do próprio CLI V2

## Convenções e Gotchas

- **Shebang**: Scripts Termux usam `#!/data/data/com.termux/files/usr/bin/bash`
  (não `/bin/bash` — não existe no Termux). Scripts dentro do proot usam
  `#!/usr/bin/env bash`.
- **`--shared-tmp`**: Mapeia `/tmp` do proot para `$PREFIX/tmp` do Termux.
  Essencial para o handoff dos 3 arquivos (`/tmp/opencode_tunnel_{url,pair,password}.txt`). Não remover.
  → Detalhes: `docs/proot-distro/README.md`, `docs/termux/filesystem-layout.md`
- **`exec` no proot**: Dentro do proot, o `bash -c` faz `cd "$1" && exec ./run-opentunnel.sh`
  — substitui o bash, evita processo órfão. Não refatorar para `bash -c` sem `exec`.
- **Fire-and-forget**: `disown` + PID file — o CLI tem bug onde Ctrl+C não
  termina (#21505). O manager só inicia e sai; use `opencode_tunnel_stop` para parar.
- **`kill -0`**: Padrão POSIX para testar se processo existe, mas retorna 0 para
  processos zumbis (não é teste suficiente de vida). O stop canônico
  (`bin/opencode-tunnel-stop.sh`) combina `kill -0` com `is_zombie()` para
  detectar zumbis antes de tentar matar. A limpeza de órfãos roda por padrão
  (mesmo sem PID file).
- **Kill amplo proibido**: NUNCA matar processos por padrão amplo de nome
  (`pkill -f`/`pgrep -f` com padrão do serviço) — o padrão alcança sessões
  TUI/dev legítimas do mesmo CLI. O stop canônico mata por PID file + varredura
  zombie-aware dentro do proot.
- **`stty sane`** no stop: Reset de terminal pós-proot (quirk Termux). Não remover.
- **`termux-notification-remove`** removido: Causa abertura de configurações de bateria
  em MIUI/Xiaomi. A notificação com `--id` e `--ongoing` é limpa automaticamente
  pelo Android quando o processo termina.
  → Detalhes: `docs/termux/termux-notification.md`
- **`.env` loading**: Scripts carregam `.env` de `$SCRIPT_DIR` (raiz do repo), não do CWD.
  O launcher `run-opentunnel.sh` TAMBÉM carrega o `.env` de `$SCRIPT_DIR`: o
  `proot-distro login` NÃO propaga o ambiente do Termux (fato medido 08/12/2026 —
  `OPENCODE_TEST=123 proot-distro login ubuntu -- env | grep OPENCODE_TEST` não
  imprimiu nada). `OPENCODE_SKIP_PAIR` (decisão interativa do wrapper) é a
  exceção: chega explicitamente pela linha do proot (`env OPENCODE_SKIP_PAIR=...`),
  não pelo `.env`.
- **`.config/opencode/.gitignore`**: Ignora `node_modules`, `bun.lock` e o
  próprio `.gitignore` — intencional (mantém package.json/lock versionados,
  exclui node_modules). O arquivo é **local-only**: **não versionado e
  auto-ignorado** (ele se auto-ignora via a própria entrada `.gitignore`, então
  nunca entra no índice). O ignore de `service.json` NÃO está no arquivo local —
  a garantia **repo-wide** está no `.gitignore` da **raiz** do repo
  (`.config/opencode/service.json`) — num clone novo o arquivo local não existe,
  e é a regra da raiz que impede versionar a senha do servidor em texto claro.
- **`opencode.json`**: usa paths relativos `.config/opencode/skills/`.
  Agentes são definidos via markdown em `.config/opencode/agents/` (auto-descobertos).
- **JSON em plans**: dentro de strings JSON, escapar `\.` como `\\.` (o JSON de um
  plano quebrou por escape inválido; a regra vale para regex dentro de acceptance).
- **`permission.task` (OpenCode 2)**: Substitui o `rbac` custom. Controla
  quais subagentes um agente pode invocar via Task tool.

  > **⚠️ WARN**: `permission.task` NÃO é suportado no frontmatter .md dos agentes.
  > O parser ignora este campo em arquivos .md.
  > Para configurar isolamento de subagentes, use `opencode.json` do projeto (seção `"agent"`).
  > Ver seção 9.6.3 de `docs/MULTI_AGENT_ORCHESTRATION.md` para detalhes.

  No `opencode.json`, o formato é:

  ```json
  "permission": {
    "task": []
  }
  ```

  Agentes primários (ex: `task-build`) não precisam de `permission.task` —
  podem chamar todos os subagentes por padrão.
  
  → Detalhes: `docs/MULTI_AGENT_ORCHESTRATION.md` (seção 5.3)
  
- **Cores dos agentes**: Cada agente tem uma cor distinta no TUI:
  `task-build`=blue, `task-planner`=green, `dev`=orange, `code-review`=purple, `git-commit`=gray.
- **proot não expõe interfaces de rede**: binds explícitos em todas as interfaces
  falham dentro do proot (o daemon não consegue enumerar as interfaces do device).
  O service mode escuta no default (`127.0.0.1`) e a rota do túnel conecta nele —
  não force bind de todas as interfaces dentro do proot.
  → Detalhes: `docs/proot-distro/README.md` (section: networking limitations)
- **Log de diagnóstico**: Saída do proot vai para `$PREFIX/tmp/opencode_tunnel.log`
  (`LOG_FILE`). Se o túnel não subir, consulte este arquivo.

## Referências Externas

Documentação de referência para as ferramentas utilizadas, salva localmente
para acesso offline e versionamento no repositório.

| Doc | Cobre | Usado por |
| --- | --- | --- |
| `docs/proot-distro/README.md` | Login, `--shared-tmp`, distros, troubleshooting | `run-opentunnel.sh`, `bin/opencode-tunnel.sh` |
| `docs/termux/filesystem-layout.md` | `$PREFIX`, `$TMPDIR`, hierarquia de dirs | Todos os scripts (paths de handoff) |
| `docs/termux/termux-notification.md` | Flags, `--id`, `--ongoing`, `--action` | `bin/opencode-tunnel.sh` (notificação) |
| `docs/termux/ssh-sftp-access.md` | SSH/SFTP setup, Termius, caminhos | `bin/termux-ssh.sh` |
| `docs/MULTI_AGENT_ORCHESTRATION.md` | Orquestração, RBAC, circuit breaker, anti-padrões | Agentes e skills |
| `docs/opencode-v2-migration-notes.md` | Notas da migração para o V2/service mode | Registro de decisões |
| `docs/AGENTS_TEMPLATE.md` | Template de agentes | Criação/edição de subagentes |
| `docs/decisions/` (ADR-001 a ADR-010) | Decisões arquiteturais do workflow | Contexto de decisões |

> **Staleness**: As docs de `proot-distro/` e `termux/` são cópias estáticas de
> repositórios externos. Data de snapshot: **19/06/2026**. Se alguma ferramenta
> quebrar após atualização, verifique se a doc local ainda corresponde à versão
> instalada.

## Leitura Recomendada por Tarefa

| Tarefa | Docs para ler |
| --- | --- |
| **Setup em device novo** | `proot-distro/README.md`, `termux/filesystem-layout.md` |
| **Debug do túnel não subir** | Log em `$PREFIX/tmp/opencode_tunnel.log`, `proot-distro/README.md` (troubleshooting) |
| **Adicionar notificação customizada** | `termux/termux-notification.md` |
| **Acesso remoto SSH/SFTP** | `termux/ssh-sftp-access.md` |
| **Decisões da migração e do workflow** | `opencode-v2-migration-notes.md`, `decisions/ADR-*` |

## Agent Workflow — Orquestração

> **Visão geral**: Esta seção é um overview rápido dos workflows.
> Para documentação completa (templates, RBAC, circuit breaker, crash recovery,
> anti-padrões detalhados, etc.), veja `docs/MULTI_AGENT_ORCHESTRATION.md`.

### Qual agente usar

Para tabela completa de qual agente usar para cada tarefa, veja `docs/MULTI_AGENT_ORCHESTRATION.md` (seção 1, "Quando usar task-build vs. abordagem manual").

 > **Isolamento**: agentes inferiores (`dev`, `code-review`, `task-planner`, `git-commit`) NÃO possuem `permission.task: []` no frontmatter (não suportado pelo parser). Para isolar subagentes, configure `permission.task` no `opencode.json` do projeto.

### Padrões de orquestração

Para padrões detalhados (simples, completo, revisão), veja `docs/MULTI_AGENT_ORCHESTRATION.md` (seção 3, "Fluxo de Orquestração").

### Regras de delegação

Para regras de delegação detalhadas, veja `docs/MULTI_AGENT_ORCHESTRATION.md` (seção 5.3, "Regras de Permissão (quem pode chamar quem)").

### Uso de Skills

```bash
# Carregar skill quando tarefa casa com descrição
skill(name="code-reviewer")    # revisão de código
skill(name="systematic-debugging")  # debug de bugs
skill(name="test-master")      # criar testes
skill(name="executing-plans")  # executar plano existente
```

### Loop de trabalho (referência rápida)

Para o workflow detalhado (passos 0–8), veja `task-build.md` e `docs/MULTI_AGENT_ORCHESTRATION.md`.
O loop resumido abaixo cobre os passos essenciais para pipelines orquestrados:

0. Ler AGENTS.md e carregar skills obrigatórias + dinâmicas (SEMPRE)
1. Entender/receber a tarefa do usuário
2. Verificar/criar plano (task-planner, se necessário)
3. Revisão do plano (plan-reviewer) → Gate dinâmico (4c) → Apresentar plano ao usuário
4. Criar feature branch (via git-commit)
5. Para cada task: dev implementa → code-review revisa (individual)
6. Revisão consolidada final (todas as tasks)
7. Commitar (via git-commit) e gerar relatório

> **Regra**: Code review é OBRIGATÓRIO antes de CADA commit (individual + consolidado).
> task-build NUNCA edita arquivos — todas as mudanças são delegadas para dev.

#### Notas

- Este resumo é uma visão de alto nível. Sempre siga o workflow completo em `task-build.md` ao usar o agente `task-build`.
- Para fluxos simples (sem task-build), siga `docs/MULTI_AGENT_ORCHESTRATION.md` (seção 3.2, "Fluxo Simples (sem task-build)").

### Anti-padrões

Para anti-padrões detalhados, veja `docs/MULTI_AGENT_ORCHESTRATION.md` (seção 9.2).

## Registro de Mudanças Recentes

Registro curto e atual; o histórico completo de versões e melhorias vive no git
(`git log`) e nas notas da migração — esta seção lista apenas o estado vigente:

- Migração para o OpenCode 2 em service mode (OpenTunnel): binário `opencode2-latest`, `service start/stop`, `pair --remote` — canais de túnel externos removidos
- Scripts canônicos: `run-opentunnel.sh`, `bin/opencode-tunnel.sh`, `bin/opencode-tunnel-stop.sh`, `bin/limpar-opencode.sh` — stop zombie-aware e limpeza de órfãos por padrão
- Plugin/SDK globais alinhados ao V2 (`@opencode/plugin`, `@opencode/sdk`)
- O stop canônico nunca mata por padrão amplo de nome (usa PID file + varredura zombie-aware dentro do proot)
- `bin/opencode-update.sh` + alias `opencode_update`: atualiza o V2 via npm no prefixo do Termux (o `/update` do TUI não funciona no proot), pina a MESMA versão resolvida nos dois pacotes e roda o postinstall com shim + auto-reparo (detalhes em `docs/opencode-v2-migration-notes.md` §12.13) e grava a versão INSTALADA em `opencode-version.txt`; o setup resolve a versão em 3 níveis — binário no PATH (`opencode2-latest --version`) > `package.json` do prefixo npm do V2 (nível que corrige o fluxo Termux nativo, onde o binário não está no PATH) > `npm view` como último fallback (fix do drift medido 10/12/2026: arquivo 2.4.5 × instalado 2.2.6; §12.15)
- Prompts dos agentes: budget de granulação multi-dimensional (6 dimensões) como critério de roteamento e gate no `task-build`; failure modes (posse, ordem de efeitos, modo do arquivo, comportamento real da CLI) no `dev`
- Merges em `main` são `--no-ff` com mensagem descritiva do conteúdo; branches de feature/fix são preservadas após o merge (nunca deletadas); PRs não fazem parte do fluxo (decisão do usuário)
- ADRs 001–010 registram as decisões do workflow em `docs/decisions/`

Para o registro completo da migração e das decisões, consulte `docs/opencode-v2-migration-notes.md`, `docs/decisions/` e o histórico do git.

## Comandos Úteis

```bash
# Execução
opencode_tunnel           # inicia o serviço + túnel (fire-and-forget, notifica)
opencode_tunnel_stop      # para (service stop + cleanup zombie-aware)

# SSH/SFTP
termux_ssh                # inicia sshd + notifica IP
termux_ssh_stop           # para sshd

# Atualização
opencode_update           # atualiza o OpenCode V2 (npm) e grava a versão instalada

# Limpeza
limpar_opencode           # limpa DB/cache do opencode

# Status manual
cat $PREFIX/tmp/opencode_tunnel.pid             # PID do processo proot
cat $PREFIX/tmp/opencode_tunnel.log             # Log de diagnóstico
ls -l /tmp/opencode_tunnel_{url,pair,password}.txt   # handoffs (modo 600)
```
