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
# Os aliases apontam para bin/* com shebang Termux — só executam no shell do
# Termux. Quando o setup roda DENTRO do proot (HOME=/root) com o home do
# Termux visível, o bashrc correto é o do usuário do Termux (o /root/.bashrc
# não é lido pelo shell do Termux; e executar os wrappers de dentro do proot
# aninharia proot). Overrides de teste: SETUP_BASHRC_TARGET (alvo explícito do
# bashrc), SETUP_TERMUX_HOME e SETUP_PD_BASE (fixtures do modo proot simulado) —
# os testes isolam HOME e nunca tocam o bashrc real nem o symlink global.
TERMUX_HOME="${SETUP_TERMUX_HOME:-/data/data/com.termux/files/home}"
# Branch in-proot SIMULADA (apenas testes): com AMBOS os overrides de fixture
# definidos (SETUP_PD_BASE + SETUP_TERMUX_HOME), a branch in-proot dispara com
# HOME isolado em sandbox — os testes NUNCA rodam o setup inteiro com
# HOME=/root real (isso tocaria o symlink global ~/.config/opencode).
SETUP_PROOT_SIM=0
if [ -n "${SETUP_PD_BASE:-}" ] && [ -n "${SETUP_TERMUX_HOME:-}" ]; then
    SETUP_PROOT_SIM=1
fi
IN_PROOT=0
if { [ "$HOME" = "/root" ] || [ "$SETUP_PROOT_SIM" -eq 1 ]; } && [ -d "$TERMUX_HOME" ]; then
    IN_PROOT=1
fi
if [ -n "${SETUP_BASHRC_TARGET:-}" ]; then
    BASHRC="$SETUP_BASHRC_TARGET"
    echo "[INFO] SETUP_BASHRC_TARGET definido — aliases registrados em $BASHRC (override de teste)"
elif [ "$IN_PROOT" -eq 1 ]; then
    BASHRC="$TERMUX_HOME/.bashrc"
    echo "[INFO] Clone dentro do proot detectado — aliases registrados no .bashrc do Termux ($BASHRC)"
else
    BASHRC="$HOME/.bashrc"
fi

