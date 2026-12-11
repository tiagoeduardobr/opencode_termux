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
# Uma instalacao pode estar QUEBRADA: o tarball do @opencode/cli NAO contem o
# executavel — quem o materializa e o postinstall. Se um update anterior falhou
# no meio, `--version` quebra. Com o prefixo valido o update PROSSEGUE e REPARA
# (CURRENT=0.0.0; o gate pos-install garante o resultado). Sem prefixo valido,
# aborta como antes.
BROKEN_INSTALL="false"
if ! CURRENT="$(read_version)" || [ -z "$CURRENT" ]; then
    if [ -f "$OPENCODE_V2_PREFIX/package.json" ]; then
        BROKEN_INSTALL="true"
        CURRENT="0.0.0"
        if [ "$CHECK_ONLY" = "true" ]; then
            log WARN "Instalacao atual ilegivel (binario ausente/quebrado)."
        else
            log WARN "Versao instalada ilegivel (binario ausente/quebrado) — o update vai reparar a instalacao."
        fi
    else
        log ERROR "Nao foi possivel ler a versao de '$OPENCODE_BIN' — o binario existe e e executavel?"
        exit 1
    fi
fi
if [ "$BROKEN_INSTALL" = "true" ]; then
    log INFO "OpenCode V2 instalado: ilegivel (binario ausente/quebrado)."
else
    log INFO "OpenCode V2 instalado: v$CURRENT"
fi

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
    if [ "$BROKEN_INSTALL" = "true" ]; then
        log INFO "Reparo disponivel: ilegivel -> v$LATEST (nenhuma alteracao feita; --check)."
    else
        log INFO "Atualizacao disponivel: v$CURRENT -> v$LATEST (nenhuma alteracao feita; --check)."
    fi
    exit 0
fi

# --- 3. Confirmacao ----------------------------------------------------------
# Default S (Enter/vazio). stdin NAO-terminal nao pergunta e prossegue
# (convencao do bin/opencode-tunnel.sh); --yes pula a pergunta.
if [ "$ASSUME_YES" != "true" ] && [ -t 0 ]; then
    if [ "$BROKEN_INSTALL" = "true" ]; then
        printf 'Reparar o OpenCode V2 (instalacao ilegivel) para v%s? [S/n] ' "$LATEST"
    else
        printf 'Atualizar o OpenCode V2 de v%s para v%s? [S/n] ' "$CURRENT" "$LATEST"
    fi
    read -r REPLY || REPLY=""
    case "$REPLY" in
        n|N)
            log INFO "Abortado pelo usuario — nada foi instalado (rc=2)."
            exit 2
            ;;
    esac
    unset REPLY
fi

# --- 4. Guards do prefixo e do ambiente --------------------------------------

if [ ! -d "$OPENCODE_V2_PREFIX" ] || [ ! -f "$OPENCODE_V2_PREFIX/package.json" ]; then
    log ERROR "Prefixo npm do V2 invalido: $OPENCODE_V2_PREFIX (esperado package.json)."
    log ERROR "Ajuste OPENCODE_V2_PREFIX (default: /data/data/com.termux/files/usr/opt/opencode-v2-latest)."
    exit 1
fi

# O postinstall do @opencode/cli resolve a plataforma via `os.platform()`:
# sem o shim (que forca `linux`) ele procura o binario android-arm64 e aborta.
# O shim NAO e do npm (o install nao o remove) e vive na raiz do prefixo.
# Fato medido 11/12/2026 (docs/opencode-v2-migration-notes.md §12.13).
SHIM="$OPENCODE_V2_PREFIX/.termux-os-linux-shim.cjs"
if [ ! -f "$SHIM" ]; then
    log ERROR "Prefixo sem .termux-os-linux-shim.cjs ($SHIM) — o postinstall nao resolveria a plataforma linux."
    exit 1
fi
if ! command -v node >/dev/null 2>&1; then
    log ERROR "'node' nao encontrado no PATH — o postinstall manual do @opencode/cli nao pode rodar."
    exit 1
fi

