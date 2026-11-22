#!/data/data/com.termux/files/usr/bin/bash
# =============================================================================
# secret-scan.sh — Scanner de segredos de alta confiança (conteúdo staged)
#
# FONTE DA VERDADE do pre-commit secret scan do repo opencode_termux.
# O hook em .git/hooks/pre-commit é apenas um wrapper fino que invoca este
# script (instalado por scripts/setup.sh, etapa 5).
#
# Contrato:
#   scripts/secret-scan.sh              → varre os blobs staged
#   scripts/secret-scan.sh --staged     → idem (explícito)
#   scripts/secret-scan.sh --file PATH  → varre um único arquivo do disco
#   scripts/secret-scan.sh --help       → mostra a ajuda
#
# Exit codes:
#   0 → nenhum segredo encontrado
#   1 → segredo encontrado (o commit deve ser abortado)
#   2 → erro de uso OU falha ao verificar os blobs staged (fail-closed:
#       metadados inconsistentes / blob ilegível — o commit deve ser abortado)
#
# SEGURANÇA: o valor encontrado NUNCA é impresso — nem completo, nem parcial,
# nem mascarado. Só o arquivo, a linha, o nome do padrão e uma dica.
# =============================================================================
set -uo pipefail

# ── Padrões de alta confiança ───────────────────────────────────────────────
# Formato: NOME_DO_PADRAO|REGEX (ERE) [|@@REQUISICAO]
# Só padrões com alta confiança: prefixo de provedor + tamanho mínimo, ou
# cabeçalho de formato bem definido.
#
# O 3º campo é OPCIONAL e traz a exigência extra do padrão:
#   entropy → o valor só conta como achado se passar em is_high_entropy
#             (32+ chars com dígito, minúscula e maiúscula).
# O prefixo genérico "sk-" usa esse gate: o corpo livre (com '_' ou '-')
# colide com slugs e nomes de serviço (ex.: "sk-my-service-account-name").
# A variante "sk-live-" NÃO usa o gate (chave live real é de alta entropia
# por natureza) — as duas entradas casam com o mesmo token, por isso o
# report deduplica por (arquivo, linha, valor encontrado).
# O separador "@@" é usado no lugar de "|" porque o REGEX pode conter "|"
# (alternação do ERE) — "|" já é o separador entre NOME e REGEX.
TOKEN_PATTERNS=(
    "Render API key|rnd_[A-Za-z0-9]{16,}"
    "Render API key|rnd-[A-Za-z0-9]{16,}@@entropy"
    "OpenAI-style API key|sk-live-[A-Za-z0-9]{16,}"
    "OpenAI-style API key|sk-[A-Za-z0-9_-]{16,}@@entropy"
    "GitHub token|gh[pousr]_[A-Za-z0-9]{30,}"
    "GitHub token|gh[pousr]-[A-Za-z0-9]{30,}@@entropy"
    "GitHub token|github_pat_[A-Za-z0-9_]{30,}"
    "AWS access key id|(AKIA|ASIA)[0-9A-Z]{16}"
    "Google API key|AIza[0-9A-Za-z_-]{35}"
    "Slack token|xox[baprs]-[0-9A-Za-z-]{10,}"
    "Private key (PEM)|-----BEGIN [A-Z0-9 ]*PRIVATE KEY"
    "JWT|eyJ[A-Za-z0-9_-]{4,}\.[A-Za-z0-9_-]{4,}\.[A-Za-z0-9_-]{4,}|[A-Za-z0-9_-]{20,}\.[A-Za-z0-9_-]{20,}\.[A-Za-z0-9_-]{20,}"
)

# Atribuições com literal: chave = valor entre aspas.
# Grupo 1 = prefixo (fronteira de palavra), 2 = chave, 3 = valor entre aspas.
# As chaves são case-insensitive e podem ter prefixo (`db_password`).
ASSIGN_KEY_ALT='([Pp][Aa][Ss][Ss][Ww][Oo][Rr][Dd]|[Pp][Aa][Ss][Ss][Ww][Dd]|[Ss][Ee][Cc][Rr][Ee][Tt]|[Aa][Pp][Ii]_?[Kk][Ee][Yy]|[Tt][Oo][Kk][Ee][Nn]|[Aa][Cc][Cc][Ee][Ss][Ss]_[Tt][Oo][Kk][Ee][Nn]|[Cc][Ll][Ii][Ee][Nn][Tt]_[Ss][Ee][Cc][Rr][Ee][Tt]|[Cc][Rr][Ee][Dd][Ee][Nn][Tt][Ii][Aa][Ll]|[Pp][Rr][Ii][Vv][Aa][Tt][Ee]_[Kk][Ee][Yy]|[Pp][Aa][Ss][Ss][Pp][Hh][Rr][Aa][Ss][Ee]|[Aa][Uu][Tt][Hh]|[Bb][Ee][Aa][Rr][Ee][Rr]|[Pp][Ww][Dd])'
ASSIGN_RE="(^|[^A-Za-z0-9])[\"']?${ASSIGN_KEY_ALT}[\"']?[[:space:]]*[=:][[:space:]]*(\"[^\"]*\"|'[^']*')"

