#!/usr/bin/env bash
# Launcher do canal OpenTunnel (service mode) do OpenCode V2.
#
# EXECUTADO DENTRO DO proot (Termux -> proot-distro login ubuntu --shared-tmp).
# Contrato de invocacao (wrapper Termux, T15): o launcher e chamado via `exec`
# — nunca `bash -c` sem `exec`:
#
#   proot-distro login ubuntu --shared-tmp -- \
#     bash -c 'cd "$1" && exec ./run-opentunnel.sh' _ "$REPO_DIR"
#
# O `exec` substitui o bash do proot pelo launcher: nenhum processo orfao fica
# entre o proot e o daemon. Dentro do proot, /tmp e o $PREFIX/tmp do Termux
# (via --shared-tmp) — e por isso que os handoffs sao gravados em /tmp.
set -euo pipefail

# Todo arquivo criado pelo launcher nasce em modo 600 (e os diretorios em 700):
# sem janela de criacao em modo 644 para os arquivos de segredo (FIND-011).
umask 077

# ---------------------------------------------------------------------------
# Configuracao
# ---------------------------------------------------------------------------

# Raiz do repo (path absoluto). O launcher vive na raiz do repo.
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# .env do repo (SCRIPT_DIR): o proot-distro login NÃO propaga o ambiente do
# Termux (fato medido 08/12/2026 — OPENCODE_TEST não atravessou). Restaura a
# convenção do repo: scripts carregam .env de $SCRIPT_DIR.
# SC1091 intencional: o .env é opcional e específico do device (não existe em clone novo) — fora da análise estática.
# OPENCODE_SKIP_PAIR é a exceção: a decisão interativa do wrapper chega
# EXPLICITAMENTE pela linha do proot (env OPENCODE_SKIP_PAIR=...) e NÃO vem do
# .env — o guard abaixo restaura o valor recebido após o source.
if [ -n "${OPENCODE_SKIP_PAIR+x}" ]; then
    _open_skip_pair_prev="$OPENCODE_SKIP_PAIR"
fi
# shellcheck disable=SC1091
if [ -f "$SCRIPT_DIR/.env" ]; then set -a; . "$SCRIPT_DIR/.env"; set +a; fi
if [ -n "${_open_skip_pair_prev+x}" ]; then
    OPENCODE_SKIP_PAIR="$_open_skip_pair_prev"
else
    unset OPENCODE_SKIP_PAIR
fi
unset _open_skip_pair_prev

# Binario do V2: o default e o canal `latest` (`opencode2-latest`), que possui
# o subcomando `service` exigido pelo service mode deste launcher.
# Definido DEPOIS do .env (FIND-001): um OPENCODE_BIN no .env vence o default,
# na mesma ordem do bin/opencode-tunnel-stop.sh, que carrega o .env antes.
OPENCODE_BIN="${OPENCODE_BIN:-opencode2-latest}"

# O daemon do service mode faz process.chdir($HOME) -> cwd /root -> o
# opencode.json do projeto NUNCA e descoberto sozinho. OPENCODE_CONFIG precisa
# de path ABSOLUTO. Ex.: /root/Projetos/opencode_termux/opencode.json
OPENCODE_CONFIG="$SCRIPT_DIR/opencode.json"

# Segredo do servidor: gerado e persistido FORA do repo (recuperavel).
# NUNCA vem do .env, nem de OPENCODE_PASSWORD / OPENCODE_SERVER_PASSWORD
# (ambos ignorados em service mode).
# O arquivo de saida bruta do `pair` mora aqui tambem (fora do repo, 600).
SECRET_DIR="${OPENCODE_TUNNEL_SECRET_DIR:-/root/.local/share/opencode-tunnel}"
SECRET_PASSWORD_FILE="$SECRET_DIR/password"
PAIR_OUTPUT_FILE="$SECRET_DIR/pair-output.txt"
SERVICE_START_FILE="$SECRET_DIR/service-start.txt"
LAUNCHER_LOG_FILE="$SECRET_DIR/launcher.log"
LOCK_FILE="$SECRET_DIR/launcher.lock"
# Route do OpenTunnel persistida FORA do repo (600): o cleanup remove o
# service.json (que guarda a senha em texto claro — FIND-010), mas a route
# precisa sobreviver para a URL publica nao mudar entre execucoes (FIND-005).
ROUTE_FILE="$SECRET_DIR/route"
# Config do USUARIO (port/cors/hostname/env) persistida FORA do repo (600):
# o cleanup remove o `service.json` (que guarda a senha em texto claro —
# FIND-010), entao sem esta copia as chaves do usuario nao sobreviveriam ao
# fim da execucao — a proxima volta ao default 49374 (FIND-002).
SERVICE_CONFIG_FILE="$SECRET_DIR/service-config.json"
# Status consultavel APOS o launcher encerrar (FIND-015): o `warn` sozinho
# degrada o MCP `render` em silencio. Nao e removido no cleanup.
STATUS_FILE="$SECRET_DIR/status.txt"
# RENDER_API_KEY em arquivo DEDICADO fora do repo (600, chave CRUA em UMA
# linha — sem `export`, sem aspas). Criado e mantido pelo USUARIO: o launcher
# NUNCA o cria, move nem apaga (nenhuma migracao automatica dos shell rc).
RENDER_KEY_FILE="$SECRET_DIR/render-api-key"

# DB ISOLADO por invocacao: sem OPENCODE_DB, o daemon do service
# mode do V2 resolve `~/.local/share/opencode/opencode.db` — o DB padrao
# compartilhado — e pode migrar/escrever fora do isolamento por invocacao que
# este launcher garante.
# O path e isolado por invocacao (default isolado por invocacao; override de `OPENCODE_TUNNEL_DB` via `.env` de $SCRIPT_DIR, carregado no startup acima — ex.: DB padrao para compartilhar sessoes).
SERVICE_DB="${OPENCODE_TUNNEL_DB:-$SECRET_DIR/opencode.db}"

# Log do proprio V2: o CLI do V2 loga o proprio argv em
# `~/.local/share/opencode/log/opencode.log` (modo 644 por padrao) — e
# `service set <chave> <valor>` vaza o VALOR nesse log (FIND-002).
# Endurecer o modo e MITIGACAO, nao correcao: o CLI sempre loga o argv.
V2_LOG_DIR="$HOME/.local/share/opencode/log"
V2_LOG_FILE="$V2_LOG_DIR/opencode.log"

# service.json do V2 (schema ESTRITO). Fica DENTRO do repo (symlink global) e
# guarda a senha em texto claro — o cleanup o remove (FIND-010). A variavel e
# definida AQUI (antes do uso) porque o status do RENDER_API_KEY precisa ler
# o valor EFETIVO de `env.RENDER_API_KEY` DELE (FIND-004 da 9a revisao).
SERVICE_JSON_FILE="$HOME/.config/opencode/service.json"

# ---------------------------------------------------------------------------
# Guarda de integridade do config global (FIND-016)
# ---------------------------------------------------------------------------
#
# O config global (`~/.config/opencode/opencode.jsonc`) e VERSIONADO no repo e
# guarda a RENDER_API_KEY como PLACEHOLDER (`{env:RENDER_API_KEY}`). Um
# REESCRITOR externo pode gravar ali o valor RESOLVIDO em texto claro — e um
# `git add -A` passaria a versionar o segredo (a chave NUNCA foi commitada:
# `git log --all -S` vazio).
#
# MEDIDO: as 5 chamadas do launcher (`service set password`,
# `service set env`, `service set remote true`, `service start`,
# `pair --remote --yes`) NAO reescrevem o config global — o hash ficou
# INALTERADO em todas (probe com HOME isolado, `~/.config/opencode` como
# symlink e OPENCODE_CONFIG absoluto). O culpado medido foi uma sessao
# interativa (run=034b6fc9): `edit` + `formatting file=/root/.config/opencode/opencode.jsonc`
# em 2026-11-16T19:27:37.584Z (= mtime 16/11/2026 16:27:37 local).
#
# A protecao e FAIL-CLOSED e independe do culpado: o launcher registra o hash
# e uma copia byte-exata do conteudo ORIGINAL antes da secao critica e, no fim
# (e no cleanup), verifica se o config global passou a conter a chave em
# claro — nesse caso o conteudo ORIGINAL e restaurado e o launcher ABORTA
# (exit != 0). A chave NUNCA e impressa (nem no log, nem no stdout).
GLOBAL_CONFIG_FILE="$HOME/.config/opencode/opencode.jsonc"
GLOBAL_CONFIG_BACKUP=""
GLOBAL_CONFIG_HASH_BEFORE=""
GLOBAL_CONFIG_MODE=""

# Handoffs de nomes FIXOS (dentro do proot, /tmp == $PREFIX/tmp do Termux).
HANDOFF_URL="/tmp/opencode_tunnel_url.txt"
HANDOFF_PAIR="/tmp/opencode_tunnel_pair.txt"
HANDOFF_PASSWORD="/tmp/opencode_tunnel_password.txt"

# Origem EXPLICITA do RENDER_API_KEY: o launcher roda dentro do proot, onde o
# shell do Termux NAO e carregado.
#
# Proveniencia (11/12/2026): o arquivo dedicado ($RENDER_KEY_FILE, fora do
# repo, 600) e a origem PREFERENCIAL — a rotacao da chave vira "editar 1
# arquivo". Os shell rc (/root/.bashrc, /root/.profile) sao sourced em TODO
# shell interativo, enquanto o arquivo dedicado so o launcher le; os rc files
# PERMANECEM como fallback porque tambem resolvem o placeholder
# `{env:RENDER_API_KEY}` do config global para shells interativos (TUI direto
# no terminal) — NAO remove-los.
RENDER_KEY_FILES=("$RENDER_KEY_FILE" "/root/.bashrc" "/root/.profile")

# Porta do service mode: default do canal `latest` = 49374.
DEFAULT_SERVICE_PORT="49374"

# Estado controlado pelo launcher (usado pelo trap).
STARTED_DAEMON_PID=""
DAEMON_PID_BEFORE=""
SHUTDOWN_REQUESTED="false"
SLEEP_PID=""
RENDER_API_KEY_STATUS="missing"
# O launcher escreveu/assumiu o service.json? O cleanup so remove o arquivo
# quando a posse e do launcher (FIND-001 da 11a revisao).
SERVICE_JSON_OWNED="false"

# ---------------------------------------------------------------------------
# Diretorio de segredos + log do launcher (600)
# ---------------------------------------------------------------------------

mkdir -p "$SECRET_DIR"
chmod 700 "$SECRET_DIR" 2>/dev/null || true
# O log e ACUMULADO (nao truncado): um launcher abortado por lock nao pode
# apagar o historico do launcher que esta rodando.
# MODO 600 ANTES do append (FIND-011): o redirect `>>` PRESERVA o modo do
# arquivo pre-existente — um log pre-existente em 644 receberia a linha em
# 644 (o `umask 077` so vale para arquivos NOVOS).
chmod 600 "$LAUNCHER_LOG_FILE" 2>/dev/null || true
printf '\n===== sessao %s =====\n' "$(date '+%d/%m/%Y:%H:%M:%S')" >> "$LAUNCHER_LOG_FILE"
chmod 600 "$LAUNCHER_LOG_FILE"

# ---------------------------------------------------------------------------
# Funcoes auxiliares
# ---------------------------------------------------------------------------

# O log do launcher e 600: ele nunca pode conter a senha nem o pairing link
# (FIND-013). As mensagens vao para o arquivo E para o stdout/stderr.
_log() {
    local level="$1"; shift
    local line
    line="$(printf '[%s] %s' "$level" "$*")"
    # MODO 600 ANTES do append (FIND-011): o redirect `>>` PRESERVA o modo do
    # arquivo pre-existente — o log do launcher nunca pode ficar legivel por
    # outros (ele nunca pode conter a senha nem o pairing link — FIND-013).
    chmod 600 "$LAUNCHER_LOG_FILE" 2>/dev/null || true
    printf '%s\n' "$line" >> "$LAUNCHER_LOG_FILE" 2>/dev/null || true
    printf '%s\n' "$line"
}

log_info() { _log INFO "$@"; }
log_warn() { _log WARN "$@" >&2; }
log_error() { _log ERROR "$@" >&2; }

