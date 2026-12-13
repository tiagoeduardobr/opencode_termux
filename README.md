[![GitHub stars](https://img.shields.io/github/stars/tiagoeduardobr/opencode_termux?style=flat-square)](https://github.com/tiagoeduardobr/opencode_termux/stargazers)
[![GitHub forks](https://img.shields.io/github/forks/tiagoeduardobr/opencode_termux/network/members)](https://github.com/tiagoeduardobr/opencode_termux/network/members)
[![GitHub issues](https://img.shields.io/github/issues/tiagoeduardobr/opencode_termux)](https://github.com/tiagoeduardobr/opencode_termux/issues)
[![Platform](https://img.shields.io/badge/Platform-Termux%20%2F%20Android-0D1117.svg?style=flat-square)](https://f-droid.org/packages/com.termux/)
[![OpenCode](https://img.shields.io/badge/OpenCode-2-blue.svg?style=flat-square)](https://opencode.ai)
[![NVIDIA NIM](https://img.shields.io/badge/NVIDIA-NIM%20Compatible-76B900.svg?style=flat-square)](https://build.nvidia.com)

# opencode_termux

Tudo que você precisa para rodar [OpenCode](https://opencode.ai) no Termux (Android)
como um serviço remoto acessível de qualquer lugar via **OpenTunnel** — o service
mode do próprio CLI (OpenCode 2) — com notificação push.

> **Público-alvo**: Android 14+ (arm64, MIUI/Xiaomi), Termux F-Droid + proot-distro Ubuntu.
> Testado com Poco X7 Pro, Android 14, MIUI HyperOS.

---

## Estrutura do repositório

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

> **📌 Como funciona**: `~/.config/opencode/` → symlink → `opencode_termux/.config/opencode/`
> Skills e agentes vivem no repositório e são referenciados globalmente pelo symlink.
> Clone em qualquer device, rode `bash scripts/setup.sh`, e tudo funciona.
>
> **📖 Documentação completa**: Para detalhes sobre orquestração de agentes,
> veja `docs/MULTI_AGENT_ORCHESTRATION.md`.

---

## ⚠️ Antes de começar — leia

- **Use o Termux da F-Droid**, não o da Play Store (a versão Play é abandonada e quebra).
- O ambiente Ubuntu via **proot** é obrigatório — o OpenCode CLI exige glibc, e o Termux nativo usa bionic.
- Dentro do proot, instale pacotes com `apt` (Node.js incluso) — não é necessário baixar `.deb` manuais.
- A notificação local via `termux-notification` fica **degradada sem o app Termux:API** (`com.termux.api`): o wrapper avisa antes de subir o túnel, e a URL pública continua chegando pelo **[ntfy.sh](https://ntfy.sh)**.
- A URL pública do OpenTunnel é **estável** entre execuções — a route é persistida fora do repositório.
- O Ctrl+C no CLI tem um bug conhecido (#21505) que impede o processo de terminar. Este projeto contorna isso com uma arquitetura **Fire-and-Forget** — o manager inicia e sai, deixando o serviço em background. Use `opencode_tunnel_stop` para parar.

---

## Tutorial passo a passo

### 1. Termux — setup inicial

Instale o Termux pela [F-Droid](https://f-droid.org/packages/com.termux/).

Ao abrir pela primeira vez, atualize os pacotes:

```bash
pkg upgrade -y
pkg install proot-distro curl -y
```

### 2. Ubuntu via proot

```bash
proot-distro install ubuntu
proot-distro login ubuntu
```

Dentro do proot (usuário root), teste a rede:

```bash
curl -s https://ifconfig.me
```

### 3. Node.js inside proot

```bash
apt update && apt install nodejs npm -y
node -v
npm -v
```

### 4. OpenCode 2 CLI

```bash
npm install -g @opencode/cli@latest
opencode2-latest --version
```

> **Por que `opencode2-latest`?** O canal `latest` do npm fornece o binário
> `opencode2-latest`, que possui o subcomando `service` exigido pelo service mode.
> É esse o default de `OPENCODE_BIN` nos scripts deste repositório. A versão
> exata resolvida na execução é registrada pelo setup em
> `.config/opencode/opencode-version.txt`.
>
> **Sobre o banco de dados local**: vive em `~/.local/share/opencode/opencode.db`
> (o CLI cria o diretório e o schema na primeira execução). Para limpeza manual,
> use o alias `limpar_opencode` — ele para o serviço antes de remover o arquivo
> (seção [Referência](#referência)).

### 5. Sair do proot e clonar o repositório

```bash
exit  # sai do proot
```

De volta ao Termux nativo:

```bash
git clone <url-do-repositorio> opencode_termux
cd opencode_termux
```

### 6. Rodar o setup

```bash
bash scripts/setup.sh
```

O que o `scripts/setup.sh` faz (V2-only):

1. Faz backup de `~/.config/opencode/` existente (se não for symlink) e cria o symlink
2. Instala as dependências npm de `.config/opencode/`
3. Registra o `source` dos aliases no `~/.bashrc`
4. Grava a versão **instalada** do CLI (lida do binário/prefixo npm — não a do registry) em `.config/opencode/opencode-version.txt`
5. Instala o pre-commit hook de secret-scan (barreira de segredos em texto claro)

Isso torna skills e agentes disponíveis globalmente para **todos os projetos**.

### 7. Configurar aliases

Adicione ao `~/.bashrc` do **Termux nativo** (não dentro do proot):

```bash
echo 'source /root/Projetos/opencode_termux/shell/aliases.sh' >> ~/.bashrc
source ~/.bashrc
```

Aliases definidos: `opencode_tunnel`, `opencode_tunnel_stop`, `termux_ssh`, `termux_ssh_stop`, `limpar_opencode` e `opencode_update`.

### 8. Copiar .env e ajustar

```bash
cp .env.example .env
# edite NTFY_TOPIC, PROJECT_DIR, SSH_PORT se necessário
```

### 9. Primeira execução

```bash
opencode_tunnel
```

O que acontece:

1. O wrapper valida os pré-requisitos e remove handoffs de execuções anteriores (evita falso-verde)
2. Adquire wake lock (impede o Android de dormir)
3. Inicia `proot-distro login ubuntu --shared-tmp` rodando `run-opentunnel.sh`
4. Dentro do proot: o launcher define `OPENCODE_CONFIG` absoluto e `OPENCODE_DB` isolado, gera o segredo do serviço (persistido fora do repo, escrita atômica), executa `service set password`/`env`/`remote true` → `service start` → `pair --remote --yes`
5. Os 3 handoffs são gravados em `/tmp` (== `$PREFIX/tmp` do Termux, via `--shared-tmp`): `opencode_tunnel_url.txt`, `opencode_tunnel_pair.txt`, `opencode_tunnel_password.txt` — todos modo `600`
6. A notificação via ntfy.sh traz a URL pública, a senha **e o pairing link** (one-time, expira ~5 min — útil se lido imediatamente; se expirar, re-rodar `opencode_tunnel` respondendo S; tópico aleatório = credencial — decisão 07/12/2026)
7. A notificação local do Android tem o botão **"Copiar senha"** — lê o handoff no toque; a senha TAMBÉM vai no corpo da notificação ntfy (tópico aleatório = credencial — decisão 07/12/2026, ver `run-opentunnel.sh`)
8. O manager **sai** — o serviço fica rodando em background (PID salvo)

Para parar:

```bash
opencode_tunnel_stop
```

Para ver o status (manual):

```bash
cat $PREFIX/tmp/opencode_tunnel.pid             # PID do processo proot
cat $PREFIX/tmp/opencode_tunnel.log             # Log de diagnóstico
ls -l /tmp/opencode_tunnel_{url,pair,password}.txt   # handoffs (modo 600)
```

---

## Acesso SSH/SFTP ao Termux

Acesse os arquivos do Termux via SSH/SFTP usando o [Termius](https://termius.com) ou qualquer cliente SSH.

### Instalar openssh

```bash
pkg install openssh -y
```

### Configurar senha

```bash
passwd
```

### Iniciar sshd

```bash
termux_ssh
```

O que acontece:

1. Verifica se `openssh` está instalado
2. Inicia `sshd` na porta 8022
3. Detecta o IP do dispositivo
4. Envia notificação push com o comando SSH formatado
5. No Termius, cole o comando: `ssh root@<IP> -p 8022`

### Parar sshd

```bash
termux_ssh_stop
```

### Configuração no Termius

1. Abra o Termius → **New Host**
2. Preencha:
   - **Hostname**: `<IP do dispositivo>`
   - **Port**: `8022`
   - **Username**: `root`
   - **Password**: (a senha que você definiu com `passwd`)
3. Salve e conecte

### Acessar via SFTP

No Termius, após conectar via SSH:

- Clique no ícone **SFTP** na barra lateral
- Navegue pelos diretórios do Termux

Ou use um cliente SFTP separado (FileZilla, WinSCP) com as mesmas credenciais.

### Caminhos acessíveis

| Caminho | Descrição |
| --- | --- |
| `$HOME` (`~`) | Diretório home do Termux |
| `$PREFIX/tmp` | Temp (limpo ao reiniciar) |
| `/sdcard` | Armazenamento interno do Android |
| `/storage/emulated/0` | Armazenamento compartilhado |

> **⚠️ Limitação**: `$PREFIX/tmp` é apagado ao reiniciar o Termux. Para arquivos persistentes, use `~/storage` após rodar `termux-setup-storage`.

---

## Arquitetura

### Camada de config — symlink global

```text
~/.config/opencode/  ──symlink──►  opencode_termux/.config/opencode/
                                         │
                                      skills/ (50 skills)
                                    agents/ (git-commit.md, code-review.md, task-planner.md, dev.md, task-build.md)
                                    opencode.jsonc

Todos os projetos enxergam skills e agentes via ~/.config/opencode/
```

### Camada de execução — Termux → proot

```text
Termux (nativo)                       proot (Ubuntu)
──────────────────────────────────────────────────────
bin/opencode-tunnel.sh ──proot──►  run-opentunnel.sh
(fire-and-forget)                       ├── umask 077 + OPENCODE_CONFIG absoluto
                                        ├── segredo do serviço (fora do repo, 600)
                                        ├── service set password/env/remote
                                        ├── service start (daemon escuta em 127.0.0.1)
                                        ├── pair --remote --yes (URL pública + senha)
                                        └── ntfy push (URL pública + senha + pairing link)
                                        │
                                  handoffs /tmp/opencode_tunnel_{url,pair,password}.txt (600)
                                        │
                                  ┌─────┘
                                  ▼
                         notificação local (botão copia a senha do handoff)
```

> O proot não expõe interfaces de rede: o service mode escuta no default
> (`127.0.0.1`) e a rota do túnel conecta nele — não force bind de todas as
> interfaces dentro do proot. Detalhes: `docs/proot-distro/README.md`.

### Fluxo

| Passo | Quem | O que faz |
| --- | --- | --- |
| 1 | `bin/opencode-tunnel.sh` | Valida pré-requisitos, limpa handoffs antigos, adquire wake lock |
| 2 | `bin/opencode-tunnel.sh` | Inicia o proot (`--shared-tmp`) com o launcher (`disown` + PID file) e espera os 3 handoffs (até 90s) |
| 3 | proot + `run-opentunnel.sh` | Gera o segredo do serviço e persiste fora do repo (escrita atômica `.tmp` → `chmod 600` → `mv -f`) |
| 4 | proot | `service set password`/`env`/`remote true` → `service start` (daemon do CLI) |
| 5 | proot | `pair --remote --yes` → grava os 3 handoffs em `/tmp` (modo 600) e envia ntfy com a URL pública, a senha e o pairing link (handoff local como fallback) |
| 6 | `bin/opencode-tunnel.sh` | Entrega a notificação local (botão "Copiar senha" lê o handoff) |
| 7 | `bin/opencode-tunnel.sh` | **Sai** — serviço continua em background |

### Por que Fire-and-Forget?

O CLI tem um bug conhecido onde Ctrl+C não termina o processo (#21505). Com Fire-and-Forget:

- O manager **não** aguarda o proot — usa `disown` + PID file
- O stop é feito por um **script dedicado** (`bin/opencode-tunnel-stop.sh`) com parada canônica (`service stop`), varredura de residuais dentro do proot e kill zombie-aware
- Sem traps, sem raw mode, sem travamentos de terminal

---

## Dependências (device)

- `@opencode/cli` via npm (OpenCode 2), dentro do proot Ubuntu — o canal `latest` fornece o binário `opencode2-latest` (versão instalada registrada em `.config/opencode/opencode-version.txt`)
- `proot-distro` + distro ubuntu (`--shared-tmp` nos logins que compartilham `/tmp`)
- Termux:API (app `com.termux.api`) — sem ele a notificação local fica degradada (a URL pública continua chegando pelo ntfy)
- Nenhum túnel externo e nenhum binário avulso: o túnel é o service mode do próprio CLI

---

## Skills e Subagentes

50 skills em `.config/opencode/skills/` (24 globais + 14 do obra/superpowers + 10 upstream + 2 unificadas), além de `customize-opencode` (built-in do opencode, sem diretório).

| Agente | Modo | Responsabilidade |
| -------- | ------ | ------------------ |
| `task-build` | primary | Orquestra pipelines completas |
| `task-planner` | subagent | Planeja tasks antes da implementação |
| `dev` | subagent | Implementa código |
| `code-review` | subagent | Revisa código |
| `git-commit` | subagent | Cria commits semânticos |

> Prompts dos 5 agentes reforçados em 19–21/08/2026 (`58fc4ea`, `609d579`, `68e2b11`, `825294a`, `5a1bf2b`) — detalhes em `docs/MULTI_AGENT_ORCHESTRATION.md`.
>
> **Nota**: `customize-opencode` é built-in do opencode (sem diretório em skills/)
>
> **Skills obrigatórias**: `executing-plans`, `systematic-debugging`, `verification-before-completion`, `plan-reviewer` — carregadas automaticamente pelo agent `task-build`.
>
> **Regra**: Code review é **obrigatório** antes de cada commit (individual + consolidado).

Subagentes: `git-commit`, `code-review`, `task-planner`, `dev`, `task-build` (prompts em `.config/opencode/agents/`).
Lista completa: `opencode.json` permission.skill.

---

## Referência

> **Fonte canônica**: o `AGENTS.md` documenta o fluxo completo do OpenTunnel
> (contrato de invocação, ordem de boot, handoffs e cleanup). Esta seção resume o uso.

### `run-opentunnel.sh`

Launcher canônico do canal OpenTunnel (service mode do OpenCode 2), executado **dentro do proot** (`proot-distro login ubuntu --shared-tmp`). Contrato de invocação: `exec` — nunca `bash -c` sem `exec`.

Variáveis (via `.env` ou env var):

| Variável | Default | Descrição |
| --- | --- | --- |
| `OPENCODE_BIN` | `opencode2-latest` | Binário do OpenCode 2 (canal `latest` tem o subcomando `service`) |
| `OPENCODE_TUNNEL_SECRET_DIR` | `/root/.local/share/opencode-tunnel` | Segredos, route, status e log do launcher (fora do repo, `600`) |
| `OPENCODE_TUNNEL_DB` | `$SECRET_DIR/opencode.db` | DB isolado por invocação (`OPENCODE_DB` do daemon) |

A `RENDER_API_KEY` é lida preferencialmente do arquivo dedicado `$OPENCODE_TUNNEL_SECRET_DIR/render-api-key` (`600`, chave crua em uma linha — rotação = editar esse arquivo); fallback: `/root/.bashrc`/`/root/.profile`. Aspas externas **casadas** copiadas dos rc para o arquivo dedicado são removidas na extração (só-aspas = ausente).

### `bin/opencode-tunnel.sh`

Wrapper Termux fire-and-forget: valida pré-requisitos, remove handoffs de execuções anteriores (evita falso-verde), adquiri wake lock, sobe o proot com o launcher (`disown` + PID file), espera os 3 handoffs (até 90s, modo `600`) em paths fixos (`$PREFIX/tmp/opencode_tunnel_{url,pair,password}.txt`) e entrega a notificação local — o botão "Copiar senha" lê o handoff no toque; a senha TAMBÉM vai no corpo da notificação ntfy (tópico aleatório = credencial — decisão 07/12/2026, ver `run-opentunnel.sh`).

Variáveis (via `.env` ou env var):

| Variável | Default | Descrição |
| --- | --- | --- |
| `PID_FILE` | `$PREFIX/tmp/opencode_tunnel.pid` | PID do processo proot |
| `LOG_FILE` | `$PREFIX/tmp/opencode_tunnel.log` | Log da execução no proot |
| `PROJECT_DIR` | diretório do script | Projeto exibido no log de inicialização (informativo) |

### `bin/opencode-tunnel-stop.sh`

Stop canônico, em dois shells: a parada canônica (`service stop`) e a varredura de residuais rodam DENTRO do proot (o SIGTERM no PID do proot não propaga para o launcher interno); o cleanup dos artefatos compartilhados (`service.json`, handoffs, PID file) roda no Termux. Kill zombie-aware (`kill -0` + `is_zombie()` + `kill_graceful`: SIGTERM → espera → SIGKILL) e `stty sane` no fim. Route e identidade são preservadas (URL estável); `--purge-identity` remove a identidade dentro do proot.

Variáveis (via `.env` ou env var):

| Variável | Default | Descrição |
| --- | --- | --- |
| `OPENCODE_BIN` | `opencode2-latest` | Binário usado no `service stop` |
| `PID_FILE` | `$PREFIX/tmp/opencode_tunnel.pid` | PID do processo proot |
| `LOG_FILE` | `$PREFIX/tmp/opencode_tunnel.log` | Log da execução no proot |

### `bin/limpar-opencode.sh`

Limpeza manual do DB/cache do OpenCode 2 — uso: `limpar-opencode.sh [--yes] [--force-live-db]`.
Não existe subcomando `db` no CLI atual: a limpeza é por REMOÇÃO DO ARQUIVO, com o serviço
parado antes (`service stop`), o `service.json` removido e o teste funcional via `stats`
(que autostarta o serviço — o trap remove o `service.json` de novo). Preserva
`auth.json`/`account.json`, o config versionado, `~/.cache/opencode` e `/tmp/opencode/`.
Gate fail-closed (rc=1) com servidor em produção segurando o DB — só `--force-live-db` assume o risco.

Variáveis (via `.env` ou env var):

| Variável | Default | Descrição |
| --- | --- | --- |
| `OPENCODE_BIN` | `opencode2-latest` | Binário do OpenCode 2 (`service` só existe a partir da versão 2) |
| `OPENCODE_BACKUP_FILE` | — | Caminho do backup citado no relatório (override) |
| `LIMPAR_SNAPSHOTS` | `0` | `1` = também remove os snapshots |
| `OPENCODE_DB` | — | DB efetivo quando exportado dentro do proot (maior precedência: vence o `OPENCODE_TUNNEL_DB`) |
| `OPENCODE_TUNNEL_DB` | — | Lido do `.env` do repo; define o DB alvo quando o túnel compartilha o DB (default: DB padrão) |

### `bin/opencode-update.sh`

Atualiza o OpenCode V2 para a versão `@latest` do npm — uso:
`opencode-update.sh [--check] [--yes]`. O `/update` do TUI **não funciona dentro
do proot**; o script roda `npm install @opencode/cli@$LATEST @opencode/cli-linux-arm64@$LATEST`
(versão resolvida por `latest_version()` — não `@latest` independente) no prefixo do V2
(o symlink `/usr/local/bin/opencode2-latest` permanece válido após o
update) e re-executa dentro do proot quando invocado do Termux. Verifica a versão
efetiva do binário após instalar e grava a versão **instalada** (nunca a do registry)
em `.config/opencode/opencode-version.txt`. Reinicie o túnel depois
(`opencode_tunnel_stop && opencode_tunnel`). `--check` só reporta, sem instalar.
O `npm install` usa `--force --ignore-scripts` e pina a **mesma versão resolvida** nos
dois pacotes (não `@latest` independente); o postinstall roda **manualmente** com
`.termux-os-linux-shim.cjs` (o npm do Termux é android dentro do proot e rejeitaria o
pacote com `EBADPLATFORM`; o npm 11 tem o gate `allowScripts`). Se o postinstall falhar,
a instalação pode ficar sem binário — rodar `opencode_update` de novo **repara**.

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

### `shell/aliases.sh`

Define os aliases `opencode_tunnel`, `opencode_tunnel_stop`, `termux_ssh`, `termux_ssh_stop`, `limpar_opencode` e `opencode_update`.

---

## NVIDIA NIM — Modelos gratuitos

O OpenCode suporta [NVIDIA NIM](https://build.nvidia.com) como provedor de inferência com **tier gratuito** (sem billing por token, ~40 requests/minuto).

### Configuração rápida

1. Obtenha uma API key em [build.nvidia.com](https://build.nvidia.com) (conta gratuita)

2. No OpenCode, use o comando `/connect`:

   ```text
   /connect nvidia
   ```

3. Ou configure manualmente em `opencode.json` do seu projeto:

   ```json
   {
     "$schema": "https://opencode.ai/config.json",
     "provider": {
       "nvidia": {
         "options": {
           "baseURL": "https://integrate.api.nvidia.com/v1"
         }
       }
     }
   }
   ```

4. Defina a variável de ambiente (dentro do proot):

   ```bash
   export NVIDIA_API_KEY="nvapi-xxx..."
   ```

### Modelos populares (gratuitos)

| Modelo | Descrição |
| --- | --- |
| `meta/llama-3.1-70b-instruct` | Geral, bom custo-benefício |
| `nvidia/nemotron-70b-instruct` | Instruções complexas |
| `deepseek/deepseek-v4-flash` | Rápido, respostas curtas |

---

## FAQ

| Pergunta | Resposta |
| --- | --- |
| Como saber a URL atual? | Na inicialização ela aparece no terminal e chega por ntfy.sh. Depois, `cat $PREFIX/tmp/opencode_tunnel_url.txt` — a URL é estável entre execuções. |
| O que é `--shared-tmp`? | Faz o `/tmp` do proot compartilhar o mesmo diretório do Termux nativo (`$PREFIX/tmp`), permitindo que o wrapper leia os handoffs. |
| `termux-wake-lock` falha? | Instale `termux-api` (F-Droid) ou ignore — o wake lock não é estritamente necessário. |
| O túnel caiu e não sobe de novo? | `opencode_tunnel_stop` primeiro, depois `opencode_tunnel` novamente (o stop é zombie-aware e limpa residuais por padrão). |
| Preciso instalar algum túnel externo? | Não — o túnel é o service mode do próprio CLI (OpenTunnel). |
| A senha vai na notificação ntfy? | **Sim** — a notificação traz URL + senha **e o pairing link** no corpo (one-time, expira ~5 min — útil se lido imediatamente; se expirar, re-rodar `opencode_tunnel` respondendo S; tópico aleatório = credencial). O handoff local segue como fallback. |
| Como limpar o DB/cache do opencode? | `limpar_opencode` (ou `bin/limpar-opencode.sh`) — para o serviço, remove o arquivo do DB e preserva auth/config/cache. Veja a seção [Referência](#referência). |
| Como atualizar o OpenCode V2? | O `/update` do TUI **não funciona dentro do proot** — use `opencode_update` (ou `bin/opencode-update.sh`). Ele instala a versão mais recente **resolvida** do registry (pin `@$LATEST` nos dois pacotes) no prefixo do V2, verifica a versão efetiva do binário e grava em `.config/opencode/opencode-version.txt`. Depois reinicie o túnel (`opencode_tunnel_stop && opencode_tunnel`). `--check` só reporta, sem instalar. |
| Preciso de API key da Anthropic? | Não necessariamente — use NVIDIA NIM (gratuito), OpenAI, ou outros provedores via `/connect`. Veja a seção [NVIDIA NIM](#nvidia-nim--modelos-gratuitos). |
| Como usar NVIDIA NIM (gratuito)? | Obtenha API key em build.nvidia.com, use `/connect nvidia` no OpenCode ou configure `provider.nvidia` em `opencode.json`. |
| Posso usar outros provedores além da Anthropic? | Sim — OpenCode suporta OpenAI, Google Gemini, NVIDIA NIM, e outros via `/connect`. Configure o provider em `opencode.json`. |
| Como mudar de modelo? | Na interface web do serviço, use o seletor de modelo. Ou edite `opencode.json` → campo `model`. |
| Como acessar os arquivos do Termux via SSH? | Instale `openssh`, configure senha com `passwd`, rode `termux_ssh`. Conecte com Termius na porta 8022. |
| O SSH funciona com SFTP? | Sim — use o Termius ou qualquer cliente SFTP com as mesmas credenciais (IP, porta 8022, root, senha). |
| Preciso de IP fixo? | Não — o script detecta o IP automaticamente e envia via notificação push. |
