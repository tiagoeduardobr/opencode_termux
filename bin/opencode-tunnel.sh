#!/data/data/com.termux/files/usr/bin/bash
# Wrapper Termux do canal OpenTunnel (service mode do OpenCode V2).
# O launcher roda dentro do proot e grava os handoffs em /tmp compartilhado.
set -uo pipefail
umask 077

SCRIPT_DIR="$(cd "$(dirname "$0")/.." && pwd)"

# Configuracao sempre vem da raiz do repo, nunca do CWD.
# SC1091 intencional: o .env e opcional e especifico do device (nao existe em clone novo) — fora da analise estatica.
# shellcheck disable=SC1091
if [ -f "$SCRIPT_DIR/.env" ]; then
    set -a; source "$SCRIPT_DIR/.env"; set +a
fi

if [ -z "${PREFIX:-}" ]; then
    echo "[ERROR] PREFIX do Termux nao definido."
    exit 1
fi

PID_FILE="${PID_FILE:-$PREFIX/tmp/opencode_tunnel.pid}"
LOG_FILE="${LOG_FILE:-$PREFIX/tmp/opencode_tunnel.log}"
PROJECT_DIR="${PROJECT_DIR:-$SCRIPT_DIR}"
HANDOFF_URL="$PREFIX/tmp/opencode_tunnel_url.txt"
HANDOFF_PAIR="$PREFIX/tmp/opencode_tunnel_pair.txt"
HANDOFF_PASSWORD_FILE="$PREFIX/tmp/opencode_tunnel_password.txt"

show_log_tail() {
    tail -20 "$LOG_FILE" 2>/dev/null || echo "(log vazio ou inacessivel)"
}

notify_local() {
    local url="$1" pair_link="$2" content
    content="ATENÇÃO: este device está exposto à internet.
URL pública: ${url}
Pairing link (expira em 5 min): ${pair_link}
Acesso: use a senha estável (botão Copiar senha) ou o pairing link acima."

    # Politica vigente (decisao 07/12/2026, rev. 09/12/2026): o launcher envia
    # a notificacao ntfy com a URL publica, a SENHA e o pairing link one-time
    # (~5 min) — o TOPICO aleatorio e a credencial (quem o conhece ja lia
    # tudo). Os handoffs locais em $PREFIX/tmp seguem como FALLBACK (url, pair
    # e senha), e a notificacao local abaixo e outro canal local.
    #
    # O wrapper NAO envia ntfy: o topic aleatorio vive no proot e nao e
    # acessivel pelo Termux; duplicar a mensagem so aumentaria a exposicao.
    # A senha usada pelo botao e lida do handoff no momento da acao e nunca
    # aparece no argv deste wrapper.
    printf '%s' "$content" | timeout 10 termux-notification \
        --id opencode-opentunnel \
        --title "OpenCode exposto à internet" \
        --action "$PREFIX/bin/termux-open-url '$url'" \
        --button1 "Abrir" \
        --button1-action "$PREFIX/bin/termux-open-url '$url'" \
        --button2 "Copiar senha" \
        --button2-action "$PREFIX/bin/cat ${HANDOFF_PASSWORD_FILE} | $PREFIX/bin/termux-clipboard-set" \
        --priority high \
        --ongoing
}

if [ -f "$PID_FILE" ]; then
    EXISTING_PID="$(cat "$PID_FILE" 2>/dev/null || true)"
    if [ -n "$EXISTING_PID" ] && kill -0 "$EXISTING_PID" 2>/dev/null; then
        echo "[ERROR] Ja esta rodando (PID $EXISTING_PID). Use opencode_tunnel_stop primeiro."
        exit 1
    fi
fi

if ! command -v proot-distro >/dev/null 2>&1; then
    echo "[ERROR] proot-distro nao encontrado. Instale o proot-distro."
    exit 1
fi