# Escrita ATOMICA de arquivo de segredo (FIND-011).
#
# O redirect `>` TRUNCA o arquivo existente e PRESERVA o modo dele — um
# arquivo de segredo pre-existente em 644 continuaria 644 durante a escrita
# (o `umask 077` so vale para arquivos NOVOS). O padrao
# `escrever .tmp -> chmod 600 -> mv -f` garante o modo 600 no arquivo final
# (o `mv` substitui o inode) e nao deixa janela de leitura em 644.
#
# $1 = caminho do arquivo final; $2 = conteudo (o caller inclui o \n final
# quando o formato original o tinha).
write_secret() {  # $1=arquivo  $2=conteudo
    printf '%s' "$2" > "$1.tmp"; chmod 600 "$1.tmp"; mv -f "$1.tmp" "$1"
}

# ---------------------------------------------------------------------------
# Guarda de integridade do config global (FIND-016) — helpers
# ---------------------------------------------------------------------------

# Estado do config global: "<hash>|<cleartext yes|no|error>".
#
# A deteccao de chave em claro e ESTRUTURAL (nao compara com o valor
# conhecido): qualquer valor LITERAL de RENDER_API_KEY conta como vazamento —
# assim a guarda pega ate uma chave ROTACIONADA, e o launcher nao precisa ter
# o segredo em memoria para decidir. O valor NUNCA e impresso.
#
# Formas NAO-literal (OBS-N02) — placeholder `{env:...}`, referencia `${VAR}`,
# referencia `$VAR` e string vazia — NAO sao segredo em claro: o estado e
# "no" (limpo) e o launcher NAO aborta por causa delas.
#
# Falha de I/O (OBS-N07): o estado e "error" (FAIL-CLOSED) — nunca
# "ABSENT|no", que trataria um erro de leitura como "config ausente e limpo".
global_config_state() {
    python3 - "$GLOBAL_CONFIG_FILE" <<'PY'
import hashlib
import re
import sys

path = sys.argv[1]
try:
    with open(path, "rb") as handle:
        raw = handle.read()
except OSError:
    # FAIL-CLOSED (OBS-N07): erro de leitura NAO e "config ausente e limpo".
    print("ERROR|error")
    raise SystemExit


def is_literal_secret(value):
    """True SO para um SEGREDO LITERAL (chave em texto claro)."""
    if value == "":
        return False
    if re.fullmatch(r"\{env:[^}]*\}", value):
        return False
    if re.fullmatch(r"\$\{[A-Za-z_][A-Za-z0-9_]*\}", value):
        return False
    if re.fullmatch(r"\$[A-Za-z_][A-Za-z0-9_]*", value):
        return False
    return True


text = raw.decode("utf-8", errors="replace")
pattern = re.compile(r'"RENDER_API_KEY"\s*:\s*"((?:[^"\\]|\\.)*)"')
clear = "no"
for match in pattern.finditer(text):
    if is_literal_secret(match.group(1)):
        clear = "yes"
        break
print(f"{hashlib.sha256(raw).hexdigest()}|{clear}")
PY
}

# Path REAL do config global (OBS-06).
#
# Se o arquivo for um symlink, um `os.replace`/`mv -f` no path LITERAL
# substituiria o LINK por um arquivo regular (o `rename()` nao atravessa o
# symlink). A resolucao usa o `python3` (pre-condicao do launcher) e cai no
# path literal quando a resolucao falha — nunca aborta o launcher.
global_config_real_path() {
    local resolved
    resolved="$(python3 - "$GLOBAL_CONFIG_FILE" <<'PY'
import os
import sys

print(os.path.realpath(sys.argv[1]))
PY
)" || resolved=""
    [ -n "$resolved" ] || resolved="$GLOBAL_CONFIG_FILE"
    printf '%s' "$resolved"
}

# Reescreve SO a linha afetada: todo valor LITERAL de RENDER_API_KEY volta a
# ser o placeholder `{env:RENDER_API_KEY}`. O resto do arquivo (comentarios
# JSONC, ordem das chaves, formatacao, quebras de linha) e preservado byte a
# byte. Usado como FALLBACK quando nao ha copia original limpa (o arquivo ja
# estava contaminado quando o launcher comecou).
#
# Formas NAO-literal (OBS-N02) — `{env:...}`, `${VAR}`, `$VAR` e string vazia
# — NAO sao segredo em claro: ficam INTACTAS (o saneamento nao as toca).
#
# RETORNO (OBS-N07): o numero de SUBSTITUICOES EFETIVAS (nao de matches) —
# um valor que ja era o placeholder (ou uma referencia a variavel) NAO conta.
sanitize_global_config() {
    python3 - "$GLOBAL_CONFIG_FILE" <<'PY'
import os
import re
import sys

# OBS-06: resolve o symlink ANTES de escrever. Um `os.replace` no path
# LITERAL substituiria o LINK por um arquivo regular (o `rename()` nao
# atravessa o symlink) — o alvo real e preservado.
path = os.path.realpath(sys.argv[1])
try:
    with open(path, "rb") as handle:
        raw = handle.read()
    mode = os.stat(path).st_mode & 0o7777
except OSError:
    print(0)
    raise SystemExit


def is_literal_secret(value):
    """True SO para um SEGREDO LITERAL (chave em texto claro)."""
    if value == "":
        return False
    if re.fullmatch(r"\{env:[^}]*\}", value):
        return False
    if re.fullmatch(r"\$\{[A-Za-z_][A-Za-z0-9_]*\}", value):
        return False
    if re.fullmatch(r"\$[A-Za-z_][A-Za-z0-9_]*", value):
        return False
    return True


text = raw.decode("utf-8", errors="surrogateescape")
pattern = re.compile(r'("RENDER_API_KEY"\s*:\s*")((?:[^"\\]|\\.)*)(")')
substitutions = [0]


def replace(match):
    # SO um valor LITERAL e saneado (OBS-N02): placeholders e referencias a
    # variaveis de ambiente NAO sao segredo em claro.
    if not is_literal_secret(match.group(2)):
        return match.group(0)
    substitutions[0] += 1
    return match.group(1) + "{env:RENDER_API_KEY}" + match.group(3)


new, _matches = pattern.subn(replace, text)
# SUBSTITUICOES EFETIVAS (OBS-N07): `subn` conta MATCHES, nao trocas — um
# valor que ja era o placeholder (ou uma referencia a variavel) contaria como
# match sem alterar o arquivo.
fixed = substitutions[0]
if not fixed:
    print(0)
    raise SystemExit

# ESCRITA ATOMICA: o `.tmp` nasce ao lado do alvo (mesmo filesystem) e o
# `os.replace` publica o conteudo — o modo original e preservado.
tmp = path + ".sanitize.tmp"
with open(tmp, "w", encoding="utf-8", errors="surrogateescape", newline="") as handle:
    handle.write(new)
os.chmod(tmp, mode)
os.replace(tmp, path)
print(fixed)
PY
}

# Snapshot do config global: hash + copia byte-exata do conteudo ORIGINAL
# (fora do repo, 600). Se o arquivo JA estiver contaminado no inicio, a linha
# afetada e saneada ANTES do snapshot (a copia original tem de ser limpa).
snapshot_global_config() {
    GLOBAL_CONFIG_HASH_BEFORE=""
    GLOBAL_CONFIG_BACKUP=""
    GLOBAL_CONFIG_MODE=""
    # O config global versionado e OBRIGATORIO (OBS-03): sem ele o launcher
    # nao pode garantir a integridade do arquivo versionado. Ausente => ABORT
    # (fail-closed), nunca "nada a guardar" (o `return 0` antigo deixava o
    # launcher prosseguir para a secao critica e terminar sempre com exit 1).
    if [ ! -f "$GLOBAL_CONFIG_FILE" ]; then
        log_error "config global versionado ($GLOBAL_CONFIG_FILE) NAO existe — ABORTANDO (o config global versionado e obrigatorio para o launcher; a chave nao e impressa)."
        return 1
    fi

    local state clear fixed
    state="$(global_config_state || true)"
    clear="${state##*|}"
    # FAIL-CLOSED (OBS-N07): a leitura do config global falhou (existe mas
    # NAO e legivel) — o launcher nao pode garantir a integridade de um
    # arquivo que nao consegue ler.
    if [ "$clear" = "error" ]; then
        log_error "config global ($GLOBAL_CONFIG_FILE) NAO pode ser lido — ABORTANDO (a guarda de integridade e fail-closed; a chave nao e impressa)."
        return 1
    fi
    if [ "$clear" = "yes" ]; then
        fixed="$(sanitize_global_config || true)"
        # Normaliza o retorno do saneamento: uma saida nao numerica (erro do
        # python) conta como 0 — nunca como "substituicao efetivada".
        case "${fixed:-}" in
            ''|*[!0-9]*) fixed=0 ;;
        esac
        # O saneamento PRECISA ter surtido efeito: sem esta checagem, um
        # snapshot CONTAMINADO seria tirado e restaurado no fim (devolvendo
        # o segredo ao arquivo versionado).
        local post_state
        post_state="$(global_config_state 2>/dev/null | cut -d'|' -f2 || true)"
        [ -n "$post_state" ] || post_state="error"
        if [ "${fixed:-0}" -le 0 ] || [ "$post_state" = "yes" ] || [ "$post_state" = "error" ]; then
            log_error "config global ($GLOBAL_CONFIG_FILE) JA estava com a RENDER_API_KEY em texto claro e o saneamento FALHOU — ABORTANDO (a chave nao e impressa)."
            return 1
        fi
        log_warn "config global ($GLOBAL_CONFIG_FILE) estava contaminado e foi RESTAURADO ao placeholder do estado commitado (${fixed} substituicao(oes)); a chave nao e impressa. Revise o git diff deste arquivo."
    fi

    GLOBAL_CONFIG_HASH_BEFORE="$(global_config_state | cut -d'|' -f1)"
    GLOBAL_CONFIG_MODE="$(stat -c '%a' "$GLOBAL_CONFIG_FILE" 2>/dev/null || true)"
    GLOBAL_CONFIG_BACKUP="$SECRET_DIR/global-config.backup"
    if ! cp "$GLOBAL_CONFIG_FILE" "$GLOBAL_CONFIG_BACKUP.tmp" 2>/dev/null; then
        GLOBAL_CONFIG_BACKUP=""
        log_warn "nao foi possivel copiar o config global para $SECRET_DIR — a restauracao byte-exata ficara indisponivel (o saneamento por linha continua disponivel)."
        return 0
    fi
    chmod 600 "$GLOBAL_CONFIG_BACKUP.tmp" 2>/dev/null || true
    # OBS-N03: o `mv` nao pode abortar o launcher sob `set -e` sem
    # diagnostico — a falha vira um warn e a guarda segue pelo saneamento por
    # linha (fallback), sem copia byte-exata.
    if ! mv -f "$GLOBAL_CONFIG_BACKUP.tmp" "$GLOBAL_CONFIG_BACKUP" 2>/dev/null; then
        rm -f "$GLOBAL_CONFIG_BACKUP.tmp" 2>/dev/null || true
        GLOBAL_CONFIG_BACKUP=""
        log_warn "nao foi possivel publicar a copia do config global em $SECRET_DIR/global-config.backup — a restauracao byte-exata ficara indisponivel (o saneamento por linha continua disponivel)."
        return 0
    fi
    log_info "Guarda de integridade: config global registrado (hash $GLOBAL_CONFIG_HASH_BEFORE; copia original em $GLOBAL_CONFIG_BACKUP, 600)."
}

# Restaura o config global ao conteudo ORIGINAL (byte a byte). Fallback: sem
# copia original, reescreve SO a linha afetada.
restore_global_config() {
    # OBS-06: grava no caminho REAL resolvido — um `mv -f` no path literal
    # substituiria um symlink por um arquivo regular.
    local target
    target="$(global_config_real_path)"
    if [ -n "$GLOBAL_CONFIG_BACKUP" ] && [ -f "$GLOBAL_CONFIG_BACKUP" ]; then
        if cp "$GLOBAL_CONFIG_BACKUP" "$target.tmp" 2>/dev/null; then
            if [ -n "$GLOBAL_CONFIG_MODE" ]; then
                chmod "$GLOBAL_CONFIG_MODE" "$target.tmp" 2>/dev/null || true
            fi
            if mv -f "$target.tmp" "$target" 2>/dev/null; then
                # VERIFICACAO POS-RESTAURACAO: o conteudo restaurado tem de
                # estar LIMPO — um snapshot contaminado nao pode ser aceito.
                [ "$(global_config_state | cut -d'|' -f2)" = "no" ] || return 1
                return 0
            fi
        fi
        rm -f "$target.tmp" 2>/dev/null || true
    fi
    # FALLBACK: sem copia original, saneia SO a linha afetada.
    local fixed
    fixed="$(sanitize_global_config || true)"
    case "${fixed:-}" in
        ''|*[!0-9]*) fixed=0 ;;
    esac
    if [ "${fixed:-0}" -gt 0 ]; then
        # MESMA REGRA do caminho com copia: o resultado tem de estar LIMPO.
        [ "$(global_config_state | cut -d'|' -f2)" = "no" ] || return 1
        return 0
    fi
    return 1
}