# --- 5. Instalar a versao resolvida no prefixo -------------------------------
# Pinar AMBOS os pacotes na MESMA versao resolvida (`@$LATEST`, nao `@latest`
# independente): o resolveBinary() do postinstall exige versao identica — tags
# divergentes (lag de registry) fariam o fallback interno do postinstall rodar
# npm SEM `--force` -> EBADPLATFORM. Se a plataforma ainda nao tiver a versao,
# o npm falha na RESOLUCAO (ETARGET) ANTES de tocar o prefixo — falha limpa,
# sem estado quebrado.
# `--force`: o npm resolvido dentro do proot e o do TERMUX (os=android) e
# rejeita @opencode/cli com EBADPLATFORM (wanted darwin/linux/win32) — fato
# medido 11/12/2026. `--ignore-scripts`: o npm 11 tem o gate `allowScripts`
# (postinstall nao roda sem aprovacao) — o postinstall roda MANUALMENTE abaixo
# com NODE_OPTIONS apontando para o shim linux.
# `--no-fund --no-audit`: saida enxuta e sem chamadas extras ao registry.
log INFO "Instalando @opencode/cli@$LATEST + @opencode/cli-linux-arm64@$LATEST em $OPENCODE_V2_PREFIX..."
INSTALL_OUT="$(
    (
        cd "$OPENCODE_V2_PREFIX" \
            && npm install --force --ignore-scripts --no-fund --no-audit \
                "@opencode/cli@$LATEST" "@opencode/cli-linux-arm64@$LATEST"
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

# --- 6. Postinstall manual com o shim linux ----------------------------------
# O `--ignore-scripts` pulou o postinstall (gate allowScripts do npm 11); ele
# e o que MATERIALIZA o binario (hardlink do pacote linux-arm64 -> bin/opencode.exe,
# chmod 755). Sem o shim, `os.platform()` retorna "android" e o postinstall
# aborta procurando @opencode/cli-android-arm64 — fato medido 11/12/2026
# (docs/opencode-v2-migration-notes.md §12.13).
CLI_DIR="$OPENCODE_V2_PREFIX/node_modules/@opencode/cli"
if [ ! -f "$CLI_DIR/postinstall.mjs" ]; then
    log WARN "postinstall.mjs ausente em $CLI_DIR (layout do pacote mudou?) — seguindo para a verificacao do binario."
else
    log INFO "Materializando o binario (postinstall com shim linux)..."
    POSTINSTALL_OUT="$(
        (
            cd "$CLI_DIR" \
                && NODE_OPTIONS="--require $SHIM" node ./postinstall.mjs
        ) 2>&1
    )"
    POSTINSTALL_RC=$?
    if [ "$POSTINSTALL_RC" -ne 0 ]; then
        log ERROR "postinstall falhou (rc=$POSTINSTALL_RC) — abortando sem gravar o opencode-version.txt."
        log ERROR "A instalacao pode ter ficado SEM binario (o tarball do @opencode/cli nao o contem)."
        log ERROR "Rodar 'opencode_update' de novo REPARA a instalacao (binario ilegivel nao bloqueia o update)."
        log ERROR "Manual: cd $OPENCODE_V2_PREFIX && npm install --force --ignore-scripts \"@opencode/cli@$LATEST\" \"@opencode/cli-linux-arm64@$LATEST\""
        log ERROR "Manual: (cd node_modules/@opencode/cli && NODE_OPTIONS=\"--require $SHIM\" node ./postinstall.mjs)"
        while IFS= read -r line; do
            [ -n "$line" ] && log WARN "  postinstall: $line"
        done <<< "$(printf '%s\n' "$POSTINSTALL_OUT" | tail -n 10)"
        exit 1
    fi
    log OK "Postinstall concluido."
fi

# --- 7. Verificar a versao EFETIVA do binario --------------------------------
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

# --- 8. Gravar a versao INSTALADA (arquivo auditavel) ------------------------
mkdir -p "$(dirname "$VERSION_FILE")"
if printf '%s\n' "$NEW" > "$VERSION_FILE" 2>/dev/null; then
    log OK "Versao instalada gravada em $VERSION_FILE — atualize o arquivo versionado (commit) se necessario."
else
    log WARN "Nao foi possivel gravar $VERSION_FILE (a instalacao em si foi concluida)."
fi

# --- 9. Aviso final ----------------------------------------------------------
# O daemon VIVO mantem o binario antigo em memoria ate reiniciar.
log WARN "Reinicie o tunel para aplicar a nova versao: opencode_tunnel_stop && opencode_tunnel"
exit 0