# A entrega local e degradada (nao fatal) quando o Termux:API nao esta
# instalado: o tunel sobe e a URL publica continua chegando pelo ntfy.
for command_name in termux-wake-lock termux-notification termux-open-url termux-clipboard-set; do
    if ! command -v "$command_name" >/dev/null 2>&1; then
        echo "[WARN] $command_name nao encontrado: a entrega local via notificacao fica degradada."
    fi
done

# FATO MEDIDO (device MIUI): o cliente termux-notification existe no \$PREFIX,
# mas sem o APP Termux:API (com.termux.api) ele trava esperando o socket.
# Detectado aqui para avisar ANTES de subir o tunel.
PM_BIN="/system/bin/pm"
if [ ! -x "$PM_BIN" ]; then
    PM_BIN="$(command -v pm 2>/dev/null || true)"
fi
if [ -n "$PM_BIN" ] && ! "$PM_BIN" path com.termux.api >/dev/null 2>&1; then
    echo "[WARN] App Termux:API nao instalado: a notificacao local nao funcionara neste device."
    echo "[WARN] A URL publica sera entregue via ntfy; a senha fica em $HANDOFF_PASSWORD_FILE."
fi

if [ ! -x "$SCRIPT_DIR/run-opentunnel.sh" ]; then
    echo "[ERROR] Launcher nao executavel: $SCRIPT_DIR/run-opentunnel.sh"
    exit 1
fi

# Pair opcional (08/12/2026): o pairing link e ONE-TIME (expira em 5 min e o
# launcher o reemite a cada execucao) — restart de rotina nao precisa reemitir.
# A pergunta so acontece com stdin de terminal: execucao nao-interativa NUNCA
# pula (comportamento anterior preservado). A decisao NAO vem do .env: o
# `proot-distro login` NAO propaga o ambiente do Termux (fato medido
# 08/12/2026 — OPENCODE_TEST nao atravessou), entao o export e REFORÇADO na
# LINHA do proot com `env OPENCODE_SKIP_PAIR=...` (injecao explicita antes do
# `bash -c` — o unico canal garantido ate o launcher).
if [ -t 0 ]; then
    printf '%s' "Executar pair --remote? [S/n] "
    read -r PAIR_ANSWER || PAIR_ANSWER=""
    case "$PAIR_ANSWER" in
        n|N)
            export OPENCODE_SKIP_PAIR=1
            echo "[INFO] Pair será pulado nesta execução"
            ;;
        *)
            # Default S (Enter/vazio): reforcado em 0 para a resposta vencer
            # um OPENCODE_SKIP_PAIR=1 eventualmente vindo do .env/ambiente.
            export OPENCODE_SKIP_PAIR=0
            ;;
    esac
    unset PAIR_ANSWER
else
    # Nao-interativo: sem prompt e sem skip — mesmo se a var vier do ambiente.
    export OPENCODE_SKIP_PAIR=0
fi

# Handoffs de uma execucao anterior produziriam falso-verde. Eles sao
# removidos ANTES de subir o proot; o launcher os recria atomicamente em 600.
rm -f "$HANDOFF_URL" "$HANDOFF_PAIR" "$HANDOFF_PASSWORD_FILE" "$PID_FILE" "$LOG_FILE" \
    || { echo "[ERROR] Nao foi possivel limpar os handoffs anteriores."; exit 1; }

if termux-wake-lock 2>/dev/null; then
    echo "[INFO] Wake lock adquirido"
else
    echo "[WARN] Wake lock nao adquirido"
fi

echo "[INFO] Iniciando proot + OpenTunnel..."
echo "[INFO] Projeto: $PROJECT_DIR"
echo "[INFO] Log: $LOG_FILE"

