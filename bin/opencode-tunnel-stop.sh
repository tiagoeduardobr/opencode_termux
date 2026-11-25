#!/data/data/com.termux/files/usr/bin/bash
# Stop script (Termux-side) do canal OpenTunnel (service mode do OpenCode V2).
#
# DOIS SHELLS (arquitetura critica do plano):
#   - este script roda no TERMUX (shebang Termux, invocado pelo alias);
#   - o daemon do service mode e o binario do V2 vivem DENTRO do proot.
# Por isso a PARADA CANONICA (`<V2_BIN> service stop`) e a VARREDURA de
# residuais rodam DENTRO do proot (via `proot-distro login ubuntu
# --shared-tmp`) e o cleanup dos artefatos COMPARTILHADOS (service.json,
# handoffs, PID file) roda aqui no Termux.
#
# MEDIDO na sessao da T15 (ainda nao registrado em
# docs/opencode-v2-facts-20261109.md — pendente de registro): o SIGTERM no PID do
# proot NAO propaga para o launcher interno — por isso o stop nao pode
# confiar SO em matar o PID do proot: ele precisa de `service stop` +
# varredura de residuais + (se ainda existir) do launcher interno.
#
# REGRA DE OURO (ADR-009): o `opencode` do Termux e filho do TUI — nunca
# identificar por string generica e nunca usar `pkill -f "opencode web"`.
set -uo pipefail
umask 077

SCRIPT_DIR="$(cd "$(dirname "$0")/.." && pwd)"

# Configuracao sempre vem da raiz do repo, nunca do CWD.
if [ -f "$SCRIPT_DIR/.env" ]; then
    set -a; source "$SCRIPT_DIR/.env"; set +a
fi

# Binario do V2. Antes do cutover (T24) o `opencode` ainda e o V1 1.19.3, que
# NAO possui o subcomando `service` — por isso o default e `opencode2-latest`.
# Apos o cutover o default passa a ser `opencode`.
OPENCODE_BIN="${OPENCODE_BIN:-opencode2-latest}"

# Handoffs e PID file vivem no $PREFIX/tmp do Termux (dentro do proot, /tmp e
# o mesmo lugar via --shared-tmp).
if [ -n "${PREFIX:-}" ]; then
    TMP_DIR="$PREFIX/tmp"
else
    TMP_DIR="/tmp"
fi

PID_FILE="${PID_FILE:-$TMP_DIR/opencode_tunnel.pid}"
LOG_FILE="${LOG_FILE:-$TMP_DIR/opencode_tunnel.log}"
HANDOFF_URL="$TMP_DIR/opencode_tunnel_url.txt"
HANDOFF_PAIR="$TMP_DIR/opencode_tunnel_pair.txt"
HANDOFF_PASSWORD_FILE="$TMP_DIR/opencode_tunnel_password.txt"

# O `service.json` e COMPARTILHADO: `~/.config/opencode` e um symlink para o
# `.config/opencode/` do repo. O arquivo guarda a senha do servidor em TEXTO
# CLARO dentro do repo — por isso a remocao nunca pode ser abortada por outra
# falha. Removemos SO o `service.json` (o `opencode.jsonc` versionado nunca
# e tocado).
SERVICE_JSON_FILE="$SCRIPT_DIR/.config/opencode/service.json"
# OBS-005: `$HOME` pode estar indefinido — sob `set -u` a expansao abortaria o
# script ANTES do bloco de cleanup (a senha do servidor em TEXTO CLARO ficaria
# dentro do repo). `${HOME:-}` nunca aborta; o path resultante so e usado no
# cleanup, onde a resolucao do HOME e verificada de novo.
SERVICE_JSON_ALT="${HOME:-}/.config/opencode/service.json"

# A route persistida fora do repo ($SECRET_DIR/route) e a identidade
# (~/.local/share/opentunnel) sao PRESERVADAS: a route mantem a URL publica
# estavel. A identidade so e removida sob a flag explicita --purge-identity
# (e a remocao roda DENTRO do proot, onde ela vive).
PURGE_IDENTITY="false"

