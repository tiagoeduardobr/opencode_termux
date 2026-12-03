#!/usr/bin/env bash
set -euo pipefail
IFS=$'\n\t'

SCRIPT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
CONFIG_TARGET="$SCRIPT_DIR/.config/opencode"
CONFIG_LINK="$HOME/.config/opencode"

echo "========================================"
echo " opencode_termux — Setup"
echo "========================================"
echo ""

# ── 1. Global opencode config symlink ──────────────────────────────────
if [ -e "$CONFIG_LINK" ] || [ -L "$CONFIG_LINK" ]; then
    if [ -L "$CONFIG_LINK" ] && [ "$(readlink "$CONFIG_LINK")" = "$CONFIG_TARGET" ]; then
        echo "[OK] Symlink ja aponta para $CONFIG_TARGET"
    else
        BAK="${CONFIG_LINK}.bak.$(date +%Y%m%d%H%M%S)"
        echo "[INFO] Fazendo backup de $CONFIG_LINK → $BAK"
        mv "$CONFIG_LINK" "$BAK"
        echo "[INFO] Criando symlink: $CONFIG_LINK → $CONFIG_TARGET"
        ln -s "$CONFIG_TARGET" "$CONFIG_LINK"
    fi
else
    echo "[INFO] Criando $CONFIG_LINK..."
    mkdir -p "$HOME/.config"
    echo "[INFO] Criando symlink: $CONFIG_LINK → $CONFIG_TARGET"
    ln -s "$CONFIG_TARGET" "$CONFIG_LINK"
fi

echo ""

# ── 2. npm install ────────────────────────────────────────────────────
if [ -f "$CONFIG_TARGET/package.json" ]; then
    echo "[INFO] Instalando dependencias npm..."
    cd "$CONFIG_TARGET" && npm install --quiet 2>/dev/null || true
    echo "[OK] Dependencias instaladas"
fi

echo ""

# ── 3. Aliases ─────────────────────────────────────────────────────────
ALIAS_LINE="source \"$SCRIPT_DIR/shell/aliases.sh\""
BASHRC="$HOME/.bashrc"

if [ -f "$BASHRC" ] && grep -qF "$ALIAS_LINE" "$BASHRC" 2>/dev/null; then
    echo "[OK] Aliases ja configurados em $BASHRC"
else
    echo "[INFO] Adicionando alias ao $BASHRC..."
    echo "$ALIAS_LINE" >> "$BASHRC"
    echo "[OK] Alias adicionado"
fi

echo ""

# ── 4. OpenCode V2 — versão @latest e config global ──────────────────────
# O path da config precisa ser ABSOLUTO: o daemon do service mode faz
# process.chdir($HOME) e nunca descobriria um path relativo ou com ~.
OPENCODE_CONFIG="$CONFIG_TARGET/opencode.jsonc"
VERSION_FILE="$CONFIG_TARGET/opencode-version.txt"

V2_VERSION=""
# Resolução real do canal @latest no registry (o valor deriva com o tempo —
# nunca congelar um literal; o setup registra o que resolveu na execução).
if command -v npm >/dev/null 2>&1; then
    V2_VERSION="$(npm view @opencode/cli@latest version 2>/dev/null \
        | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | head -n 1 || true)"
fi
# Fallback: canal @latest já instalado no device (wrapper opencode2-latest).
if [ -z "$V2_VERSION" ] && command -v opencode2-latest >/dev/null 2>&1; then
    V2_VERSION="$(opencode2-latest --version 2>/dev/null \
        | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | head -n 1 || true)"
fi

if [ -n "$V2_VERSION" ]; then
    # Garante que o diretório da config global existe (repos sintéticos de
    # teste podem não tê-lo; idempotente — sem || true: sob set -euo pipefail
    # um fracasso real de FS deve abortar).
    mkdir -p "$CONFIG_TARGET"
    printf '%s\n' "$V2_VERSION" > "$VERSION_FILE"
    echo "[OK] OpenCode V2 (canal @latest): $V2_VERSION"
    echo "[OK] Versao auditavel gravada em $VERSION_FILE"