# Verificacao EXPLICITA (fail-closed): o config global versionado NAO pode
# terminar a execucao com a chave em claro. Se terminar, o conteudo ORIGINAL
# e restaurado e o launcher ABORTA (exit != 0). A chave NUNCA e impressa.
verify_global_config_integrity() {
    local phase="$1" state hash clear
    state="$(global_config_state || true)"
    hash="${state%%|*}"
    clear="${state##*|}"

    # FAIL-CLOSED (OBS-N07): a leitura falhou — o launcher nao pode AFIRMAR
    # que o config global esta integro (o estado "error" nunca e "limpo").
    if [ "$clear" = "error" ]; then
        log_error "config global ($GLOBAL_CONFIG_FILE) NAO pode ser lido apos $phase — ABORTANDO (a guarda de integridade e fail-closed; a chave nao e impressa)."
        return 1
    fi

    if [ "$clear" = "yes" ]; then
        log_error "config global ($GLOBAL_CONFIG_FILE) contem a RENDER_API_KEY em TEXTO CLARO apos $phase — restaurando o conteudo original (a chave nao e impressa)."
        if restore_global_config; then
            # OBS-07: o hash pode estar VAZIO (o snapshot abortou antes de
            # computa-lo e o cleanup restaurou via fallback) — o parentese
            # com hash vazio e omitido.
            if [ -n "$GLOBAL_CONFIG_HASH_BEFORE" ]; then
                log_error "config global restaurado (hash original $GLOBAL_CONFIG_HASH_BEFORE). ABORTANDO: o config global versionado nunca pode ficar com a chave em claro."
            else
                log_error "config global restaurado. ABORTANDO: o config global versionado nunca pode ficar com a chave em claro."
            fi
        else
            log_error "config global NAO pode ser restaurado automaticamente — ABORTANDO (a chave nao e impressa)."
        fi
        return 1
    fi

    if [ -n "$GLOBAL_CONFIG_HASH_BEFORE" ] && [ "$hash" != "$GLOBAL_CONFIG_HASH_BEFORE" ]; then
        log_warn "config global alterado durante a execucao ($GLOBAL_CONFIG_HASH_BEFORE -> $hash) SEM chave em claro — conteudo preservado (nao e do launcher)."
    fi
    return 0
}

# Topic do ntfy do canal OpenTunnel: ALEATORIO por device (persistido fora do repo, 600) — reutilizado entre execucoes para idempotencia (FIND-005).
#
# O topic fixo do `.env` e PUBLICO e ja contem 18 mensagens com a senha antiga
# (invalidada, 401) e os pairing links — o ntfy.sh publico nao oferece delete
# confiavel, entao o historico nao pode ser apagado. O canal OpenTunnel passa
# a usar um topic ALEATORIO, persistido fora do repo (600) para ser reutilizado
# nas execucoes seguintes (idempotencia) e pelo wrapper da T15.
# O `.env` continua sendo usado por outros fluxos fora deste launcher.
NTFY_TOPIC_FILE="$SECRET_DIR/ntfy-topic"

# Gera um topic do ntfy ALEATORIO com entropia alta (FIND-005 da 9a revisao).
#
# A versao anterior (`head -c 6 /dev/urandom | base64 | tr -dc 'a-z0-9'`)
# filtrava o base64 (64 chars) por um alfabeto de 36: sobravam ~4,5 chars
# validos (~23 bits) e a parte aleatoria podia ficar VAZIA
# (P = (28/64)^8 ~ 0,14%) — um topic fixo e adivinhavel no ntfy.sh publico.
#
# Aqui sao 24 bytes -> 32 chars base64 -> filtro alfanumerico (62 de 64) ->
# `cut -c1-32`: ~32 chars aleatorios (~190 bits). O fallback em hex (48 chars)
# cobre o caso patologico de o topic ficar com menos de 20 chars.
generate_ntfy_topic() {
    local topic=""
    topic="opencode-tunnel-$(head -c 24 /dev/urandom | base64 | tr -dc 'A-Za-z0-9' | cut -c1-32)"
    [ "${#topic}" -ge 20 ] || topic="opencode-tunnel-$(head -c 24 /dev/urandom | od -An -tx1 | tr -d ' \n')"
    printf '%s' "$topic"
}

resolve_ntfy_topic() {
    local topic=""
    if [ -f "$NTFY_TOPIC_FILE" ]; then
        topic="$(cat "$NTFY_TOPIC_FILE" 2>/dev/null || true)"
        topic="${topic%$'\r'}"
        if [ -n "$topic" ]; then
            chmod 600 "$NTFY_TOPIC_FILE" 2>/dev/null || true
            printf '%s' "$topic"
            return 0
        fi
    fi
    topic="$(generate_ntfy_topic)"
    mkdir -p "$SECRET_DIR"
    chmod 700 "$SECRET_DIR" 2>/dev/null || true
    # ESCRITA ATOMICA (FIND-011): o redirect direto `>` preservaria o modo de
    # um `ntfy-topic` pre-existente em 644 durante a escrita do topic.
    write_secret "$NTFY_TOPIC_FILE" "$topic"$'\n'
    printf '%s' "$topic"
    return 0
}

# Extrai o RENDER_API_KEY de uma origem consultada pelo launcher. Nao imprime
# o valor. Dois formatos:
#   - shell rc (/root/.bashrc, /root/.profile): linha
#     `export RENDER_API_KEY=...` — tolera comentario inline, aspas simples e
#     duplas e a forma indentada dentro de um `if` (FIND-014).
#   - arquivo dedicado ($RENDER_KEY_FILE): conteudo CRU em UMA linha (sem
#     `export`; aspas externas casadas removidas — incidente 11/12/2026,
#     valor copiado dos rc COM aspas). Vazio/só-whitespace ou multi-linha ->
#     ausente (exit 1; o loop segue para as proximas origens).
extract_render_api_key() {
    local file="$1" mode=""
    [ -f "$file" ] || return 1
    mode="$(stat -c '%a' "$file" 2>/dev/null || true)"
    if [ -n "$mode" ] && [ "$mode" != "600" ]; then
        log_warn "$file esta em modo $mode (esperado 600) — origem do RENDER_API_KEY deveria ser 600"
    fi
    python3 - "$file" <<'PY'
import re
import sys

path = sys.argv[1]
value = ""
saw_assignment = False
try:
    with open(path, encoding="utf-8", errors="replace") as handle:
        lines = handle.readlines()
        for line in lines:
            match = re.match(r"^\s*(?:export\s+)?RENDER_API_KEY\s*=\s*(.*)$", line)
            if match:
                saw_assignment = True
                value = match.group(1)
except OSError:
    sys.exit(1)

# Sem atribuicao no formato shell rc -> tenta o formato dedicado (conteudo
# cru). A presenca do regex decide o formato: um arquivo rc com atribuicao
# vazia NAO cai no raw (evita virar valor lixo).
if not saw_assignment:
    raw = "".join(lines).strip()
    if not raw or "\n" in raw:
        sys.exit(1)
    # Incidente 11/12/2026: valor copiado dos rc COM aspas ("...") para o
    # arquivo dedicado. Aspas externas CASADAS sao removidas (espelho do
    # branch rc; Render keys nao contem aspas). Nao casadas ficam; só aspas
    # ("") vira vazio -> ausente (exit 1).
    if len(raw) >= 2 and raw[0] == raw[-1] and raw[0] in ("'", '"'):
        raw = raw[1:-1]
    if not raw:
        sys.exit(1)
    sys.stdout.write(raw)
    raise SystemExit

value = value.strip()
if not value:
    sys.exit(1)

# Remove comentario inline, mas preserva '#' dentro de aspas.
kept = []
quote = None
for char in value:
    if quote is not None:
        if char == quote:
            quote = None
        kept.append(char)
    elif char in ("'", '"'):
        quote = char
        kept.append(char)
    elif char == "#":
        break
    else:
        kept.append(char)
value = "".join(kept).strip()

if len(value) >= 2 and value[0] == value[-1] and value[0] in ("'", '"'):
    value = value[1:-1]

if not value:
    sys.exit(1)
sys.stdout.write(value)
PY
}

# Senha do servidor: gerada uma vez e persistida fora do repo (idempotente).
# NUNCA vem do .env, nem de OPENCODE_PASSWORD / OPENCODE_SERVER_PASSWORD
# (ambos ignorados em service mode).
resolve_server_password() {
    local generated=""
    if [ -f "$SECRET_PASSWORD_FILE" ]; then
        local existing
        existing="$(cat "$SECRET_PASSWORD_FILE" 2>/dev/null || true)"
        existing="${existing%$'\r'}"
        if [ -n "$existing" ]; then
            chmod 600 "$SECRET_PASSWORD_FILE" 2>/dev/null || true
            printf '%s' "$existing"
            return 0
        fi
    fi
    # O alfabeto exclui '-' para que a senha nunca seja interpretada como flag pelo CLI.
    generated="$(head -c 32 /dev/urandom | base64 | tr '+/' '-_' | tr -d '=\n' | tr -d '-')"
    mkdir -p "$SECRET_DIR"
    chmod 700 "$SECRET_DIR" 2>/dev/null || true
    # ESCRITA ATOMICA (FIND-011): o redirect direto `>` preservaria o modo de
    # um `password` pre-existente em 644 durante a escrita da senha.
    write_secret "$SECRET_PASSWORD_FILE" "$generated"$'\n'
    printf '%s' "$generated"
}

# Notificacao via ntfy.sh (topic ALEATORIO por device (persistido fora do repo, 600) — reutilizado entre execucoes para idempotencia — FIND-005). Nunca
# aborta o launcher.
#
# REGRA DE OURO (rev. 07/12/2026 — SUBSTITUI o FIND-001, decisao do usuario):
# o topic do ntfy.sh e PUBLICO por padrao — qualquer pessoa que conheca o nome
# do topic le as mensagens. Com a senha agora no CORPO da notificacao, o
# TOPICO aleatorio (~32 chars base62, ~190 bits — generate_ntfy_topic) passa a
# ser a credencial: quem o conhece le tudo, inclusive a senha. Trade-off
# aceito (07/12/2026) para tirar a dependencia do handoff local como unico
# canal da senha. REV. 09/12/2026 (pedido do usuario): o PAIRING LINK passa a
# ir TAMBEM no corpo — o link ser ONE-TIME e expirar em ~5 min limitam a
# exposicao; o TOPICO continua sendo a credencial (quem o conhece ja lia tudo,
# inclusive o link).
#
# ENTREGA VERIFICADA (07/12/2026): o publish usa `curl -f` + `-w '%{http_code}'`;
# HTTP 200 e logado como entregue; qualquer outro resultado e WARN. A falha
# NUNCA aborta o launcher (`|| true` preserva a semantica de nao-bloqueio).
#
# O ponteiro usa o path do TERMUX (`$PREFIX/tmp/...`): dentro do proot o
# `/tmp` e o `$PREFIX/tmp` do Termux (via --shared-tmp), mas o path `/tmp`
# nao existe no lado Termux — o usuario expande `$PREFIX` no shell Termux
# (FIND-006). O `$PREFIX` literal no texto usa escape `\$` dentro de aspas
# duplas (SC2016 so se aplica a aspas simples; nenhuma directive e necessaria).
# O CORPO da mensagem NUNCA vai para o log (o _log grava em arquivo 600) —
# so o resultado HTTP e logado.
notify_ntfy() {
    local topic="$1" url="$2" password="$3" pair_link="$4"
    local body="" http_code=""
    if [ -z "$topic" ]; then
        log_warn "Topic do ntfy vazio — notificacao ntfy omitida"
        return 0
    fi
    body="OpenTunnel ativo
URL publica: ${url}"
    if [ -n "$password" ]; then
        body="${body}
Senha: ${password}"
    else
        # Guard (07/12/2026): arquivo de senha ausente/ilegivel NAO bloqueia o
        # envio — a mensagem sai SEM a senha e o handoff local e o fallback.
        log_warn "Senha do servidor vazia/indisponivel — notificacao ntfy SEM a senha (handoff local: \$PREFIX/tmp/opencode_tunnel_password.txt)"
    fi
    # REV. 09/12/2026 (pedido do usuario): o pairing link vai NO CORPO. Sem
    # link (pair pulado via OPENCODE_SKIP_PAIR=1): texto explicito de
    # nao-emitido — NUNCA um link stale de execucao anterior (one-time, ja
    # expirou).
    if [ -n "$pair_link" ]; then
        body="${body}
Pairing link (one-time, expira ~5 min): ${pair_link}"
    else
        body="${body}
Pairing link: não emitido nesta execução (OPENCODE_SKIP_PAIR=1) — use a senha estável"
    fi
    # `-f`: 4xx/5xx devolve RC != 0; `-w '%{http_code}'` imprime o codigo MESMO
    # em falha (`000` para erro de rede). O `|| true` mantem o launcher vivo.
    http_code="$(curl -s -f --max-time 10 -o /dev/null -w '%{http_code}' \
        -d "$body" "https://ntfy.sh/${topic}")" || true
    if [ "$http_code" = "200" ]; then
        log_info "Notificacao ntfy entregue (HTTP $http_code)"
    else
        log_warn "Notificacao ntfy FALHOU (HTTP: ${http_code:-sem resposta})"
    fi
}