# OPENCODE_SKIP_PAIR na LINHA do proot (não via export): o `proot-distro login`
# NÃO propaga o ambiente do Termux (fato medido 08/12/2026 — OPENCODE_TEST não
# atravessou); a injeção `env VAR=valor` antes do `bash -c` garante que a
# decisão interativa chegue ao launcher.
# SC2016 intencional: aspas simples preservam $1 para o bash -c INTERNO do proot (o path real chega via `_ "$SCRIPT_DIR"`).
# shellcheck disable=SC2016
nohup proot-distro login ubuntu --shared-tmp -- \
    env OPENCODE_SKIP_PAIR="${OPENCODE_SKIP_PAIR:-0}" bash -c '
  cd "$1" && exec ./run-opentunnel.sh
' _ "$SCRIPT_DIR" </dev/null >"$LOG_FILE" 2>&1 &
PROOT_PID=$!

echo "$PROOT_PID" > "$PID_FILE"
disown "$PROOT_PID" 2>/dev/null || true

sleep 2
if ! kill -0 "$PROOT_PID" 2>/dev/null; then
    echo "[ERROR] Proot morreu rapidamente. Ultimas linhas do log:"
    show_log_tail
    rm -f "$PID_FILE"
    exit 1
fi

echo "[INFO] Aguardando os 3 handoffs (PID proot: $PROOT_PID)..."
HANDOFFS_READY=false
for _ in {1..90}; do
    if [ -s "$HANDOFF_URL" ] && [ -s "$HANDOFF_PAIR" ] && [ -s "$HANDOFF_PASSWORD_FILE" ]; then
        HANDOFFS_READY=true
        break
    fi
    if ! kill -0 "$PROOT_PID" 2>/dev/null; then
        break
    fi
    sleep 1
done

if [ "$HANDOFFS_READY" != "true" ]; then
    echo "[ERROR] Handoffs nao ficaram disponiveis em 90s. Ultimas linhas do log:"
    show_log_tail
    rm -f "$PID_FILE"
    exit 1
fi

for handoff in "$HANDOFF_URL" "$HANDOFF_PAIR" "$HANDOFF_PASSWORD_FILE"; do
    HANDOFF_MODE="$(stat -c %a "$handoff" 2>/dev/null || true)"
    if [ "$HANDOFF_MODE" != "600" ]; then
        echo "[ERROR] Handoff com modo invalido (esperado 600): $handoff"
        show_log_tail
        rm -f "$PID_FILE"
        exit 1
    fi
done

URL="$(cat "$HANDOFF_URL")"
PAIR_LINK="$(cat "$HANDOFF_PAIR")"
if ! [[ "$URL" =~ ^https://[A-Za-z0-9.-]+$ ]]; then
    echo "[ERROR] URL publica malformada."; rm -f "$PID_FILE"; exit 1
fi
case "$PAIR_LINK" in
    https://*/auth/connect/*) ;;
    *)
        # Com o pair pulado (OPENCODE_SKIP_PAIR=1), o handoff do pair contem a
        # NOTA explicativa do launcher — nao um link (o anterior era one-time e
        # ja expirou). Nesse caso o valor segue para a notificacao como nota;
        # fora do skip, conteudo nao-URL continua sendo erro.
        if [ "${OPENCODE_SKIP_PAIR:-0}" = "1" ]; then
            echo "[INFO] Pairing link não disponível (pair pulado nesta execução; use a senha estável)."
        else
            echo "[ERROR] Pairing link malformado."; rm -f "$PID_FILE"; exit 1
        fi
        ;;
esac

if notify_local "$URL" "$PAIR_LINK"; then
    echo "[INFO] Tunnel ativo. URL, pairing link e acesso local entregues na notificacao."
else
    echo "[WARN] Notificacao local indisponivel (Termux:API ausente ou travado)."
    echo "[WARN] URL publica: $URL"
    echo "[WARN] Senha e pairing link: leia localmente em $HANDOFF_PASSWORD_FILE e $HANDOFF_PAIR"
fi

echo "[INFO] Servico rodando em background (PID $PROOT_PID). Use opencode_tunnel_stop para parar."
