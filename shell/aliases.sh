# shellcheck shell=bash
# SC2139 intencional: o path absoluto do repo e fixado na DEFINICAO de cada alias (expansao unica no `source`; os scripts alvo nao se movem apos o setup).
# shellcheck disable=SC2139
OPENCODE_TERMUX_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

alias opencode_tunnel="$OPENCODE_TERMUX_DIR/bin/opencode-tunnel.sh"
alias opencode_tunnel_stop="$OPENCODE_TERMUX_DIR/bin/opencode-tunnel-stop.sh"
alias termux_ssh="$OPENCODE_TERMUX_DIR/bin/termux-ssh.sh"
alias termux_ssh_stop="$OPENCODE_TERMUX_DIR/bin/termux-ssh-stop.sh"

# Limpeza manual do DB/cache do opencode
alias limpar_opencode="$OPENCODE_TERMUX_DIR/bin/limpar-opencode.sh"

# Atualizacao do OpenCode V2 (o /update do TUI nao funciona dentro do proot)
alias opencode_update="$OPENCODE_TERMUX_DIR/bin/opencode-update.sh"