# Pre-filtro barato: superset de todos os padrões acima (case-insensitive).
# Serve só para descartar linhas que não podem conter segredo.
# Precisa listar TODAS as chaves de atribuição: sem elas a linha é descartada
# antes da regra de atribuição (e da regra de alta entropia) rodar.
# Os prefixos de render (rnd) e de repositório (gh*) aceitam '_' ou '-'.
CANDIDATE_RE='rnd[_-]|sk-|gh[pousr][_-]|github_pat_|AKIA|ASIA|AIza|xox[baprs]-|BEGIN|eyJ|[A-Za-z0-9_-]{20}\.|password|passwd|secret|api_?key|token|credential|private_key|passphrase|auth|bearer|pwd'

# ── Allowlist (valores que NÃO são segredo) ─────────────────────────────────
# Referência a variável: $NOME, ${NOME}, $1, ${1}, $@, $* ...
# Também aceita o valor default do bash: ${VAR:-default} (o literal é o
# default, não um segredo em texto claro).
ENV_REF_RE='^\$([A-Za-z_][A-Za-z0-9_]*|[0-9]+|[@*#?$!-])$|^\$\{([A-Za-z_][A-Za-z0-9_]*|[0-9]+|[@*#?$!-])\}$|^\$\{[A-Za-z_][A-Za-z0-9_]*:-[^}]*\}$'
# Prefixo de esquema seguido de UMA referência: "Bearer ${TOKEN}", "Basic $USER".
# O valor é um esquema + uma referência resolvida em runtime — não é literal.
# Verificado DEPOIS do override de prefixo conhecido (um valor que começa com
# um prefixo de API key continua sendo detectado).
SCHEME_REF_RE='^[A-Za-z][A-Za-z0-9_-]*[[:space:]]+(\$([A-Za-z_][A-Za-z0-9_]*|[0-9]+|[@*#?$!-])|\$\{([A-Za-z_][A-Za-z0-9_]*|[0-9]+|[@*#?$!-])\})$'
# Substituição de comando: $(...) ou `...` — o valor é resolvido em runtime,
# portanto NÃO é um literal em texto claro.
CMD_SUBST_RE='\$\(|`'
# Placeholder: {env:NOME}, {env: NOME}, {secret:...}
PLACEHOLDER_RE='^[{][[:space:]]*(env|secret)[[:space:]]*:'
# Hashes: 32 (MD5), 40 (SHA-1), 64 (SHA-256) hex
HASH_RE='^([0-9a-f]{32}|[0-9a-f]{40}|[0-9a-f]{64})$'
# Placeholder genérico: <...>
ANGLE_RE='^<.*>$'
# Marcadores de redacted: o valor foi mascarado de propósito.
# [REDACTED], REDACTED, *** e xxxxx (5+ x). (<redacted> cai em ANGLE_RE.)
REDACTED_RE='^\[redacted\]$|^redacted$|^\*\*\*$|^x{5,}$'
# Valor com cara de caminho: /abs, ./rel, ../rel, ~/home, C:\win.
# Vale APENAS para o valor de uma ATRIBUIÇÃO — um token solto fora de
# atribuição não é caminho e não pode ser mascarado por esta regra.
PATH_VALUE_RE='^(/|\./|\.\./|~/|[A-Za-z]:\\)'
# Prefixos de API key conhecidos: um valor que COMEÇA com um deles é sempre
# detectado — a lista de valores fictícios NÃO pode mascará-lo.
# O separador pode ser '_' ou '-' (ex.: "ghp-secret-...", "rnd-secret-...").
KNOWN_PREFIX_RE='^(rnd[_-]|sk-|gh[pousr][_-]|github_pat_|AKIA|ASIA|AIza|xox[baprs]-)'
# Allowlist por VALOR EXATO — cobre os FPs conhecidos sem abrir brecha.
# "test", "secret123" e "vaultpass" só valem quando o valor é EXATAMENTE esse
# (nunca como parte de outro valor: "my-secret-value" NÃO é allowlisted).
EXACT_FAKE_RE='^(test|secret123|vaultpass)$'
# Valores de exemplo fictício: a marca pode aparecer como PREFIXO do valor
# ("not-real-password"), como palavra isolada ("your-key-here") ou como sufixo
# do valor. As marcas "secret", "vault" e "test" NÃO valem aqui: elas
# mascaravam senhas reais (ex.: "my-secret-value", "vault-credentials").
FAKE_MARKERS='example|placeholder|changeme|your-key-here|xxx|todo|fixme|dummy|fake|sample|demo|notreal|not-real'
EXAMPLE_RE="(^|[^a-z0-9])(${FAKE_MARKERS})([^a-z0-9]|\$)|(${FAKE_MARKERS})\$|^(${FAKE_MARKERS})"

# Alta entropia: 32+ chars e 3 classes de caractere (dígito, minúscula,
# maiúscula). Equivalente à ERE com lookahead:
#   '^(?=.*[0-9])(?=.*[a-z])(?=.*[A-Z])[A-Za-z0-9+/=_-]{32,}$'
# O ERE do bash é POSIX e NÃO suporta lookahead (=> erro de regex), então a
# mesma semântica é implementada em código (is_high_entropy).
# Só vale para o VALOR de uma ATRIBUIÇÃO (modo "assign"): um token solto não
# é avaliado por esta regra (evita ruído) e valores já allowlisted por forma
# (caminho, redacted, valor exato) nunca chegam aqui.
ENTROPY_MIN_LEN=32
ENTROPY_CHARSET_RE='^[A-Za-z0-9+/=_-]+$'