# Conteúdo da linha registrada:
#   - Nativo (Termux): path do repo como o Termux o vê ($SCRIPT_DIR).
#   - In-proot (HOME=/root + home do Termux visível): o MESMO clone é visto
#     pelo Termux pelo rootfs do proot-distro. A linha é $PREFIX-relativa: o
#     SHELL DO TERMUX resolve $PREFIX no source; $SCRIPT_DIR entra integral
#     (o rootfs espelha o / do proot). O layout do proot-distro NÃO é chutado —
#     é DETECTADO listando o dir base do proot-distro (visível de dentro do
#     proot; medido em 05/12/2026). Layouts conhecidos:
#       - containers/<distro>/rootfs     (proot-distro antigo — layout deste device)
#       - installed-rootfs/<distro>/root (proot-distro novo)
#     O bloco V1 quebrou exatamente por path de rootfs congelado quando o
#     layout mudou (containers/ → installed-rootfs/); com detecção, re-rodar o
#     setup regenera a linha. Sem layout detectável → [WARN] e NENHUMA linha
#     gravada (nunca repetir o bug de gravar path morto no bashrc do usuário).
PROOT_LAYOUT=""
if [ "$IN_PROOT" -eq 1 ]; then
    # <distro> do rootfs: ID do /etc/os-release (canônico, já minúsculo);
    # fallback NAME→minúsculo (1ª palavra) e, por último, 'ubuntu'.
    DISTRO=""
    if [ -r /etc/os-release ]; then
        DISTRO="$(grep -m1 '^ID=' /etc/os-release 2>/dev/null | cut -d= -f2- | tr -d '"' || true)"
        if [ -z "$DISTRO" ]; then
            DISTRO="$(grep -m1 '^NAME=' /etc/os-release 2>/dev/null | cut -d= -f2- | tr -d '"' \
                | tr '[:upper:]' '[:lower:]' | awk 'NR==1{print $1}' || true)"
        fi
    fi
    DISTRO="${DISTRO:-ubuntu}"
    # Layout do proot-distro: detectado no dir base (o mesmo que o shell do
    # Termux enxerga via $PREFIX — visível de dentro do proot; medido em
    # 05/12/2026). Detecção em vez de chute: o path de rootfs difere por layout.
    PD_BASE="${SETUP_PD_BASE:-/data/data/com.termux/files/usr/var/lib/proot-distro}"
    # Ambiguidade: com AMBOS os layouts existentes, 'containers' vence (layout
    # antigo — o que o proot-distro instalado usa neste device; convenção
    # registrada em docs/opencode-v2-migration-notes.md §12.8). O WARN evita
    # precedência silenciosa.
    if [ -d "$PD_BASE/containers" ] && [ -d "$PD_BASE/installed-rootfs" ]; then
        echo "[WARN] Ambos os layouts do proot-distro existem em $PD_BASE (containers/ e installed-rootfs/)."
        echo "       Precedência: containers vence (layout antigo, o usado pelo proot-distro instalado neste device)."
    fi
    if [ -d "$PD_BASE/containers" ]; then
        PROOT_LAYOUT="containers"          # rootfs interno do distro = rootfs
    elif [ -d "$PD_BASE/installed-rootfs" ]; then
        PROOT_LAYOUT="installed-rootfs"    # rootfs interno do distro = root
    fi
    # $PREFIX deve permanecer LITERAL na linha gravada (o shell do Termux resolve
    # no source) — aspas simples intencionais; SC2016 é falso-positivo aqui.
    if [ "$PROOT_LAYOUT" = "containers" ]; then
        # shellcheck disable=SC2016
        ALIAS_LINE='source "$PREFIX/var/lib/proot-distro/containers/'"$DISTRO/rootfs$SCRIPT_DIR"'/shell/aliases.sh"'
    elif [ "$PROOT_LAYOUT" = "installed-rootfs" ]; then
        # shellcheck disable=SC2016
        ALIAS_LINE='source "$PREFIX/var/lib/proot-distro/installed-rootfs/'"$DISTRO/root$SCRIPT_DIR"'/shell/aliases.sh"'
    else
        ALIAS_LINE=""
        echo "[WARN] Não foi possível detectar o layout do proot-distro em $PD_BASE."
        echo "       Registre a linha manualmente — NENHUMA linha gravada (evita path morto)."
    fi
else
    ALIAS_LINE="source \"$SCRIPT_DIR/shell/aliases.sh\""
fi

if [ -z "$ALIAS_LINE" ]; then
    : # layout não detectado — já avisado acima; nada gravado no bashrc
elif [ -f "$BASHRC" ] && grep -qF "$ALIAS_LINE" "$BASHRC" 2>/dev/null; then
    echo "[OK] Aliases ja configurados em $BASHRC"
else
    echo "[INFO] Adicionando alias ao $BASHRC..."
    echo "$ALIAS_LINE" >> "$BASHRC"
    echo "[OK] Alias adicionado"
fi

# Aviso de bloco obsoleto (sem editar o bashrc do usuário — a limpeza é manual):
# 'opencode_web' é marcador V1 universal. O marcador de path de rootfs é
# layout-aware: a linha VÁLIDA contém o path do layout detectado, então o
# marcador de path morto é o layout OPOSTO — com 'containers' detectado, linhas
# 'installed-rootfs/...' são mortas (inclusive a gravada pelo setup anterior,
# que chutava o layout); com 'installed-rootfs', o congelado do bloco V1
# 'containers/<distro>/rootfs' é o morto. No modo NATIVO (sem proot) nenhuma
# linha válida contém path de rootfs (a linha gravada é baseada em $SCRIPT_DIR)
# — qualquer resto 'containers/<distro>/rootfs' é morto (cobertura pré-diff).
OBSOLETE_PAT='opencode_web|containers/[^/]+/rootfs'
if [ "$PROOT_LAYOUT" = "containers" ]; then
    OBSOLETE_PAT='opencode_web|installed-rootfs/'