else
    echo "[WARN] Nao foi possivel resolver a versao @latest do OpenCode V2 — $VERSION_FILE nao gravado"
    echo "       O binario V2 (ex.: opencode2-latest) e instalado manualmente no device."
fi
echo "[INFO] Config global V2: $OPENCODE_CONFIG"
echo ""

# ── 5. Pre-commit hook (barreira de segredos) ──────────────────────────────
# Instala .git/hooks/pre-commit: wrapper fino que chama scripts/secret-scan.sh
# e bloqueia o commit quando encontra uma API key em texto claro.
# Idempotente: o hook e reescrito do zero a cada execucao.
# Fail-closed: sem o scanner o hook NAO e instalado (barreira inativa) e o
# hook instalado ABORTA o commit quando o scanner some — nunca segue em silêncio.
# O hook só e instalado no repositorio DESTE projeto: se o repo estiver
# aninhado dentro de outro repositorio git (sem .git proprio), o
# `git rev-parse` subiria a arvore e instalaria o hook no repo PAI.
if [ ! -x "$SCRIPT_DIR/scripts/secret-scan.sh" ]; then
    echo "[ERROR] scripts/secret-scan.sh ausente ou nao executavel — hook NAO instalado (barreira inativa)"
else
    REPO_TOP="$(git -C "$SCRIPT_DIR" rev-parse --show-toplevel 2>/dev/null || true)"
    if [ -n "$REPO_TOP" ] && [ "$(cd "$REPO_TOP" && pwd -P)" = "$(cd "$SCRIPT_DIR" && pwd -P)" ]; then
        HOOK_DIR="$(git -C "$SCRIPT_DIR" rev-parse --git-path hooks)"
        case "$HOOK_DIR" in
            /*) ;;
            *) HOOK_DIR="$SCRIPT_DIR/$HOOK_DIR" ;;
        esac
        mkdir -p "$HOOK_DIR"
        cat > "$HOOK_DIR/pre-commit" <<'HOOK_EOF'
#!/data/data/com.termux/files/usr/bin/bash
# pre-commit — barreira de segredos em texto claro.
# Wrapper fino: delega a varredura para scripts/secret-scan.sh e propaga o
# exit code (0 = nada encontrado, 1 = segredo encontrado, 2 = erro de uso OU
# falha fail-closed ao verificar os blobs staged).
# Instalado por scripts/setup.sh (etapa 5). Nao versionado (fica em .git/).
# Fail-closed: sem o scanner (ou sem raiz do repo) o commit e ABORTADO —
# a barreira nunca some em silencio.
set -uo pipefail

ROOT="$(git rev-parse --show-toplevel 2>/dev/null)" || {
    printf '[ERROR] pre-commit: nao foi possivel resolver a raiz do repo — ABORTANDO (fail-closed)\n' >&2
    exit 1
}
SCANNER="$ROOT/scripts/secret-scan.sh"

if [ ! -x "$SCANNER" ]; then
    printf '[ERROR] pre-commit: scanner nao encontrado ou nao executavel: %s — ABORTANDO (a barreira e fail-closed)\n' "$SCANNER" >&2
    exit 1
fi

exec "$SCANNER" --staged
HOOK_EOF
        chmod +x "$HOOK_DIR/pre-commit"
        echo "[OK] Pre-commit hook (secret-scan) instalado em $HOOK_DIR/pre-commit"
    else
        echo "[WARN] Nao e um repositorio git (ou esta aninhado em outro) — pre-commit hook nao instalado"
    fi
fi

echo ""

echo "========================================"
echo " Setup concluido!"
echo "========================================"
echo ""
echo "Proximo passo:"
echo "  1. source shell/aliases.sh  (ou recarregue o .bashrc)"
echo "  2. cp .env.example .env  (e edite se necessario)"
echo "  3. Reinicie o opencode para aplicar as mudancas"
echo ""