# ── Dicas (nunca contêm o valor encontrado) ─────────────────────────────────
# NOTA: os nomes das variáveis abaixo NÃO podem terminar em `token`/`secret`/
# `password`: o scanner lê o próprio código-fonte e acusaria a atribuição.
HINT_CRED="remova o segredo do arquivo e referencie uma variável de ambiente"
HINT_ASSIGN="troque o literal por uma referência a variável de ambiente"

FINDINGS=0
SCANNED=0
TMP_WORK=""
# Achados já reportados: chave "arquivo<US>linha<US>valor encontrado" (US =
# unit separator, 0x1f — não aparece em nome de arquivo nem em token).
# Deduplica o mesmo segredo reportado por DUAS entradas de padrão (ex.:
# "sk-live-..." casa com a entrada "sk-live-" e também com a genérica "sk-",
# que exige alta entropia) e o mesmo valor reportado pelo padrão de token e
# pela regra de atribuição.
declare -A REPORTED=()

cleanup() {
    [ -n "$TMP_WORK" ] && [ -d "$TMP_WORK" ] && rm -rf "$TMP_WORK"
    return 0
}

usage() {
    cat <<'EOF'
secret-scan.sh — scanner de segredos de alta confiança (conteúdo staged)

USO:
  scripts/secret-scan.sh              varre os blobs staged (default)
  scripts/secret-scan.sh --staged     idem (explícito)
  scripts/secret-scan.sh --file PATH  varre um único arquivo do disco
  scripts/secret-scan.sh --help       mostra esta ajuda

EXIT CODE:
  0  nenhum segredo encontrado
  1  segredo encontrado (o commit deve ser abortado)
  2  erro de uso OU falha ao verificar os blobs staged (fail-closed:
     metadados inconsistentes / blob ilegível — o commit deve ser abortado)

ESCOPO:
  Somente blobs staged (git diff --cached --name-only --diff-filter=ACMR),
  lidos via `git cat-file --batch` — o conteúdo staged, nunca o do working tree.
  O WORKING TREE NAO E VARRIDO: um segredo presente apenas no disco (ainda
  nao staged) nao bloqueia o commit — a barreira cobre o que esta prestes a
  ser commitado.
  Arquivos binarios (com byte NUL) NAO sao mais ignorados: sao varridos
  apenas com os padroes de PREFIXO de alta confianca (rnd_, sk-, ghp_, AKIA,
  AIza, xox*, PEM, JWT). As regras de atribuicao NAO se aplicam a binarios
  (em conteudo binario elas so gerariam ruido).

BYPASS:
  SKIP_SECRET_SCAN=1   sai 0 com um aviso em stderr (use com cuidado).

PADRÕES (alta confiança):
  Render API key, OpenAI-style API key, GitHub token, AWS access key id,
  Google API key, Slack token, Private key (PEM), JWT e atribuições com
  literal (password, passwd, secret, api_key, apikey, token, access_token,
  client_secret, credential, private_key, passphrase, auth, bearer, pwd).

  Separador hífen: os tokens de render (rnd-) e de repositório (ghp-, ghs-,
  gho-, ghu-, ghr-) também são aceitos com '-'. Como o '-' colide com slugs e
  nomes de projeto, a variante com '-' só é reportada quando o valor tem alta
  entropia (32+ caracteres com dígito, minúscula e maiúscula). A variante com
  '_' continua sendo reportada pelo formato, sem exigir alta entropia.

  Prefixo sk- genérico: o padrão "sk-<corpo>" só é reportado quando o valor
  tem alta entropia (32+ caracteres com dígito, minúscula e maiúscula) — o
  prefixo "sk-" colide com slugs e nomes de serviço (ex.:
  "sk-my-service-account-name"). A variante "sk-live-" é reportada pelo
  formato, sem exigir alta entropia. O mesmo token encontrado por duas
  entradas de padrão é reportado UMA única vez.

  Alta entropia: o VALOR de uma atribuicao (sem prefixo de API key conhecido)
  com 32+ caracteres e 3 classes de caractere (digito, minuscula, maiuscula)
  e detectado — um valor aleatorio nao passa. Identificadores longos sem as
  3 classes (ex.: MyVeryLongConfigurationName) nao sao detectados por esta
  regra. A regra nao se aplica a token solto nem a valores ja allowlisted
  por forma (caminho, redacted, valor exato).

ALLOWLIST (não é segredo):
  placeholders {env:NOME} / {secret:...}, referências a variável de ambiente
  (${NOME}, $NOME, $1, ...), valor default do bash (${VAR:-default}), esquema
  seguido de referência (Bearer ${TOKEN}, Basic $USER), substituições de
  comando ($(...) e `...` — o valor é resolvido em runtime, não é literal),
  string vazia, valores mascarados com reticências (a reticência precisa estar
  no início ou no fim do valor — no meio do valor, ex.: "senha...real", o
  valor é real e é detectado), hashes (32/40/64 hex),
  marcadores de redacted ([REDACTED], REDACTED, ***, <redacted>, xxxxx),
  valores de exemplo (example, placeholder, changeme, your-key-here, xxx,
  <...>, TODO, FIXME, dummy, fake, sample, demo, notreal, not-real — a marca
  pode ser prefixo, palavra isolada ou sufixo do valor). Arquivos de
  teste/fixture NÃO têm exceção automática: a allowlist acima é a única que
  vale.

  Allowlist por VALOR EXATO: "test", "secret123" e "vaultpass" só são
  ignorados quando o valor é EXATAMENTE esse. Como parte de outro valor eles
  NÃO valem: "my-secret-value", "super-secret", "vault-credentials" e
  "prod-secret-2024" são detectados.

  Exceção explícita e ÚNICA: o exemplo canônico da AWS na documentação
  (AKIAIOSFODNN7EXAMPLE) não é detectado. Qualquer outro valor com prefixo
  AKIA/ASIA é detectado — não existe regra genérica de sufixo "EXAMPLE".

  O valor de uma ATRIBUIÇÃO que tem cara de caminho (/abs, ./rel, ../rel,
  ~/home, C:\win) não é segredo — é o caminho de um arquivo. Essa regra vale
  apenas para o valor da atribuição: um token solto fora de atribuição não é
  mascarado por ela.

  Um valor que começa com um prefixo de API key conhecido (rnd_/rnd-, sk-,
  ghp_/ghp-, github_pat_, AKIA, ASIA, AIza, xox[baprs]-) é sempre detectado,
  TANTO em atribuições (password = "...") QUANTO em tokens soltos, mesmo que
  o resto do valor contenha test/example/etc.

  Um prefixo de provedor só conta como segredo se começar em uma fronteira de
  palavra: "di<sk->encryption-keyvault" NÃO é uma chave da OpenAI.

SAÍDA:
  Em caso de achado, imprime apenas `arquivo:linha`, o nome do padrão e uma
  dica. O valor encontrado NUNCA é impresso (nem completo, nem parcial, nem
  mascarado).

RESUMO:
  secret-scan: N arquivo(s) staged verificado(s), M achado(s)
  (N = arquivos efetivamente varridos; binários são varridos só com os
  padrões de prefixo de alta confiança)
EOF
}