log() {
    local level="$1"; shift
    case "$level" in
        INFO)  echo "[INFO] $*" ;;
        WARN)  echo "[WARN] $*" >&2 ;;
        ERROR) echo "[ERROR] $*" >&2 ;;
    esac
}

usage() {
    cat <<'EOF'
Uso: opencode-tunnel-stop.sh [--purge-identity]

  --purge-identity  remove a identidade do OpenTunnel (~/.local/share/opentunnel/default)
                    DENTRO do proot. Sem a flag, a identidade e a route sao preservadas
                    (a URL publica continua a mesma na proxima execucao).
EOF
}

# Flags (a remocao da identidade SO ocorre sob flag explicita).
for arg in "$@"; do
    case "$arg" in
        --purge-identity) PURGE_IDENTITY="true" ;;
        -h|--help) usage; exit 0 ;;
        *) log ERROR "Opcao desconhecida: $arg"; usage >&2; exit 2 ;;
    esac
done

# ADR-009: `kill -0` retorna 0 para processos zumbis — nao e teste de vida.
is_zombie() {
    local pid="$1" stat
    stat=$(ps -o stat= -p "$pid" 2>/dev/null | tr -d ' ')
    case "$stat" in
        Z*) return 0 ;;
        *)  return 1 ;;
    esac
}

# ADR-009: SIGTERM -> espera -> SIGKILL, zombie-aware.
kill_graceful() {
    local pid="$1" tries="${2:-3}" i
    kill "$pid" 2>/dev/null || true
    for ((i = 0; i < tries; i++)); do
        kill -0 "$pid" 2>/dev/null || return 0
        if is_zombie "$pid"; then
            log INFO "PID $pid virou zumbi; sera reaped pelo init."
            return 0
        fi
        sleep 1
    done
    if kill -0 "$pid" 2>/dev/null && ! is_zombie "$pid"; then
        kill -9 "$pid" 2>/dev/null || true
    fi
}

# Extrai uma chave do resumo emitido pelo payload interno do proot.
kv() {
    printf '%s\n' "$PROOT_OUTPUT" | grep -E "^$1=" | head -n1 | cut -d= -f2-
}

# ---------------------------------------------------------------------------
# Payload interno (roda DENTRO do proot)
# ---------------------------------------------------------------------------
#
# O daemon do service mode e o binario do V2 vivem no proot: a parada
# canonica e a varredura de residuais precisam rodar no MESMO ambiente em que
# o daemon foi iniciado (o launcher T14).
#
# PADRAO RESTRITO AO V2 (pre-cutover): o cmdline canonico do daemon e
# `/.l2s/.l2s.opencode0001.0002 serve --service` — ele NAO casa com
# `opencode serve` nem com `opencode2`, entao um grep por esses nomes
# reportaria 0 falsos e deixaria o servico vivo. O padrao AMPLO
# ("+[o]pencode serve|[o]pencode web") e SO para contagem e SO pos-cutover
# (ate a T24 o V1 `opencode web` esta EM PRODUCAO na 4096 e contaria como
# residual). A identificacao do processo do V1 e feita por PID file / caminho
# do binario, nunca por string generica.
INNER_PAYLOAD='
set -uo pipefail
PAYLOAD_MARKER="__OPENCODE_TUNNEL_STOP__"

# OBS-008 — PROTECAO ESTRUTURAL (nao posicional) contra falso positivo.
# O texto do payload inteiro esta no argv do shell do payload E do proot que
# o hospeda. Se um literal do padrao de residuais (sem os colchetes do truque
# `[s]erve`) entrar no payload, o proot passa a casar com o PROPRIO padrao:
# o sweep contaria o host como residual e tentaria matar o proprio pai. A
# protecao nao pode depender de o literal estar FORA do payload.
#
# (1) MARKER: um token unico que existe SO no texto do payload (nas primeiras
#     linhas do payload — offset ~20 B — para sobreviver a qualquer truncamento
#     do `ps` pelo tail). Todo processo
#     que carrega o texto do payload — o shell do payload, o proot e
#     qualquer wrapper no meio — e filtrado da lista de residuais: o falso
#     positivo e IMPOSSIVEL, onde quer que o literal esteja.
#
# (2) EXCLUSAO POR PID (abaixo): o shell do payload ($$) e o proot que o
#     hospeda ($PPID) nunca sao residuais — e a exclusao vale na CONTA (nao
#     so no kill), entao FOUND e KILLED continuam coerentes.
#
# (3) GUARD (passo 1b): detecta o literal na RAIZ e aborta explicitamente.