# Le o service.json direto (sem chamar a CLI): cada invocacao de
# `opencode2-latest` custa ~1-4 s neste device (Bun + DB de 3,1 GB) e o
# launcher precisa caber na janela de 15 s do Verification da T14.
#
# Leitura via python3 + json.load (FIND-014): o `sed` do launcher anterior era
# fragil (casava `remote.route` com `route` e quebrava em valores com
# aspas). Suporta campo aninhado com ponto: `remote.route`.
read_service_json_field() {
    local field="$1" file="$2"
    [ -f "$file" ] || return 1
    python3 - "$file" "$field" <<'PY'
import json
import sys

path, field = sys.argv[1], sys.argv[2]
try:
    with open(path, encoding="utf-8") as handle:
        data = json.load(handle)
except (OSError, ValueError):
    sys.exit(1)

if not isinstance(data, dict):
    sys.exit(1)

current = data
for part in field.split("."):
    if not isinstance(current, dict) or part not in current:
        sys.exit(1)
    current = current[part]

if current is None:
    sys.exit(1)
if isinstance(current, bool):
    sys.stdout.write("true" if current else "false")
elif isinstance(current, (str, int, float)):
    sys.stdout.write(str(current))
else:
    sys.exit(1)
PY
}

# Persiste a route do OpenTunnel fora do repo (600).
#
# POR QUE (FIND-005 x FIND-010): o cleanup remove o `service.json` (ele guarda
# a senha do servidor em texto claro DENTRO do repo via symlink). Sem uma
# copia da route fora do repo, a proxima execucao perderia `remote.route` e o
# V2 geraria uma route nova — a URL publica mudaria a cada execucao.
persist_route() {
    local route="$1"
    [ -n "$route" ] || return 0
    # ESCRITA ATOMICA (FIND-011): o helper garante `> .tmp` -> `chmod 600` ->
    # `mv -f` (o redirect direto `>` preservaria o modo de um `route`
    # pre-existente em 644 durante a escrita da route).
    write_secret "$ROUTE_FILE" "$route"
}

# Le a route atual do service.json (so se o arquivo for VALIDO no schema V2 e
# tiver `remote: {route: <string>}`).
current_service_route() {
    read_service_json_field remote.route "$SERVICE_JSON_FILE" 2>/dev/null || true
}

# Compara a route persistida com a route que o V2 deixou no service.json.
# O `service set` pode reescrever o arquivo e descartar `remote.route` quando
# o schema e invalido; nesse caso a URL mudaria silenciosamente. O guard e
# executado depois de CADA `service set` (FIND-001).
check_route_preserved() {
    local expected="$1" phase="$2" ROUTE_NOW
    ROUTE_NOW="$(current_service_route)"
    if [ -n "$expected" ] && [ "$ROUTE_NOW" != "$expected" ]; then
        log_error "Route descartada/regenerada pelo V2 ($expected -> ${ROUTE_NOW:-<vazia>}) — o service.json violava o schema estrito."
        exit 1
    fi
    # Na primeira exposicao ainda nao existe uma route esperada. Depois de
    # `service set remote true`, porem, a route tem de existir: sem ela o
    # `pair` nao pode produzir uma URL estavel.
    if [ "$phase" = "remote true" ] && [ -z "$ROUTE_NOW" ]; then
        log_error "Route descartada/regenerada pelo V2 (${expected:-<vazia>} -> <vazia>) — o service.json violava o schema estrito."
        exit 1
    fi
}

# Garante que o service.json exista, seja VALIDO no schema V2, carregue a
# route persistida E a senha persistida — ANTES de qualquer `service set`.
#
# POR QUE (FIND-005): o V2 le o service.json com o schema ESTRITO
# (`disabled|remote{route}|remoteAccepted|hostname|port|password|cors|env`).
# Se o arquivo violar o schema (ex.: `remote: true` booleano legado, `port`
# como string), o V2 cai no parser leniente e REGENERA a route — a URL publica
# muda. Escrevendo um service.json valido, a route e preservada.
#
# POR QUE MESCLAR (FIND-002): o arquivo e MESCLADO, nao reescrito do zero.
# As chaves que o usuario configurou (`port`, `cors`, `hostname`, `disabled`,
# `env`) precisam SOBREVIVER: o guard do launcher de `disabled` le essa chave
# DEPOIS deste restore_route — um arquivo reescrito do zero a apagaria, o
# guard leria `None` e nunca dispararia (guard inalcancavel).
#
# POR QUE a SENHA (FIND-002): o `service.json` e a UNICA fonte da senha do V2.
# Sem ele, um `service start` fora do launcher (autostart apos
# reboot, `service start` manual) sobe o daemon com uma senha NOVA — a senha
# persistida em $SECRET_DIR/password passa a responder 401, e a senha nova
# fica em texto claro dentro da arvore do repo (via symlink
# ~/.config/opencode).
# Reescrevendo o arquivo com a senha persistida, o V2 sobe com ela
# ENQUANTO o `service.json` existir — o cleanup o remove, entao um
# autostart posterior (`pair`/`debug config` autostartam o
# servico) gera uma senha nova e as credenciais entregues em
# /tmp/opencode_tunnel_password.txt passam a responder 401.
#
# POR QUE PERSISTIR A CONFIG DO USUARIO (FIND-002): o cleanup remove o
# `service.json` (FIND-010), entao as chaves do usuario (`port`, `cors`,
# `hostname`, `env`) so sobrevivem DURANTE a execucao — sem persistencia, a
# proxima volta ao default 49374. As chaves sao gravadas FORA do repo em
# $SECRET_DIR/service-config.json (600) e restauradas como DEFAULTS no inicio
# da execucao seguinte (sem sobrescrever o que ja existir no service.json).
restore_route() {
    local password="$1" current saved
    current="$(current_service_route)"
    if [ -n "$current" ]; then
        saved="$current"
        # A route valida do service.json tambem e persistida fora do repo
        # (600): e a fonte da URL publica estavel entre execucoes.
        persist_route "$current"
    else
        [ -s "$ROUTE_FILE" ] || return 0
        saved="$(cat "$ROUTE_FILE" 2>/dev/null || true)"
        [ -n "$saved" ] || return 0
    fi
    python3 - "$SERVICE_JSON_FILE" "$saved" "$password" "$SERVICE_CONFIG_FILE" "$DEFAULT_SERVICE_PORT" <<'PY'
import json
import os
import sys

path, route, password, saved_path = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4]
try:
    default_port = int(sys.argv[5])
except (IndexError, TypeError, ValueError):
    default_port = 49374
# Schema V2 ESTRITO: `remote` e um OBJETO {route: string}; `remoteAccepted`
# e booleano; `password` e a senha PERSISTIDA (a fonte da senha para o V2).
#
# MESCLAGEM (FIND-002): o arquivo EXISTENTE e lido e as chaves aceitas pelo
# V2 (`disabled|remote{route}|remoteAccepted|hostname|port|password|cors|env`)
# sao PRESERVADAS — `port`, `cors`, `hostname`, `disabled` e `env` nao podem
# ser apagados. So as 3 chaves que o launcher GOVERNA sao sobrescritas:
# `remote` (objeto do schema estrito), `remoteAccepted` e `password`.
# Um arquivo ausente/ilegivel/corrompido vira um dict vazio (sem perder o
# launcher: o `service set` seguinte recria o arquivo valido).
data = {}
try:
    with open(path, encoding="utf-8") as handle:
        loaded = json.load(handle)
    if isinstance(loaded, dict):
        data = loaded
except (OSError, ValueError):
    data = {}

# DEFAULTS PERSISTIDOS (FIND-002): o cleanup remove o `service.json` (ele
# guarda a senha em texto claro DENTRO do repo), entao as chaves do usuario
# precisam sobreviver FORA do repo. O arquivo persistido e aplicado como
# DEFAULT: o que ja existir no `service.json` atual NAO e sobrescrito.
try:
    with open(saved_path, encoding="utf-8") as handle:
        defaults = json.load(handle)
    if isinstance(defaults, dict):
        for key, value in defaults.items():
            data.setdefault(key, value)
except (OSError, ValueError):
    pass

# NORMALIZACAO (FIND-001): o V2 usa um schema ESTRITO. Descarta chaves
# desconhecidas, converte `port` para numero e normaliza os booleanos. Sem
# essa etapa, um `service.json` invalido faz o V2 descartar `remote.route` e
# regenerar a route — a URL publica mudaria silenciosamente.
ALLOWED = ("disabled", "remote", "remoteAccepted", "hostname", "port", "password", "cors", "env")
data = {key: value for key, value in data.items() if key in ALLOWED}
if "port" in data:
    try:
        data["port"] = int(data["port"])
    except (TypeError, ValueError):
        data.pop("port")
for key in ("disabled", "remoteAccepted"):
    if key in data and not isinstance(data[key], bool):
        data[key] = data[key] in (True, "true")
# Defaults explicitos mantem o arquivo e a copia externa no schema estrito:
# `disabled` e booleano e `port` e numerico, mesmo quando o usuario nao
# configurou esses campos.
data.setdefault("disabled", False)
data.setdefault("port", default_port)

data["remote"] = {"route": route}
data["remoteAccepted"] = True
data["password"] = password

# PERSISTENCIA (FIND-001): a copia externa guarda os TIPOS NORMALIZADOS.
# Assim um estado invalido nao e re-injetado na execucao seguinte. A senha e
# a route tem arquivos proprios; `remote` e `password` nao entram aqui.
#
# ORDEM (FIND-010): a config normalizada e persistida PRIMEIRO. Se esta
# escrita falhar (ENOSPC/EACCES/...), o `service.json` — que guarda a senha
# do servidor em TEXTO CLARO dentro da arvore do repo (symlink
# ~/.config/opencode) — NAO e tocado: o Python sai com codigo != 0, o
# `set -e` aborta o launcher e o `SERVICE_JSON_OWNED` continua "false", logo
# o cleanup PRESERVA o `service.json` (de outro dono). Na ordem inversa
# (service.json primeiro), a falha da 2a escrita deixava a senha em claro
# DENTRO do repo, preservada pelo cleanup.
keep = ("disabled", "remoteAccepted", "hostname", "port", "cors", "env")
kept = {key: data[key] for key in keep if key in data}
saved_tmp = saved_path + ".tmp"
with open(saved_tmp, "w", encoding="utf-8") as handle:
    json.dump(kept, handle, indent=2)
    handle.write("\n")
os.chmod(saved_tmp, 0o600)
os.replace(saved_tmp, saved_path)

# SO AGORA o `service.json` (FIND-010): a senha em texto claro so entra no
# repo DEPOIS de a config externa estar persistida com sucesso.
tmp = path + ".tmp"
with open(tmp, "w", encoding="utf-8") as handle:
    json.dump(data, handle, indent=2)
    handle.write("\n")
os.chmod(tmp, 0o600)
os.replace(tmp, path)
PY
    # POSSE (FIND-001): o launcher acabou de ESCREVER o `service.json` — o
    # cleanup pode remove-lo ao encerrar.
    SERVICE_JSON_OWNED="true"
    log_info "service.json NORMALIZADO no schema V2 valido (route=$saved + senha persistida; chaves desconhecidas descartadas; port numerico; disabled/remoteAccepted normalizados para booleanos; disabled sera normalizado para false no passo 4b; config normalizada persistida em $SERVICE_CONFIG_FILE (600)) — a URL publica nao muda e um 'service start' fora do launcher nao invalida a senha do usuario."
}