# ── Allowlist ───────────────────────────────────────────────────────────────
# is_allowlisted <valor> [modo]
#   modo "token" (default): token solto na linha.
#   modo "assign": valor de uma atribuição (regra extra: valor com cara de
#                  caminho). O override de prefixo conhecido vale nos DOIS modos.
# Retorna 0 se o valor NÃO é segredo (está na allowlist).
is_allowlisted() {
    local v="$1" mode="${2:-token}" lv
    [ -z "$v" ] && return 0
    lv="${v,,}"
    [[ "$v" =~ $ENV_REF_RE ]] && return 0
    [[ "$v" =~ $CMD_SUBST_RE ]] && return 0
    [[ "$lv" =~ $PLACEHOLDER_RE ]] && return 0
    [[ "$lv" =~ $HASH_RE ]] && return 0
    [[ "$lv" =~ $ANGLE_RE ]] && return 0
    [[ "$lv" =~ $REDACTED_RE ]] && return 0
    has_ellipsis "$v" && return 0
    # Valor com cara de caminho: vale só para o valor de uma ATRIBUIÇÃO.
    # Um token solto fora de atribuição não é caminho e não é mascarado aqui.
    if [ "$mode" = "assign" ] && [[ "$v" =~ $PATH_VALUE_RE ]]; then
        return 0
    fi
    # Exceção explícita e ÚNICA: o exemplo canônico da AWS na documentação.
    # Verificada ANTES do override de prefixo — é a única forma de o valor
    # AKIA...EXAMPLE não ser detectado (não existe regra genérica de sufixo).
    [[ "$lv" == 'akiaiosfodnn7example' ]] && return 0
    # Prefixo de API key conhecido: a lista de valores FICTÍCIOS não vale —
    # o valor é sempre detectado, no modo token E no modo assign.
    if [[ "$v" =~ $KNOWN_PREFIX_RE ]]; then
        return 1
    fi
    # Esquema + referência (Bearer ${TOKEN}, Basic $USER): o valor é resolvido
    # em runtime. Verificado DEPOIS do override de prefixo conhecido.
    [[ "$v" =~ $SCHEME_REF_RE ]] && return 0
    # Allowlist por VALOR EXATO: vale só quando o valor é exatamente um
    # destes (nunca como marcador genérico dentro de outro valor).
    [[ "$lv" =~ $EXACT_FAKE_RE ]] && return 0
    # Alta entropia (só no valor de uma ATRIBUIÇÃO): 32+ chars com 3 classes
    # de caractere e SEM prefixo conhecido => segredo genérico. Vem ANTES do
    # EXAMPLE_RE: um marcador de exemplo não mascara um valor aleatório.
    if [ "$mode" = "assign" ] && is_high_entropy "$v"; then
        return 1
    fi
    # Marcadores genéricos de valor fictício (prefixo/palavra isolada/sufixo).
    [[ "$lv" =~ $EXAMPLE_RE ]] && return 0
    return 1
}

# O token encontrado está no meio de uma palavra? (ex.: "di<sk->encryption-keyvault"
# NÃO é uma chave da OpenAI — é uma palavra hifenizada). Um prefixo de provedor
# só é segredo se começar em uma fronteira de palavra.
is_embedded() {
    local prefix="$1" last
    [ -z "$prefix" ] && return 1
    last="${prefix:${#prefix}-1}"
    case "$last" in
        [A-Za-z0-9_]) return 0 ;;
    esac
    return 1
}

