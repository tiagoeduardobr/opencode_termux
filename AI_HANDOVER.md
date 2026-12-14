# AI_HANDOVER — 2026-08-17

> Snapshot auto-contido da sessão. Criado antes da exclusão da DB do OpenCode
> (`~/.local/share/opencode/opencode.db`, ~856MB + WAL 279MB) para preservar
> contexto para agentes futuros que não terão acesso ao histórico.

## Estado corrente (pointer)

Este arquivo permanece como **snapshot de agosto/2026** (não é mantido) — o
estado vigente do OpenCode/device está em `AGENTS.md` (seção "Dependências"),
`docs/opencode-v2-migration-notes.md` (registro completo da migração V2, §1–§12.15)
e `docs/decisions/ADR-010-migracao-opencode-v2-ga.md` (decisão da migração — completa
a T22/T23 do plano `.opencode/plans/20261022_1023_migracao-opencode-2.0.md`, que pedia
aqui um bloco "Migração V2" datado + link ao ADR-010; registrado por pointer para não
reescrever o snapshot).

> Registrado em 13/12/2026 — ver `docs/decisions/README.md` para o índice de ADRs.

## Propósito

Preservar contexto de sessão para agentes futuros. O OpenCode DB cresceu demais
(~856MB + WAL 279MB) e causa o erro "Question request not found". O usuário pretende
excluir a DB — este documento garante que o contexto da sessão não se perca.

## Estado do Repositório

> **⚠️ Snapshot histórico — não é o estado corrente.** Os dados abaixo
> registram o estado no momento da criação deste documento e de suas
> atualizações pontuais (agosto/2026) e **não são mantidos continuamente**.
> A versão vigente do OpenCode está em `AGENTS.md` (seção "Dependências"),
> `docs/MULTI_AGENT_ORCHESTRATION.md` (cabeçalho "Versão do sistema") e em
> `.config/opencode/opencode-version.txt`.

- Branch: `main` em commit `3497e95`
- Sincronizado com `origin/main`
- Working tree limpo (sem alterações pendentes)
- OpenCode versão: a do snapshot original permanece no histórico do git
  (`git log -- AI_HANDOVER.md`); a vigente está em `AGENTS.md`
- Device: Poco X7 Pro, Android 14, MIUI HyperOS, Termux

## Sessão de 2026-08-14 — Melhoria do Stop Script

### Problema

O stop script original matava apenas o PID do proot via PID_FILE. Processos
órfãos (launcher interno e processos filhos do túnel) sobreviviam à morte do
proot — o SIGTERM no PID do proot NÃO propaga para o launcher interno. Processos
zumbis `<defunct>` não morriam com `kill` comum.

### Solução (commit dc4f00a)

Reescrita do stop script (32→140 linhas) com:

1. Carregamento de `.env` via `$SCRIPT_DIR` com defaults
2. Helpers `is_zombie()` e `kill_graceful()` (SIGTERM → 3×1s → SIGKILL, zombie-aware)
3. Limpeza de órfãos que roda **sempre** (mesmo sem PID_FILE):
   - Fase A: SIGTERM em todos os processos alvo
   - Espera 3×1s (zombie-aware, dedup com `sort -n | uniq`)
   - Fase B: SIGKILL nos sobreviventes
   - Alvos: processos do túnel e da porta do serviço, identificados por PID file e varredura dentro do proot
4. **NUNCA** `pkill -f` com padrão amplo de nome do serviço (risco de matar sessão TUI em outro terminal)
5. Verificação final: zumbis → INFO (reap pelo init), vivos → WARN com `ps`
6. Cleanup: PID file, notify file, log, `stty sane`, `termux-wake-unlock`

> A metodologia desta sessão foi preservada no stop canônico do OpenCode 2
> (`bin/opencode-tunnel-stop.sh`) e está registrada no ADR-009.

### Validação no Device (4 cenários)

1. Stop normal (service rodando)
2. Reprodução do bug real (`kill -9` do proot, verificando limpeza de órfãos)
3. Dry run (sem serviço ativo)
4. Stop sem PID file (varredura de órfãos roda por padrão)

## Arquitetura dos Scripts

