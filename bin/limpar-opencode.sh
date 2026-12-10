#!/data/data/com.termux/files/usr/bin/bash
# =============================================================================
# limpar-opencode.sh — Limpeza manual do DB/cache do OpenCode (V2)
#
# ONDE O SCRIPT RODA:
#   - o DB do V2 e o binario do V2 vivem DENTRO do proot
#     (/root/.local/share/opencode/opencode.db e /usr/local/bin/opencode2-latest);
#   - o Termux invoca o script via `proot-distro login ubuntu -- bash <script>`;
#   - dentro do proot, o alias do repo (shell/aliases.sh) executa o script
#     direto — o shebang do Termux funciona no proot (o prefixo do Termux e
#     bind-mounted no mesmo path);
#   - invocado direto do Termux (sem o binario do V2 no PATH), o script
#     re-executa dentro do proot (exec, sem processo orfao).
#
# MIGRACAO PARA O V2 (T18):
#   - o subcomando `db` NAO EXISTE no V2 (removido): a limpeza do DB e
#     feita por REMOCAO DO ARQUIVO, com o servico do V2 PARADO antes;
#   - o binario do V2 e resolvido por variavel (OPENCODE_BIN, default
#     `opencode2-latest`): o subcomando `service` so existe a partir da
#     versao 2;
#   - o `service.json` (senha do servidor em TEXTO CLARO dentro do repo, via
#     symlink ~/.config/opencode) e REMOVIDO — medido: o `service stop` do V2
#     NAO o remove;
#   - o teste funcional usa `stats` (existe no V2). MEDIDO: `stats` AUTOSTARTA
#     o servico background e recria o `service.json` — por isso o servico e
#     parado e o `service.json` removido DEPOIS do teste (e no trap).
#
# PROTECOES (whitelist — NUNCA tocar):
#   - ~/.config/opencode/            (repo versionado; so o service.json sai)
#   - auth.json, account.json        (credenciais — preservadas)
#   - ~/.cache/opencode/bin/         (binario ripgrep)
#   - ~/.cache/opencode/packages/    (plugins)
#   - /tmp/opencode/                 (tmp compartilhado do proot)
#
# GATES (fail-closed — abortam com rc != 0):
#   - um servidor OpenCode EM PRODUCAO segurando o DB: remover o arquivo com
#     o servidor vivo NAO libera o espaco e deixa o estado orfao. ADR-009:
#     este script NUNCA mata o servidor em producao — para-lo e acao do
#     usuario (`opencode_tunnel_stop`). So a flag explicita `--force-live-db`
#     assume o risco.
#   - Qualquer processo do V2/V1 no ar (service mode `.l2s.opencode* serve
#     --service`, standalone `opencode2 serve` ou o binario legado `opencode`,
#     que usa o MESMO DB): o DB nao pode ser removido com o daemon vivo.
#   - A varredura de residuais (`ps`) nao pode ser executada/validada: sem
#     varredura nao ha prova de que o servico parou.
#
# POSSE (o trap nunca destroi estado de outra execucao):
#   - `service.json`: so e removido quando ESTE script o removeu/escreveu.
#   - DB (`opencode.db`, `-wal`, `-shm`): so e normalizado pelo trap quando a
#     remocao ja comecou.
# =============================================================================
set -uo pipefail
umask 077

# --- Configuracao ------------------------------------------------------------

# Raiz do repo (o script vive em <repo>/bin/).
REPO_DIR="$(cd "$(dirname "$0")/.." && pwd)"

# `.env` do repo: o `proot-distro login` NAO propaga o ambiente do Termux
# (fato medido 08/12/2026 — docs/opencode-v2-migration-notes.md §12.11).
# Carregar o `.env` aqui restaura a convencao do repo e garante que o
# `OPENCODE_TUNNEL_DB` (decisao 07/12/2026: tunel e TUI compartilham o DB)
# defina o alvo efetivo da limpeza.
# SC1091 intencional: o .env e opcional e especifico do device (nao existe em
# clone novo) — fora da analise estatica.
# shellcheck disable=SC1091
if [ -f "$REPO_DIR/.env" ]; then set -a; . "$REPO_DIR/.env"; set +a; fi

# Binario do V2. O subcomando `service` so existe a partir da versao 2 — por
# isso o default e `opencode2-latest`. Definido DEPOIS do `.env`: um
# `OPENCODE_BIN` no .env vence o default (mesma ordem do
# bin/opencode-tunnel-stop.sh, que carrega o .env antes).
# Apos a migracao o default passa a ser `opencode`.
OPENCODE_BIN="${OPENCODE_BIN:-opencode2-latest}"

# Padrao de residuais do V2 — T16, `bin/opencode-tunnel-stop.sh:170`.
# `[o]pencode web` NAO entra: um servidor web legado em producao na 4096
# contaria como residual. O padrao cobre o service mode (`serve --service`) e
# o V2 standalone (`opencode2 serve` / `opencode2-latest serve`).
RESIDUAL_PATTERN="[s]erve --service|[o]pencode2 serve|[o]pencode2-latest serve"

