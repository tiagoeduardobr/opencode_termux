#!/data/data/com.termux/files/usr/bin/bash
# =============================================================================
# opencode-update.sh — atualiza o OpenCode V2 (npm) para a versao @latest
#
# POR QUE ESTE SCRIPT EXISTE:
#   - o `/update` do TUI NAO funciona dentro do proot (nao consegue atualizar o
#     prefixo npm do V2, que vive no filesystem do Termux);
#   - o binario do V2 e um symlink ESTAVEL:
#       /usr/local/bin/opencode2-latest
#         -> /data/data/com.termux/files/usr/opt/opencode-v2-latest/node_modules/.bin/opencode2
#     O symlink em /usr/local/bin permanece valido APOS os updates — atualizar
#     o prefixo e suficiente.
#
# FATOS MEDIDOS (10/12/2026):
#   - prefixo npm do V2 (Termux, visivel dentro do proot):
#       /data/data/com.termux/files/usr/opt/opencode-v2-latest/
#     com package.json {"dependencies":{"@opencode/cli":"^2.2.6",
#     "@opencode/cli-linux-arm64":"^2.2.6"}};
#   - o prefixo tambem contem `.termux-os-linux-shim.cjs` — NAO e do npm:
#     `npm install` nao o remove (nao tocar);
#   - DRIFT: `.config/opencode/opencode-version.txt` dizia 2.4.5 com o binario
#     instalado em 2.2.6 — o setup.sh preferia `npm view` (registry) ao
#     `--version` do binario real. Este script grava a versao INSTALADA e o
#     setup.sh foi corrigido para a mesma precedencia.
#
# ONDE O SCRIPT RODA:
#   - node/npm vivem dentro do proot; invocado direto do Termux (sem o binario
#     do V2 no PATH) o script re-executa dentro do proot via proot-distro
#     (exec — sem processo orfao entre o Termux e o proot).
# =============================================================================
set -uo pipefail

# Raiz do repo (o script vive em <repo>/bin/).
REPO_DIR="$(cd "$(dirname "$0")/.." && pwd)"

# `.env` do repo (convencao dos scripts): o `proot-distro login` NAO propaga o
# ambiente do Termux — dentro do proot o `.env` e relido a partir do REPO_DIR.
# SC1091 intencional: o .env e opcional e especifico do device (nao existe em
# clone novo) — fora da analise estatica.
# shellcheck disable=SC1091
if [ -f "$REPO_DIR/.env" ]; then set -a; . "$REPO_DIR/.env"; set +a; fi

# Overrides explicitos (env var ou `.env`) — capturados ANTES dos defaults
# para serem repassados na linha do proot: o `proot-distro login` NAO propaga
# o ambiente do Termux (fato medido 08/12/2026 — ver run-opentunnel.sh).
EXPLICIT_OPENCODE_BIN="${OPENCODE_BIN:-}"
EXPLICIT_OPENCODE_V2_PREFIX="${OPENCODE_V2_PREFIX:-}"

# Binario do V2 (o canal `latest` do npm fornece `opencode2-latest`).
OPENCODE_BIN="${OPENCODE_BIN:-opencode2-latest}"

# Prefixo npm do V2 (medido 10/12/2026). O override existe para os testes
# hermeticos; no device o default e o path real.
OPENCODE_V2_PREFIX="${OPENCODE_V2_PREFIX:-/data/data/com.termux/files/usr/opt/opencode-v2-latest}"

# Arquivo auditavel: a versao gravada e a INSTALADA (nunca a do registry).
VERSION_FILE="$REPO_DIR/.config/opencode/opencode-version.txt"

ASSUME_YES="false"
CHECK_ONLY="false"

# --- Saida -------------------------------------------------------------------

log() {
    local level="$1"; shift
    case "$level" in
        INFO)  printf '[INFO] %s\n' "$*" ;;
        OK)    printf '[OK] %s\n' "$*" ;;
        WARN)  printf '[WARN] %s\n' "$*" >&2 ;;
        ERROR) printf '[ERRO] %s\n' "$*" >&2 ;;
        *)     printf '%s\n' "$*" ;;
    esac
}

usage() {
    cat <<'EOF'
Uso: opencode-update.sh [--check] [--yes]

  --check   so reporta (instalada vs @latest) — NAO instala
  --yes, -y nao pergunta (execucao nao interativa)
  --help    mostra esta ajuda

Codigos de saida:
  0 = atualizado, ja estava atualizado ou --check concluido
  1 = falha (rede/registry, prefixo invalido, npm install ou verificacao)
  2 = opcao invalida ou abort pelo usuario

Variaveis de ambiente:
  OPENCODE_BIN        binario do V2 (default: opencode2-latest)
  OPENCODE_V2_PREFIX  prefixo npm do V2
                      (default: /data/data/com.termux/files/usr/opt/opencode-v2-latest)

Obs.: o `/update` do TUI nao funciona dentro do proot — use este script/alias
(`opencode_update`). A versao INSTALADA e gravada em
.config/opencode/opencode-version.txt (atualize o arquivo versionado/commit).
EOF
}