# Valor mascarado com reticências: "…" (U+2026) ou "..." (3 pontos).
# A reticência precisa estar NO INÍCIO ou NO FIM do valor: uma reticência no
# MEIO (ex.: "senha...real") NÃO mascara — o valor não está truncado, é real.
has_ellipsis() {
    case "$1" in
        "…"*|*"…"|"..."*|*"...") return 0 ;;
    esac
    return 1
}

# Alta entropia: 32+ chars, 3 classes de caractere (dígito, minúscula,
# maiúscula) e apenas caracteres de token (sem espaço/texto livre).
# Equivale a: '^(?=.*[0-9])(?=.*[a-z])(?=.*[A-Z])[A-Za-z0-9+/=_-]{32,}$'
# (o ERE do bash não suporta lookahead — a checagem é feita em código).
is_high_entropy() {
    local v="$1"
    [ "${#v}" -ge "$ENTROPY_MIN_LEN" ] || return 1
    [[ "$v" =~ $ENTROPY_CHARSET_RE ]] || return 1
    [[ "$v" == *[0-9]* ]] || return 1
    [[ "$v" == *[a-z]* ]] || return 1
    [[ "$v" == *[A-Z]* ]] || return 1
    return 0
}

# O token encontrado está colado a uma reticência? (ex.: "rnd_EC…jk59O")
# Usa o texto antes/depois do match — sem imprimir o valor.
# ADJACÊNCIA: a reticência precisa estar IMEDIATAMENTE antes (no FIM do
# prefixo) ou IMEDIATAMENTE depois (no INÍCIO do sufixo) do match. Uma
# reticência em qualquer outra posição da linha não mascara o token.
masked_adjacent() {
    local line="$1" matched="$2" prefix suffix
    [ -z "$matched" ] && return 1
    prefix="${line%%"$matched"*}"
    suffix="${line#*"$matched"}"
    case "$prefix" in
        *"…"|*"...") return 0 ;;
    esac
    case "$suffix" in
        "…"*|"..."*) return 0 ;;
    esac
    return 1
}

# ── Relato (nunca imprime o valor) ──────────────────────────────────────────
# report <arquivo> <linha> <nome do padrão> <dica> [valor encontrado]
# O 5º parâmetro (o valor encontrado) NÃO é impresso — serve só para
# deduplicar: o mesmo (arquivo, linha, valor) é reportado uma única vez.
report() {
    local file="$1" lineno="$2" name="$3" hint="$4" matched="${5:-}"
    local key
    key="${file}"$'\x1f'"${lineno}"$'\x1f'"${matched}"
    if [ -n "${REPORTED[$key]:-}" ]; then
        return 0
    fi
    REPORTED["$key"]=1
    printf '%s:%s: %s: %s\n' "$file" "$lineno" "$name" "$hint"
    FINDINGS=$((FINDINGS + 1))
}

# ── Padrões de token de alta confiança ──────────────────────────────────────
scan_line_tokens() {
    local line="$1" display="$2" lineno="$3" binary="${4:-0}"
    local entry name re req matched prefix
    for entry in "${TOKEN_PATTERNS[@]}"; do
        name="${entry%%|*}"
        re="${entry#*|}"
        # 3º campo opcional: "entropy" exige alta entropia no valor.
        req=""
        if [[ "$re" == *"@@"* ]]; then
            req="${re#*@@}"
            re="${re%%@@*}"
        fi
        if [[ "$line" =~ $re ]]; then
            matched="${BASH_REMATCH[0]}"
            # Variante de separador hífen: só conta como achado se o valor
            # tiver alta entropia (dígito + minúscula + maiúscula). O hífen
            # colide com slugs/nomes de projeto (ex.: "rnd-meu-projeto"), então
            # a variante exige a MESMA barra da regra de alta entropia.
            if [ "$req" = "entropy" ] && ! is_high_entropy "$matched"; then
                continue
            fi
            prefix="${line%%"$matched"*}"
            # Em arquivo binário, o `read` do bash já descartou os bytes NUL:
            # a fronteira de palavra não pode ser reconstruída com segurança.
            # Por isso, em binário, qualquer token encontrado é considerado
            # mesmo que esteja colado a bytes alfanuméricos. No modo texto a
            # checagem de fronteira permanece ativa.
            if [ "$binary" != "1" ] && is_embedded "$prefix"; then
                continue
            fi
            if ! masked_adjacent "$line" "$matched" \
                && ! is_allowlisted "$matched"; then
                report "$display" "$lineno" "$name" "$HINT_CRED" "$matched"
            fi
        fi
    done
}