| Script | Local | Função |
| -------- | ------- | -------- |
| `bin/opencode-tunnel.sh` | Host Termux | Manager fire-and-forget: sobe proot + launcher, espera handoffs e notifica |
| `run-opentunnel.sh` | Dentro do proot | Service mode: `service start` + `pair --remote --yes` + notificação ntfy |
| `bin/opencode-tunnel-stop.sh` | Host Termux | Stop canônico: `service stop` + limpeza zombie-aware de órfãos |
| `bin/limpar-opencode.sh` | Host Termux | Limpeza manual do DB/cache do OpenCode (por remoção do arquivo) |
| `bin/opencode-update.sh` | Host Termux (re-exec no proot) | Atualiza o OpenCode V2 via npm no prefixo do Termux (o `/update` do TUI não funciona no proot) |
| `bin/termux-ssh.sh` | Host Termux | Inicia sshd para acesso remoto |
| `bin/termux-ssh-stop.sh` | Host Termux | Para sshd |

## Convenções Importantes do Projeto

- **Shebang Termux**: `#!/data/data/com.termux/files/usr/bin/bash` (não `/bin/bash`)
- **Shebang proot**: `#!/usr/bin/env bash`
- **`--shared-tmp`**: mapeia `/tmp` do proot para `$PREFIX/tmp` do Termux (essencial para handoff de URL)
- **Fire-and-forget**: `disown` + PID file — opencode tem bug onde Ctrl+C não termina (#21505)
- **`kill -0` + `is_zombie()`**: `kill -0` retorna 0 para zumbis — não é teste suficiente de vida; stop script combina com `is_zombie()`
- **`stty sane`**: reset de terminal pós-proot (quirk Termux)
- **proot não expõe interfaces de rede**: binds explícitos em todas as interfaces falham dentro do proot (o daemon não consegue enumerar as interfaces do device); o service mode escuta no default (`127.0.0.1`)
- **`.env` loading**: scripts carregam de `$SCRIPT_DIR` (raiz do repo), não do CWD
- **`termux-notification-remove` removido**: causava abertura de config de bateria em MIUI/Xiaomi
- **`pkill -f` com padrão amplo de nome NUNCA**: risco de matar sessão TUI em outro terminal
- **`permission.task`**: funciona via `opencode.json`, NÃO no frontmatter .md dos agentes

## Decisões Documentadas

- Ver `docs/decisions/` (ADR-001 a ADR-008, mais ADR-009 se já criado)

> **[13/12/2026:** hoje existem **ADR-001 a ADR-010** + índice `docs/decisions/README.md` (a migração V2 é o ADR-010, com backfill 12/12/2026).]

- Ver `docs/MULTI_AGENT_ORCHESTRATION.md` para orquestração completa

## Pendências / Conhecimento Útil

- **DB do OpenCode**: para excluir, `rm ~/.local/share/opencode/opencode.db ~/.local/share/opencode/opencode.db-wal ~/.local/share/opencode/opencode.db-shm`

> **[13/12/2026:** superado — hoje o caminho canônico é o alias `limpar_opencode` (`bin/limpar-opencode.sh`) — para o serviço (fail-closed se em execução), remove o DB EFETIVO (`OPENCODE_DB` > `OPENCODE_TUNNEL_DB` > padrão), recria vazio via `stats`; ver AGENTS.md.]

- **Recriar contexto do stop script**: plano detalhado `20260814_1142_stop-script-zombies.md` (removido do working tree; histórico no git — `git log -- .opencode/plans/`)
- **Testes integrados**: todos validados no device (4 cenários descritos acima)

## Sessão de 2026-08-17 — Upgrades Sequenciais do OpenCode (histórico no git)

### Resumo

Cadeia de upgrades do OpenCode (CLI + plugin) realizados ao longo de múltiplas
sessões, cada um seguindo o mesmo pipeline: branch → npm install →
plugin bump + docs → commit → merge direto (fast-forward). A tabela de commits e versões
desse período permanece no histórico do git (`git log -- AI_HANDOVER.md`); com
o cutover para o OpenCode 2 (service mode), a fonte da versão vigente passou a
ser `.config/opencode/opencode-version.txt`.

### Decisões de Workflow (vigentes)

> **[13/12/2026:** superado — hoje os merges em main são `--no-ff` com branch PRESERVADA (nunca deletada); "usuário nunca quer PRs" continua valendo; evidência: `git log --merges` (commits de merge) e branches mescladas preservadas localmente; política documentada em AGENTS.md (Registro de Mudanças Recentes).]

- **Merge direto sempre**: usuário nunca quer PRs — merges são fast-forward
- **Pattern de upgrade**: branch `feature/upgrade-opencode-X-Y-Z` → npm install → dev edita → git-commit commit + merge + delete branch
- **Permission.task**: não funciona em frontmatter .md (parser ignora); usar `opencode.json` (documentado em 9.6.3 de MULTI_AGENT_ORCHESTRATION.md)
- **subagent_depth=0**: subagentes isolados por padrão (OpenCode 2)

## Sessão de 2026-08-17 — Ajustes de Coerência Documental e Agentes

### Resumo

Correção de inconsistências documentais e ajustes nos agentes do sistema multi-agente.

### Mudanças Implementadas

| Commit | Descrição |
| -------- | ----------- |
| `19676cf` | 23 inconsistências corrigidas em 5 arquivos (AGENTS.md, MULTI_AGENT_ORCHESTRATION.md, doc de contexto da sessão — excluída, histórico no git —, README.md, ADR-005) |
| `ba0df7f` | MULTI_AGENT_ORCHESTRATION.md: skill count 49→50, nova seção 4.5 "Como Adicionar Skills a um Projeto" |
| `a83ec74` | task-planner.md: detecção obrigatória de skills por tecnologia (17 stacks mapeadas) |
| `3497e95` | dev.md: regra explícita "NUNCA sugerir commit" — task-build controla momento |

### Detalhes por Mudança

#### Coerência Documental (19676cf)

- ADR-005: plan-reviewer invocado via code-review, timeouts corrigidos
- MULTI_AGENT_ORCHESTRATION.md seção 2.1: plan-reviewer, code review, revisão consolidada
- AGENTS.md: steps 0-8, melhorias atualizadas, referências quebradas corrigidas
- Doc de contexto da sessão (excluída; histórico no git): data 10/07/2026, 7 mudanças documentadas
- README.md: 50 skills, plan-reviewer, code review, aritmética corrigida

#### task-planner.md — Skills por Tecnologia (a83ec74)

17 stacks mapeados com skills obrigatórios:

| Tecnologia | Skills Obrigatórios |
| ------------ | --------------------- |
| React Native | `react-native-best-practices` |
| Expo | `expo-*` (conforme módulo) |
| Python | `python-pro` |
| FastAPI | `fastapi-expert` |
| PostgreSQL | `postgres-pro`, `sql-pro` |
| Terraform | `terraform-engineer` |
| Kubernetes | `devops-engineer` |
| AWS/Azure/GCP | `cloud-architect` |
| Frontend Web | `frontend-complete`, `code-architecture-tailwind-v4-best-practices` |
| React | `javascript-typescript` |
| Data Science | `data-science-expert` |
| Monitoring | `monitoring-expert` |
| Security | `security-reviewer`, `secure-code-guardian`, `api-security-best-practices` |
| Architecture | `architecture-designer`, `microservices-architect` |
| SRE | `sre-engineer` |
| Git | `using-git-worktrees` |

Regra: skills de tecnologia são OBRIGATÓRIOS mesmo que task-build indique outros.

#### dev.md — Não Sugerir Commit (3497e95)

Adicionada seção `### Commit` nas Regras do dev.md:

```markdown
### Commit
- NUNCA sugerir ou iniciar commit — task-build decide o momento correto
- NUNCA mencionar "pronto para commit" ou "commitar agora"
- Retornar apenas "Pronto para review" ou "Precisa de ajustes"
```

## Sessão de 2026-08-17 — SSH/SFTP Access para Termux

### Resumo

Implementação de scripts para acesso SSH/SFTP ao Termux via Termius, com notificação push ntfy.sh incluindo botão de copiar.

### Contexto

Usuário queria acessar arquivos do Termux remotamente via SFTP. Pesquisou sobre opções (JuiceSSH, Termius) e escolheu Termius. Pedeu para criar script que:

- Inicia sshd se não estiver rodando
- Detecta IP do dispositivo
- Envia notificação ntfy push com comando SSH formatado (botão copiar via `copy` action do ntfy)
- Envia notificação local Termux com botão copiar

### Descoberta Importante

ntfy.sh suporta **action type `copy`** via header `Actions: copy, <label>, <value>` — copia valor para o clipboard do Android. Isso permite que o usuário copie o comando SSH com um toque na notificação.

### Arquivos Criados

| Arquivo | Descrição |
| --- | --- |
| `bin/termux-ssh.sh` | Script principal: inicia sshd, detecta IP, envia notificações (ntfy + Termux local) |
| `bin/termux-ssh-stop.sh` | Script de parada: graceful kill → force kill → cleanup |
| `docs/termux/ssh-sftp-access.md` | Documentação de referência SSH/SFTP |

### Arquivos Modificados

| Arquivo | Mudança |
| --- | --- |
| `shell/aliases.sh` | Adicionados aliases `termux_ssh` e `termux_ssh_stop` |
| `.env` | Adicionada variável `SSH_PORT=8022` |
| `.env.example` | Adicionada variável `SSH_PORT=8022` |
| `AGENTS.md` | Seção SSH em scripts, docs e comandos úteis |
| `README.md` | Estrutura, seção SSH/SFTP, referência dos scripts, 3 perguntas FAQ |

### Commits

| Commit | Descrição |
| --- | --- |
| `b5b6e7f` | `feat: add SSH/SFTP access scripts for remote Termux file management` |
| `f733ba4` | `docs: update AI_HANDOVER.md with SSH/SFTP session context` |
| `4f3884c` | `fix: sshd port flag, stop script env loading, agents comment` |
| `6e9968e` | `fix: sshd foreground mode for correct PID tracking` |
| `1a32670` | `fix: add disown, quote PID, remove invalid --delete flag` |

Todos os commits foram push para `main → origin/main`.

### Issues Encontrados e Corrigidos (Code Review)

| # | Severidade | Issue | Fix | Commit |
| --- | --- | --- | --- | --- |
| 1 | Crítico | `sshd` sem flag `-p` — porta do `.env` ignorada | `sshd -D -p "$SSH_PORT" &` | `4f3884c` |
| 2 | Importante | `termux-ssh-stop.sh` não carregava `.env` | Adicionado `SCRIPT_DIR` + source `.env` | `4f3884c` |
| 3 | Menor | AGENTS.md comment desatualizado | Comentário atualizado com 6 aliases | `4f3884c` |
| 4 | Crítico | PID tracking quebrado — `sshd` sem `-D` e `&` | `sshd -D -p "$SSH_PORT" &` (foreground mode) | `6e9968e` |
| 5 | Importante | Stop script sem validação de PID vazio | Adicionada validação `if [ -z "$PID" ]` | `6e9968e` |
| 6 | Menor | `disown` ausente — sshd podia morrer com SIGHUP | Adicionado `disown` após background | `1a32670` |
| 7 | Menor | `echo $!` sem quotes | `echo "$SSHD_PID"` | `1a32670` |
| 8 | Menor | `--delete` pode não existir no `termux-notification` | Substituído por comentário | `1a32670` |

### Padrões do Projeto Confirmados

- Shebang Termux: `#!/data/data/com.termux/files/usr/bin/bash`
- `[INFO]`/`[ERROR]`/`[OK]` messages (sem cores)
- `.env` loading via `$SCRIPT_DIR` com `set -a; source ...; set +a`
- PID file pattern com `kill -0`
- `termux-notification` com `--id`, `--ongoing`, `--button1`/`--button2`
- Stop script: graceful kill → 3×1s wait → force kill → cleanup
- `sshd -D` para foreground mode (PID tracking correto)
- `disown` para proteger processos background contra SIGHUP
- ntfy push: `curl -s -d "..." "https://ntfy.sh/$NTFY_TOPIC" >/dev/null 2>&1 || true`

### Uso

```bash
termux_ssh          # inicia sshd + notifica IP
termux_ssh_stop     # para sshd
```

Porta padrão: 8022. Autenticação via senha (`passwd`).

---

*Documento gerado em 2026-08-17. Atualizar após mudanças significativas no repositório.*

> **[13/12/2026:** manutenção corrente limitada à seção "Estado corrente (pointer)" no topo; o restante permanece snapshot de agosto/2026.]