OPENCODE_BIN="$1"
PURGE_IDENTITY="$2"

RESIDUAL_PATTERN="[s]erve --service|[o]pencode2 serve|[o]pencode2-latest serve"
# O launcher interno e identificado pelo NOME EXATO do script deste repo
# (nunca por string generica): o alvo do kill e o PID encontrado.
LAUNCHER_PATTERN="[r]un-opentunnel\.sh"
SELF_PID_PATTERN="^(${PPID}|$$)$"

is_zombie() {
    local stat
    stat=$(ps -o stat= -p "$1" 2>/dev/null | tr -d "[:space:]")
    case "$stat" in
        Z*) return 0 ;;
        *)  return 1 ;;
    esac
}

kill_graceful() {
    local pid="$1" tries="${2:-3}" i
    kill "$pid" 2>/dev/null || true
    for ((i = 0; i < tries; i++)); do
        kill -0 "$pid" 2>/dev/null || return 0
        if is_zombie "$pid"; then
            return 0
        fi
        sleep 1
    done
    if kill -0 "$pid" 2>/dev/null && ! is_zombie "$pid"; then
        kill -9 "$pid" 2>/dev/null || true
    fi
}

# Filtro por `comm` (nunca por PID): o filtro por PID exclui so o shell pai e
# produz falso positivo nao-deterministico.
# `tr -d "[:blank:]"` (e nao "[:space:]"): o "[:space:]" apagaria tambem o
# "\n" e concatenaria todos os PIDs num token so ("11112222") — o gate de
# residuais ficaria incapaz de falhar. O "[:blank:]" remove so espaco/tab e
# PRESERVA o terminador de linha (um PID por linha).
# OBS-008: o filtro pelo MARKER e pelo PID do proprio payload e ESTRUTURAL —
# o falso positivo nao depende mais da POSICAO do literal no arquivo.
residual_pids() {
    ps -eo pid,comm,args \
        | grep -vE "^[[:space:]]*[0-9]+[[:space:]]+(bash|sh|dash|zsh|ksh|proot)[[:space:]]" \
        | grep -vF "$PAYLOAD_MARKER" \
        | grep -E "$RESIDUAL_PATTERN" \
        | grep -oE "^[[:space:]]*[0-9]+" \
        | tr -d "[:blank:]" \
        | grep -vE "$SELF_PID_PATTERN"
}

launcher_pids() {
    ps -eo pid,comm,args \
        | grep -vF "$PAYLOAD_MARKER" \
        | grep -E "$LAUNCHER_PATTERN" \
        | grep -oE "^[[:space:]]*[0-9]+" \
        | tr -d "[:blank:]"
}

# --- 1) PARADA CANONICA: <V2_BIN> service stop ---------------------------
SERVICE_STOP_RC=0
if command -v "$OPENCODE_BIN" >/dev/null 2>&1; then
    "$OPENCODE_BIN" service stop >/dev/null 2>&1 || SERVICE_STOP_RC=$?
else
    SERVICE_STOP_RC=127
fi

# --- 1b) GUARD ESTRUTURAL: o payload nao pode casar com o proprio padrao ---
# A exclusao pelo MARKER (passo 0) ja impede o falso positivo na contagem;
# este guard detecta o erro na RAIZ (um literal do padrao dentro do texto do
# payload) e aborta EXPLICITAMENTE, em vez de deixar o sweep rodar sobre um
# payload corrompido. O `service stop` canonico ja rodou (passo 1).
SELF_MATCH=0
if ps -eo args | grep -F "$PAYLOAD_MARKER" | grep -qE "$RESIDUAL_PATTERN"; then
    SELF_MATCH=1
fi
if [ "$SELF_MATCH" = "1" ]; then
    # O payload ABORTA aqui: nao houve varredura, portanto nao se emite
    # `RESIDUAIS_AFTER` (um "0" seria uma afirmacao sem evidencia). O
    # resumo incompleto e detectado no lado Termux (OBS-004) e o
    # `PAYLOAD_SELF_MATCH` e reportado explicitamente.
    echo "PAYLOAD_SELF_MATCH=1"
    echo "SERVICE_STOP_RC=$SERVICE_STOP_RC"
    exit 1