# Detecta se o daemon do service mode ja esta rodando, SEM invocar a CLI
# (`service status` bloqueia ate o daemon ficar pronto).
#
# PADRAO RESTRITO ao service mode (FIND-008): o cmdline canonico do daemon e
# `/.l2s/.l2s.opencode0001.0002 serve --service`. O padrao antigo
# (`[o]pencode2 serve`) casava tambem com um servidor STANDALONE
# (`opencode2 serve --port 4097`) e fazia o launcher concluir "ja ativo".
service_daemon_running() {
    local count
    count="$(service_daemon_pids | wc -l | tr -d ' ')"
    [ "${count:-0}" -gt 0 ]
}

# Lista os PIDs dos daemons do service mode (um por linha).
service_daemon_pids() {
    # SC2009 intencional (FIND-008): padrao restrito de args com exclusao previa de shells — `pgrep -f` tem semantica diferente.
    # shellcheck disable=SC2009
    ps -eo pid,comm,args \
        | grep -vE '^[[:space:]]*[0-9]+[[:space:]]+(bash|sh|dash|zsh|ksh)[[:space:]]' \
        | grep -E '[s]erve --service' \
        | awk '{print $1}'
}

# PID do daemon do service mode (o primeiro). Vazio se nao houver.
service_daemon_pid() {
    service_daemon_pids | head -n1
}

# Aguarda o daemon do service mode aparecer e devolve o PID (FIND-007).
wait_for_daemon_pid() {
    local pid=""
    for _ in $(seq 1 10); do
        pid="$(service_daemon_pid || true)"
        if [ -n "$pid" ]; then
            printf '%s' "$pid"
            return 0
        fi
        sleep 1
    done
    return 1
}

# `setsid --wait` existe? (FIND-004) — sem `--wait`, o `setsid` pode forkar e
# devolver imediatamente quando e lider de grupo de processos, quebrando a
# ordem exigida (service set -> service start -> pair).
SETSID_WAIT_AVAILABLE="false"
if command -v setsid >/dev/null 2>&1 && setsid --wait true >/dev/null 2>&1; then
    SETSID_WAIT_AVAILABLE="true"
fi

# Executa um comando CRITICO isolado do grupo de processos. Um SIGTERM
# encaminhado ao grupo (o `kill` do wrapper Termux, o `timeout` do
# Verification da T14) nao pode matar o `service start`/`pair` no meio: o
# launcher precisa concluir a secao critica e gravar os 3 handoffs, senao o
# device fica exposto sem URL/link/senha entregues.
#
# `setsid --wait` (FIND-004) espera o comando terminar e propaga o exit code.
# O fd 9 (lock do launcher) e fechado no filho: o daemon do service mode
# NUNCA pode herdar o lock, senao o lock ficaria retido para sempre.
run_critical() {
    if [ "$SETSID_WAIT_AVAILABLE" = "true" ]; then
        setsid --wait "$@" 9>&-
    else
        "$@" 9>&-
    fi
}

# Endurece o log do V2 (FIND-002). MITIGACAO, nao correcao: o CLI do V2
# SEMPRE loga o proprio argv, e `service set <chave> <valor>` expoe o valor
# no log (e no `ps` durante a chamada — CWE-214).
harden_v2_log() {
    mkdir -p "$V2_LOG_DIR" 2>/dev/null || true
    if [ ! -f "$V2_LOG_FILE" ]; then
        : > "$V2_LOG_FILE" 2>/dev/null || true
    fi
    chmod 600 "$V2_LOG_FILE" 2>/dev/null || true
}

# Redige IN-PLACE os valores vazados pelo argv do CLI (FIND-002).
#
# O CLI do V2 loga `args="[\"service\",\"set\",\"password\",\"<valor>\"]"`.
# O valor e substituido por 'X' do MESMO TAMANHO: o arquivo mantem o inode e
# o TAMANHO — o daemon continua escrevendo no mesmo fd. (Um `sed -i` trocaria
# o inode e o daemon passaria a escrever num inode orfao, perdendo os logs
# seguintes.)
#
# PROCESSAMENTO LINHA A LINHA (FIND-001): o log vivo tem ~40 MB. Ler o
# arquivo inteiro + a copia redigida custava um pico de ~120 MB de RAM no
# device. Aqui o arquivo e percorrido LINHA A LINHA (buffer de 1 linha) e
# cada linha redigida e reescrita NO MESMO OFFSET — a troca e 1:1, o tamanho
# nao muda e o offset dos bytes seguintes permanece valido.
#
# TRUNCATE (FIND-001): o arquivo NUNCA e truncado para menos que o tamanho
# original. O daemon pode anexar bytes entre a leitura e a escrita; truncar
# ali apagaria log de diagnostico. Garantia real: inode preservado, tamanho
# nunca reduzido abaixo do original e NENHUM byte do daemon perdido.
#
# FORMATO DO ARGV (FIND-001, 7a revisao): o payload usa aspas JSON escapadas.
# A chave vem antes do valor, mas o valor pode estar depois de `--` e, no
# caso de `env`, depois do nome da variavel. Por isso a busca e feita no
# payload `args=` inteiro e o ULTIMO token e redigido — nunca o token
# imediatamente apos a chave (que seria `--` ou o nome da env).
redact_v2_log_secrets() {
    [ -f "$V2_LOG_FILE" ] || return 0
    python3 - "$V2_LOG_FILE" <<'PY'
import os
import re
import sys

path = sys.argv[1]
argpat = re.compile(rb'args="((?:[^"\\]|\\.)*)"')
tokpat = re.compile(rb'\\"((?:[^"\\]|\\.)*?)\\"')

def redact_line(line):
    out = bytearray(line)
    hits = 0
    for m in argpat.finditer(line):
        toks = list(tokpat.finditer(m.group(1)))
        if len(toks) < 4:
            continue
        names = [t.group(1) for t in toks]
        if names[0] != b"service" or names[1] != b"set" or names[2] not in (b"password", b"env"):
            continue
        # `env` exige o nome da variavel antes do valor. `password` aceita
        # a forma sem separador e a forma `password -- <valor>`.
        if names[2] == b"env" and len(toks) < 5:
            continue
        last = toks[-1]
        value = last.group(1)
        # Nao redigir um separador isolado nem um payload ja saneado.
        if not value or value == b"--" or set(value) == {ord("X")}:
            continue
        # Os spans do token sao relativos ao grupo `args`; somar o inicio do
        # grupo torna a troca no offset absoluto da linha. A troca e 1:1:
        # mesmo numero de bytes, mesmo inode e offsets seguintes preservados.
        base = m.start(1)
        start = base + last.start(1)
        end = base + last.end(1)
        out[start:end] = b"X" * len(value)
        hits += 1
    return bytes(out), hits

count = 0
try:
    with open(path, "r+b") as handle:
        original_size = os.fstat(handle.fileno()).st_size
        offset = 0
        while True:
            line = handle.readline()
            if not line:
                break
            start = offset
            offset += len(line)
            redacted, hits = redact_line(line)
            if hits:
                count += hits
                # Troca 1:1 (mesmo numero de bytes): o offset dos bytes
                # seguintes NAO muda e o daemon continua escrevendo no fim.
                handle.seek(start)
                handle.write(redacted)
                handle.seek(offset)
        # NAO truncar abaixo do tamanho original: o daemon pode ter anexado
        # bytes depois do read() — truncar ali apagaria log de diagnostico.
        # A reescrita e 1:1, entao o tamanho ja e preservado; o truncate
        # abaixo e apenas uma rede de seguranca (nunca reduz o arquivo).
        if handle.tell() < original_size:
            handle.truncate(original_size)
except OSError:
    sys.exit(0)
print(count)
PY
}

# Redige IN-PLACE os valores de segredo conhecidos, em QUALQUER lugar do log
# (FIND-002): o mesmo segredo pode aparecer em linhas de outra origem (ex.:
# o log de avaliacao de permissao da CLI, que grava o comando avaliado).
# A troca e 1:1 (mesmo tamanho) — inode e tamanho preservados, sem truncate
# abaixo do tamanho original e sem perda de bytes do daemon (FIND-001).
redact_v2_log_values() {
    [ -f "$V2_LOG_FILE" ] || return 0
    [ "$#" -gt 0 ] || return 0

    # Os segredos NAO entram no argv do Python (FIND-002): um heredoc ocupa o
    # stdin do interpretador, portanto o pipe sugerido na especificacao nao
    # pode ser combinado com `python3 - ... <<'PY'`. A alternativa segura e
    # um arquivo temporario 600 dentro de $SECRET_DIR; o Python o le e o
    # apaga. O argv contem apenas paths, nunca a senha ou a RENDER_API_KEY.
    local secrets_file rc=0
    secrets_file="$(mktemp "$SECRET_DIR/redact-secrets.XXXXXX")" || return 0
    chmod 600 "$secrets_file" 2>/dev/null || true
    if ! printf '%s\0' "$@" > "$secrets_file"; then
        rm -f "$secrets_file"
        return 0
    fi

    python3 - "$V2_LOG_FILE" "$secrets_file" <<'PY' || rc=$?
import os
import sys

path, secrets_path = sys.argv[1], sys.argv[2]
try:
    with open(secrets_path, "rb") as handle:
        raw = handle.read()
finally:
    try:
        os.unlink(secrets_path)
    except OSError:
        pass

secrets = [value for value in raw.split(b"\0") if value]
if not secrets:
    sys.exit(0)

count = 0
try:
    with open(path, "r+b") as handle:
        original_size = os.fstat(handle.fileno()).st_size
        offset = 0
        while True:
            line = handle.readline()
            if not line:
                break
            start = offset
            offset += len(line)
            redacted = line
            hits = 0
            for secret in secrets:
                found = redacted.count(secret)
                if found:
                    redacted = redacted.replace(secret, b"X" * len(secret))
                    hits += found
            if hits:
                count += hits
                handle.seek(start)
                handle.write(redacted)
                handle.seek(offset)
        # NAO truncar abaixo do tamanho original (FIND-001): o daemon pode ter
        # anexado bytes depois do read() — truncar ali apagaria log.
        if handle.tell() < original_size:
            handle.truncate(original_size)
except OSError:
    sys.exit(0)
print(count)
PY
    rm -f "$secrets_file"
    return "$rc"
}