# Argumentos da CLI preservados para o re-exec (dentro de uma funcao, "$@" sao
# os argumentos da FUNCAO — o re-exec perderia as flags).
CLI_ARGS=("$@")

for arg in "$@"; do
    case "$arg" in
        --check) CHECK_ONLY="true" ;;
        --yes|-y) ASSUME_YES="true" ;;
        --help|-h) usage; exit 0 ;;
        *) log ERROR "Opcao desconhecida: $arg"; usage >&2; exit 2 ;;
    esac
done

# --- Helpers -----------------------------------------------------------------

# Re-executa o script dentro do proot quando o binario do V2 nao esta no PATH
# (invocacao direta do Termux). O `exec` substitui o processo: nenhum orfao
# fica entre o Termux e o proot (mesmo padrao do bin/limpar-opencode.sh).
reexec_in_proot() {
    if ! command -v proot-distro >/dev/null 2>&1; then
        log ERROR "proot-distro nao encontrado e o binario do V2 ($OPENCODE_BIN) nao esta no PATH."
        log ERROR "O binario do V2 so existe dentro do proot (/usr/local/bin/$OPENCODE_BIN)."
        return 1
    fi

    log INFO "Executando dentro do proot (binario do V2: $OPENCODE_BIN)..."

    # Overrides explicitos atravessam a linha do proot via `env` (o
    # `proot-distro login` NAO propaga o ambiente do Termux — mesmo padrao do
    # `env OPENCODE_SKIP_PAIR=...` do bin/opencode-tunnel.sh).
    local -a env_args=()
    [ -n "$EXPLICIT_OPENCODE_BIN" ] && env_args+=("OPENCODE_BIN=$EXPLICIT_OPENCODE_BIN")
    [ -n "$EXPLICIT_OPENCODE_V2_PREFIX" ] && env_args+=("OPENCODE_V2_PREFIX=$EXPLICIT_OPENCODE_V2_PREFIX")

    # As flags SAO repassadas (`_ "$REPO_DIR" "${CLI_ARGS[@]}"`): sem isso o
    # re-exec perderia --check/--yes.
    # SC2016 intencional: $1/$@ sao posicionais do bash -c INTERNO do proot (args repassados apos `_`).
    # shellcheck disable=SC2016
    exec proot-distro login ubuntu --shared-tmp -- env "${env_args[@]}" bash -c \
        'cd "$1" && shift && exec bash ./bin/opencode-update.sh "$@"' \
        _ "$REPO_DIR" "${CLI_ARGS[@]}"
}

# Versao INSTALADA (fonte de verdade): `--version` do binario real.
# MEDIDO: a saida e `opencode vX.Y.Z` (ex.: `opencode v2.2.6`).
read_version() {
    local raw
    raw="$("$OPENCODE_BIN" --version 2>/dev/null | head -n1 | tr -d '\r')"
    [ -n "$raw" ] || return 1
    printf '%s\n' "$raw" | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | head -n1
}

# Versao @latest no registry npm. Falha de rede/registry e EXPLICITA (rc=1):
# sem a versao de referencia nao ha update seguro.
latest_version() {
    local out cleaned
    if ! command -v npm >/dev/null 2>&1; then
        log ERROR "'npm' nao encontrado no PATH — rode dentro do proot (node/npm vivem la)."
        return 1
    fi
    if ! out="$(npm view @opencode/cli@latest version 2>/dev/null)"; then
        log ERROR "Falha ao consultar o registry npm (@opencode/cli@latest) — verifique a rede e tente de novo."
        return 1
    fi
    cleaned="$(printf '%s\n' "$out" | tr -d '\r' | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | head -n1)"
    [ -n "$cleaned" ] || return 1
    printf '%s\n' "$cleaned"
}

# --- 1. Binario do V2 --------------------------------------------------------

if ! command -v "$OPENCODE_BIN" >/dev/null 2>&1; then
    reexec_in_proot || exit 1
fi

# --- 2. Versoes (instalada vs @latest) ---------------------------------------

if ! CURRENT="$(read_version)" || [ -z "$CURRENT" ]; then
    log ERROR "Nao foi possivel ler a versao de '$OPENCODE_BIN' — o binario existe e e executavel?"
    exit 1