# Gate do servidor em producao: QUALQUER processo do V2 — e o binario LEGADO
# `opencode` (V1), que usa o MESMO `~/.local/share/opencode/opencode.db`
# (docs/opencode-v2-migration-notes.md §6) e cujo servidor web em producao
# tambem segura o DB. O primeiro token e ANCHORADO no campo de comando (args)
# para nao casar substring solta em args de outros processos (ex.: um
# `tail -f /root/Projetos/opencode_termux/...` NAO pode disparar o gate):
#   - primeiro token = binario do V2/V1 em qualquer path — inclui o daemon do
#     service mode, cujo path termina em `.l2s.opencode*` — ou `opencode2`,
#     `opencode2-latest` e o legado `opencode` (bare ou via path);
#   - OU o cmdline contem `serve --service` (service mode; por SUBSTRING de
#     proposito — fail-closed: um abort espurio nao causa dano, basta rodar
#     de novo).
V2_PATTERN='^[[:space:]]*[0-9]+[[:space:]]+([^[:space:]]*/)?(\.l2s\.opencode[^[:space:]]*|opencode2(-latest)?|opencode)([[:space:]]|$)|(^|[[:space:]])serve[[:space:]]+--service([[:space:]]|$)'

# HOME pode estar indefinido: a resolucao e verificada antes de qualquer uso.
HOME_DIR="${HOME:-}"
if [ -z "$HOME_DIR" ]; then
    printf '[ERRO] HOME indefinido — o script nao sabe onde estao o DB e as credenciais.\n' >&2
    exit 1
fi

OC_DATA="$HOME_DIR/.local/share/opencode"
OC_DB="$OC_DATA/opencode.db"
OC_LOG="$OC_DATA/log/opencode.log"
OC_TOOL="$OC_DATA/tool-output"
OC_SNAPSHOT="$OC_DATA/snapshot"
OC_CACHE="$HOME_DIR/.cache/opencode"
OC_CONFIG="$HOME_DIR/.config/opencode"
SERVICE_JSON="$OC_CONFIG/service.json"
AUTH_JSON="$OC_DATA/auth.json"
ACCOUNT_JSON="$OC_DATA/account.json"

# Backups conhecidos. A criacao via subcomando `db`
# (`VACUUM INTO ...`) nao existe mais no V2: o backup e apenas INFORMATIVO
# (o script avisa
# quando nao ha nenhum e exige confirmacao explicita antes de remover o DB).
# O path historico (`$HOME/opencode-backup-20260916/opencode.db.backup`) NAO
# existe no device — a sondagem abaixo usa os backups REAIS da T1 e reporta
# o que existe (a copia duravel vem antes da volatil).
BACKUP_CANDIDATES=(
    "${OPENCODE_BACKUP_FILE:-}"
    "/root/backups/opencode-v1-backup-20261108_0017/opencode.db"
    "/data/data/com.termux/files/usr/tmp/opencode-v1-backup-20261108_0017/opencode.db"
)
# NOTA (ponto cego `v1-`): os paths acima com prefixo `opencode-v1-backup-*`
# sao REAIS no device (sondagem de backup da migracao) — NAO sao vestigio do
# V1 a remover. As guardas de varredura deste script (remocao por padrao de
# nome) tem um ponto cego CONHECIDO para a forma curta `v1-` (ex.: um
# `opencode-v1-*.db` solto que nao case nos candidatos acima) —
# documentado como EXCECAO, nao como bug: a sondagem e whitelisted e
# o cleanup nao varre genericamente por `v1-`.
BACKUPS_FOUND=()

# Snapshots: default NAO limpa (LIMPAR_SNAPSHOTS=1 antes de executar).
LIMPAR_SNAPSHOTS="${LIMPAR_SNAPSHOTS:-0}"

ASSUME_YES="false"
FORCE_LIVE_DB="false"
REMOVIDOS=()
PRESERVADOS=()
SERVICE_JSON_REMOVED="false"
DB_RECRIADO=""
# DB EFETIVO: o V2 grava/recria o DB no path que ELE usa — precedencia:
# OPENCODE_DB (exportado dentro do proot) > OPENCODE_TUNNEL_DB (do `.env` do
# repo; decisao 07/12/2026: tunel e TUI compartilham o DB) > DB padrao.
# A REMOCAO e a recriacao do teste funcional operam NESTE path (o alvo real).
DB_EFFECTIVE="${OPENCODE_DB:-${OPENCODE_TUNNEL_DB:-$OC_DB}}"
# WAL/SHM derivam do path do DB: a geracao e sempre do DB EFETIVO.
DB_EFF_WAL="$DB_EFFECTIVE-wal"
DB_EFF_SHM="$DB_EFFECTIVE-shm"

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
Uso: limpar-opencode.sh [--yes] [--force-live-db]

  --yes, -y         nao pede confirmacao (execucao nao interativa)
  --force-live-db   assume o risco de remover o DB com um servidor OpenCode
                    EM PRODUCAO ainda segurando o arquivo.
                    Sem esta flag o script ABORTA (fail-closed, rc=1).
  --help, -h        mostra esta ajuda