fi

# --- 2) AMOSTRAGEM INICIAL DE RESIDUAIS (restrita ao V2) -----------------
RESIDUAIS_BEFORE="$(residual_pids | wc -l | tr -d "[:space:]")"

# --- 3) LAUNCHER INTERNO (por PID, nunca por string generica) -------------
# O launcher e morto ANTES da varredura de residuais: assim ele nao pode
# ressuscitar o daemon entre a varredura e a amostragem final.
LAUNCHER_KILLED=0
for pid in $(launcher_pids); do
    [ "$pid" = "$$" ] && continue
    [ "$pid" = "$PPID" ] && continue
    kill_graceful "$pid" 10
    LAUNCHER_KILLED=$((LAUNCHER_KILLED + 1))
done

# --- 4) VARREDURA DE RESIDUAIS (restrita ao V2) --------------------------
# A lista de residuais e MATERIALIZADA UMA UNICA VEZ: `FOUND` e `KILLED` vem
# da MESMA lista, entao nao divergem por causa de um processo que morreu
# entre duas varreduras (o `trap cleanup` do launcher T14 mata o daemon de
# forma assincrona). A divergencia que sobra e de PARSE (a lista foi mal
# parseada, ex.: bug do "tr -d "[:space:]"") -> o payload reporta
# SWEEP_DIVERGENCE.
RESIDUAL_LIST="$(residual_pids)"
# NOTA DE QUOTING: o payload inteiro vive dentro de uma string delimitada por
# ASPAS SIMPLES (INNER_PAYLOAD=...). Uma aspa simples dentro do payload
# ENCERRARIA essa string e o resto seria re-parseado pelo shell de fora (o
# backslash do \n seria consumido e viraria %sn). Por isso o formato do
# printf usa ASPAS DUPLAS.
FOUND="$(printf "%s\n" "$RESIDUAL_LIST" | grep -c . || true)"
KILLED=0
for pid in $RESIDUAL_LIST; do
    [ "$pid" = "$$" ] && continue
    [ "$pid" = "$PPID" ] && continue
    kill_graceful "$pid" 3
    KILLED=$((KILLED + 1))
done
[ "$KILLED" -eq "$FOUND" ] || echo "SWEEP_DIVERGENCE=encontrados=$FOUND mortos=$KILLED"

# Amostragem FINAL: depois do kill do launcher e da varredura — e este o valor
# reportado (um daemon ressuscitado pelo launcher e contado aqui).
RESIDUAIS_AFTER="$(residual_pids | wc -l | tr -d "[:space:]")"