# Encerra APENAS o que este launcher iniciou. Nunca usa `pkill -f` amplo por
# padrao de nome — um filtro generico alcancaria processos alheios a este
# launcher (inclusive o TUI).
#
# A posse do daemon e decidida pelo PID ATUAL (FIND-007 + FIND-001 da 9a
# revisao): o snapshot do estado ANTES do start (`DAEMON_PID_BEFORE`) NAO
# decide — os proprios `service set` matam o daemon pre-existente (SIGTERM)
# e o `service start` sobe um daemon NOVO. O que decide e
# quem esta NO AR agora: se o PID ATUAL do daemon difere do PID inicial, o
# daemon no ar e deste launcher e PRECISA ser encerrado — senao ele fica
# orfao segurando a porta 49374 depois que o `service.json` e removido.
#
# O `flock` (adquirido ANTES do trap) serializa as execucoes: um 2º launcher
# aborta SEM tocar no servico do 1º, e o `service stop` do 1º nunca alcanca
# o daemon de outro launcher.
cleanup() {
    # GUARDA DE INTEGRIDADE (FIND-016): se o config global foi contaminado
    # durante o encerramento, o conteudo original e restaurado (fail-closed).
    # O codigo de saida do launcher e preservado, salvo quando era 0.
    local exit_code=$?
    if ! verify_global_config_integrity "o cleanup"; then
        if [ "$exit_code" -eq 0 ]; then
            exit_code=1
        fi
    fi
    # HIGIENE (FIND-016) — PRIMEIRO passo do cleanup (OBS-02): a copia do
    # config global (usada so para a restauracao byte-exata) e os `.tmp` das
    # escritas ATOMICAS do config global sao removidos ANTES de qualquer
    # outro `rm -f`. O `.tmp` do config global vive DENTRO do repo (via
    # symlink) e nao pode sobrar para um `git add -A`.
    #
    # A ordem importa: sob `set -e`, um `rm -f` desprotegido posterior abortaria
    # o `trap cleanup` ANTES deste bloco e os `.tmp` do config global
    # sobrariam (e o `exit "$exit_code"` nunca seria alcancado).
    #
    # OBS-N03: sob `set -e`, um `rm -f` que falha abortaria o `cleanup` SEM
    # diagnostico e ANTES do `exit "$exit_code"` (o codigo de saida seria
    # perdido). As remocoes sao protegidas: a falha vira um warn e o cleanup
    # SEMPRE chega ao `exit "$exit_code"`.
    local global_config_target
    global_config_target="$(global_config_real_path 2>/dev/null || true)"
    [ -n "$global_config_target" ] || global_config_target="$GLOBAL_CONFIG_FILE"
    if [ -n "$GLOBAL_CONFIG_BACKUP" ]; then
        rm -f "$GLOBAL_CONFIG_BACKUP" "$GLOBAL_CONFIG_BACKUP.tmp" 2>/dev/null || log_warn "nao foi possivel remover a copia do config global ($GLOBAL_CONFIG_BACKUP) — remova manualmente se necessario."
    fi
    rm -f "$GLOBAL_CONFIG_FILE.tmp" "$GLOBAL_CONFIG_FILE.sanitize.tmp" \
        "$global_config_target.tmp" "$global_config_target.sanitize.tmp" 2>/dev/null || log_warn "nao foi possivel remover os .tmp do config global em $GLOBAL_CONFIG_FILE — remova manualmente se necessario."
    # O `sleep` do laco e um filho deste launcher: ele so pode ser morto se
    # AINDA for o nosso `sleep` (um PID reciclado nao pode ser morto).
    if [ -n "$SLEEP_PID" ] && kill -0 "$SLEEP_PID" 2>/dev/null; then
        if tr '\0' ' ' < "/proc/$SLEEP_PID/cmdline" 2>/dev/null | grep -q 'sleep 3600'; then
            kill "$SLEEP_PID" 2>/dev/null || true
        fi
    fi
    # HIGIENE (OBS-006): os `.tmp` orfaos das escritas ATOMICAS sao removidos
    # junto com os arquivos brutos. Sem isso, uma escrita interrompida (ENOSPC,
    # SIGKILL) deixa o `.tmp` para sempre — o conteudo e um segredo (a senha, a
    # route, o topic, a config) em modo 600, fora do repo, mas orfao.
    # Os arquivos FINAIS (`password`, `route`, `ntfy-topic`,
    # `service-config.json`) NAO sao removidos: eles precisam sobreviver ao
    # cleanup (a senha e a route sao recuperaveis; o topic e a config sao
    # reaproveitados na execucao seguinte).
    #
    # OBS-02: as remocoes sao PROTEGIDAS (`|| log_warn`) — sob `set -e`, um
    # `rm -f` que falha abortaria o `trap cleanup` e o `exit "$exit_code"`
    # (o codigo de saida do launcher) seria perdido.
    rm -f "$PAIR_OUTPUT_FILE" "$PAIR_OUTPUT_FILE.tmp" "$SERVICE_START_FILE" "$SERVICE_START_FILE.tmp" \
        "$NTFY_TOPIC_FILE.tmp" \
        "$SECRET_PASSWORD_FILE.tmp" \
        "$ROUTE_FILE.tmp" \
        "$SERVICE_CONFIG_FILE.tmp" 2>/dev/null || log_warn "nao foi possivel remover os arquivos brutos/.tmp do launcher — remova manualmente se necessario."
    # POSSE PELO PID ATUAL (FIND-001): o `service stop` encerra o daemon que
    # esta no ar agora. O `DAEMON_PID_BEFORE` ja foi morto pelos `service set`,
    # entao ele nunca e o alvo. O PID novo pode nao ter sido identificado logo
    # apos o start — a decisao NAO depende desse snapshot.
    local current_pid
    current_pid="$(service_daemon_pid || true)"
    if [ -n "$current_pid" ] && [ "$current_pid" != "$DAEMON_PID_BEFORE" ]; then
        log_info "Encerrando o servico background do V2 (PID $current_pid, substituiu o pre-existente $DAEMON_PID_BEFORE)..."
        "$OPENCODE_BIN" service stop >/dev/null 2>&1 || true
    fi
    # O service.json fica DENTRO do repo (symlink ~/.config/opencode) e guarda
    # a senha em texto claro (FIND-010). A senha continua recuperavel em
    # $SECRET_DIR/password. A T16 tambem remove (idempotente).
    #
    # ANTES de remover: a route e persistida fora do repo (FIND-005 x
    # FIND-010) — sem isso a proxima execucao geraria uma route nova e a URL
    # publica mudaria.
    local final_route
    final_route="$(current_service_route)"
    if [ -n "$final_route" ]; then
        # A escrita da route NUNCA pode impedir a remocao do `service.json`
        # (FIND-012): com `set -e`, uma falha do `write_secret` abortaria o
        # `trap cleanup` ANTES do `rm -f "$SERVICE_JSON_FILE"` e deixaria a
        # senha do servidor em TEXTO CLARO dentro da arvore do repo (symlink
        # ~/.config/opencode). O `|| log_warn` isola a falha: a remocao
        # acontece MESMO ASSIM.
        if persist_route "$final_route"; then
            log_info "Route do OpenTunnel preservada em $ROUTE_FILE (600) — a URL publica nao muda na proxima execucao."
        else
            log_warn "nao foi possivel persistir a route no cleanup — o service.json sera removido mesmo assim"
        fi
        # HIGIENE (OBS-006): a escrita que falhou acima pode ter deixado o
        # `.tmp` da route orfao (o `mv -f` e a ultima etapa) — remove.
        # OBS-02: protegido (`|| log_warn`) — a falha nao pode abortar o
        # `trap cleanup` sob `set -e` (o `exit "$exit_code"` seria perdido).
        rm -f "$ROUTE_FILE.tmp" 2>/dev/null || log_warn "nao foi possivel remover o .tmp da route ($ROUTE_FILE.tmp) — remova manualmente se necessario."
    fi
    # POSSE DO service.json (FIND-001): o cleanup so remove o arquivo quando o
    # launcher o escreveu/assumiu. Um `service.json` de OUTRO dono (servico
    # iniciado fora do launcher) e PRESERVADO — o launcher nao tocou no servico.
    #
    # OBS-02: o `rm -f` e PROTEGIDO (`|| log_warn`) — sob `set -e`, uma falha
    # abortaria o `trap cleanup` e o `exit "$exit_code"` (o codigo de saida do
    # launcher) seria perdido. O warn deixa explicito o residuo: o
    # `service.json` guarda a senha do servidor em TEXTO CLARO dentro da arvore
    # do repo (symlink ~/.config/opencode).
    if [ "$SERVICE_JSON_OWNED" = "true" ]; then
        rm -f "$SERVICE_JSON_FILE" 2>/dev/null || log_warn "nao foi possivel remover o service.json ($SERVICE_JSON_FILE) — ele contem a senha do servidor em TEXTO CLARO dentro do repo; remova manualmente."
    else
        log_info "service.json nao e do launcher — preservado (o launcher nao tocou no servico.)"
    fi
    # O codigo de saida e preservado (o `exit` explicito mantem o status do
    # launcher; a guarda de integridade pode apenas PROMOVE-lo para != 0).
    exit "$exit_code"
}

# Encerramento adiado: um SIGTERM/SIGINT durante a secao critica (config ->
# service start -> pair -> handoffs) NAO aborta no meio — o launcher conclui a
# secao critica e so entao sai, deixando sempre um estado consistente (os 3
# handoffs gravados). Sem isso, um `kill` durante o `pair` deixaria o device
# exposto sem URL/link/senha entregues.
#
# O `sleep` do laco e um FILHO deste launcher: se nao for morto aqui, ele
# vira orfao (PPID 1) e se acumula a cada execucao (FIND-004). O `wait`
# retorna quando o `sleep` morre, o laco sai e o cleanup (trap EXIT) roda.
request_shutdown() {
    SHUTDOWN_REQUESTED="true"
    [ -n "$SLEEP_PID" ] && kill "$SLEEP_PID" 2>/dev/null || true
    log_info "Sinal de encerramento recebido — concluindo a secao critica antes de sair."
}

# ---------------------------------------------------------------------------
# Lock: serializa as execucoes do launcher (FIND-007)
# ---------------------------------------------------------------------------
#
# Sem lock, 2 launchers concorrentes disputam o mesmo service.json e o mesmo
# daemon. O lock e adquirido ANTES dos traps: um launcher que nao consegue o
# lock aborta SEM tocar no service.json nem no daemon do outro.
exec 9>"$LOCK_FILE"
if ! flock -w 10 9; then
    log_error "Outro launcher do OpenTunnel ja esta em execucao (lock $LOCK_FILE). Abortando sem tocar no servico existente."
    exit 1
fi

# O `trap cleanup EXIT` NAO e instalado aqui (FIND-001): um `exit 1` nas
# pre-condicoes (binario ausente, config invalida, python3 ausente) dispararia
# o cleanup, que removeria um `service.json` de OUTRO dono. O trap e instalado
# depois das pre-condicoes, quando o launcher passa a poder tocar no servico.
trap request_shutdown INT TERM

# ---------------------------------------------------------------------------
# Pre-condicoes
# ---------------------------------------------------------------------------

if ! command -v "$OPENCODE_BIN" >/dev/null 2>&1; then
    log_error "$OPENCODE_BIN nao encontrado no PATH do proot."
    exit 1
fi