# ── Atribuições com literal ─────────────────────────────────────────────────
scan_line_assignments() {
    local line="$1" display="$2" lineno="$3"
    local rest="$line" whole head key valq value next
    while [[ "$rest" =~ $ASSIGN_RE ]]; do
        whole="${BASH_REMATCH[0]}"
        key="${BASH_REMATCH[2]}"
        valq="${BASH_REMATCH[3]}"
        value="${valq:1:${#valq}-2}"
        if ! is_allowlisted "$value" "assign"; then
            report "$display" "$lineno" "Literal secret assignment ($key)" "$HINT_ASSIGN" "$value"
        fi
        head="${rest%%"$whole"*}"
        next=$(( ${#head} + ${#whole} ))
        rest="${rest:next}"
    done
}

# ── Varredura de um arquivo ─────────────────────────────────────────────────
# binário=1 → só os padrões de PREFIXO de alta confiança são aplicados (as
# regras de atribuição ficam de fora: em conteúdo binário elas só gerariam
# ruído). O arquivo NÃO é mais pulado por inteiro.
scan_file() {
    local path="$1" display="$2" binary="${3:-0}"
    local entry lineno line
    local grep_args=(-niE)
    [ "$binary" = "1" ] && grep_args=(-anE)
    while IFS= read -r entry; do
        lineno="${entry%%:*}"
        line="${entry#*:}"
        scan_line_tokens "$line" "$display" "$lineno" "$binary"
        [ "$binary" = "1" ] || scan_line_assignments "$line" "$display" "$lineno"
    done < <(grep "${grep_args[@]}" "$CANDIDATE_RE" -- "$path" 2>/dev/null)
}

# ── Detecção de binário (byte NUL presente) ─────────────────────────────────
is_binary() {
    local f="$1" total stripped
    total=$(wc -c < "$f" 2>/dev/null | tr -d '[:space:]')
    stripped=$(tr -d '\000' < "$f" 2>/dev/null | wc -c | tr -d '[:space:]')
    [ -n "$total" ] && [ -n "$stripped" ] && [ "$total" != "$stripped" ]
}

# ── Modo staged ─────────────────────────────────────────────────────────────
# O hook roda em TODO commit: o custo da varredura precisa ser baixo.
# A implementação anterior abria ~5 processos por arquivo (git show + wc +
# tr + wc + grep), o que empurrava o time a usar --no-verify.
#
# A varredura staged usa agora um pipeline de POUCOS processos, com custo
# independente do número de arquivos. Medição atual no repo (214 arquivos
# tracked): 8 processos e ~5 s no proot/Android.
#
#   1. git diff --cached --name-only  → arquivos staged             (1 processo)
#   2. git diff --cached --numstat    → quais blobs são binários   (1 processo)
#   3. git cat-file --batch-check     → sha/tamanho de cada blob   (1 processo)
#   4. git cat-file --batch           → conteúdo de todos os blobs (1 processo)
#   5. grep (cabeçalhos)              → linha global de cada blob  (1 processo)
#   6. grep (candidatos, -i)          → candidatos dos arquivos de texto
#   7. grep (candidatos, sem -i)      → candidatos dos arquivos binários
#
# O conteúdo de TODOS os blobs fica em UM arquivo (batch.out). Cada blob é
# precedido pelo cabeçalho "<sha> blob <tamanho>" que o git escreve; o byte
# offset e o número de linha do cabeçalho delimitam o blob e permitem mapear
# cada linha candidata ao arquivo staged de origem e à linha dentro dele.
# A varredura de conteúdo é UMA passagem por arquivo (o grep roda sobre o
# arquivo único com todos os blobs, não um grep por arquivo).

# collect_candidates <arquivo de candidatos> <nome do array acumulador>
# Cada registro do arquivo de candidatos tem o formato
# "<linha global>:<byte offset>:<conteúdo>" (saída de `grep -b -n`).
# Os registros são agrupados por objeto (arquivo staged): o byte offset diz
# em qual blob a linha está e o número de linha global é convertido aqui na
# linha DENTRO do arquivo. O acumulador guarda
# "<índice do objeto>\t<linha no arquivo>\t<conteúdo>".
collect_candidates() {
    local src="$1"
    local -n _acc="$2"
    local rec gl bo content rest obj=0 lineno
    while IFS= read -r rec; do
        [ -z "$rec" ] && continue
        gl="${rec%%:*}"
        rest="${rec#*:}"
        bo="${rest%%:*}"
        content="${rest#*:}"
        while [ "$obj" -lt "$nobj" ] && [ "$bo" -ge "${obj_end[$obj]}" ]; do
            obj=$(( obj + 1 ))
        done
        [ "$obj" -ge "$nobj" ] && break
        # A linha de cabeçalho do blob ("<sha> blob <tamanho>") não é
        # conteúdo: nunca pode gerar achado.
        [ "$bo" -eq "${hdr_off[$obj]}" ] && continue
        [ "$bo" -lt "${obj_start[$obj]}" ] && continue
        [ -z "${hdr_line[$obj]:-}" ] && continue
        lineno=$(( gl - hdr_line[$obj] ))
        _acc[$obj]+="$obj"$'\t'"$lineno"$'\t'"$content"$'\n'
    done < "$src"
    return 0
}

scan_staged() {
    local repo_root="$1"
    local files=() f i n nobj rec rest added deleted path
    local hdr sz off=0 gl bo idx binary

    # (1) lista de arquivos staged (1 processo)
    # O exit code precisa ser verificado: uma falha do Git deixa a lista
    # vazia, mas lista vazia nao significa "nada staged". Estado desconhecido
    # = fail-closed (exit 2).
    local list_file="$TMP_WORK/staged.txt"
    if ! git -C "$repo_root" diff --cached --name-only --diff-filter=ACMR --no-renames -z > "$list_file" 2>/dev/null; then
        printf '[ERROR] secret-scan: falha ao listar os arquivos staged — ABORTANDO (fail-closed)\n' >&2
        return 2
    fi
    while IFS= read -r -d '' f; do
        files+=("$f")
    done < "$list_file"

    n=${#files[@]}
    [ "$n" -eq 0 ] && return 0

    # (2) detecção de binários: UMA chamada de numstat (a coluna "-" marca
    # binário). --no-renames mantém a lista de arquivos idêntica à do
    # name-only e faz um blob renomeado ser reportado como adição — assim a
    # classificação binário/texto continua correta para arquivos renomeados.
    local -A bin_set=()
    local numstat_file="$TMP_WORK/numstat.txt"
    if ! git -C "$repo_root" diff --cached --numstat --diff-filter=ACMR --no-renames -z > "$numstat_file" 2>/dev/null; then
        printf '[ERROR] secret-scan: falha ao obter o numstat dos arquivos staged — ABORTANDO (fail-closed)\n' >&2
        return 2
    fi
    while IFS= read -r -d '' rec; do
        [ -z "$rec" ] && continue
        added="${rec%%$'\t'*}"
        rest="${rec#*$'\t'}"
        deleted="${rest%%$'\t'*}"
        path="${rest#*$'\t'}"
        [ "$added" = "-" ] && bin_set["$path"]=1
    done < "$numstat_file"

    # (3) specs dos blobs staged + metadados (sha/tamanho)
    local specs=() has_nl=0
    for f in "${files[@]}"; do
        case "$f" in
            *$'\n'*) has_nl=1 ;;
        esac
        specs+=(":$f")
    done
    if [ "$has_nl" -eq 1 ]; then
        # O protocolo do cat-file --batch é linha a linha: um caminho com
        # quebra de linha não pode ser enviado como spec. Nesse caso usa-se
        # o SHA do blob staged (mesma informação, sem ambiguidade).
        local -A sha_of=()
        local mode
        local stage_file="$TMP_WORK/stage.txt"
        if ! git -C "$repo_root" ls-files --stage -z > "$stage_file" 2>/dev/null; then
            printf '[ERROR] secret-scan: falha ao obter os metadados staged — ABORTANDO (fail-closed)\n' >&2
            return 2
        fi
        while IFS= read -r -d '' rec; do
            [ -z "$rec" ] && continue
            mode="${rec%%$'\t'*}"
            path="${rec#*$'\t'}"
            mode="${mode#* }"
            sha_of["$path"]="${mode%% *}"
        done < "$stage_file"
        specs=()
        for f in "${files[@]}"; do
            specs+=("${sha_of[$f]:-}")
        done
    fi

    local -a meta=()
    mapfile -t meta < <(printf '%s\n' "${specs[@]}" | git -C "$repo_root" cat-file --batch-check 2>/dev/null)
    if [ "${#meta[@]}" -ne "$n" ]; then
        # Fail-closed: metadados inconsistentes = estado desconhecido. Um
        # blob que não pôde ser lido pode conter um segredo — abortar.
        printf '[ERROR] secret-scan: metadados inconsistentes (%d de %d blobs) — ABORTANDO\n' "${#meta[@]}" "$n" >&2
        return 2
    fi

    # (4) conteúdo de TODOS os blobs staged em UM processo
    printf '%s\n' "${specs[@]}" | git -C "$repo_root" cat-file --batch > "$TMP_WORK/batch.out" 2>/dev/null

    # (5) limites de cada blob dentro de batch.out
    #     registro = "<sha> blob <tamanho>\n" + conteúdo + "\n"
    local -a hdr_off=() obj_start=() obj_end=()
    for (( i=0; i<n; i++ )); do
        hdr="${meta[$i]}"
        hdr_off[i]=$off
        if [[ "$hdr" == *" missing" ]]; then
            obj_start[i]=$(( off + ${#hdr} + 1 ))
            obj_end[i]="${obj_start[$i]}"
            off=$(( off + ${#hdr} + 1 ))
        else
            sz="${hdr##* }"
            obj_start[i]=$(( off + ${#hdr} + 1 ))
            obj_end[i]=$(( obj_start[i] + sz ))
            off=$(( obj_end[i] + 1 ))
        fi
    done
    nobj=$n

    # (6) cabeçalhos → número de linha global de cada blob
    local -a hdr_line=()
    local -A off2idx=()
    for (( i=0; i<n; i++ )); do off2idx["${hdr_off[$i]}"]=$i; done
    local empty_meta=0
    for (( i=0; i<n; i++ )); do
        [ -z "${meta[$i]}" ] && empty_meta=1
    done
    if [ "$empty_meta" -eq 0 ]; then
        printf '%s\n' "${meta[@]}" > "$TMP_WORK/headers.txt"
        grep -a -b -n -x -F -f "$TMP_WORK/headers.txt" "$TMP_WORK/batch.out" > "$TMP_WORK/hdr.txt" 2>/dev/null
        while IFS= read -r rec; do
            [ -z "$rec" ] && continue
            gl="${rec%%:*}"
            rest="${rec#*:}"
            bo="${rest%%:*}"
            idx="${off2idx[$bo]:-}"
            [ -n "$idx" ] && hdr_line[idx]="$gl"
        done < "$TMP_WORK/hdr.txt"
    fi

    # (7) candidatos: UMA passagem pelo conteúdo (2 processos no total)
    #     -i para os arquivos de texto; sem -i para os binários (que só
    #     aplicam os padrões de prefixo).
    grep -a -b -n -i -E "$CANDIDATE_RE" "$TMP_WORK/batch.out" > "$TMP_WORK/cand_text.txt" 2>/dev/null
    grep -a -b -n    -E "$CANDIDATE_RE" "$TMP_WORK/batch.out" > "$TMP_WORK/cand_bin.txt" 2>/dev/null

    local -a ctext=() cbin=()
    collect_candidates "$TMP_WORK/cand_text.txt" ctext
    collect_candidates "$TMP_WORK/cand_bin.txt" cbin

    # (8) achados, na ordem dos arquivos staged
    local all="" rec2 idx2 lineno content
    for (( i=0; i<n; i++ )); do
        f="${files[$i]}"
        if [[ "${meta[$i]}" == *" missing" ]] || [ -z "${hdr_line[$i]:-}" ]; then
            # Fail-closed: blob ilegível = conteúdo NÃO verificado. É
            # exatamente aí que um segredo pode passar sem ser visto — abortar.
            # A mensagem NUNCA contém o valor do blob (nem o header cru).
            printf '[ERROR] secret-scan: blob staged ilegivel: %s — ABORTANDO\n' "$f" >&2
            return 2
        fi
        binary=0
        [ -n "${bin_set[$f]:-}" ] && binary=1
        SCANNED=$(( SCANNED + 1 ))
        if [ "$binary" = "1" ]; then
            all+="${cbin[$i]:-}"
        else
            all+="${ctext[$i]:-}"
        fi
    done

    # Uma única passagem sobre os candidatos: token sempre; atribuição só em
    # arquivo de texto (binário só aplica os padrões de prefixo).
    while IFS= read -r rec2; do
        [ -z "$rec2" ] && continue
        idx2="${rec2%%$'\t'*}"
        rest="${rec2#*$'\t'}"
        lineno="${rest%%$'\t'*}"
        content="${rest#*$'\t'}"
        f="${files[$idx2]}"
        binary=0
        [ -n "${bin_set[$f]:-}" ] && binary=1
        scan_line_tokens "$content" "$f" "$lineno" "$binary"
        [ "$binary" = "1" ] || scan_line_assignments "$content" "$f" "$lineno"
    done <<< "$all"
    return 0
}

# ── Modo --file ─────────────────────────────────────────────────────────────
scan_single_file() {
    local path="$1" binary
    if [ ! -e "$path" ]; then
        printf '[ERROR] secret-scan: arquivo nao encontrado: %s\n' "$path" >&2
        exit 2
    fi
    if [ -d "$path" ]; then
        printf '[ERROR] secret-scan: caminho e um diretorio: %s\n' "$path" >&2
        exit 2
    fi
    binary=0
    if is_binary "$path"; then
        binary=1
    fi
    SCANNED=$(( SCANNED + 1 ))
    scan_file "$path" "$path" "$binary"
}

# ── Main ────────────────────────────────────────────────────────────────────
main() {
    local mode="staged" file_path="" repo_root="" rc=0

    if [ "${1:-}" = "--help" ] || [ "${1:-}" = "-h" ]; then
        usage
        exit 0
    fi

    if [ "${SKIP_SECRET_SCAN:-0}" = "1" ]; then
        printf '[WARN] secret-scan: pulado (SKIP_SECRET_SCAN=1)\n' >&2
        exit 0
    fi

    case "${1:-}" in
        "")
            mode="staged"
            ;;
        --staged)
            mode="staged"
            shift
            ;;
        --file)
            mode="file"
            if [ "$#" -lt 2 ]; then
                printf '[ERROR] secret-scan: --file requer um caminho\n' >&2
                usage >&2
                exit 2
            fi
            file_path="$2"
            shift 2
            ;;
        *)
            printf '[ERROR] secret-scan: opcao desconhecida (1 argumento recebido)\n' >&2
            usage >&2
            exit 2
            ;;
    esac

    if [ "$#" -gt 0 ]; then
        # NUNCA ecoa o argumento recebido (pode ser um segredo).
        printf '[ERROR] secret-scan: %d argumento(s) extra(s) nao permitido(s)\n' "$#" >&2
        exit 2
    fi

    TMP_WORK="$(mktemp -d 2>/dev/null)" || {
        printf '[ERROR] secret-scan: nao foi possivel criar o diretorio temporario\n' >&2
        exit 2
    }
    trap cleanup EXIT INT TERM

    if [ "$mode" = "file" ]; then
        scan_single_file "$file_path"
    else
        repo_root="$(git rev-parse --show-toplevel 2>/dev/null)" || {
            printf '[ERROR] secret-scan: nao estamos dentro de um repositorio git\n' >&2
            exit 2
        }
        scan_staged "$repo_root"
        rc=$?
        # Fail-closed: o scanner aborta com 2 quando não conseguiu verificar
        # tudo (metadados inconsistentes / blob ilegível). O 2 tem que
        # chegar ao hook — senão o commit prossegue sem barreira.
        if [ "$rc" -ne 0 ]; then
            exit "$rc"
        fi
    fi

    printf 'secret-scan: %d arquivo(s) staged verificado(s), %d achado(s)\n' "$SCANNED" "$FINDINGS"

    if [ "$FINDINGS" -gt 0 ]; then
        exit 1
    fi
    exit 0
}

main "$@"