# --- 5) IDENTIDADE (purge explicito; a route e sempre preservada) --------
# OBS-005: `$HOME` pode estar indefinido — sob `set -u` a expansao abortaria
# o payload (e o `service.json` ficaria para tras). O path so e usado se o
# HOME existir.
# ESTADOS de IDENTITY_PURGED: 1 = removida; "absent" = nao havia identidade
# para remover; 0 = o purge falhou (ou nao foi pedido). O estado "absent" e
# DISTINTO de "1": `rm -rf` devolve 0 tambem quando o path nao existia, e
# reportar "removida" sem ter removido nada seria uma afirmacao falsa.
IDENTITY_PURGED=0
if [ "$PURGE_IDENTITY" = "true" ] && [ -n "${HOME:-}" ]; then
    if [ -e "$HOME/.local/share/opentunnel/default" ]; then
        if rm -rf "$HOME/.local/share/opentunnel/default" 2>/dev/null; then
            IDENTITY_PURGED=1
        fi
    else
        IDENTITY_PURGED="absent"
    fi
    rm -f "$HOME"/.local/share/opentunnel/*.tmp 2>/dev/null || true
fi

echo "SERVICE_STOP_RC=$SERVICE_STOP_RC"
echo "RESIDUAIS_BEFORE=$RESIDUAIS_BEFORE"
echo "RESIDUAIS_AFTER=$RESIDUAIS_AFTER"
echo "LAUNCHER_KILLED=$LAUNCHER_KILLED"
echo "IDENTITY_PURGED=$IDENTITY_PURGED"
'

run_in_proot() {
    PROOT_OUTPUT="$(proot-distro login ubuntu --shared-tmp -- bash -c "$INNER_PAYLOAD" _ "$OPENCODE_BIN" "$PURGE_IDENTITY" 2>&1)"
    PROOT_RC=$?
}

# ---------------------------------------------------------------------------
# 1) Le o PID file e para o proot (SIGTERM -> espera -> SIGKILL)
# ---------------------------------------------------------------------------
PROOT_PID=""
if [ -f "$PID_FILE" ]; then
    PROOT_PID="$(cat "$PID_FILE" 2>/dev/null || true)"
fi

PROOT_WAS_ALIVE="false"
if [ -z "$PROOT_PID" ]; then
    log INFO "Nao ha PID file do proot ($PID_FILE) — nada a parar no Termux."
elif ! kill -0 "$PROOT_PID" 2>/dev/null; then
    log WARN "PID $PROOT_PID nao esta mais rodando."
elif is_zombie "$PROOT_PID"; then
    log WARN "PID $PROOT_PID e um processo zumbi; nao pode ser morto; sera reaped pelo init."
else
    PROOT_WAS_ALIVE="true"
    log INFO "Parando o proot (PID $PROOT_PID)..."
    kill_graceful "$PROOT_PID" 3
fi

# O `service.json` existe? (a senha em texto claro esta dentro do repo)
SERVICE_JSON_EXISTED="false"
if [ -f "$SERVICE_JSON_FILE" ] || [ -f "$SERVICE_JSON_ALT" ]; then
    SERVICE_JSON_EXISTED="true"
fi

# ---------------------------------------------------------------------------
# 2) Dentro do proot: `service stop` + varredura de residuais + launcher
# ---------------------------------------------------------------------------
PROOT_OUTPUT=""
PROOT_RC=0
PROOT_AVAILABLE="false"
if command -v proot-distro >/dev/null 2>&1; then
    PROOT_AVAILABLE="true"
    log INFO "Executando a parada canonica dentro do proot (binario: $OPENCODE_BIN)..."
    run_in_proot
else
    log ERROR "proot-distro nao encontrado: a parada canonica do V2 nao pode rodar."
fi

SERVICE_STOP_RC="$(kv SERVICE_STOP_RC)"
RESIDUAIS_BEFORE="$(kv RESIDUAIS_BEFORE)"
RESIDUAIS_AFTER="$(kv RESIDUAIS_AFTER)"
LAUNCHER_KILLED="$(kv LAUNCHER_KILLED)"
IDENTITY_PURGED="$(kv IDENTITY_PURGED)"
SWEEP_DIVERGENCE="$(kv SWEEP_DIVERGENCE)"
PAYLOAD_SELF_MATCH="$(kv PAYLOAD_SELF_MATCH)"

EXIT_CODE=0
SOMETHING_TO_STOP="false"
if [ "$PROOT_WAS_ALIVE" = "true" ] || [ "$SERVICE_JSON_EXISTED" = "true" ]; then
    SOMETHING_TO_STOP="true"
fi
if [ "${RESIDUAIS_BEFORE:-0}" -gt 0 ] 2>/dev/null; then
    SOMETHING_TO_STOP="true"
fi

# OBS-004: a AUSENCIA de uma chave no payload NAO pode ser lida como
# sucesso. `kv` devolve string vazia quando a chave nao foi emitida; um
# `:-0` nesse caso transformaria "payload sem saida" em "rc=0" e o
# `service stop` seria considerado bem-sucedido sem nunca ter rodado. As 5
# chaves do resumo sao OBRIGATORIAS: se alguma faltar, o payload nao produziu
# um resumo confiavel -> `SERVICE_STOP_RC=unknown` + falha explicita.
PAYLOAD_INCOMPLETE="false"
PAYLOAD_KEYS_MISSING=""
for key in SERVICE_STOP_RC RESIDUAIS_BEFORE RESIDUAIS_AFTER LAUNCHER_KILLED IDENTITY_PURGED; do
    if [ -z "$(kv "$key")" ]; then
        PAYLOAD_INCOMPLETE="true"
        PAYLOAD_KEYS_MISSING="${PAYLOAD_KEYS_MISSING:+$PAYLOAD_KEYS_MISSING, }$key"
    fi
done
if [ "$PAYLOAD_INCOMPLETE" = "true" ]; then
    # `SERVICE_STOP_RC` deixa de ser "0" (vazio) e passa a ser "unknown": o
    # gate abaixo NAO pode mais ler a ausencia de saida do payload como
    # sucesso.
    SERVICE_STOP_RC="unknown"
    if [ "$PROOT_AVAILABLE" = "true" ]; then
        log WARN "O payload do proot nao emitiu as chaves obrigatorias ($PAYLOAD_KEYS_MISSING) — o resumo e incompleto."
    fi
    if [ "$SOMETHING_TO_STOP" = "true" ]; then
        EXIT_CODE=1
    fi
fi

if [ "$PROOT_AVAILABLE" != "true" ] || [ "$PROOT_RC" != "0" ]; then
    if [ "$SOMETHING_TO_STOP" = "true" ]; then
        log ERROR "Falha ao executar a parada canonica dentro do proot (rc=$PROOT_RC) — o servico pode continuar no ar."
        EXIT_CODE=1
    else
        log INFO "Nada a parar (proot indisponivel ou payload falho, mas nenhum servico em execucao no Termux)."
    fi
elif [ "$PAYLOAD_INCOMPLETE" = "true" ]; then
    if [ "$SOMETHING_TO_STOP" = "true" ]; then
        log ERROR "O payload do proot nao emitiu o resumo completo ($PAYLOAD_KEYS_MISSING) — o \`service stop\` nao pode ser considerado bem-sucedido."
        EXIT_CODE=1
    else
        log WARN "O payload do proot nao emitiu o resumo completo ($PAYLOAD_KEYS_MISSING) — nada a parar no Termux."
    fi
elif [ "${SERVICE_STOP_RC:-0}" != "0" ]; then
    if [ "$SOMETHING_TO_STOP" = "true" ]; then
        log ERROR "O stop canonico falhou (service stop rc=$SERVICE_STOP_RC) — nao e seguro declarar sucesso."
        EXIT_CODE=1
    else
        log INFO "O servico nao estava em execucao (service stop rc=$SERVICE_STOP_RC) — nada a parar."
    fi
fi

# A varredura de residuais roda DENTRO do proot: so se ela rodou de fato o
# "0" e um fato medido (nunca uma afirmacao sem evidencia).
SWEEP_RAN="false"
if [ "$PROOT_AVAILABLE" = "true" ] && [ "$PROOT_RC" = "0" ] && [ -n "$RESIDUAIS_AFTER" ]; then
    SWEEP_RAN="true"
fi

if [ "$SWEEP_RAN" = "true" ]; then
    if [ "${RESIDUAIS_AFTER:-0}" != "0" ] 2>/dev/null; then
        log ERROR "Ainda ha $RESIDUAIS_AFTER processo(s) residual(is) do V2 — verifique manualmente."
        EXIT_CODE=1
    else
        log INFO "Residuais do V2: 0."
    fi
else
    log WARN "Residuais do V2: NAO VERIFICADOS (a varredura roda dentro do proot, que nao respondeu)."
fi

# Divergencia reportada pelo payload interno: o numero de PIDs ENCONTRADOS
# difere do numero de kills TENTADOS — a lista de PIDs foi mal parseada e o
# daemon pode ter sobrado no ar. Falha explicita (fail-closed).
if [ -n "$SWEEP_DIVERGENCE" ]; then
    log ERROR "Divergencia na varredura de residuais ($SWEEP_DIVERGENCE) — o numero de PIDs encontrados difere do numero de kills tentados; o servico pode continuar no ar."
    EXIT_CODE=1
fi

# O payload detectou que o PROPRIO texto casaria com o padrao de residuais
# (falso positivo estrutural): a varredura foi abortada para nao matar o
# proprio host. Falha explicita (fail-closed).
if [ -n "$PAYLOAD_SELF_MATCH" ]; then
    log ERROR "O payload do proot casaria com o proprio padrao de residuais ($PAYLOAD_SELF_MATCH) — a varredura foi abortada para nao matar o proprio host; o texto do payload contem um literal do padrao."
    EXIT_CODE=1
fi

if [ "${LAUNCHER_KILLED:-0}" != "0" ] 2>/dev/null; then
    log INFO "Launcher interno encerrado (por PID)."
fi

if [ "$PURGE_IDENTITY" = "true" ]; then
    if [ "${IDENTITY_PURGED:-0}" = "1" ]; then
        # OBS-006: a identidade local foi removida, mas a ROUTE persistida em
        # $SECRET_DIR/route (fora do repo) foi PRESERVADA — o launcher T14 a
        # restaura no `service.json` seguinte. A URL publica pode, portanto,
        # permanecer a MESMA: nao se promete identidade nova.
        log WARN "Identidade do OpenTunnel removida (--purge-identity) — a route persistida em \$SECRET_DIR/route (/root/.local/share/opencode-tunnel/route) FOI PRESERVADA: a URL publica pode permanecer a mesma."
    elif [ "${IDENTITY_PURGED:-0}" = "absent" ]; then
        # O purge foi pedido, mas NAO havia identidade para remover: o pedido
        # foi ATENDIDO (nao havia nada a remover) — nao e falha. A mensagem NAO
        # diz "removida" (afirmacao falsa) e a route segue PRESERVADA.
        log INFO "Identidade do OpenTunnel AUSENTE (--purge-identity) — nao havia identidade para remover; a route persistida em \$SECRET_DIR/route (/root/.local/share/opencode-tunnel/route) FOI PRESERVADA: a URL publica pode permanecer a mesma."
    else
        # OBS-006: o purge foi pedido e NAO foi atendido (proot indisponivel,
        # payload sem saida ou remocao falhada) — o pedido do usuario falhou.
        log WARN "purge solicitado, mas a identidade NAO foi removida (--purge-identity) — o proot pode estar indisponivel ou a remocao falhou; a identidade em ~/.local/share/opentunnel foi PRESERVADA."
        EXIT_CODE=1
    fi
else
    log INFO "Identidade do OpenTunnel preservada (~/.local/share/opentunnel) e route preservada — a URL publica nao muda."
fi

# ---------------------------------------------------------------------------
# 3) Cleanup (sempre executado, mesmo com falha acima)
# ---------------------------------------------------------------------------
# A remocao do `service.json` NUNCA pode ser abortada por outra falha: ele
# contem a senha do servidor em TEXTO CLARO dentro do repo (symlink
# ~/.config/opencode). O `opencode.jsonc` versionado nunca e tocado.
rm -f "$SERVICE_JSON_FILE" 2>/dev/null \
    || log WARN "nao foi possivel remover o service.json ($SERVICE_JSON_FILE) — ele contem a senha do servidor em TEXTO CLARO dentro do repo; remova manualmente."
if [ -n "${HOME:-}" ]; then
    rm -f "$SERVICE_JSON_ALT" 2>/dev/null \
        || log WARN "nao foi possivel remover o service.json ($SERVICE_JSON_ALT) — remova manualmente."
else
    log WARN "HOME indefinido: o service.json alternativo nao pode ser resolvido — verifique manualmente se ele existe."
fi

rm -f "$PID_FILE" "$LOG_FILE" "$HANDOFF_URL" "$HANDOFF_PAIR" "$HANDOFF_PASSWORD_FILE" 2>/dev/null \
    || log WARN "nao foi possivel remover o PID file / LOG / handoffs — remova manualmente."

stty sane 2>/dev/null || true
termux-wake-unlock 2>/dev/null || true

if [ "$EXIT_CODE" = "0" ]; then
    if [ "$SWEEP_RAN" = "true" ]; then
        log INFO "Servico parado. Estado limpo: sem service.json e sem processo residual."
    else
        log INFO "Nada a parar: sem service.json e sem PID file (a varredura interna do proot nao pode ser executada neste ambiente)."
    fi
else
    log ERROR "Parada concluida com FALHA — verifique o estado do servico."
fi

exit "$EXIT_CODE"