case "$OPENCODE_CONFIG" in
    /*) ;;
    *) log_error "OPENCODE_CONFIG precisa ser path absoluto (obtido: $OPENCODE_CONFIG)"; exit 1 ;;
esac

if [ ! -f "$OPENCODE_CONFIG" ]; then
    log_error "opencode.json do repo nao encontrado: $OPENCODE_CONFIG"
    exit 1
fi

if ! command -v python3 >/dev/null 2>&1; then
    log_error "python3 nao encontrado no PATH do proot (necessario para ler o service.json e o RENDER_API_KEY)."
    exit 1
fi

# Daqui em diante o launcher pode tocar no servico: o cleanup passa a ser
# instalado (FIND-001). Ate as pre-condicoes, um `exit 1` nao executa NADA —
# o `service.json` de outro dono fica intacto.
trap cleanup EXIT

# A versao NAO e consultada aqui de proposito: cada invocacao da CLI custa
# ~1-4 s neste device e o launcher precisa caber na janela de 15 s do
# Verification da T14. Use `opencode2-latest --version` para diagnostico.
log_info "Launcher do canal OpenTunnel (service mode) — binario: $OPENCODE_BIN ($(command -v "$OPENCODE_BIN"))"
log_info "OPENCODE_CONFIG (absoluto): $OPENCODE_CONFIG"
log_info "Log do launcher (600): $LAUNCHER_LOG_FILE"

# Detecta o estado ANTES de qualquer `service set`: no V2, um `service set`
# (ex.: `service set password`) envia SIGTERM ao daemon em execucao para que
# ele recarregue a config — ou seja, o daemon cai no meio da configuracao.
# O PID do daemon ANTES e medido para decidir a POSSE no cleanup (FIND-007).
#
# TEM de ser ANTES do snapshot do config global (0b): o snapshot pode ABORTAR
# o launcher (saneamento falhou) e o cleanup roda mesmo assim — sem o PID de
# referencia (DAEMON_PID_BEFORE vazio), o cleanup adotaria QUALQUER daemon
# pre-existente (`current_pid != ""`) e chamaria `service stop` em um servico
# que este launcher NAO criou (violacao de posse, FIND-001).
DAEMON_PID_BEFORE="$(service_daemon_pid || true)"
if [ -n "$DAEMON_PID_BEFORE" ]; then
    log_info "Servico background ja estava ativo no inicio (PID $DAEMON_PID_BEFORE) — os 'service set' o encerram (SIGTERM) e o 'service start' sobe um daemon NOVO; o PID inicial fica so como referencia de posse no cleanup."
else
    log_info "Nenhum servico background ativo no inicio — o daemon do 'service start' sera um daemon NOVO deste launcher."
fi

# ---------------------------------------------------------------------------
# 0b) Guarda de integridade do config global (FIND-016)
# ---------------------------------------------------------------------------
#
# O config global versionado NAO pode ficar com a RENDER_API_KEY em texto
# claro. O hash e uma copia byte-exata do conteudo original sao registrados
# ANTES da secao critica; no fim (e no cleanup) o launcher verifica, restaura
# e aborta se a chave em claro tiver sido introduzida.
#
# O snapshot ABORTA o launcher quando o saneamento nao surtiu efeito
# (FIND-NEW-001): sem essa checagem, um snapshot CONTAMINADO seria tirado e
# restaurado no fim (devolvendo o segredo ao arquivo versionado).
if ! snapshot_global_config; then
    exit 1
fi

# ---------------------------------------------------------------------------
# 1) OPENCODE_CONFIG — path absoluto, exportado para o daemon herdar
# ---------------------------------------------------------------------------

export OPENCODE_CONFIG

# DB ISOLADO por invocacao (FIND-003): o daemon do service mode do V2 nao
# pode abrir o DB padrao compartilhado fora do isolamento deste launcher.
export OPENCODE_DB="$SERVICE_DB"
log_info "DB isolado do service mode: $SERVICE_DB (o DB padrao em ~/.local/share/opencode/opencode.db NAO e tocado)."

# Endurece o log do V2 ANTES de qualquer `service set` (FIND-002).
harden_v2_log
# Redige o que ficou de execucoes anteriores (o CLI do V2 loga o proprio argv).
REDACTED_BEFORE="$(redact_v2_log_secrets || true)"
log_info "Log do V2 endurecido (chmod 600): $V2_LOG_FILE — MITIGACAO: o CLI do V2 sempre loga o argv; 'service set <chave> <valor>' expoe o valor no log e no ps (CWE-214); linhas de argv saneadas: ${REDACTED_BEFORE:-0} (execucoes anteriores)."

# ---------------------------------------------------------------------------
# 2) service set password <senha>
# ---------------------------------------------------------------------------

# Garante um service.json VALIDO com a route persistida E a senha persistida
# ANTES de qualquer `service set` (FIND-005 x FIND-002): o V2 regenera
# `remote.route` quando o arquivo viola o schema — e a URL publica mudaria a
# cada execucao; e, sem a senha no arquivo, um `service start` fora do
# launcher subiria o daemon com uma senha nova (401 na senha do usuario).
SERVER_PASSWORD="$(resolve_server_password)"
log_info "Senha do servidor obtida de $SECRET_PASSWORD_FILE (fora do repo, chmod 600)."
restore_route "$SERVER_PASSWORD"

# A route esperada e lida da copia persistida ANTES do primeiro `service set`.
# O `service set password` pode reescrever o service.json; se o V2 descartar
# a route por causa de um schema invalido, o guard abaixo aborta em vez de
# persistir silenciosamente uma URL nova (FIND-001).
EXPECTED_ROUTE="$(cat "$ROUTE_FILE" 2>/dev/null || true)"
EXPECTED_ROUTE="${EXPECTED_ROUTE%$'\r'}"
log_info "Route esperada antes do primeiro service set: ${EXPECTED_ROUTE:-<vazia>}."
run_critical "$OPENCODE_BIN" service set password -- "$SERVER_PASSWORD"
# POSSE (FIND-001): o `service set password` grava/assumiu o `service.json`
# (tambem quando o `restore_route` nao tinha route para escrever) — o cleanup
# pode remove-lo ao encerrar.
SERVICE_JSON_OWNED="true"
# Redige a senha imediatamente: se o guard abortar, o log nao deve manter o
# valor em texto claro.
REDACTED_VALUES="$(redact_v2_log_values "$SERVER_PASSWORD" || true)"
log_info "Senha redigida no log do V2: ${REDACTED_VALUES:-0} ocorrencia(s) (in-place: inode, tamanho e offset preservados)."
check_route_preserved "$EXPECTED_ROUTE" "service set password"

# ---------------------------------------------------------------------------
# 3) service set env RENDER_API_KEY <valor> — origem explicita
# ---------------------------------------------------------------------------

RENDER_API_KEY=""
RENDER_KEY_SOURCE=""
# O arquivo dedicado e mantido pelo USUARIO: vazio/só-whitespace e tratado
# como AUSENTE (o loop abaixo segue para os shell rc). Log informativo SEM
# expor o valor.
if [ -f "$RENDER_KEY_FILE" ] \
    && [ -z "$(tr -d '[:space:]' < "$RENDER_KEY_FILE" 2>/dev/null || true)" ]; then
    log_info "Arquivo dedicado $RENDER_KEY_FILE vazio/só-whitespace — tratado como ausente; seguindo para os shell rc."
fi
for key_file in "${RENDER_KEY_FILES[@]}"; do
    if [ -z "$RENDER_API_KEY" ]; then
        if RENDER_API_KEY="$(extract_render_api_key "$key_file")"; then
            if [ "$key_file" = "$RENDER_KEY_FILE" ]; then
                RENDER_KEY_SOURCE="arquivo dedicado $RENDER_KEY_FILE"
                RENDER_API_KEY_STATUS="present (arquivo dedicado $RENDER_KEY_FILE)"
            else
                RENDER_KEY_SOURCE="shell rc $key_file"
                RENDER_API_KEY_STATUS="present (shell rc $key_file)"
            fi
        fi
    fi
done

if [ -n "$RENDER_API_KEY" ]; then
    log_info "RENDER_API_KEY obtido de $RENDER_KEY_SOURCE (nao e lido do .env do repo)."
    run_critical "$OPENCODE_BIN" service set env RENDER_API_KEY -- "$RENDER_API_KEY"
    # Redige os dois segredos do log do V2 (FIND-002): o CLI acabou de logar o
    # proprio argv com a senha e a chave.
    REDACTED_VALUES="$(redact_v2_log_values "$SERVER_PASSWORD" "$RENDER_API_KEY" || true)"
    log_info "Segredos redigidos no log do V2: ${REDACTED_VALUES:-0} ocorrencia(s) (in-place: inode, tamanho e offset preservados)."
    check_route_preserved "$EXPECTED_ROUTE" "service set env"
else
    # STATUS EFETIVO (FIND-004 da 9a revisao): o `restore_route` reaplica o
    # `service-config.json` via `data.setdefault(key, value)` e `env` esta
    # entre as chaves preservadas — logo, mesmo com a chave AUSENTE na fonte
    # (`/root/.bashrc` / `/root/.profile`), o `service.json` restaurado
    # CONTINUA carregando a chave obsoleta e o daemon sobe com ela. Reportar
    # `missing` seria falso: o status tem de refletir o valor EFETIVO.
    EFFECTIVE_RENDER_KEY="$(read_service_json_field env.RENDER_API_KEY "$SERVICE_JSON_FILE" 2>/dev/null || true)"
    if [ -n "$EFFECTIVE_RENDER_KEY" ]; then
        RENDER_KEY_SOURCE="${RENDER_KEY_FILES[*]}"
        RENDER_API_KEY_STATUS="stale (persistido em $SERVICE_CONFIG_FILE; ausente em $RENDER_KEY_SOURCE)"
        log_warn "RENDER_API_KEY ausente nas origens consultadas (arquivo dedicado + shell rc: ${RENDER_KEY_FILES[*]}) mas PRESENTE no service.json restaurado (persistido em $SERVICE_CONFIG_FILE) — 'service set env' PULADO; o daemon sobe com a chave obsoleta (status: stale)."
    else
        RENDER_API_KEY_STATUS="missing"
        log_warn "RENDER_API_KEY nao encontrado em nenhuma origem consultada (arquivo dedicado + shell rc: ${RENDER_KEY_FILES[*]}) — 'service set env' PULADO (o MCP 'render' vai falhar no daemon)."
    fi
    unset EFFECTIVE_RENDER_KEY
    REDACTED_VALUES="$(redact_v2_log_values "$SERVER_PASSWORD" || true)"
    log_info "Senha redigida no log do V2: ${REDACTED_VALUES:-0} ocorrencia(s)."
fi
unset RENDER_API_KEY

# ---------------------------------------------------------------------------
# 4) service set remote true
# ---------------------------------------------------------------------------
#
# A route e PRESERVADA: com o service.json no schema V2 valido (garantido por
# `restore_route` acima), o V2 reaproveita `remote.route` — o passo so
# REGENERA a route quando o arquivo viola o schema (FIND-005).
# O passo e sempre executado porque ele tambem garante que o tunel OpenTunnel
# esteja de pe (o `service set` anterior derrubou o daemon em execucao).
run_critical "$OPENCODE_BIN" service set remote true
check_route_preserved "$EXPECTED_ROUTE" "service set remote true"
ROUTE_AFTER="$(current_service_route)"
if [ -n "$ROUTE_AFTER" ]; then
    persist_route "$ROUTE_AFTER"
    log_info "Route do OpenTunnel preservada (remote.route=$ROUTE_AFTER) — a URL publica nao muda."
else
    log_error "Route descartada/regenerada pelo V2 (${EXPECTED_ROUTE:-<vazia>} -> <vazia>) — o service.json violava o schema estrito."
    exit 1
fi

# ---------------------------------------------------------------------------
# 4b) disabled=false — o `pair` falha com o servico desabilitado. So grava
# quando o service.json realmente tem `disabled: true` (evita uma invocacao
# extra da CLI, que custa ~1 s neste device).
if [ "$(read_service_json_field disabled "$SERVICE_JSON_FILE" 2>/dev/null || true)" = "true" ]; then
    log_info "Servico marcado como disabled — corrigindo para disabled=false."
    run_critical "$OPENCODE_BIN" service set disabled false
    check_route_preserved "$EXPECTED_ROUTE" "service set disabled false"
else
    log_info "disabled ja esta false (pair funciona)."
fi

# 4c) Porta do service mode — leitura para log e status: a porta configurada
# e lida do service.json; se nao houver, vale o default do canal `latest`
# (49374).
SERVICE_PORT="$(read_service_json_field port "$SERVICE_JSON_FILE" 2>/dev/null || true)"
[ -n "$SERVICE_PORT" ] || SERVICE_PORT="$DEFAULT_SERVICE_PORT"
log_info "Porta do service mode: $SERVICE_PORT."

# ---------------------------------------------------------------------------
# 5) service start
# ---------------------------------------------------------------------------

# `service start` tambem vai para arquivo (mesmo motivo do `pair`): um SIGTERM
# durante a execucao nao pode orfa o comando nem perder a saida.
# ESCRITA ATOMICA (FIND-011): o comando escreve no `.tmp` (600) e o `mv -f`
# publica o resultado — o redirect direto `>` TRUNCA o arquivo pre-existente
# e PRESERVA o modo dele (644 -> 644 durante a escrita da saida).
SERVICE_START_TMP="$SERVICE_START_FILE.tmp"
: > "$SERVICE_START_TMP"
chmod 600 "$SERVICE_START_TMP"
if ! run_critical "$OPENCODE_BIN" service start > "$SERVICE_START_TMP" 2>&1; then
    if service_daemon_running; then
        log_warn "service start retornou erro, mas o daemon esta ativo — seguindo para o pair."
    else
        log_error "service start falhou:"
        cat "$SERVICE_START_TMP" >&2
        rm -f "$SERVICE_START_TMP"
        exit 1
    fi
fi
mv -f "$SERVICE_START_TMP" "$SERVICE_START_FILE"
cat "$SERVICE_START_FILE"

# Status consultavel do RENDER_API_KEY (FIND-015): o `warn` sozinho degrada o
# MCP `render` em silencio.
printf 'RENDER_API_KEY=%s\n' "$RENDER_API_KEY_STATUS" >> "$SERVICE_START_FILE"
log_info "RENDER_API_KEY=$RENDER_API_KEY_STATUS (registrado em $SERVICE_START_FILE)."

# Posse do daemon por PID (FIND-007): o `service start` pode ter trazido um
# daemon NOVO (os `service set` matam o daemon em execucao).
#
# A DECISAO de posse NAO e tomada aqui: ela vive no cleanup e usa o PID ATUAL
# (FIND-001 da 9a revisao) — o snapshot do inicio nao decide. Estas linhas sao
# so o diagnostico do que o `service start` deixou no ar.
STARTED_DAEMON_PID="$(wait_for_daemon_pid || true)"
if [ -n "$STARTED_DAEMON_PID" ]; then
    if [ -z "$DAEMON_PID_BEFORE" ] || [ "$STARTED_DAEMON_PID" != "$DAEMON_PID_BEFORE" ]; then
        log_info "Daemon do service mode sob este launcher: PID $STARTED_DAEMON_PID."
    else
        log_info "Daemon do service mode ja era o PID $STARTED_DAEMON_PID — este launcher nao o encerrara no cleanup."
    fi
else
    log_warn "Nao foi possivel identificar o PID do daemon apos o start — o cleanup decidira a posse pelo PID ATUAL."
fi

# ---------------------------------------------------------------------------
# 6) pair --remote --yes — URL publica + pairing link (reemitido a cada execucao)
# ---------------------------------------------------------------------------
#
# O pairing link e ONE-TIME (expira em 5 min e cada `pair` reemite outro):
# restarts de rotina NAO precisam reemitir o link. O wrapper Termux pergunta
# [S/n] antes de lancar e repassa a decisao via OPENCODE_SKIP_PAIR=1; parear
# de novo so e necessario para conectar um device/browser NOVO.

if [ "${OPENCODE_SKIP_PAIR:-0}" = "1" ]; then
    log_info "Pair pulado (OPENCODE_SKIP_PAIR=1)"
    # Sem `pair` nao ha link novo de onde extrair o host: a URL publica e
    # estavel (a route foi preservada e guardada no passo 4) e a fonte e o
    # status da execucao anterior ($STATUS_FILE, linha `url=` — o arquivo NAO
    # e removido no cleanup, FIND-015). Sem `sed` (deny-list): grep + expansao
    # de parametro; o `|| true` e OBRIGATORIO (FIND-002) com `set -euo pipefail`.
    PUBLIC_URL="$(grep '^url=' "$STATUS_FILE" 2>/dev/null | head -n1 || true)"
    PUBLIC_URL="${PUBLIC_URL#url=}"
    # Guard de consistencia (estrutura medida em 08/12/2026: o host publicado
    # e `<route>.<dominio>`). Se o host nao comecar pela route ATUAL, o status
    # esta STALE (a route foi regenerada) e a URL nao pode ser entregue como
    # se fosse a do tunel que acabou de subir — falha rapida, sem parear.
    case "$PUBLIC_URL" in
        "https://$ROUTE_AFTER".*) : ;;
        *)
            log_error "OPENCODE_SKIP_PAIR=1 sem URL publica consistente (url do status: ${PUBLIC_URL:-<vazio>}; route atual: ${ROUTE_AFTER:-<vazia>})."
            log_error "Rode UMA execucao sem OPENCODE_SKIP_PAIR para reemitir o pairing link e o status."
            exit 1
            ;;
    esac
    # O handoff do pair e gravado MESMO ASSIM (contrato dos 3 handoffs que o
    # wrapper espera: url, pair, password — sem ele o wrapper esperaria 90s e
    # falharia). O conteudo e a NOTA abaixo, nao um link: o link anterior era
    # one-time e ja expirou. O wrapper reconhece a nota (ele proprio pediu o
    # skip) e nao a valida como URL.
    PAIR_LINK="pair pulado nesta execução (OPENCODE_SKIP_PAIR=1)"
else
    log_info "Emitindo o pairing link (pair --remote --yes)..."
    # A saida vai para um arquivo (fora do repo) em vez de command substitution:
    # assim o `pair` e um filho direto do launcher e um SIGTERM durante a execucao
    # nao o orfa — o bash adia o trap ate o comando terminar.
    mkdir -p "$SECRET_DIR"
    chmod 700 "$SECRET_DIR" 2>/dev/null || true
    # ESCRITA ATOMICA (FIND-011): idem do `service start` — o comando escreve no
    # `.tmp` (600) e o `mv -f` publica o resultado (o redirect direto `>`
    # TRUNCA o arquivo pre-existente e PRESERVA o modo dele).
    PAIR_OUTPUT_TMP="$PAIR_OUTPUT_FILE.tmp"
    : > "$PAIR_OUTPUT_TMP"
    chmod 600 "$PAIR_OUTPUT_TMP"
    if ! run_critical "$OPENCODE_BIN" pair --remote --yes > "$PAIR_OUTPUT_TMP" 2>&1; then
        log_error "pair --remote --yes falhou:"
        # A saida bruta do `pair` pode conter o PAIRING LINK e
        # o stderr do launcher pode acabar num log legivel por outros (FIND-003):
        # o link e REDIGIDO antes de despejar. Sem `sed` (deny-list) — a redacao e
        # feita em python3.
        python3 - "$PAIR_OUTPUT_TMP" <<'PY' >&2
import re, sys
data = open(sys.argv[1], encoding="utf-8", errors="replace").read()
sys.stdout.write(re.sub(r"/auth/connect/[A-Za-z0-9_-]+", "/auth/connect/<REDACTED>", data))
PY
        rm -f "$PAIR_OUTPUT_TMP"
        exit 1
    fi
    mv -f "$PAIR_OUTPUT_TMP" "$PAIR_OUTPUT_FILE"
    # O pairing link NAO e impresso no stdout (FIND-013): ele e um segredo de uso
    # unico e o stdout do launcher pode acabar num log legivel por outros. O
    # handoff local ja o tem.

    # O `|| true` e OBRIGATORIO (FIND-002): com `set -euo pipefail`, um `grep`
    # sem match devolve 1 e o pipeline inteiro devolve 1 — o `set -e` abortaria o
    # launcher ANTES do `if [ -z "$PAIR_LINK" ]`, com exit 1 mudo e sem
    # diagnostico. Com o `|| true` o pipeline devolve 0 e o branch de erro
    # (que da o diagnostico) fica ALCANCAVEL.
    PAIR_LINK="$(grep -oE 'https://[A-Za-z0-9.-]+/auth/connect/[A-Za-z0-9_-]+' "$PAIR_OUTPUT_FILE" | head -n1 || true)"
    if [ -z "$PAIR_LINK" ]; then
        log_error "Nao foi possivel extrair o pairing link da saida do pair."
        exit 1
    fi
    # URL publica = o pairing link SEM o caminho `/auth/connect/<token>`. Sem
    # `sed` (deny-list): o corte e feito em python3 e o link NUNCA vai pelo argv
    # (ele passaria a ser visivel no `ps` — FIND-013).
    PUBLIC_URL="$(printf '%s' "$PAIR_LINK" | python3 -c 'import sys; sys.stdout.write(sys.stdin.read().split("/auth/connect/", 1)[0])')"
fi

# ---------------------------------------------------------------------------
# Handoffs (nomes fixos) + notificacao ntfy
# ---------------------------------------------------------------------------

# Escrita ATOMICA com modo GARANTIDO (FIND-003): o redirect `>` TRUNCA o
# arquivo existente e PRESERVA o modo dele — um handoff pre-existente em 644
# continuaria 644 (o `umask 077` so vale para arquivos NOVOS). O padrao
# `escrever .tmp -> chmod 600 -> mv` garante o modo 600 no arquivo final (o
# `mv` substitui o inode) e nao deixa janela de leitura em 644.
for f in "$HANDOFF_URL" "$HANDOFF_PAIR" "$HANDOFF_PASSWORD"; do
    : > "$f.tmp"
    chmod 600 "$f.tmp"
done
printf '%s\n' "$PUBLIC_URL"     > "$HANDOFF_URL.tmp"
printf '%s\n' "$PAIR_LINK"      > "$HANDOFF_PAIR.tmp"
printf '%s\n' "$SERVER_PASSWORD" > "$HANDOFF_PASSWORD.tmp"
mv -f "$HANDOFF_URL.tmp" "$HANDOFF_URL"
mv -f "$HANDOFF_PAIR.tmp" "$HANDOFF_PAIR"
mv -f "$HANDOFF_PASSWORD.tmp" "$HANDOFF_PASSWORD"

log_info "Handoff URL publica:  $HANDOFF_URL"
log_info "Handoff pairing link: $HANDOFF_PAIR"
log_info "Handoff senha (600):  $HANDOFF_PASSWORD"

# Status consultavel APOS o launcher encerrar (FIND-015): o `warn` sozinho
# degrada o MCP `render` em silencio e o `service-start.txt` (saida bruta) e
# removido no cleanup. Este arquivo NAO e removido e NAO contem segredo.
{
    printf 'url=%s\n' "$PUBLIC_URL"
    printf 'port=%s\n' "$SERVICE_PORT"
    printf 'route=%s\n' "$(current_service_route)"
    printf 'render_api_key=%s\n' "$RENDER_API_KEY_STATUS"
    printf 'password_file=%s\n' "$SECRET_PASSWORD_FILE"
    printf 'updated_at=%s\n' "$(date '+%d/%m/%Y:%H:%M')"
} > "$STATUS_FILE.tmp"
chmod 600 "$STATUS_FILE.tmp"
mv -f "$STATUS_FILE.tmp" "$STATUS_FILE"
log_info "Status consultavel gravado em $STATUS_FILE (600)."

# Redige os valores que o CLI do V2 acabou de logar no proprio argv
# (FIND-002): a senha e o RENDER_API_KEY nao podem ficar em texto claro no
# log, mesmo com o arquivo em modo 600.
REDACTED_AFTER="$(redact_v2_log_secrets || true)"
log_info "Log do V2: linhas de argv saneadas: ${REDACTED_AFTER:-0} (apos a secao critica; in-place: inode, tamanho e offset preservados)."

NTFY_TOPIC="$(resolve_ntfy_topic)"
# MUDANCA 07/12/2026: a senha passa a ir NO CORPO da notificacao (o TOPICO
# aleatorio e a credencial — ver comentario de notify_ntfy; substitui o
# FIND-001). O `$SECRET_PASSWORD_FILE` (= $SECRET_DIR/password) e lido aqui;
# se o arquivo nao existir, o cat falha silenciosamente (`|| true`, obrigatorio
# com `set -e`) e a funcao envia SEM a senha (WARN dentro dela). O handoff
# local segue como fallback.
# MUDANCA 09/12/2026 (pedido do usuario): o pairing link passa a ir NO CORPO
# TAMBEM. A fonte e o proprio `PAIR_LINK`, que o launcher ja tem em escopo
# (o handoff $HANDOFF_PAIR e gravado dele). No skip, `PAIR_LINK` e a nota
# "pair pulado nesta execução..." (nao um link); o booleano OPENCODE_SKIP_PAIR
# — a MESMA condicao do branch do par acima — decide pelo VAZIO, que cai no
# texto "nao emitido" da notify_ntfy (o link anterior era one-time e ja
# expirou — envia-lo seria enganoso). No fluxo nao-skip, `PAIR_LINK` e SEMPRE
# a URL extraida (o launcher aborta se a extracao falhar), entao o booleano
# basta: nenhum string-matching no texto da nota (FIND-002).
if [ "${OPENCODE_SKIP_PAIR:-0}" = "1" ]; then
    PAIR_LINK_NTFY=""
else
    PAIR_LINK_NTFY="$PAIR_LINK"
fi
notify_ntfy "$NTFY_TOPIC" "$PUBLIC_URL" "$(cat "$SECRET_PASSWORD_FILE" 2>/dev/null || true)" "$PAIR_LINK_NTFY"
log_info "Notificacao ntfy: URL publica + senha + pairing link para o topic ALEATORIO '$NTFY_TOPIC' (persistido em $NTFY_TOPIC_FILE, 600) — o TOPICO e a credencial (rev. do FIND-001, 07/12/2026); entrega verificada por HTTP."

# GUARDA DE INTEGRIDADE (FIND-016): o config global versionado nao pode
# terminar a execucao com a chave em claro. Se a chave em claro tiver sido
# introduzida durante a secao critica, o conteudo original e restaurado e o
# launcher ABORTA (exit != 0) — a chave nunca e impressa.
if ! verify_global_config_integrity "a secao critica"; then
    exit 1
fi

# Secao critica concluida: se ha um pedido de encerramento pendente, sai agora.
if [ "$SHUTDOWN_REQUESTED" = "true" ]; then
    log_info "Secao critica concluida — encerrando."
    exit 143
fi

# ---------------------------------------------------------------------------
# Fica em foreground: o daemon do service mode e quem sustenta o tunel,
# mas o launcher precisa ficar vivo para o wrapper Termux
# manter o PID file valido e para o trap saber o que encerrar.
# ---------------------------------------------------------------------------

log_info "Launcher ativo. Ctrl-C / SIGTERM encerra apenas o servico iniciado por ele."
while [ "$SHUTDOWN_REQUESTED" = "false" ]; do
    # O fd 9 (lock) e FECHADO no filho: um `sleep` orfao (launcher morto com
    # SIGKILL) reteria o lock para sempre e nenhum launcher voltaria a rodar.
    sleep 3600 9>&- &
    SLEEP_PID=$!
    # O trap pode ter disparado ENTRE a checagem do laco e o start do sleep:
    # o sleep novo precisa ser morto aqui (senao vira orfao, PPID 1).
    if [ "$SHUTDOWN_REQUESTED" = "true" ]; then
        kill "$SLEEP_PID" 2>/dev/null || true
    fi
    wait "$SLEEP_PID" || true
    # SLEEP_PID NAO e zerado aqui: o cleanup (trap EXIT) usa esse PID para
    # garantir que o `sleep` nao vire orfao (FIND-004).
done
log_info "Encerramento solicitado — saindo."