Codigos de saida:
  0 = limpeza concluida · 1 = gate fail-closed (servidor em producao vivo, servico do V2 no ar, `ps` indisponivel) · 2 = opcao invalida ou abort pelo usuario

Variaveis de ambiente:
  OPENCODE_BIN        binario do V2 (default: opencode2-latest; apos a
                      migracao o default passa a ser `opencode`)
  OPENCODE_DB         DB efetivo quando exportado dentro do proot (maior
                      precedencia — vence o OPENCODE_TUNNEL_DB)
  OPENCODE_TUNNEL_DB  DB alvo definido no `.env` do repo (o V2 do tunel
                      compartilha este DB; default: DB padrao)
  OPENCODE_BACKUP_FILE  caminho do backup a citar no relatorio (override)
  LIMPAR_SNAPSHOTS    1 = tambem remove os snapshots (default: 0)
EOF
}

# Argumentos da CLI preservados para o re-exec (FIND-012): dentro de uma
# funcao, `"$@"` sao os argumentos da FUNCAO (vazios aqui), nao os do script.
CLI_ARGS=("$@")

for arg in "$@"; do
    case "$arg" in
        --yes|-y) ASSUME_YES="true" ;;
        --force-live-db) FORCE_LIVE_DB="true" ;;
        --help|-h) usage; exit 0 ;;
        *) log ERROR "Opcao desconhecida: $arg"; usage >&2; exit 2 ;;
    esac
done

# --- Cleanup (trap) ----------------------------------------------------------
#
# O teste funcional (`stats`) AUTOSTARTA o servico do V2 e recria o
# `service.json` (senha do servidor em TEXTO CLARO dentro do repo). O trap
# garante que nenhum daemon e nenhum segredo fiquem para tras, mesmo em
# interrupcao (Ctrl+C / timeout).
#
# POSSE: o trap so age depois da CONFIRMACAO do usuario (LIMPEZA_AUTORIZADA).
# Antes dela (abortar, versao < 2, binario ausente) o script nao toca em
# NADA — o `service.json` de outra execucao e preservado.
SERVICE_TOCADO="false"
LIMPEZA_AUTORIZADA="false"
# POSSE (FIND-002): o `service.json` so e removido pelo trap quando ESTE
# script o removeu/escreveu. Um `service.json` de um servico VIVO que o script
# nao tocou (gate fail-closed) e PRESERVADO — a senha do servico em producao
# (a senha vem SO de `service.json.password`) nao pode ser perdida
# do disco por um abort do script.
SERVICE_JSON_OWNED="false"
# NORMALIZACAO (observacao do review): a remocao do DB comeca em `remove_db`;
# se o script for interrompido no meio (ex.: entre `rm opencode.db` e
# `rm opencode.db-wal`), o trap remove os TRES arquivos (db/-wal/-shm) para
# nao deixar um WAL orfao ao lado do DB recriado.
DB_REMOCAO_INICIADA="false"
STATS_OUT_FILE=""