elif [ "$PROOT_LAYOUT" = "installed-rootfs" ]; then
    OBSOLETE_PAT='opencode_web|containers/[^/]+/rootfs'
fi
if grep -qE "$OBSOLETE_PAT" "$BASHRC" 2>/dev/null; then
    echo "[WARN] $BASHRC contém aliases V1 obsoletos (opencode_web*) ou path de rootfs morto (layout diferente do detectado: ${PROOT_LAYOUT:-n/d})."
    echo "       Remova manualmente — os aliases atuais vêm da linha 'source .../shell/aliases.sh'."
fi

echo ""

# ── 4. OpenCode V2 — versão @latest e config global ──────────────────────
# O path da config precisa ser ABSOLUTO: o daemon do service mode faz
# process.chdir($HOME) e nunca descobriria um path relativo ou com ~.
OPENCODE_CONFIG="$CONFIG_TARGET/opencode.jsonc"
VERSION_FILE="$CONFIG_TARGET/opencode-version.txt"

V2_VERSION=""
# Precedência em 3 níveis — a versão gravada é a INSTALADA no device:
#   1. binário no PATH (`opencode2-latest --version`) — fonte de verdade quando
#      o setup roda dentro do proot (onde node/npm vivem);
#   2. `package.json` do prefixo npm do V2 — path do Termux, legível do Termux
#      NATIVO (o fluxo documentado de device novo roda aqui, SEM o binário no
#      PATH; sem este nível o drift voltaria sempre);
#   3. `npm view` no registry — último fallback (o registry deriva com o tempo;
#      nunca congelar um literal).
# DRIFT MEDIDO (10/12/2026): o setup gravou 2.4.5 (registry) em
# opencode-version.txt com o binário instalado em 2.2.6 — o arquivo versionado
# passou a mentir. Os níveis 1-2 leem a versão REAL instalada.
V2_PREFIX="${OPENCODE_V2_PREFIX:-/data/data/com.termux/files/usr/opt/opencode-v2-latest}"
if command -v opencode2-latest >/dev/null 2>&1; then
    V2_VERSION="$(opencode2-latest --version 2>/dev/null \
        | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | head -n 1 || true)"
fi
# Nível 2: campo dependencies["@opencode/cli"] do prefixo. O valor pode ser
# range (`^2.2.6`/`~2.2.6`): extrair só X.Y.Z; parse inválido cai no nível 3.
if [ -z "$V2_VERSION" ] && [ -f "$V2_PREFIX/package.json" ]; then
    V2_VERSION="$(grep -o '"@opencode/cli"[[:space:]]*:[[:space:]]*"[^"]*"' \
        "$V2_PREFIX/package.json" 2>/dev/null \
        | head -n 1 \
        | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | head -n 1 || true)"
fi
# Nível 3: canal @latest no registry (sem binário nem prefixo disponíveis).
if [ -z "$V2_VERSION" ] && command -v npm >/dev/null 2>&1; then
    V2_VERSION="$(npm view @opencode/cli@latest version 2>/dev/null \
        | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | head -n 1 || true)"
fi

if [ -n "$V2_VERSION" ]; then
    # Garante que o diretório da config global existe (repos sintéticos de
    # teste podem não tê-lo; idempotente — sem || true: sob set -euo pipefail
    # um fracasso real de FS deve abortar).
    mkdir -p "$CONFIG_TARGET"
    printf '%s\n' "$V2_VERSION" > "$VERSION_FILE"
    echo "[OK] OpenCode V2: $V2_VERSION"
    echo "[OK] Versao auditavel gravada em $VERSION_FILE"
else
    echo "[WARN] Nao foi possivel resolver a versao instalada do OpenCode V2 — $VERSION_FILE nao gravado"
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