fi
log INFO "OpenCode V2 instalado: v$CURRENT"

if ! LATEST="$(latest_version)" || [ -z "$LATEST" ]; then
    log ERROR "Nao foi possivel resolver a versao @latest do OpenCode V2."
    exit 1
fi
log INFO "OpenCode V2 no registry (@latest): v$LATEST"

if [ "$CURRENT" = "$LATEST" ]; then
    log OK "Ja atualizado (v$CURRENT)."
    exit 0
fi

if [ "$CHECK_ONLY" = "true" ]; then
    log INFO "Atualizacao disponivel: v$CURRENT -> v$LATEST (nenhuma alteracao feita; --check)."
    exit 0
fi

# --- 3. Confirmacao ----------------------------------------------------------
# Default S (Enter/vazio). stdin NAO-terminal nao pergunta e prossegue
# (convencao do bin/opencode-tunnel.sh); --yes pula a pergunta.
if [ "$ASSUME_YES" != "true" ] && [ -t 0 ]; then
    printf 'Atualizar o OpenCode V2 de v%s para v%s? [S/n] ' "$CURRENT" "$LATEST"
    read -r REPLY || REPLY=""
    case "$REPLY" in
        n|N)
            log INFO "Abortado pelo usuario — nada foi instalado (rc=2)."
            exit 2
            ;;
    esac
    unset REPLY
fi

# --- 4. Guard do prefixo -----------------------------------------------------

if [ ! -d "$OPENCODE_V2_PREFIX" ] || [ ! -f "$OPENCODE_V2_PREFIX/package.json" ]; then
    log ERROR "Prefixo npm do V2 invalido: $OPENCODE_V2_PREFIX (esperado package.json)."
    log ERROR "Ajuste OPENCODE_V2_PREFIX (default: /data/data/com.termux/files/usr/opt/opencode-v2-latest)."
    exit 1
fi

# --- 5. Instalar @latest no prefixo -----------------------------------------
# `--no-fund --no-audit`: saida enxuta e sem chamadas extras ao registry.
log INFO "Instalando @opencode/cli@latest + @opencode/cli-linux-arm64@latest em $OPENCODE_V2_PREFIX..."
INSTALL_OUT="$(
    (
        cd "$OPENCODE_V2_PREFIX" \
            && npm install --no-fund --no-audit \
                @opencode/cli@latest @opencode/cli-linux-arm64@latest
    ) 2>&1
)"
INSTALL_RC=$?
if [ "$INSTALL_RC" -ne 0 ]; then
    log ERROR "npm install falhou (rc=$INSTALL_RC) — a versao instalada NAO foi alterada."
    while IFS= read -r line; do
        [ -n "$line" ] && log WARN "  npm: $line"
    done <<< "$(printf '%s\n' "$INSTALL_OUT" | tail -n 10)"
    exit 1
fi
log OK "npm install concluido."

# --- 6. Verificar a versao EFETIVA do binario --------------------------------
# npm pode concluir com o symlink apontando para outro prefixo: a verificacao
# pos-install e o gate de que o binario realmente mudou.
if ! NEW="$(read_version)" || [ -z "$NEW" ]; then
    log ERROR "Pos-instalacao: nao foi possivel ler '$OPENCODE_BIN --version'."
    log ERROR "Verifique o symlink /usr/local/bin/$OPENCODE_BIN e o prefixo $OPENCODE_V2_PREFIX."
    exit 1
fi
if [ "$NEW" != "$LATEST" ]; then
    log ERROR "Pos-instalacao: '$OPENCODE_BIN --version' reporta v$NEW (esperado v$LATEST)."
    log ERROR "Verifique o symlink /usr/local/bin/$OPENCODE_BIN e o prefixo $OPENCODE_V2_PREFIX."
    exit 1
fi
log OK "Binario atualizado: v$NEW."

# --- 7. Gravar a versao INSTALADA (arquivo auditavel) ------------------------
mkdir -p "$(dirname "$VERSION_FILE")"
if printf '%s\n' "$NEW" > "$VERSION_FILE" 2>/dev/null; then
    log OK "Versao instalada gravada em $VERSION_FILE — atualize o arquivo versionado (commit) se necessario."
else
    log WARN "Nao foi possivel gravar $VERSION_FILE (a instalacao em si foi concluida)."
fi

# --- 8. Aviso final ----------------------------------------------------------
# O daemon VIVO mantem o binario antigo em memoria ate reiniciar.
log WARN "Reinicie o tunel para aplicar a nova versao: opencode_tunnel_stop && opencode_tunnel"
exit 0