# SC2329 intencional: `cleanup` e invocada indiretamente via `trap cleanup EXIT` — nunca por chamada direta.
# shellcheck disable=SC2329
cleanup() {
    local rc=$?
    if [ "$LIMPEZA_AUTORIZADA" = "true" ]; then
        if [ "$SERVICE_TOCADO" = "true" ]; then
            "$OPENCODE_BIN" service stop >/dev/null 2>&1 || true
        fi
        # POSSE (FIND-002): o `service.json` so sai do disco se ESTE script o
        # removeu/escreveu. Um arquivo de um servico VIVO que o script nao
        # tocou e PRESERVADO (a senha do servico em producao sobrevive).
        if [ "$SERVICE_JSON_OWNED" = "true" ]; then
            rm -f "$SERVICE_JSON" 2>/dev/null || true
        elif [ -f "$SERVICE_JSON" ]; then
            log INFO "service.json nao e deste script — preservado (o script nao tocou no servico vivo)."
        fi
        # NORMALIZACAO: geracao parcial do DB (interrompido entre `rm
        # opencode.db` e `rm opencode.db-wal`) deixa um WAL orfao ao lado do
        # DB recriado. O trap remove os TRES de forma consistente — mas SO
        # quando a remocao ja tinha comecado (o script nao pode apagar um DB
        # que ele nao tocou) e a saida e anormal (no fluxo normal o script
        # decide o estado final e o reporta).
        if [ "$DB_REMOCAO_INICIADA" = "true" ] && [ "$rc" -ne 0 ]; then
            rm -f "$DB_EFFECTIVE" "$DB_EFF_WAL" "$DB_EFF_SHM" 2>/dev/null || true
        fi
        rm -f "$STATS_OUT_FILE" 2>/dev/null || true
    fi
    exit "$rc"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

# --- Helpers -----------------------------------------------------------------

# Re-executa o script dentro do proot quando o binario do V2 nao esta no PATH
# (invocacao direta do Termux). O `exec` substitui o processo: nenhum orfao
# fica entre o Termux e o proot.
reexec_in_proot() {
    if ! command -v proot-distro >/dev/null 2>&1; then
        log ERROR "proot-distro nao encontrado e o binario do V2 ($OPENCODE_BIN) nao esta no PATH."
        log ERROR "O binario do V2 so existe dentro do proot (/usr/local/bin/$OPENCODE_BIN)."
        return 1
    fi

    # HOME explicito (sandbox) e preservado; o HOME PADRAO do Termux e trocado
    # pelo HOME do proot (/root), onde o DB do V2 vive.
    local target_home="" termux_home resolved_home path prefix
    termux_home="$(cd "${PREFIX:-/data/data/com.termux/files/usr}/../home" 2>/dev/null && pwd -P || true)"
    resolved_home="$(cd "$HOME_DIR" 2>/dev/null && pwd -P || printf '%s' "$HOME_DIR")"
    if [ -n "$termux_home" ] && [ "$resolved_home" != "$termux_home" ]; then
        # O path e normalizado para o prefixo absoluto: dentro do proot,
        # `/tmp` e o `$PREFIX/tmp` do host (--shared-tmp), e nao o `/tmp` real
        # do Termux (FIND-006).
        #
        # Normaliza um path `/tmp/...` para o prefixo ABSOLUTO do Termux.
        #
        # MEDIDO no device (27/11/2026): do lado TERMUX, `/tmp` e um diretorio REAL
        # (inode 1) e NAO o `$PREFIX/tmp`; dentro do proot com `--shared-tmp`, `/tmp`
        # e o `$PREFIX/tmp` do host (inode 1476861). Repassar `/tmp/...` verbatim
        # faria o sandbox do Termux resolver para OUTRO diretorio dentro do proot — o
        # sandbox aparenta ser respeitado e nao e. A normalizacao garante que o
        # caminho repassado aponte para o MESMO diretorio dos dois lados.
        path="$HOME_DIR"
        prefix="${PREFIX:-/data/data/com.termux/files/usr}"
        case "$path" in
            /tmp|/tmp/*) target_home="${prefix}${path}" ;;
            *) target_home="$path" ;;
        esac
    fi

    log INFO "Executando dentro do proot (binario do V2: $OPENCODE_BIN)..."
    # `exec bash ./bin/limpar-opencode.sh` (FIND-007): o interpretador e o do
    # proot — a execucao nao depende do shebang do Termux. O shebang Termux
    # permanece para a invocacao direta pelo alias.
    #
    # Os argumentos da CLI SAO repassados (`shift 2 && ... "$@"`): sem isso o
    # re-exec perderia `--yes`/`--force-live-db` e o script abortaria no
    # prompt (sem TTY) ou no gate do servidor em producao — achado medido
    # na validacao no device (FIND-012).
    # SC2016 intencional: $1/$2/$@ sao posicionais do bash -c INTERNO do proot (args repassados apos `_` — FIND-012).
    # shellcheck disable=SC2016
    exec proot-distro login ubuntu --shared-tmp -- bash -c \
        'cd "$1" && HOME="${2:-$HOME}" && shift 2 && exec bash ./bin/limpar-opencode.sh "$@"' \
        _ "$REPO_DIR" "$target_home" "${CLI_ARGS[@]}"
}

# Versao do binario: o V2 e >= 2 (o subcomando `service` so existe a partir
# da versao 2).
# MEDIDO: `--version` nao autostarta o servico (nao cria service.json).
check_version() {
    local raw major
    raw="$("$OPENCODE_BIN" --version 2>/dev/null | head -n1 | tr -d '\r')"
    if [ -z "$raw" ]; then
        log ERROR "Nao foi possivel ler a versao de '$OPENCODE_BIN' — o binario existe e e executavel?"
        return 1
    fi
    major="$(printf '%s\n' "$raw" | grep -oE '[0-9]+(\.[0-9]+)*' | head -n1 | cut -d. -f1)"
    if [ -z "$major" ]; then
        log ERROR "Versao nao reconhecida em '$raw' — esperado algo como 'opencode v2.2.6'."
        return 1
    fi
    if [ "$major" -lt 2 ]; then
        log ERROR "'$OPENCODE_BIN' e a versao '$raw' — o subcomando 'service' so existe a partir da versao 2."
        log ERROR "Aponte OPENCODE_BIN para o binario do V2 (ex.: OPENCODE_BIN=opencode2-latest)."
        return 1
    fi
    log OK "Binario do V2: $OPENCODE_BIN ($raw)"
    return 0
}

# Varredura de processos FAIL-CLOSED (usada por `stop_service` e pelo gate do
# servidor em producao): imprime as linhas de `ps -eo pid,args` que casam com
# o padrao estendido `$1`, EXCLUINDO shells e proot (o cmdline HERDADO de
# `bash -c`/`$(...)` contem o literal do comando e seria falso positivo).
# `ps` ausente, `ps` falhando ou saida vazia → rc=1 (uma varredura que nao
# rodou NAO pode ser lida como "nenhum processo").
scan_procs() {
    local pattern="$1" ps_out ps_rc
    if ! command -v ps >/dev/null 2>&1; then
        log ERROR "'ps' nao encontrado no PATH — a varredura de processos NAO pode rodar (fail-closed)."
        return 1
    fi
    ps_out="$(ps -eo pid,args 2>/dev/null)"
    ps_rc=$?
    if [ "$ps_rc" -ne 0 ]; then
        log ERROR "'ps -eo pid,args' falhou (rc=$ps_rc) — a varredura de processos NAO pode rodar (fail-closed)."
        return 1
    fi
    if [ -z "${ps_out//[[:space:]]/}" ]; then
        log ERROR "'ps -eo pid,args' devolveu saida vazia — a varredura NAO pode ser confiada (fail-closed)."
        return 1
    fi
    printf '%s\n' "$ps_out" \
        | grep -vE "^[[:space:]]*[0-9]+[[:space:]]+(bash|sh|dash|zsh|ksh|proot)[[:space:]]" \
        | grep -E "$pattern" || true
}

# Para o servico background do V2 e CONFIRMA que nenhum daemon ficou no ar
# (fail-closed: com o servico vivo, remover o DB corromperia o estado).
#
# Os PIDs dos daemons do V2 sao identificados pelo padrao do T16
# (`RESIDUAL_PATTERN`): o service mode (`serve --service`) E o V2 standalone
# (`opencode2 serve` / `opencode2-latest serve`). O servidor legado em
# producao NUNCA e tocado (ADR-009).
#
# A varredura e VALIDADA antes de ser acreditada (FIND-004): sem `ps`, com
# `ps` falhando ou com saida vazia, o gate ABORTA (fail-closed) — uma
# varredura que nao rodou nao pode ser lida como "nenhum residual".
stop_service() {
    local rc=0 pids scan_out stop_out
    # A saida do `service stop` e CAPTURADA (antes era descartada): ela e o
    # diagnostico de por que a parada canonica falhou.
    stop_out="$("$OPENCODE_BIN" service stop 2>&1)" || rc=$?
    sleep 1

    scan_out="$(scan_procs "$RESIDUAL_PATTERN")" || return 1
    pids="$(printf '%s\n' "$scan_out" \
        | grep -oE "^[[:space:]]*[0-9]+" \
        | tr -d "[:blank:]" \
        | tr '\n' ' ')"
    if [ -n "${pids// /}" ]; then
        log ERROR "O servico do V2 continua no ar (PID: $pids) — ABORTANDO (fail-closed):"
        log ERROR "o DB nao pode ser removido com o servico vivo."
        return 1
    fi
    if [ "$rc" -ne 0 ]; then
        log WARN "'$OPENCODE_BIN service stop' retornou rc=$rc (nenhum daemon do V2 no ar apos a varredura)."
        while IFS= read -r line; do
            [ -n "$line" ] && log WARN "  service stop: $line"
        done <<< "$stop_out"
    else
        log OK "Servico do V2 parado ('$OPENCODE_BIN service stop', rc=0; nenhum daemon no ar apos a varredura)."
    fi
    return 0
}

# Remove o `service.json` (senha do servidor em TEXTO CLARO dentro do repo).
remove_service_json() {
    if [ -f "$SERVICE_JSON" ]; then
        if rm -f "$SERVICE_JSON" 2>/dev/null; then
            # A remocao acontece duas vezes (antes e depois do teste funcional,
            # que recria o arquivo): no RELATORIO ela conta uma vez.
            if [ "$SERVICE_JSON_REMOVED" != "true" ]; then
                REMOVIDOS+=("$SERVICE_JSON (senha do servidor em texto claro)")
                SERVICE_JSON_REMOVED="true"
            fi
            # POSSE (FIND-002): o arquivo EXISTIA e ESTE script o removeu — o
            # trap pode remove-lo de novo (o `stats` recria o arquivo).
            SERVICE_JSON_OWNED="true"
            log OK "service.json removido: $SERVICE_JSON"
        else
            log ERROR "Nao foi possivel remover o service.json: $SERVICE_JSON"
            log ERROR "Ele guarda a senha do servidor em TEXTO CLARO dentro do repo — remova manualmente."
            return 1
        fi
    else
        # O arquivo NAO existia: este script nao tem posse dele (FIND-002) —
        # a flag de posse NAO vira true aqui.
        log INFO "service.json ausente ($SERVICE_JSON) — nada a remover."
    fi
    return 0
}

# Remocao do DB por ARQUIVO (o subcomando `db` nao existe no V2). O alvo e o
# DB EFETIVO (o que o V2 realmente usa — OPENCODE_DB/OPENCODE_TUNNEL_DB). O
# WAL e o SHM sao da MESMA geracao do DB: ficam para tras, um WAL vivo seria
# reaplicado sobre um DB recriado (estado misto).
remove_db() {
    local removed=0 f
    # A remocao COMECOU: se o script for interrompido agora, o trap normaliza
    # a geracao parcial (remove db/-wal/-shm do DB EFETIVO juntos).
    DB_REMOCAO_INICIADA="true"
    for f in "$DB_EFFECTIVE" "$DB_EFF_WAL" "$DB_EFF_SHM"; do
        if [ -e "$f" ]; then
            if rm -f "$f" 2>/dev/null; then
                REMOVIDOS+=("$f")
                removed=$((removed + 1))
            else
                log ERROR "Nao foi possivel remover: $f"
                return 1
            fi
        fi
    done
    if [ "$removed" -gt 0 ]; then
        log OK "DB removido por arquivo ($removed arquivo(s) em $DB_EFFECTIVE)."
    else
        log INFO "DB ausente ($DB_EFFECTIVE) — nada a remover."
    fi
    return 0
}

# Cache e lixo que NAO dependem do subcomando `db`.
limpar_cache() {
    local f
    # models.json (cache de providers) e seus .tmp orfaos.
    for f in "$OC_CACHE/models.json" "$OC_CACHE"/models.json.*.tmp; do
        [ -e "$f" ] || continue
        if rm -f "$f" 2>/dev/null; then
            REMOVIDOS+=("$f")
        else
            log WARN "Nao foi possivel remover: $f"
        fi
    done
    [ -d "$OC_CACHE/bin" ] && PRESERVADOS+=("$OC_CACHE/bin/ (binario ripgrep)")
    [ -d "$OC_CACHE/packages" ] && PRESERVADOS+=("$OC_CACHE/packages/ (plugins)")

    # Log do opencode (o CLI do V2 loga o proprio argv — truncate e mitigacao).
    if [ -f "$OC_LOG" ]; then
        if truncate -s 0 "$OC_LOG" 2>/dev/null; then
            REMOVIDOS+=("$OC_LOG (truncado)")
        else
            log WARN "Nao foi possivel truncar o log: $OC_LOG"
        fi
    fi

    # tool-output (arquivos de saida das ferramentas). A CONTAGEM vem antes
    # da remocao: sem nenhum `tool_*` no diretorio, nada e listado (FIND-009).
    if [ -d "$OC_TOOL" ]; then
        local tool_count
        tool_count="$(find "$OC_TOOL" -maxdepth 1 -name 'tool_*' 2>/dev/null | wc -l | tr -d '[:space:]')"
        if [ "$tool_count" -gt 0 ]; then
            rm -f "$OC_TOOL"/tool_* 2>/dev/null || true
            REMOVIDOS+=("$OC_TOOL/tool_* ($tool_count arquivo(s) de saida das ferramentas)")
        else
            log INFO "tool-output sem arquivos tool_* ($OC_TOOL) — nada a remover."
        fi
    fi

    # Snapshots: opcionais (LIMPAR_SNAPSHOTS=1). `find -mindepth 1 -delete`
    # remove TAMBEM os dotfiles (o `rm -rf dir/*` nao os alcanca).
    if [ "$LIMPAR_SNAPSHOTS" = "1" ] && [ -d "$OC_SNAPSHOT" ]; then
        local snap_count
        snap_count="$(find "$OC_SNAPSHOT" -mindepth 1 2>/dev/null | wc -l | tr -d '[:space:]')"
        find "$OC_SNAPSHOT" -mindepth 1 -delete 2>/dev/null || true
        if [ "$snap_count" -gt 0 ]; then
            REMOVIDOS+=("$OC_SNAPSHOT/* ($snap_count entrada(s) de snapshot, inclusive dotfiles)")
        else
            log INFO "Diretorio de snapshots vazio ($OC_SNAPSHOT) — nada a remover."
        fi
    fi
    return 0
}

# Teste funcional pos-limpeza: `stats` EXISTE no V2 (o `db` nao existe).
# MEDIDO: `stats` autostarta o servico background e recria o `service.json` —
# por isso o cleanup (stop + remocao do service.json) roda DEPOIS do teste.
#
# O CLI do V2 le `OPENCODE_DB` (NAO le `OPENCODE_TUNNEL_DB`): a invocacao
# abaixo exporta OPENCODE_DB="$DB_EFFECTIVE" SO para o `stats`, para o DB
# vazio ser recriado no MESMO path em que a remocao ocorreu (a recriacao no
# path padrao deixaria o alvo antigo para tras e o relatorio mentiria).
#
# FIND-008: a posse e marcada ANTES do comando (o `stats` pode autostartar o
# daemon) e o comando roda em BACKGROUND + `wait` — o `wait` e interrompivel
# pelo trap, enquanto uma command substitution em foreground POSTPAGA o trap
# de INT (medido: 4 s apos o SIGINT o script seguia vivo e o daemon do V2
# sobrevivia, com o `service.json` recriado).
teste_funcional() {
    local rc=0 out stats_pid
    # POSSE (FIND-008): marcada ANTES do comando que pode autostartar o
    # servico e recriar o `service.json`.
    SERVICE_TOCADO="true"
    SERVICE_JSON_OWNED="true"
    STATS_OUT_FILE="${TMPDIR:-/tmp}/limpar-opencode-stats.$$.log"
    OPENCODE_DB="$DB_EFFECTIVE" "$OPENCODE_BIN" stats >"$STATS_OUT_FILE" 2>&1 &
    stats_pid=$!
    wait "$stats_pid"
    rc=$?
    if [ "$rc" -eq 0 ]; then
        log OK "Teste funcional: '$OPENCODE_BIN stats' rodou com sucesso (rc=0)."
    else
        log WARN "Teste funcional: '$OPENCODE_BIN stats' falhou (rc=$rc)."
        out="$(tail -n 5 "$STATS_OUT_FILE" 2>/dev/null || true)"
        while IFS= read -r line; do
            [ -n "$line" ] && printf '    %s\n' "$line"
        done <<< "$out"
    fi
    rm -f "$STATS_OUT_FILE" 2>/dev/null || true
    STATS_OUT_FILE=""
    return 0
}

# --- 1. Binario do V2 --------------------------------------------------------

if ! command -v "$OPENCODE_BIN" >/dev/null 2>&1; then
    reexec_in_proot || exit 1
fi

# --- 2. Versao (>= 2) -------------------------------------------------------

log INFO "Validando o ambiente (binario: $OPENCODE_BIN)..."
check_version || exit 1

# --- 3. Previa + confirmacao ------------------------------------------------

log INFO "Alvo da limpeza:"
log INFO "  HOME          = $HOME_DIR"
log INFO "  DB            = $OC_DB"
if [ "$DB_EFFECTIVE" != "$OC_DB" ]; then
    log WARN "  DB EFETIVO    = $DB_EFFECTIVE (OPENCODE_DB exportado ou OPENCODE_TUNNEL_DB do .env — o V2 grava/recria o DB NESTE path)"
fi
log INFO "  service.json  = $SERVICE_JSON"
log INFO "  credenciais   = $AUTH_JSON, $ACCOUNT_JSON (PRESERVADAS)"

# Backups (FIND-005): a sondagem lista o que EXISTE. O path historico
# (`$HOME/opencode-backup-20260916/...`) nao existe no device — sem a
# sondagem, o aviso "sem backup" dispararia em 100% das execucoes.
for backup_candidate in "${BACKUP_CANDIDATES[@]}"; do
    [ -n "$backup_candidate" ] && [ -f "$backup_candidate" ] && BACKUPS_FOUND+=("$backup_candidate")
done
if [ "${#BACKUPS_FOUND[@]}" -gt 0 ]; then
    for backup_found in "${BACKUPS_FOUND[@]}"; do
        log OK "Backup disponivel: $backup_found ($(du -sh "$backup_found" 2>/dev/null | cut -f1))"
    done
else
    log WARN "Nenhum backup encontrado (candidatos: ${BACKUP_CANDIDATES[*]}) — a remocao do DB e IRREVERSIVEL."
fi

# --- Gate do servidor em producao (FIND-003) ---------------------------------
#
# Um servidor OpenCode pode estar EM PRODUCAO segurando o DB: com o
# servidor vivo, remover o arquivo NAO libera o espaco (o inode fica vivo) e
# deixa o estado orfao num inode sem nome. ADR-009: este script NUNCA
# mata o servidor em producao — para-lo e acao do usuario
# (`opencode_tunnel_stop`). Fail-closed: aborta com rc=1; so a flag explicita
# `--force-live-db` assume o risco.
#
# MEDIDO (10/12/2026): `pgrep -x opencode` era CEGO para o daemon do service
# mode — o `comm` do processo e `.l2s.opencode00` (farm `/.l2s/` do V2) e o
# cmdline e `/.l2s/.l2s.opencode0002.0002 serve --service`; no device o
# `pgrep -x opencode` retornava rc=1 (nada) com o daemon VIVO. A deteccao
# passou a usar a mesma via de `ps -eo pid,args` do `stop_service`, que
# funciona porque o cmdline contem `serve --service` (ou o path do binario).
SRV_PIDS=""
SRV_VIVO="false"
SRV_SCAN="$(scan_procs "$V2_PATTERN")" || exit 1
SRV_PIDS="$(printf '%s\n' "$SRV_SCAN" \
    | grep -oE "^[[:space:]]*[0-9]+" \
    | tr -d "[:blank:]" \
    | tr '\n' ' ')"
if [ -n "${SRV_PIDS// /}" ]; then
    SRV_VIVO="true"
fi
if [ "$SRV_VIVO" = "true" ] && [ "$FORCE_LIVE_DB" != "true" ]; then
    log ERROR "OpenCode EM EXECUCAO (PID: $SRV_PIDS) — ABORTANDO (fail-closed)."
    log ERROR "Com o servidor vivo, remover o DB NAO libera o espaco em disco e deixa o estado orfao."
    log ERROR "Pare o servidor (opencode_tunnel_stop) e rode de novo,"
    log ERROR "ou use --force-live-db se voce assume o risco conscientemente."
    exit 1
fi
if [ "$SRV_VIVO" = "true" ]; then
    log WARN "OpenCode EM EXECUCAO (PID: $SRV_PIDS) — prosseguindo por --force-live-db."
    log WARN "O espaco em disco so sera recuperado DEPOIS que o servidor parar."
fi

if [ "$ASSUME_YES" != "true" ]; then
    printf 'Confirmar a limpeza? (s/N) '
    read -r REPLY || REPLY=""
    # Sem TTY (stdin em pipe) o Enter nao ecoa: a linha do prompt ficaria
    # colada na proxima mensagem.
    [ -t 0 ] || printf '\n'
    if [[ ! "$REPLY" =~ ^[sS]$ ]]; then
        # rc DEDICADO (FIND-010): o abort do usuario e distinguivel de uma
        # limpeza concluida (rc=0).
        log INFO "Abortado pelo usuario — nada foi removido (rc=2)."
        exit 2
    fi
fi

# A partir daqui a limpeza foi AUTORIZADA: o trap pode parar o servico e
# remover o `service.json` (a senha em texto claro nunca sobrevive a uma
# limpeza interrompida).
LIMPEZA_AUTORIZADA="true"

# --- 4. Parar o servico do V2 (ANTES de remover o DB) ----------------------

log INFO "Parando o servico background do V2..."
stop_service || exit 1

# --- 5. Remover o DB (por arquivo) ------------------------------------------

log INFO "Removendo o DB por arquivo (o subcomando 'db' nao existe no V2)..."
remove_db || exit 1

# --- 6. Cache e lixo --------------------------------------------------------

log INFO "Limpando cache e lixo..."
limpar_cache

# --- 7. Remover o service.json ----------------------------------------------

log INFO "Removendo o service.json (senha do servidor em texto claro)..."
remove_service_json || exit 1

# --- 8. Teste funcional (subcomando que EXISTE no V2) -----------------------

log INFO "Teste funcional pos-limpeza ('$OPENCODE_BIN stats')..."
teste_funcional

# O `stats` recria o DB (vazio) no caminho que o V2 usa: o caminho padrao
# (`$OC_DB`) ou o DB efetivo (`OPENCODE_DB` exportado / `OPENCODE_TUNNEL_DB`
# do .env — `$DB_EFFECTIVE`); o path REAL e o que o relatorio informa
# (observacao do review).
if [ -f "$DB_EFFECTIVE" ]; then
    DB_RECRIADO="$(du -h "$DB_EFFECTIVE" 2>/dev/null | cut -f1)"
    log INFO "O teste funcional recriou um DB VAZIO em $DB_EFFECTIVE ($DB_RECRIADO) — os dados antigos foram removidos."
fi

# O `stats` pode ter autostartado o servico e recriado o service.json: o
# cleanup final garante que nenhum daemon e nenhum segredo fiquem para tras.
stop_service || exit 1
remove_service_json || exit 1

# --- 9. Relatorio ------------------------------------------------------------

# As credenciais so sao listadas se EXISTIREM (FIND-009): listar um arquivo
# inexistente seria uma afirmacao falsa.
[ -f "$AUTH_JSON" ] && PRESERVADOS+=("$AUTH_JSON (credenciais)")
[ -f "$ACCOUNT_JSON" ] && PRESERVADOS+=("$ACCOUNT_JSON (credenciais)")
PRESERVADOS+=("$OC_CONFIG/ (config global versionado)")
PRESERVADOS+=("/tmp/opencode/ (tmp compartilhado do proot)")

echo ""
printf '=== REMOVIDOS ===\n'
if [ "${#REMOVIDOS[@]}" -eq 0 ]; then
    printf '  (nada)\n'
else
    printf '  %s\n' "${REMOVIDOS[@]}"
fi
echo ""
printf '=== PRESERVADOS ===\n'
printf '  %s\n' "${PRESERVADOS[@]}"
echo ""
if [ -n "$DB_RECRIADO" ]; then
    printf 'Nota: o teste funcional recriou um DB VAZIO (%s) em %s.\n' "$DB_RECRIADO" "$DB_EFFECTIVE"
    printf '      Os dados antigos foram REMOVIDOS; o arquivo novo nao tem conteudo.\n'
    echo ""
fi
if [ "$SRV_VIVO" = "true" ]; then
    printf 'Nota: o OpenCode estava EM EXECUCAO (--force-live-db) — o espaco em disco\n'
    printf '      so e recuperado DEPOIS que o servidor parar (opencode_tunnel_stop).\n'
    echo ""
fi
if [ "${#BACKUPS_FOUND[@]}" -gt 0 ]; then
    printf 'Backup preservado em:\n'
    for backup_found in "${BACKUPS_FOUND[@]}"; do
        printf '  %s\n' "$backup_found"
    done
else
    printf 'Sem backup: a remocao do DB nao pode ser desfeita.\n'
fi
echo ""
log OK "Limpeza concluida."
exit 0
