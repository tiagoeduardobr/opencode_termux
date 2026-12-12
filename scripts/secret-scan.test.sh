#!/data/data/com.termux/files/usr/bin/bash
# =============================================================================
# secret-scan.test.sh — testes do scanner de segredos (scripts/secret-scan.sh)
#
# Fixtures são criados em /tmp (nunca dentro do repo) e apagados no final.
#
# Os valores das fixtures são montados em RUNTIME de propósito: este arquivo é
# versionado e o scanner varre o conteúdo staged — se o teste contivesse
# literalmente uma credencial, o scanner acusaria o próprio arquivo de teste.
# Por isso os nomes de chave são montados por fragmento ("pass""word") e os
# valores por concatenação ("rnd_" + runtime).
#
# Saída: PASS/FAIL por caso. Exit != 0 se algum caso falhar.
# =============================================================================
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
SCAN="${SECRET_SCAN_SCRIPT:-$SCRIPT_DIR/secret-scan.sh}"
SCAN_CMD=(bash "$SCAN")
WORK="$(mktemp -d "${TMPDIR:-/tmp}/secret-scan-test.XXXXXX")" || {
    printf 'FAIL: nao foi possivel criar o diretorio temporario\n' >&2
    exit 1
}

PASS_COUNT=0
FAIL_COUNT=0

cleanup() {
    rm -rf "$WORK"
    return 0
}
trap cleanup EXIT INT TERM

ok() {
    PASS_COUNT=$(( PASS_COUNT + 1 ))
    printf 'PASS: %s\n' "$1"
}

ko() {
    FAIL_COUNT=$(( FAIL_COUNT + 1 ))
    printf 'FAIL: %s\n' "$1"
}

# ── Fragmentos (o arquivo de teste não pode conter literais detectáveis) ────
KEY_NAME="pass""word"
KEY_NAME_2="api""_key"
FAKE_RND="rnd_$(printf 'A%.0s' {1..20})"
FAKE_SK="sk-live-$(printf 'B%.0s' {1..20})"
# O padrão genérico "sk-" exige ALTA ENTROPIA (32+ chars com dígito,
# minúscula e maiúscula): o corpo traz as 3 classes.
FAKE_SK_PLAIN="sk-$(printf 'Z%.0s' {1..20})a7$(printf 'z%.0s' {1..18})"
FAKE_PEM="-----BEGIN ""RSA PRIVATE KEY-----"
FAKE_SHA256="e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
# A reticência que mascara um valor precisa estar NO INÍCIO ou NO FIM dele
# (regra "has_ellipsis" ancorada): reticência no MEIO do valor é um valor
# real e NÃO pode ser mascarado.
MASKED_VALUE="rnd_ECjk59O…"
MASKED_LONG="rnd_$(printf 'A%.0s' {1..16})…$(printf 'z%.0s' {1..8})"
FAKE_JWT="eyJ$(printf 'A%.0s' {1..20}).$(printf 'B%.0s' {1..20}).$(printf 'C%.0s' {1..20})"
FAKE_JWT_PLAIN="$(printf 'A%.0s' {1..25}).$(printf 'B%.0s' {1..25}).$(printf 'C%.0s' {1..25})"
AWS_EXAMPLE="AKIAIOSFODNN7$(printf 'EXAMPLE')"
# Atribuição cujo valor é resolvido em runtime (substituição de comando):
# o valor NÃO é literal em texto claro. Montada por fragmentos para que o
# próprio arquivo de teste não contenha um literal detectável.
SUBST_LINE="$(printf '%s%s%s' "$KEY_NAME_2" '="$(' 'resolve_server_password)"')"

# Valores das fixtures da allowlist por FORMA do valor (seção 20).
# Nenhum destes valores pode ser detectado pelo scanner quando aparece como
# valor de uma atribuição — exceto os dois controles, que devem ser.
V_PATH_ABS="/tmp/opencode_tunnel_password.txt"
V_REDACTED="[REDACTED]"
V_EXAMPLE_TEST="test"
V_EXAMPLE_ONE="secret123"
V_EXAMPLE_TWO="vaultpass"
# CONTROLE: começa com prefixo conhecido (sk-) e contém "test" no meio.
# Montado em runtime para o arquivo de teste não conter o literal.
CTRL_ASSIGN_VALUE="sk-test-$(printf 'A%.0s' {1..20})"
# CONTROLE: token solto com prefixo conhecido (ghp_ + 36 chars).
CTRL_LOOSE_VALUE="ghp_$(printf 'a%.0s' {1..36})"

# ── Fragmentos novos (FIND-001..FIND-003) ──────────────────────────────────
# Os NOMES destas variáveis não terminam em palavra-chave de atribuição
# (password/secret/token/...): o scanner varre o próprio arquivo de teste e
# não pode acusar estas linhas.
# Senhas reais que a allowlist por marcador genérico NÃO pode mascarar.
V_MY_SECRET_VALUE="my-secret-value"
V_SUPER_SECRET_VALUE="super-secret"
V_VAULT_CREDENTIALS="vault-credentials"
V_PROD_SECRET_VALUE="prod-secret-2024"
# Tokens soltos com prefixo conhecido + marcador fictício no meio (FIND-002).
# O padrão genérico "sk-" exige alta entropia: o corpo traz as 3 classes.
TOKEN_SK_TEST="sk-test-$(printf 'A%.0s' {1..20})a7$(printf 'b%.0s' {1..10})"
TOKEN_XOXB_FAKE="xoxb-secret-$(printf 'B%.0s' {1..20})"
TOKEN_AIZA_FAKE="AIza-secret-$(printf 'C%.0s' {1..35})"
# Atribuições com prefixo conhecido e separador '-' (FIND-003).
ASSIGN_GHP_FAKE="ghp-secret-$(printf 'D%.0s' {1..30})"
ASSIGN_RND_FAKE="rnd-secret-$(printf 'E%.0s' {1..20})"
# AWS access key id de 20 chars que NÃO é o exemplo canônico (FIND-002).
AWS_FAKE_KEY="AKIA$(printf 'F%.0s' {1..10})SECRET"

# ── Fragmentos novos (FIND-006..FIND-012) ─────────────────────────────────
# Os NOMES destas variáveis NÃO contêm nenhuma chave de atribuição (o scanner
# varre o próprio arquivo de teste e não pode acusar estas linhas) e os
# VALORES são montados em runtime ou quebrados em fragmentos.
K_CRED="cred""ential"
K_PRIV="private""_key"
K_PASSP="pass""phrase"
K_AUT="a""uth"
K_BEAR="be""arer"
K_PW="p""wd"
# Valor de alta entropia: 33 chars com 3 classes (maiúscula, minúscula, dígito).
ENTROPY_VALUE="Xk7$(printf 'a%.0s' {1..20})Q9$(printf 'b%.0s' {1..8})"
# Identificador longo SEM as 3 classes (só maiúsculas e minúsculas).
LONG_IDENT="MyVeryLongConfigurationName"
LONG_IDENT_NODIGIT="MyVeryLongConfigurationNameWithoutAnyDigit"
# Argumento extra (o valor NUNCA pode aparecer no stderr do scanner).
EXTRA_ARG_VALUE="arg-extra-$(printf 'z%.0s' {1..6})"

# ── Fragmentos novos (FIND-010) ────────────────────────────────────────────
# Os NOMES destas variáveis NÃO contêm nenhuma chave de atribuição (o scanner
# varre o próprio arquivo de teste e não pode acusar estas linhas) e os
# VALORES são montados em runtime ou quebrados em fragmentos.
# Token SOLTO com prefixo conhecido + marcador fictício no meio.
# O padrão genérico "sk-" exige alta entropia: o corpo traz as 3 classes.
TOKEN_LOOSE_MARKED="sk-example-$(printf 'M%.0s' {1..20})a7$(printf 'b%.0s' {1..10})"
# Senhas REAIS que contêm "secret"/"vault" no meio do valor (não são
# allowlisted: a marca não é genérica de valor fictício).
V_REAL_SECRET_A="senha-real-com-secret-2026"
V_REAL_VAULT_A="cofre-vault-real-2026"
# Valor aleatório de EXATAMENTE 32 chars, sem prefixo de API key, com as 3
# classes de caractere (maiúscula, minúscula, dígito).
RANDOM_32_VALUE="Q7$(printf 'k%.0s' {1..14})W3$(printf 'm%.0s' {1..14})"

# ── Fragmentos novos (separador hífen em render/repositório) ──────────────
# Os NOMES destas variáveis NÃO contêm nenhuma chave de atribuição (o scanner
# varre o próprio arquivo de teste) e os VALORES são montados em runtime.
# Variante com '-': só conta como achado se o valor tiver alta entropia
# (dígito + minúscula + maiúscula) — por isso o corpo traz as 3 classes.
TOKEN_RND_HYPHEN="rnd-$(printf 'a%.0s' {1..16})X7$(printf 'b%.0s' {1..16})"
TOKEN_GHP_HYPHEN="ghp-$(printf 'a%.0s' {1..16})X7$(printf 'b%.0s' {1..16})"
# Slug com '-': casa com o padrão, mas SEM dígito e SEM maiúscula → não é
# segredo (mitigação de falso positivo).
TOKEN_RND_SLUG="rnd-myprojectslugvalue"
TOKEN_GHP_SLUG="ghp-myprojectslugvaluewithoutanydigit"
# Variantes com '_' (controle): continuam detectadas pelo formato, sem exigir
# alta entropia.
TOKEN_RND_UNDER="rnd_$(printf 'a%.0s' {1..16})"
TOKEN_GHP_UNDER="ghp_$(printf 'a%.0s' {1..30})"

# ── Fragmentos novos (reticência ancorada no início/fim do valor) ─────────
# A reticência só mascara o valor quando está NO INÍCIO ou NO FIM dele.
# Os valores são montados em runtime (o arquivo de teste é versionado e o
# scanner varre o próprio conteúdo staged).
V_ELL_MIDDLE="senha$(printf '.%.0s' {1..3})real"
V_ELL_END="senha$(printf '.%.0s' {1..3})"
V_ELL_START="$(printf '.%.0s' {1..3})senha"

# ── Fragmentos novos (padrão genérico sk-: gate de entropia + dedup) ──────
# O prefixo "sk-" colide com slugs e nomes de serviço: o padrão genérico
# "sk-<corpo>" só é achado quando o valor tem ALTA ENTROPIA (32+ chars com
# dígito, minúscula e maiúscula). A variante "sk-live-" é reportada sem o
# gate. Os VALORES são montados em runtime (o arquivo de teste é versionado
# e o scanner varre o próprio conteúdo staged).
# Slug com prefixo sk-: sem dígito e sem maiúscula → NÃO é segredo.
SLUG_SK_ONE="sk-$(printf 'my-service-account-name')"
# Mesmo slug com dígitos no corpo: ainda sem maiúscula → NÃO é segredo.
SLUG_SK_TWO="sk-$(printf 'my-service-account-name-2024')"
# Token genérico sk- com as 3 classes de caractere → É segredo.
TOKEN_SK_ENTROPY="sk-$(printf 'a%.0s' {1..16})X7$(printf 'b%.0s' {1..16})"
# Token sk-live- com corpo alfanumérico (e alta entropia: casa com as DUAS
# entradas de padrão — a duplicata é o que o dedup precisa eliminar).
TOKEN_SK_LIVE_LONG="sk-live-$(printf 'a%.0s' {1..16})B7$(printf 'c%.0s' {1..16})"

# ── Helpers ─────────────────────────────────────────────────────────────────
# fixture <nome> <conteudo> → imprime o path do arquivo criado
fixture() {
    local path="$WORK/$1"
    printf '%s\n' "$2" > "$path"
    printf '%s' "$path"
}

# expect_rc <nome do caso> <exit esperado> <arquivo>
expect_rc() {
    local name="$1" want="$2" file="$3" out rc
    out="$("${SCAN_CMD[@]}" --file "$file" 2>&1)"
    rc=$?
    if [ "$rc" -eq "$want" ]; then
        ok "$name"
    else
        ko "$name (exit esperado $want, obtido $rc)"
        printf '      saida: %s\n' "$out"
    fi
}

# expect_rc_cmd <nome do caso> <exit esperado> <comando...>
expect_rc_cmd() {
    local name="$1" want="$2"; shift 2
    local out rc
    out="$("$@" 2>&1)"
    rc=$?
    if [ "$rc" -eq "$want" ]; then
        ok "$name"
    else
        ko "$name (exit esperado $want, obtido $rc)"
        printf '      saida: %s\n' "$out"
    fi
}

# expect_rc_staged <nome do caso> <exit esperado> <dir do repo>
expect_rc_staged() {
    local name="$1" want="$2" dir="$3" out rc
    out="$(cd "$dir" && "${SCAN_CMD[@]}" --staged 2>&1)"
    rc=$?
    if [ "$rc" -eq "$want" ]; then
        ok "$name"
    else
        ko "$name (exit esperado $want, obtido $rc)"
        printf '      saida: %s\n' "$out"
    fi
}

# expect_findings <nome do caso> <nº esperado de achados> <arquivo>
# Conta as LINHAS DE ACHADO da saída (formato "arquivo:linha: padrão: dica").
# Útil para provar que uma regra NÃO disparou (o total de achados não muda).
expect_findings() {
    local name="$1" want="$2" file="$3" out rc count
    out="$("${SCAN_CMD[@]}" --file "$file" 2>&1)"
    rc=$?
    count="$(printf '%s\n' "$out" | grep -cE '^[^:]+:[0-9]+: ' || true)"
    if [ "$rc" -eq 1 ] && [ "$count" -eq "$want" ]; then
        ok "$name"
    else
        ko "$name (esperado $want achado(s), obtido $count; exit $rc)"
        printf '      saida: %s\n' "$out"
    fi
}

# write_hook_from_setup <setup.sh> <destino>
# Extrai o hook do heredoc HOOK_EOF de scripts/setup.sh — o teste valida o
# artefato REAL instalado, não uma cópia que pode divergir.
# O shebang é trocado por um interpretador portátil (o shebang Termux não
# existe fora do Termux): só o interpretador muda, o corpo do hook é idêntico.
write_hook_from_setup() {
    local src="$1" dst="$2" line in_block=0 first=1
    : > "$dst"
    while IFS= read -r line; do
        if [ "$in_block" -eq 0 ]; then
            case "$line" in
                *"<<'HOOK_EOF'"*) in_block=1 ;;
            esac
            continue
        fi
        if [ "$line" = "HOOK_EOF" ]; then
            return 0
        fi
        if [ "$first" -eq 1 ]; then
            printf '#!/usr/bin/env bash\n' >> "$dst"
            first=0
        else
            printf '%s\n' "$line" >> "$dst"
        fi
    done < "$src"
    return 1
}

# write_portable_script <origem> <destino>
# Copia um script trocando apenas o shebang por um interpretador portátil.
write_portable_script() {
    local src="$1" dst="$2" line first=1
    : > "$dst"
    while IFS= read -r line; do
        if [ "$first" -eq 1 ]; then
            printf '#!/usr/bin/env bash\n' >> "$dst"
            first=0
        else
            printf '%s\n' "$line" >> "$dst"
        fi
    done < "$src"
}

printf '=== secret-scan.test.sh ===\n'
printf 'scanner: %s\n' "$SCAN"
printf 'fixtures: %s\n\n' "$WORK"

# ── 1. Chave do provedor de render (prefixo + 20 chars) → DETECTADA ────────
F_RND="$(fixture rnd.txt "$FAKE_RND")"
expect_rc "detecta chave de render (prefixo + 20 chars)" 1 "$F_RND"

# ── 2. Chave estilo OpenAI (sk-live- + 20 chars) → DETECTADA ───────────────
F_SK="$(fixture sk.txt "$FAKE_SK")"
expect_rc "detecta chave estilo OpenAI (sk-live- + 20 chars)" 1 "$F_SK"

# ── 3. Cabeçalho PEM de chave privada → DETECTADO ──────────────────────────
F_PEM="$(fixture pem.txt "$FAKE_PEM")"
expect_rc "detecta cabecalho PEM de chave privada" 1 "$F_PEM"

# ── 4. Atribuição com literal → DETECTADA ──────────────────────────────────
F_LITERAL="$(fixture literal.txt "$(printf '%s = "%s"' "$KEY_NAME" "valor-literal")")"
expect_rc "detecta atribuicao com literal" 1 "$F_LITERAL"

# ── 5. Placeholder {env:NOME} → NÃO detectado ───────────────────────────────
F_ENV="$(fixture env.txt "$(printf '%s = "{env:OPENCODE_PASSWORD}"' "$KEY_NAME")")"
expect_rc "nao acusa placeholder de env var" 0 "$F_ENV"

# ── 6. Referência ${NOME} → NÃO detectada ───────────────────────────────────
F_REF="$(fixture ref.txt "$(printf '%s = "${OPENCODE_PASSWORD}"' "$KEY_NAME")")"
expect_rc "nao acusa referencia a env var" 0 "$F_REF"

# ── 7. String vazia → NÃO detectada ─────────────────────────────────────────
F_EMPTY="$(fixture empty.txt "$(printf '%s = ""' "$KEY_NAME")")"
expect_rc "nao acusa string vazia" 0 "$F_EMPTY"

# ── 8. Valor mascarado com reticências → NÃO detectado ─────────────────────
F_MASK="$(fixture masked.txt "$(printf '%s = "%s"' "$KEY_NAME" "$MASKED_VALUE")")"
expect_rc "nao acusa valor mascarado com reticencias (atribuicao)" 0 "$F_MASK"
F_MASK2="$(fixture masked2.txt "$MASKED_LONG")"
expect_rc "nao acusa valor mascarado com reticencias (token solto)" 0 "$F_MASK2"

# ── 9. Valor de exemplo (your-key-here) → NÃO detectado ────────────────────
F_EXAMPLE="$(fixture example.txt "$(printf '%s = "%s"' "$KEY_NAME_2" "your-key-here")")"
expect_rc "nao acusa valor de exemplo ficticio" 0 "$F_EXAMPLE"

# ── 10. Hash SHA-256 → NÃO detectado ────────────────────────────────────────
F_HASH="$(fixture hash.txt "$(printf '%s = "%s"' "$KEY_NAME" "$FAKE_SHA256")")"
expect_rc "nao acusa hash SHA-256" 0 "$F_HASH"

# ── 11. Arquivo binário → ignorado, sem crash ───────────────────────────────
F_BIN="$WORK/binario.dat"
printf 'bin\000data\001\002' > "$F_BIN"
expect_rc "ignora arquivo binario sem crash" 0 "$F_BIN"

# ── 12. Bypass SKIP_SECRET_SCAN=1 → exit 0 ──────────────────────────────────
expect_rc_cmd "bypass SKIP_SECRET_SCAN=1 sai 0" 0 \
    env SKIP_SECRET_SCAN=1 "${SCAN_CMD[@]}" --file "$F_RND"

# ── 13. Chave estilo OpenAI genérica (sk- + 40 chars) → DETECTADA ───────────
F_SK_PLAIN="$(fixture sk-plain.txt "$FAKE_SK_PLAIN")"
expect_rc "detecta chave estilo OpenAI (sk- + 40 chars)" 1 "$F_SK_PLAIN"

# ── 14. Prefixo sk- no meio de uma palavra hifenizada → NÃO detectado ───────
# "di<sk->encryption-keyvault" NÃO é uma chave da OpenAI: o prefixo precisa
# começar em uma fronteira de palavra.
F_EMBED="$(fixture embedded.txt "az vm encryption enable --disk-encryption-keyvault myKV")"
expect_rc "nao acusa prefixo sk- dentro de palavra hifenizada" 0 "$F_EMBED"

# ── 15. Atribuição com substituição de comando → NÃO detectada ─────────────
# O valor é resolvido em runtime ($(...)), portanto não é literal.
F_SUBST="$(fixture subst.txt "$SUBST_LINE")"
expect_rc "nao acusa atribuicao com valor resolvido em runtime" 0 "$F_SUBST"

# ── 16. O scanner NUNCA imprime o valor encontrado ──────────────────────────
OUT_RND="$("${SCAN_CMD[@]}" --file "$F_RND" 2>&1)"
case "$OUT_RND" in
    *"$FAKE_RND"*) ko "scanner nao imprime o valor encontrado" ;;
    *) ok "scanner nao imprime o valor encontrado" ;;
esac

# ── 17. O scanner não acusa o próprio código-fonte ──────────────────────────
expect_rc "scanner nao acusa o proprio secret-scan.sh" 0 "$SCRIPT_DIR/secret-scan.sh"
expect_rc "scanner nao acusa o proprio secret-scan.test.sh" 0 "$SCRIPT_DIR/secret-scan.test.sh"

# ── 18. Contrato de uso: --help e erros de uso ──────────────────────────────
expect_rc_cmd "--help sai 0" 0 "${SCAN_CMD[@]}" --help
expect_rc_cmd "--file sem caminho sai 2" 2 "${SCAN_CMD[@]}" --file
expect_rc_cmd "--file com caminho inexistente sai 2" 2 "${SCAN_CMD[@]}" --file "$WORK/nao-existe.txt"
expect_rc_cmd "opcao desconhecida sai 2" 2 "${SCAN_CMD[@]}" --opcao-invalida

# ── 19. Modo staged (repo temporário isolado em /tmp) ───────────────────────
# Repo descartável: só `git add` no índice, nenhum commit, nenhum efeito no
# repositório do projeto.
STAGED_REPO="$WORK/repo-staged"
if git init -q "$STAGED_REPO" >/dev/null 2>&1; then
    printf '%s\n' "$FAKE_RND" > "$STAGED_REPO/creds.txt"
    git -C "$STAGED_REPO" add creds.txt >/dev/null 2>&1
    expect_rc_cmd "modo staged detecta segredo no indice" 1 \
        env -C "$STAGED_REPO" "${SCAN_CMD[@]}" --staged

    printf '%s\n' "conteudo limpo" > "$STAGED_REPO/limpo.txt"
    git -C "$STAGED_REPO" add limpo.txt >/dev/null 2>&1
    git -C "$STAGED_REPO" rm -q --cached creds.txt >/dev/null 2>&1
    expect_rc_cmd "modo staged sai 0 sem segredo no indice" 0 \
        env -C "$STAGED_REPO" "${SCAN_CMD[@]}" --staged
else
    printf 'SKIP: modo staged (git indisponivel)\n'
fi

# ── 20. Allowlist por FORMA do valor (não por nome de arquivo) ─────────────
# 20.1 valor com cara de caminho absoluto → NÃO detectado
F_PATH="$(fixture path.txt "$(printf '%s = "%s"' "$KEY_NAME" "$V_PATH_ABS")")"
expect_rc "nao acusa atribuicao cujo valor e um caminho absoluto" 0 "$F_PATH"

# 20.2 marcador de redacted → NÃO detectado
F_REDACTED="$(fixture redacted.txt "$(printf '%s = "%s"' "$KEY_NAME" "$V_REDACTED")")"
expect_rc "nao acusa atribuicao com valor de redacted" 0 "$F_REDACTED"

# 20.3 valor de exemplo "test" → NÃO detectado
F_EX_TEST="$(fixture example-test.txt "$(printf '%s = "%s"' "$KEY_NAME" "$V_EXAMPLE_TEST")")"
expect_rc "nao acusa atribuicao com valor de exemplo ficticio (test)" 0 "$F_EX_TEST"

# 20.4 valor de exemplo "secret123" → NÃO detectado
F_EX_ONE="$(fixture example-one.txt "$(printf '%s = "%s"' "$KEY_NAME" "$V_EXAMPLE_ONE")")"
expect_rc "nao acusa atribuicao com valor de exemplo ficticio (secret123)" 0 "$F_EX_ONE"

# 20.5 valor de exemplo "vaultpass" → NÃO detectado
F_EX_TWO="$(fixture example-two.txt "$(printf '%s = "%s"' "$KEY_NAME" "$V_EXAMPLE_TWO")")"
expect_rc "nao acusa atribuicao com valor de exemplo ficticio (vaultpass)" 0 "$F_EX_TWO"

# 20.6 CONTROLE: valor começa com prefixo conhecido e contém "test" no meio
#      → DETECTADO (a allowlist de valores fictícios não pode mascará-lo)
F_CTRL_ASSIGN="$(fixture control-assign.txt "$(printf '%s = "%s"' "$KEY_NAME" "$CTRL_ASSIGN_VALUE")")"
expect_rc "detecta atribuicao com prefixo conhecido mesmo contendo test" 1 "$F_CTRL_ASSIGN"

# 20.7 CONTROLE: token solto com prefixo conhecido → DETECTADO
F_CTRL_LOOSE="$(fixture control-loose.txt "$CTRL_LOOSE_VALUE")"
expect_rc "detecta token solto com prefixo conhecido" 1 "$F_CTRL_LOOSE"

# ── 21. FIND-001/002/003: a allowlist não mascara segredo real ────────────
# 21.1 marcadores "secret"/"vault" dentro do valor → DETECTADO
F_MY_SECRET_VAL="$(fixture find001-my-secret.txt "$(printf '%s = "%s"' "$KEY_NAME" "$V_MY_SECRET_VALUE")")"
expect_rc "detecta senha real com marcador 'secret' no meio (my-secret-value)" 1 "$F_MY_SECRET_VAL"

F_SUPER_SECRET_VAL="$(fixture find001-super-secret.txt "$(printf '%s = "%s"' "$KEY_NAME" "$V_SUPER_SECRET_VALUE")")"
expect_rc "detecta senha real com marcador 'secret' no fim (super-secret)" 1 "$F_SUPER_SECRET_VAL"

F_VAULT_CREDS="$(fixture find001-vault-creds.txt "$(printf '%s = "%s"' "$KEY_NAME" "$V_VAULT_CREDENTIALS")")"
expect_rc "detecta senha real com marcador 'vault' no meio (vault-credentials)" 1 "$F_VAULT_CREDS"

F_PROD_SECRET_VAL="$(fixture find001-prod-secret.txt "$(printf '%s = "%s"' "$KEY_NAME" "$V_PROD_SECRET_VALUE")")"
expect_rc "detecta senha real com marcador 'secret' no meio (prod-secret-2024)" 1 "$F_PROD_SECRET_VAL"

# 21.2 token solto com prefixo conhecido + marcador fictício → DETECTADO
F_TOK_SK_TEST="$(fixture find002-sk-test.txt "$TOKEN_SK_TEST")"
expect_rc "detecta token solto sk-test- (prefixo conhecido)" 1 "$F_TOK_SK_TEST"

F_TOK_XOXB_FAKE="$(fixture find002-xoxb-secret.txt "$TOKEN_XOXB_FAKE")"
expect_rc "detecta token solto xoxb-secret- (prefixo conhecido)" 1 "$F_TOK_XOXB_FAKE"

F_TOK_AIZA_FAKE="$(fixture find002-aiza-secret.txt "$TOKEN_AIZA_FAKE")"
expect_rc "detecta token solto AIza-secret- (prefixo conhecido)" 1 "$F_TOK_AIZA_FAKE"

# 21.3 prefixo conhecido com separador '-' → DETECTADO
F_ASSIGN_GHP_FAKE="$(fixture find003-ghp-secret.txt "$(printf '%s = "%s"' "$KEY_NAME" "$ASSIGN_GHP_FAKE")")"
expect_rc "detecta atribuicao com prefixo ghp- e separador '-'" 1 "$F_ASSIGN_GHP_FAKE"

F_ASSIGN_RND_FAKE="$(fixture find003-rnd-secret.txt "$(printf '%s = "%s"' "$KEY_NAME" "$ASSIGN_RND_FAKE")")"
expect_rc "detecta atribuicao com prefixo rnd- e separador '-'" 1 "$F_ASSIGN_RND_FAKE"

# 21.4 AWS access key id que NÃO é o exemplo canônico → DETECTADO
F_AWS_FAKE_KEY="$(fixture find002-aws-secret.txt "$(printf '%s = "%s"' "$KEY_NAME" "$AWS_FAKE_KEY")")"
expect_rc "detecta AWS access key id que nao e o exemplo canonico (atribuicao)" 1 "$F_AWS_FAKE_KEY"

F_AWS_FAKE_LOOSE="$(fixture find002-aws-secret-loose.txt "$AWS_FAKE_KEY")"
expect_rc "detecta AWS access key id que nao e o exemplo canonico (token solto)" 1 "$F_AWS_FAKE_LOOSE"

# 21.5 exemplo canônico da AWS → NÃO detectado (exceção exata e explícita)
F_AWS_EXAMPLE="$(fixture find002-aws-example.txt "$AWS_EXAMPLE")"
expect_rc "nao acusa o exemplo canonico da AWS (token solto)" 0 "$F_AWS_EXAMPLE"

F_AWS_EXAMPLE_ASSIGN="$(fixture find002-aws-example-assign.txt "$(printf '%s = "%s"' "$KEY_NAME" "$AWS_EXAMPLE")")"
expect_rc "nao acusa o exemplo canonico da AWS (atribuicao)" 0 "$F_AWS_EXAMPLE_ASSIGN"

# 21.6 allowlist por VALOR EXATO preserva os 3 FPs conhecidos
F_EX_TEST="$(fixture find001-exact-test.txt "$(printf '%s = "%s"' "$KEY_NAME" "$V_EXAMPLE_TEST")")"
expect_rc "nao acusa valor de exemplo ficticio exato (test)" 0 "$F_EX_TEST"

F_EX_ONE="$(fixture find001-exact-one.txt "$(printf '%s = "%s"' "$KEY_NAME" "$V_EXAMPLE_ONE")")"
expect_rc "nao acusa valor de exemplo ficticio exato (secret123)" 0 "$F_EX_ONE"

F_EX_TWO="$(fixture find001-exact-two.txt "$(printf '%s = "%s"' "$KEY_NAME" "$V_EXAMPLE_TWO")")"
expect_rc "nao acusa valor de exemplo ficticio exato (vaultpass)" 0 "$F_EX_TWO"

# ── 22. Hook fail-closed (FIND-004/FIND-005) ───────────────────────────────
# Repo descartável em /tmp: o hook vem do heredoc de scripts/setup.sh (o
# artefato real). Nenhum commit é criado: o hook precisa abortar.
HOOK_REPO="$WORK/repo-hook"
SETUP_SH="$SCRIPT_DIR/setup.sh"
if [ -f "$SETUP_SH" ] && git init -q "$HOOK_REPO" >/dev/null 2>&1; then
    git -C "$HOOK_REPO" config user.email "hook-test@example.invalid"
    git -C "$HOOK_REPO" config user.name "Hook Test"
    mkdir -p "$HOOK_REPO/.git/hooks"
    if write_hook_from_setup "$SETUP_SH" "$HOOK_REPO/.git/hooks/pre-commit"; then
        chmod +x "$HOOK_REPO/.git/hooks/pre-commit"

        # 22.1 SEM o scanner → o commit é ABORTADO (fail-closed)
        printf 'conteudo limpo\n' > "$HOOK_REPO/limpo.txt"
        git -C "$HOOK_REPO" add limpo.txt >/dev/null 2>&1
        OUT_HOOK="$(git -C "$HOOK_REPO" commit -m 'teste: hook sem scanner' 2>&1)"
        RC_HOOK=$?
        if [ "$RC_HOOK" -ne 0 ]; then
            ok "hook sem o scanner aborta o commit (fail-closed)"
        else
            ko "hook sem o scanner aborta o commit (fail-closed) (commit passou, exit 0)"
            printf '      saida: %s\n' "$OUT_HOOK"
        fi
        case "$OUT_HOOK" in
            *"fail-closed"*) ok "hook sem o scanner explica o abort (fail-closed)" ;;
            *) ko "hook sem o scanner explica o abort (fail-closed)"
               printf '      saida: %s\n' "$OUT_HOOK" ;;
        esac
        if git -C "$HOOK_REPO" rev-parse --verify HEAD >/dev/null 2>&1; then
            ko "nenhum commit foi criado com o hook sem o scanner"
        else
            ok "nenhum commit foi criado com o hook sem o scanner"
        fi

        # 22.2 COM o scanner + segredo staged → commit ABORTADO, valor AUSENTE
        mkdir -p "$HOOK_REPO/scripts"
        write_portable_script "$SCAN" "$HOOK_REPO/scripts/secret-scan.sh"
        chmod +x "$HOOK_REPO/scripts/secret-scan.sh"
        printf '%s\n' "$FAKE_RND" > "$HOOK_REPO/creds.txt"
        git -C "$HOOK_REPO" add creds.txt >/dev/null 2>&1
        OUT_HOOK2="$(git -C "$HOOK_REPO" commit -m 'teste: hook com segredo' 2>&1)"
        RC_HOOK2=$?
        if [ "$RC_HOOK2" -ne 0 ]; then
            ok "hook com o scanner aborta o commit quando ha segredo staged"
        else
            ko "hook com o scanner aborta o commit quando ha segredo staged (commit passou, exit 0)"
            printf '      saida: %s\n' "$OUT_HOOK2"
        fi
        case "$OUT_HOOK2" in
            *"$FAKE_RND"*) ko "hook nao imprime o valor do segredo encontrado" ;;
            *) ok "hook nao imprime o valor do segredo encontrado" ;;
        esac
        if git -C "$HOOK_REPO" rev-parse --verify HEAD >/dev/null 2>&1; then
            ko "nenhum commit foi criado com o hook e segredo staged"
        else
            ok "nenhum commit foi criado com o hook e segredo staged"
        fi
    else
        ko "hook extraido do heredoc HOOK_EOF de scripts/setup.sh"
    fi
else
    printf 'SKIP: hook fail-closed (git indisponivel ou setup.sh ausente)\n'
fi

# ── 23. FIND-007: chaves de atribuição novas + alta entropia ─────────────
# 23.1 as 6 chaves novas com um valor aleatório de 32+ chars → DETECTADO
F_CRED="$(fixture find007-credential.txt "$(printf '%s = "%s"' "$K_CRED" "$ENTROPY_VALUE")")"
expect_rc "detecta chave credential com valor de alta entropia" 1 "$F_CRED"

F_PRIV="$(fixture find007-private-key.txt "$(printf '%s = "%s"' "$K_PRIV" "$ENTROPY_VALUE")")"
expect_rc "detecta chave private_key com valor de alta entropia" 1 "$F_PRIV"

F_PASSP="$(fixture find007-passphrase.txt "$(printf '%s = "%s"' "$K_PASSP" "$ENTROPY_VALUE")")"
expect_rc "detecta chave passphrase com valor de alta entropia" 1 "$F_PASSP"

F_AUT="$(fixture find007-auth.txt "$(printf '%s = "%s"' "$K_AUT" "$ENTROPY_VALUE")")"
expect_rc "detecta chave auth com valor de alta entropia" 1 "$F_AUT"

F_BEAR="$(fixture find007-bearer.txt "$(printf '%s = "%s"' "$K_BEAR" "$ENTROPY_VALUE")")"
expect_rc "detecta chave bearer com valor de alta entropia" 1 "$F_BEAR"

F_PW="$(fixture find007-pwd.txt "$(printf '%s = "%s"' "$K_PW" "$ENTROPY_VALUE")")"
expect_rc "detecta chave pwd com valor de alta entropia" 1 "$F_PW"

# 23.2 identificador longo SEM as 3 classes → NÃO detectado
# Token solto: a regra de alta entropia só vale para o valor de uma
# ATRIBUIÇÃO (e o identificador não tem dígito, maiúscula e minúscula).
F_LONG="$(fixture find007-long-ident.txt "$LONG_IDENT")"
expect_rc "nao acusa identificador longo sem as 3 classes (token solto)" 0 "$F_LONG"

# 23.3 o mesmo identificador como valor de uma atribuição: a regra de
#      atribuição acusa (1 achado) e a de alta entropia NÃO acrescenta nada.
F_LONG_ASSIGN="$(fixture find007-long-ident-assign.txt "$(printf '%s = "%s"' "$KEY_NAME" "$LONG_IDENT_NODIGIT")")"
expect_findings "identificador longo sem digito gera 1 achado (alta entropia nao dispara)" 1 "$F_LONG_ASSIGN"

# ── 24. FIND-009: padrões legítimos de shell → NÃO detectados ─────────────
F_DEFAULT="$(fixture find009-default.txt "$(printf '%s = "${MY_PASSWORD:-default}"' "$KEY_NAME")")"
expect_rc "nao acusa valor default do bash (\${VAR:-default})" 0 "$F_DEFAULT"

F_SCHEME_ONE="$(fixture find009-bearer-scheme.txt "$(printf '%s = "Bearer ${TOKEN}"' "$KEY_NAME_2")")"
expect_rc "nao acusa esquema + referencia (Bearer \${TOKEN})" 0 "$F_SCHEME_ONE"

F_SCHEME_TWO="$(fixture find009-basic-scheme.txt "$(printf '%s = "Basic $USER"' "$KEY_NAME_2")")"
expect_rc "nao acusa esquema + referencia (Basic \$USER)" 0 "$F_SCHEME_TWO"

# ── 25. FIND-011/FIND-012: erro sem eco + binários ────────────────────────
# 25.1 argumento extra no --staged → exit 2 e o valor NÃO aparece no stderr
OUT_EXTRA="$("${SCAN_CMD[@]}" --staged "$EXTRA_ARG_VALUE" 2>&1)"
RC_EXTRA=$?
if [ "$RC_EXTRA" -eq 2 ]; then
    ok "argumento extra no --staged sai 2"
else
    ko "argumento extra no --staged sai 2 (exit obtido $RC_EXTRA)"
    printf '      saida: %s\n' "$OUT_EXTRA"
fi
case "$OUT_EXTRA" in
    *"$EXTRA_ARG_VALUE"*) ko "erro de argumento extra nao ecoa o valor recebido" ;;
    *) ok "erro de argumento extra nao ecoa o valor recebido" ;;
esac

# 25.2 arquivo binário com um prefixo de API key embutido → DETECTADO
# O nome da variável NÃO pode terminar em palavra-chave de atribuição
# (o scanner varre o próprio arquivo de teste).
F_BIN_FIXTURE="$WORK/binario-com-segredo.dat"
printf 'bin\000data\001\002%s\000tail\n' "$FAKE_RND" > "$F_BIN_FIXTURE"
expect_rc "detecta prefixo de API key embutido em arquivo binario" 1 "$F_BIN_FIXTURE"

# ── 26. FIND-006: setup.sh não escreve o hook no repo PAI ─────────────────
# Repo PAI em /tmp com um subdiretório que NÃO é um repo git próprio: o
# `git rev-parse` do setup.sh subiria a árvore e instalaria o hook no pai.
# O HOME é isolado: o setup.sh mexe em ~/.config e ~/.bashrc.
NESTED_OUTER="$WORK/repo-pai"
NESTED_INNER="$NESTED_OUTER/sub/repo-aninhado"
if git init -q "$NESTED_OUTER" >/dev/null 2>&1; then
    mkdir -p "$NESTED_INNER/scripts"
    write_portable_script "$SETUP_SH" "$NESTED_INNER/scripts/setup.sh"
    write_portable_script "$SCAN" "$NESTED_INNER/scripts/secret-scan.sh"
    chmod +x "$NESTED_INNER/scripts/secret-scan.sh"
    mkdir -p "$WORK/home-aninhado"
    OUT_NESTED="$(env HOME="$WORK/home-aninhado" bash "$NESTED_INNER/scripts/setup.sh" 2>&1)"
    RC_NESTED=$?
    if [ -e "$NESTED_OUTER/.git/hooks/pre-commit" ]; then
        ko "setup.sh nao instala hook no repo pai (repo aninhado)"
        printf '      saida: %s\n' "$OUT_NESTED"
    else
        ok "setup.sh nao instala hook no repo pai (repo aninhado)"
    fi
    case "$OUT_NESTED" in
        *"aninhado"*) ok "setup.sh avisa que o repo esta aninhado em outro" ;;
        *) ko "setup.sh avisa que o repo esta aninhado em outro"
           printf '      saida: %s\n' "$OUT_NESTED" ;;
    esac
    if [ "$RC_NESTED" -eq 0 ]; then
        ok "setup.sh termina com exit 0 no repo aninhado"
    else
        ko "setup.sh termina com exit 0 no repo aninhado (exit obtido $RC_NESTED)"
        printf '      saida: %s\n' "$OUT_NESTED"
    fi

    # CONTROLE: repo sozinho (toplevel == SCRIPT_DIR) → o hook É instalado.
    SOLO_REPO="$WORK/repo-solo"
    if git init -q "$SOLO_REPO" >/dev/null 2>&1; then
        mkdir -p "$SOLO_REPO/scripts"
        write_portable_script "$SETUP_SH" "$SOLO_REPO/scripts/setup.sh"
        write_portable_script "$SCAN" "$SOLO_REPO/scripts/secret-scan.sh"
        chmod +x "$SOLO_REPO/scripts/secret-scan.sh"
        mkdir -p "$WORK/home-solo"
        OUT_SOLO="$(env HOME="$WORK/home-solo" bash "$SOLO_REPO/scripts/setup.sh" 2>&1)"
        if [ -x "$SOLO_REPO/.git/hooks/pre-commit" ]; then
            ok "setup.sh instala o hook quando o repo e o proprio toplevel"
        else
            ko "setup.sh instala o hook quando o repo e o proprio toplevel"
            printf '      saida: %s\n' "$OUT_SOLO"
        fi
    else
        printf 'SKIP: controle repo-solo (git indisponivel)\n'
    fi
else
    printf 'SKIP: setup.sh em repo aninhado (git indisponivel)\n'
fi

# ── 27. FIND-010: cobertura das classes de bug exigidas ───────────────────
# 27.1 token SOLTO com prefixo conhecido + marcador no meio → DETECTADO
F_TOK_MARKED="$(fixture find010-token-marcado.txt "$TOKEN_LOOSE_MARKED")"
expect_rc "detecta token solto com prefixo conhecido e marcador no meio" 1 "$F_TOK_MARKED"

# 27.2 senha real contendo "secret" → DETECTADA
F_REAL_SECRET="$(fixture find010-senha-secret.txt "$(printf '%s = "%s"' "$KEY_NAME" "$V_REAL_SECRET_A")")"
expect_rc "detecta senha real contendo 'secret'" 1 "$F_REAL_SECRET"

# 27.3 senha real contendo "vault" → DETECTADA
F_REAL_VAULT="$(fixture find010-senha-vault.txt "$(printf '%s = "%s"' "$KEY_NAME" "$V_REAL_VAULT_A")")"
expect_rc "detecta senha real contendo 'vault'" 1 "$F_REAL_VAULT"

# 27.4 valor aleatório de 32 chars SEM prefixo, em atribuição → DETECTADO
F_RANDOM_32="$(fixture find010-valor-32.txt "$(printf '%s = "%s"' "$KEY_NAME" "$RANDOM_32_VALUE")")"
expect_rc "detecta valor aleatorio de 32 chars sem prefixo em atribuicao" 1 "$F_RANDOM_32"

# 27.5 hook fail-closed SEM o scanner → commit ABORTADO (e sem eco do valor)
# Repo descartável: o hook vem do heredoc de scripts/setup.sh (artefato real).
HOOK_FC_REPO="$WORK/repo-hook-fail-closed"
if [ -f "$SETUP_SH" ] && git init -q "$HOOK_FC_REPO" >/dev/null 2>&1; then
    git -C "$HOOK_FC_REPO" config user.email "hook-fc@example.invalid"
    git -C "$HOOK_FC_REPO" config user.name "Hook Fail Closed"
    mkdir -p "$HOOK_FC_REPO/.git/hooks"
    if write_hook_from_setup "$SETUP_SH" "$HOOK_FC_REPO/.git/hooks/pre-commit"; then
        chmod +x "$HOOK_FC_REPO/.git/hooks/pre-commit"
        # SEM o scanner no repo: o commit tem de ser abortado MESMO com um
        # segredo staged (o hook não pode "deixar passar" por falta do scanner).
        printf '%s\n' "$FAKE_RND" > "$HOOK_FC_REPO/creds.txt"
        git -C "$HOOK_FC_REPO" add creds.txt >/dev/null 2>&1
        OUT_FC="$(git -C "$HOOK_FC_REPO" commit -m 'teste: hook fail-closed com segredo' 2>&1)"
        RC_FC=$?
        if [ "$RC_FC" -ne 0 ]; then
            ok "hook fail-closed sem o scanner aborta o commit (com segredo staged)"
        else
            ko "hook fail-closed sem o scanner aborta o commit (com segredo staged) (commit passou, exit 0)"
            printf '      saida: %s\n' "$OUT_FC"
        fi
        if git -C "$HOOK_FC_REPO" rev-parse --verify HEAD >/dev/null 2>&1; then
            ko "hook fail-closed sem o scanner nao cria commit"
        else
            ok "hook fail-closed sem o scanner nao cria commit"
        fi
        case "$OUT_FC" in
            *"$FAKE_RND"*) ko "hook fail-closed sem o scanner nao imprime o valor do segredo" ;;
            *) ok "hook fail-closed sem o scanner nao imprime o valor do segredo" ;;
        esac
    else
        ko "hook fail-closed: extraido do heredoc HOOK_EOF de scripts/setup.sh"
    fi
else
    printf 'SKIP: hook fail-closed com segredo (git indisponivel ou setup.sh ausente)\n'
fi

# 27.6 setup.sh executado 2× → hook IDÊNTICO (mesmo md5), sem duplicação
IDEMP_REPO="$WORK/repo-idempotente"
if [ -f "$SETUP_SH" ] && git init -q "$IDEMP_REPO" >/dev/null 2>&1; then
    mkdir -p "$IDEMP_REPO/scripts"
    write_portable_script "$SETUP_SH" "$IDEMP_REPO/scripts/setup.sh"
    write_portable_script "$SCAN" "$IDEMP_REPO/scripts/secret-scan.sh"
    chmod +x "$IDEMP_REPO/scripts/secret-scan.sh"
    mkdir -p "$WORK/home-idempotente"
    IDEMP_HOOK="$IDEMP_REPO/.git/hooks/pre-commit"
    env HOME="$WORK/home-idempotente" bash "$IDEMP_REPO/scripts/setup.sh" >/dev/null 2>&1
    MD5_1="$(md5sum "$IDEMP_HOOK" 2>/dev/null)"
    MD5_1="${MD5_1%% *}"
    env HOME="$WORK/home-idempotente" bash "$IDEMP_REPO/scripts/setup.sh" >/dev/null 2>&1
    MD5_2="$(md5sum "$IDEMP_HOOK" 2>/dev/null)"
    MD5_2="${MD5_2%% *}"
    if [ -n "$MD5_1" ] && [ "$MD5_1" = "$MD5_2" ]; then
        ok "setup.sh executado 2x deixa o hook identico (mesmo md5)"
    else
        ko "setup.sh executado 2x deixa o hook identico (mesmo md5) (md5 $MD5_1 vs $MD5_2)"
    fi
    # O hook é reescrito do zero: o corpo não pode ficar duplicado.
    DUP_COUNT="$(grep -c 'exec "\$SCANNER" --staged' "$IDEMP_HOOK" 2>/dev/null || true)"
    if [ "$DUP_COUNT" -eq 1 ]; then
        ok "setup.sh executado 2x nao duplica o conteudo do hook"
    else
        ko "setup.sh executado 2x nao duplica o conteudo do hook (exec encontrado $DUP_COUNT vez(es))"
    fi
    SHEBANG_COUNT="$(grep -c '^#!' "$IDEMP_HOOK" 2>/dev/null || true)"
    if [ "$SHEBANG_COUNT" -eq 1 ]; then
        ok "setup.sh executado 2x nao duplica o shebang do hook"
    else
        ko "setup.sh executado 2x nao duplica o shebang do hook (shebang encontrado $SHEBANG_COUNT vez(es))"
    fi
else
    printf 'SKIP: idempotencia do setup.sh (git indisponivel ou setup.sh ausente)\n'
fi

# 27.7 setup.sh FORA de um repo git → exit 0 + aviso, sem crash
FORA_REPO="$WORK/fora-de-repo"
if [ -f "$SETUP_SH" ]; then
    mkdir -p "$FORA_REPO/scripts"
    write_portable_script "$SETUP_SH" "$FORA_REPO/scripts/setup.sh"
    write_portable_script "$SCAN" "$FORA_REPO/scripts/secret-scan.sh"
    chmod +x "$FORA_REPO/scripts/secret-scan.sh"
    if git -C "$FORA_REPO" rev-parse --show-toplevel >/dev/null 2>&1; then
        printf 'SKIP: setup.sh fora de repo git (o diretorio de teste esta dentro de um repo)\n'
    else
        mkdir -p "$WORK/home-fora"
        OUT_FORA="$(env HOME="$WORK/home-fora" bash "$FORA_REPO/scripts/setup.sh" 2>&1)"
        RC_FORA=$?
        if [ "$RC_FORA" -eq 0 ]; then
            ok "setup.sh fora de repo git termina com exit 0"
        else
            ko "setup.sh fora de repo git termina com exit 0 (exit obtido $RC_FORA)"
            printf '      saida: %s\n' "$OUT_FORA"
        fi
        case "$OUT_FORA" in
            *"Nao e um repositorio git"*) ok "setup.sh fora de repo git avisa que nao e um repositorio" ;;
            *) ko "setup.sh fora de repo git avisa que nao e um repositorio"
               printf '      saida: %s\n' "$OUT_FORA" ;;
        esac
        if [ -e "$FORA_REPO/.git/hooks/pre-commit" ]; then
            ko "setup.sh fora de repo git nao cria hook"
        else
            ok "setup.sh fora de repo git nao cria hook"
        fi
    fi
else
    printf 'SKIP: setup.sh fora de repo git (setup.sh ausente)\n'
fi

# 27.8 DESEMPENHO: o número de processos não pode crescer com o nº de arquivos
# O scanner abre ~5 processos por arquivo na implementação anterior (git show
# + wc + tr + wc + grep). O teste conta as invocações de git/grep/wc/tr com
# shims no PATH: com N arquivos staged o total tem que continuar CONSTANTE.
PERF_REPO="$WORK/repo-perf"
PERF_SHIM="$WORK/shim-perf"
PERF_COUNT="$WORK/perf-count"
if git init -q "$PERF_REPO" >/dev/null 2>&1; then
    mkdir -p "$PERF_SHIM"
    printf '' > "$PERF_COUNT"
    for tool in git grep wc tr; do
        real_bin="$(command -v "$tool" 2>/dev/null)"
        if [ -z "$real_bin" ]; then
            continue
        fi
        printf '#!/usr/bin/env bash\nprintf "x" >> "%s"\nexec "%s" "$@"\n' \
            "$PERF_COUNT" "$real_bin" > "$PERF_SHIM/$tool"
        chmod +x "$PERF_SHIM/$tool"
    done
    i=1
    while [ "$i" -le 60 ]; do
        printf 'conteudo limpo %s\n' "$i" > "$PERF_REPO/f$i.txt"
        i=$(( i + 1 ))
    done
    printf '%s\n' "$FAKE_RND" > "$PERF_REPO/segredo.txt"
    git -C "$PERF_REPO" add -A >/dev/null 2>&1
    PERF_OUT="$(cd "$PERF_REPO" && PATH="$PERF_SHIM:$PATH" bash "$SCAN" --staged 2>&1)"
    PERF_RC=$?
    PERF_RAW="$(<"$PERF_COUNT")"
    PERF_RAW="${PERF_RAW//[^x]/}"
    PERF_N="${#PERF_RAW}"
    if [ "$PERF_RC" -eq 1 ]; then
        ok "varredura staged com 61 arquivos detecta o segredo"
    else
        ko "varredura staged com 61 arquivos detecta o segredo (exit obtido $PERF_RC)"
        printf '      saida: %s\n' "$PERF_OUT"
    fi
    # Limite generoso: a implementação por arquivo abriria ~300 processos.
    if [ "$PERF_N" -le 30 ]; then
        ok "varredura staged usa poucos processos (61 arquivos, $PERF_N processos)"
    else
        ko "varredura staged usa poucos processos (61 arquivos, $PERF_N processos, limite 30)"
    fi
else
    printf 'SKIP: teste de desempenho (git indisponivel)\n'
fi

# ── 28. Adjacência da reticência (masked_adjacent) ───────────────────────
# A reticência só mascara o token quando está COLADA nele: imediatamente
# ANTES (no fim do prefixo) ou imediatamente DEPOIS (no início do sufixo).
# Uma reticência em qualquer outra posição da linha NÃO mascara o token.
#
# 28.1 reticências LONGE do match (no início da linha, match bem depois)
#      → o match é DETECTADO
F_FAR_ELL="$(fixture masked-far.txt "$(printf '# ... valor truncado ... %s' "$FAKE_RND")")"
expect_rc "detecta token com reticencias longe do match (comentario)" 1 "$F_FAR_ELL"

# 28.2 reticência COLADA no prefixo (imediatamente antes) → NÃO detectado
F_PRE_ELL="$(fixture masked-prefix.txt "$(printf '…%s' "$FAKE_RND")")"
expect_rc "nao acusa token com reticencia colada no prefixo" 0 "$F_PRE_ELL"

# 28.3 idem com "..." (3 pontos) no prefixo → NÃO detectado
F_PRE_ELL3="$(fixture masked-prefix3.txt "$(printf '...%s' "$FAKE_RND")")"
expect_rc "nao acusa token com reticencia (3 pontos) colada no prefixo" 0 "$F_PRE_ELL3"

# 28.4 reticência COLADA no sufixo (imediatamente depois) → NÃO detectado
F_SUF_ELL="$(fixture masked-suffix.txt "$(printf '%s…' "$FAKE_RND")")"
expect_rc "nao acusa token com reticencia colada no sufixo" 0 "$F_SUF_ELL"

# 28.5 reticência NO MEIO do valor (há conteúdo depois dela) → NÃO detectado
F_MID_ELL="$(fixture masked-middle.txt "$(printf '%s…%s' "$FAKE_RND" "$(printf 'z%.0s' {1..8})")")"
expect_rc "nao acusa token com reticencia no meio do valor" 0 "$F_MID_ELL"

# ── 29. Separador hífen nos tokens de render e repositório ───────────────
# O separador '-' também é aceito por esses dois provedores, mas a variante
# só conta como achado quando o valor tem alta entropia (dígito + minúscula +
# maiúscula) — mitigação de falso positivo (o '-' colide com slugs/nomes).
#
# 29.1 token SOLTO com separador '-' e alta entropia → DETECTADO
F_RND_HYPHEN="$(fixture hyphen-rnd.txt "$TOKEN_RND_HYPHEN")"
expect_rc "detecta token solto de render com separador '-'" 1 "$F_RND_HYPHEN"

F_GHP_HYPHEN="$(fixture hyphen-ghp.txt "$TOKEN_GHP_HYPHEN")"
expect_rc "detecta token solto de repositorio com separador '-'" 1 "$F_GHP_HYPHEN"

# 29.2 slug com separador '-' SEM dígito e SEM maiúscula → NÃO detectado
F_RND_SLUG="$(fixture hyphen-rnd-slug.txt "$TOKEN_RND_SLUG")"
expect_rc "nao acusa slug de render com separador '-' (sem digito/maiuscula)" 0 "$F_RND_SLUG"

F_GHP_SLUG="$(fixture hyphen-ghp-slug.txt "$TOKEN_GHP_SLUG")"
expect_rc "nao acusa slug de repositorio com separador '-' (sem digito/maiuscula)" 0 "$F_GHP_SLUG"

# 29.3 variantes com '_' (controle) → CONTINUAM detectadas
F_RND_UNDER="$(fixture underscore-rnd.txt "$TOKEN_RND_UNDER")"
expect_rc "detecta token solto de render com separador '_'" 1 "$F_RND_UNDER"

F_GHP_UNDER="$(fixture underscore-ghp.txt "$TOKEN_GHP_UNDER")"
expect_rc "detecta token solto de repositorio com separador '_'" 1 "$F_GHP_UNDER"

# ── 30. Fail-closed: metadados inconsistentes → exit 2 ────────────────────
# Shim de `git`: o `cat-file --batch-check` devolve MENOS linhas do que o
# número de blobs staged (metadados inconsistentes). O scanner NÃO pode
# "deixar passar" (fail-open): estado desconhecido = ABORTAR com exit 2.
META_REPO="$WORK/repo-meta-inconsistente"
META_SHIM="$WORK/shim-meta"
REAL_GIT="$(command -v git 2>/dev/null)"
if [ -n "$REAL_GIT" ] && git init -q "$META_REPO" >/dev/null 2>&1; then
    mkdir -p "$META_SHIM"
    printf 'conteudo limpo A\n' > "$META_REPO/a.txt"
    printf 'conteudo limpo B\n' > "$META_REPO/b.txt"
    git -C "$META_REPO" add -A >/dev/null 2>&1
    # O shim intercepta APENAS o --batch-check e devolve 1 linha para 2 blobs.
    cat > "$META_SHIM/git" <<SHIM_EOF
#!/usr/bin/env bash
for a in "\$@"; do
    if [ "\$a" = "--batch-check" ]; then
        printf '%s blob 1\n' "0000000000000000000000000000000000000000"
        exit 0
    fi
done
exec "$REAL_GIT" "\$@"
SHIM_EOF
    chmod +x "$META_SHIM/git"
    OUT_META="$(cd "$META_REPO" && PATH="$META_SHIM:$PATH" bash "$SCAN" --staged 2>&1)"
    RC_META=$?
    if [ "$RC_META" -eq 2 ]; then
        ok "metadados inconsistentes abortam com exit 2 (fail-closed)"
    else
        ko "metadados inconsistentes abortam com exit 2 (fail-closed) (exit obtido $RC_META)"
        printf '      saida: %s\n' "$OUT_META"
    fi
    case "$OUT_META" in
        *"ABORTANDO"*) ok "metadados inconsistentes avisam que esta abortando" ;;
        *) ko "metadados inconsistentes avisam que esta abortando"
           printf '      saida: %s\n' "$OUT_META" ;;
    esac
else
    printf 'SKIP: metadados inconsistentes (git indisponivel)\n'
fi

# ── 31. Fail-closed: blob staged ilegível → exit 2 ────────────────────────
# O objeto do blob é REMOVIDO do object-DB com o arquivo ainda staged: o
# scanner não consegue ler o conteúdo — e é exatamente aí que um segredo
# pode estar escondido. Fail-closed: abortar com exit 2, nunca pular o
# arquivo em silêncio.
ILEG_REPO="$WORK/repo-blob-ilegivel"
if git init -q "$ILEG_REPO" >/dev/null 2>&1; then
    printf 'conteudo limpo\n' > "$ILEG_REPO/segredo.txt"
    git -C "$ILEG_REPO" add segredo.txt >/dev/null 2>&1
    BLOB_SHA="$(git -C "$ILEG_REPO" rev-parse :segredo.txt 2>/dev/null)"
    OBJ_FILE="$ILEG_REPO/.git/objects/${BLOB_SHA:0:2}/${BLOB_SHA:2}"
    if [ -n "$BLOB_SHA" ] && [ -f "$OBJ_FILE" ]; then
        rm -f "$OBJ_FILE"
        OUT_ILEG="$(cd "$ILEG_REPO" && bash "$SCAN" --staged 2>&1)"
        RC_ILEG=$?
        if [ "$RC_ILEG" -eq 2 ]; then
            ok "blob staged ilegivel aborta com exit 2 (fail-closed)"
        else
            ko "blob staged ilegivel aborta com exit 2 (fail-closed) (exit obtido $RC_ILEG)"
            printf '      saida: %s\n' "$OUT_ILEG"
        fi
        case "$OUT_ILEG" in
            *"ABORTANDO"*) ok "blob ilegivel avisa que esta abortando" ;;
            *) ko "blob ilegivel avisa que esta abortando"
               printf '      saida: %s\n' "$OUT_ILEG" ;;
        esac
    else
        printf 'SKIP: blob ilegivel (objeto do blob nao encontrado)\n'
    fi
else
    printf 'SKIP: blob ilegivel (git indisponivel)\n'
fi

# ── 32. Reticência ancorada: só mascara no início ou no fim do valor ──────
# Uma reticência no MEIO do valor (ex.: "senha...real") NÃO mascara: o valor
# é real e precisa ser DETECTADO. No início ou no fim, o valor está truncado
# de propósito → mascarado (comportamento atual, preservado).
F_ELL_MID="$(fixture ell-middle.txt "$(printf '%s = "%s"' "$KEY_NAME" "$V_ELL_MIDDLE")")"
expect_rc "detecta valor com reticencia no meio (nao mascarado)" 1 "$F_ELL_MID"

F_ELL_END="$(fixture ell-end.txt "$(printf '%s = "%s"' "$KEY_NAME" "$V_ELL_END")")"
expect_rc "nao acusa valor com reticencia no fim (mascarado)" 0 "$F_ELL_END"

F_ELL_START="$(fixture ell-start.txt "$(printf '%s = "%s"' "$KEY_NAME" "$V_ELL_START")")"
expect_rc "nao acusa valor com reticencia no inicio (mascarado)" 0 "$F_ELL_START"

# ── 33. Padrão genérico sk-: gate de entropia + dedup de duplicatas ───────
# O padrão genérico "sk-<corpo>" só é reportado com alta entropia (32+ chars
# com dígito, minúscula e maiúscula): sem o gate, qualquer slug com prefixo
# "sk-" virava achado (falso positivo). A variante "sk-live-" é reportada
# pelo formato, sem gate.
#
# 33.1 slug com prefixo sk- (só minúsculas + hífen) → NÃO detectado
F_SK_SLUG="$(fixture sk-slug.txt "$SLUG_SK_ONE")"
expect_rc "nao acusa slug com prefixo sk- (sem alta entropia)" 0 "$F_SK_SLUG"

# 33.2 mesmo slug com dígitos no corpo (sem maiúscula) → NÃO detectado
F_SK_SLUG2="$(fixture sk-slug-2024.txt "$SLUG_SK_TWO")"
expect_rc "nao acusa slug com prefixo sk- e digitos (sem alta entropia)" 0 "$F_SK_SLUG2"

# 33.3 token sk- com 3 classes de caractere → DETECTADO
F_SK_ENT="$(fixture sk-entropy.txt "$TOKEN_SK_ENTROPY")"
expect_rc "detecta token sk- com alta entropia (3 classes)" 1 "$F_SK_ENT"

# 33.4 token sk-live- com corpo alfanumérico → DETECTADO (sem gate)
F_SK_LIVE="$(fixture sk-live-alnum.txt "$TOKEN_SK_LIVE_LONG")"
expect_rc "detecta token sk-live- com corpo alfanumerico (sem gate)" 1 "$F_SK_LIVE"

# 33.5 sk-live- casa com as DUAS entradas de padrão → 1 ÚNICO achado
expect_findings "token sk-live- gera 1 unico achado (sem duplicata)" 1 "$F_SK_LIVE"

# 33.6 token sk- com 3 classes → 1 ÚNICO achado
expect_findings "token sk- com alta entropia gera 1 unico achado" 1 "$F_SK_ENT"

# ── 34. Byte NUL em arquivo binário + erro sem eco do argumento ───────────
# O `read` do bash descarta bytes NUL. Em binário, um token precedido por
# qualquer byte deve continuar sendo detectado: não se aplica a fronteira
# de palavra, pois o byte NUL já não pode ser recuperado da linha lida.
F_BIN_NUL_ONE="$WORK/binario-nul-unico.dat"
printf 'bin\000%s\000tail\n' "$FAKE_RND" > "$F_BIN_NUL_ONE"
expect_rc "detecta token apos byte NUL em arquivo binario" 1 "$F_BIN_NUL_ONE"

F_BIN_NUL_TWO="$WORK/binario-nul-duplo.dat"
printf 'bin\000\000%s\000tail\n' "$FAKE_RND" > "$F_BIN_NUL_TWO"
expect_rc "detecta token apos dois bytes NUL em arquivo binario" 1 "$F_BIN_NUL_TWO"

# CONTROLE: em arquivo de texto, token colado a uma palavra continua sem
# ser detectado (a fronteira de palavra permanece ativa no modo texto).
F_TEXT_EMBEDDED="$WORK/texto-token-colado.txt"
printf 'bin%s\n' "$FAKE_RND" > "$F_TEXT_EMBEDDED"
expect_rc "nao acusa token colado a uma palavra em arquivo de texto" 0 "$F_TEXT_EMBEDDED"

# Opção desconhecida: exit 2 e o valor recebido NUNCA aparece no stderr.
UNKNOWN_OPTION_VALUE="opcao-secreta-$(printf 'z%.0s' {1..6})"
OUT_UNKNOWN="$("${SCAN_CMD[@]}" "$UNKNOWN_OPTION_VALUE" 2>&1)"
RC_UNKNOWN=$?
if [ "$RC_UNKNOWN" -eq 2 ] && [[ "$OUT_UNKNOWN" != *"$UNKNOWN_OPTION_VALUE"* ]]; then
    ok "opcao desconhecida sai 2 sem ecoar o valor recebido"
else
    ko "opcao desconhecida sai 2 sem ecoar o valor recebido (exit obtido $RC_UNKNOWN)"
    printf '      saida: %s\n' "$OUT_UNKNOWN"
fi

# ── Helpers para os testes de falha do Git (FIND-001) ───────────────────────
# Shim de `git`: falha apenas no subcomando selecionado pelo modo e delega
# todos os demais comandos ao Git real. O scanner precisa tratar QUALQUER
# falha de enumeracao como estado desconhecido e abortar com exit 2.
GIT_FAIL_SHIM="$WORK/shim-git-fail"
GIT_FAIL_REAL="$(command -v git 2>/dev/null)"
if [ -n "$GIT_FAIL_REAL" ]; then
    mkdir -p "$GIT_FAIL_SHIM"
    printf '%s\n' \
        '#!/usr/bin/env bash' \
        'case "${GIT_FAIL_MODE:-}" in' \
        '  name-only)' \
        '    for arg in "$@"; do' \
        '      if [ "$arg" = "--name-only" ]; then exit 128; fi' \
        '    done' \
        '    ;;' \
        '  numstat)' \
        '    for arg in "$@"; do' \
        '      if [ "$arg" = "--numstat" ]; then exit 128; fi' \
        '    done' \
        '    ;;' \
        '  stage)' \
        '    for arg in "$@"; do' \
        '      if [ "$arg" = "--stage" ]; then exit 128; fi' \
        '    done' \
        '    ;;' \
        'esac' \
        'exec "${REAL_GIT:?}" "$@"' > "$GIT_FAIL_SHIM/git"
    chmod +x "$GIT_FAIL_SHIM/git"
fi

expect_git_failure_rc2() {
    local name="$1" mode="$2" repo="$3" out rc
    out="$(cd "$repo" && PATH="$GIT_FAIL_SHIM:$PATH" REAL_GIT="$GIT_FAIL_REAL" GIT_FAIL_MODE="$mode" bash "$SCAN" --staged 2>&1)"
    rc=$?
    if [ "$rc" -eq 2 ] && [[ "$out" == *"ABORTANDO"* ]] && [[ "$out" != *"$FAKE_RND"* ]]; then
        ok "$name"
    else
        ko "$name (exit esperado 2, obtido $rc)"
        printf '      saida: %s\n' "$out"
    fi
}

# ── 35. FIND-001: falha ao enumerar staged → exit 2 (fail-closed) ──────────
# 35.1 `git diff --cached --name-only` falha: a lista de staged fica
# desconhecida. O scanner NÃO pode tratar a lista vazia como "nada staged".
if [ -n "$GIT_FAIL_REAL" ] && git init -q "$WORK/repo-fail-name-only" >/dev/null 2>&1; then
    FAIL_NAME_REPO="$WORK/repo-fail-name-only"
    printf '%s\n' "$FAKE_RND" > "$FAIL_NAME_REPO/creds.txt"
    git -C "$FAIL_NAME_REPO" add creds.txt >/dev/null 2>&1
    expect_git_failure_rc2 "falha ao listar arquivos staged aborta com exit 2" \
        "name-only" "$FAIL_NAME_REPO"
else
    printf 'SKIP: falha de git diff --name-only (git indisponivel)\n'
fi

# 35.2 `git diff --cached --numstat` falha: a classificacao binario/texto
# fica desconhecida. O scanner precisa abortar, nunca assumir que todos os
# arquivos sao texto.
if [ -n "$GIT_FAIL_REAL" ] && git init -q "$WORK/repo-fail-numstat" >/dev/null 2>&1; then
    FAIL_NUMSTAT_REPO="$WORK/repo-fail-numstat"
    printf '%s\n' "$FAKE_RND" > "$FAIL_NUMSTAT_REPO/creds.txt"
    git -C "$FAIL_NUMSTAT_REPO" add creds.txt >/dev/null 2>&1
    expect_git_failure_rc2 "falha ao obter numstat staged aborta com exit 2" \
        "numstat" "$FAIL_NUMSTAT_REPO"
else
    printf 'SKIP: falha de git diff --numstat (git indisponivel)\n'
fi

# 35.3 `git ls-files --stage` falha: este comando e usado quando um path
# staged contem quebra de linha. O scanner precisa abortar em vez de usar
# um SHA vazio e seguir para a varredura.
if [ -n "$GIT_FAIL_REAL" ] && git init -q "$WORK/repo-fail-stage" >/dev/null 2>&1; then
    FAIL_STAGE_REPO="$WORK/repo-fail-stage"
    FAIL_STAGE_NAME=$'arquivo\nquebra.txt'
    printf '%s\n' "conteudo limpo" > "$FAIL_STAGE_REPO/$FAIL_STAGE_NAME"
    git -C "$FAIL_STAGE_REPO" add -- "$FAIL_STAGE_NAME" >/dev/null 2>&1
    expect_git_failure_rc2 "falha ao obter ls-files --stage aborta com exit 2" \
        "stage" "$FAIL_STAGE_REPO"
else
    printf 'SKIP: falha de git ls-files --stage (git indisponivel)\n'
fi

# ── 36. FIND-004: releitura pos-saneamento com estado error aborta ────────
# O launcher e exercitado com um shim de `python3` que devolve, em ordem:
# `hash|yes` (pre-check), `1` (saneamento) e `ERROR|error` (releitura).
# A releitura com estado "error" precisa abortar ANTES de qualquer chamada
# ao binario do servico (a secao critica).
LAUNCHER="$SCRIPT_DIR/../run-opentunnel.sh"
LAUNCH_HOME="$WORK/home-opentunnel"
LAUNCH_PY_SHIM="$WORK/shim-python-opentunnel"
LAUNCH_PY_COUNT="$WORK/python-opentunnel-count"
LAUNCH_FAKE_BIN_DIR="$WORK/fake-opencode-bin"
LAUNCH_MARKER="$WORK/opentunnel-critical-called"
if [ -f "$LAUNCHER" ] && [ -n "$GIT_FAIL_REAL" ]; then
    mkdir -p "$LAUNCH_HOME/.config/opencode" "$LAUNCH_PY_SHIM" "$LAUNCH_FAKE_BIN_DIR"
    # A chave e montada em fragmentos para o proprio arquivo de teste nao
    # conter uma atribuicao detectavel pelo scanner.
    printf '{"%s%s":"%s"}\n' 'RENDER' '_API_KEY' 'literal' \
        > "$LAUNCH_HOME/.config/opencode/opencode.jsonc"
    printf '%s\n' \
        '#!/usr/bin/env bash' \
        'count=0' \
        'if [ -f "${PY_COUNT_FILE:?}" ]; then count=$(<"${PY_COUNT_FILE}"); fi' \
        'count=$((count + 1))' \
        'printf "%s" "$count" > "${PY_COUNT_FILE:?}"' \
        'case "$count" in' \
        '  1) printf "%s\\n" "hash|yes" ;;' \
        '  2) printf "%s\\n" "1" ;;' \
        '  *) printf "%s\\n" "ERROR|error" ;;' \
        'esac' > "$LAUNCH_PY_SHIM/python3"
    chmod +x "$LAUNCH_PY_SHIM/python3"
    printf '%s\n' \
        '#!/usr/bin/env bash' \
        'printf "%s\\n" "called" >> "${OPENCODE_MARKER:?}"' \
        'exit 1' > "$LAUNCH_FAKE_BIN_DIR/fake-opencode"
    chmod +x "$LAUNCH_FAKE_BIN_DIR/fake-opencode"
    OUT_LAUNCH="$(env \
        HOME="$LAUNCH_HOME" \
        PATH="$LAUNCH_PY_SHIM:$LAUNCH_FAKE_BIN_DIR:$PATH" \
        PY_COUNT_FILE="$LAUNCH_PY_COUNT" \
        OPENCODE_MARKER="$LAUNCH_MARKER" \
        OPENCODE_BIN="fake-opencode" \
        OPENCODE_CONFIG="$SCRIPT_DIR/../opencode.json" \
        OPENCODE_TUNNEL_SECRET_DIR="$WORK/opentunnel-secret" \
        OPENCODE_DB="$WORK/opentunnel.db" \
        bash "$LAUNCHER" 2>&1)"
    RC_LAUNCH=$?
    if [ "$RC_LAUNCH" -ne 0 ] && [ ! -e "$LAUNCH_MARKER" ] && [[ "$OUT_LAUNCH" == *"ABORTANDO"* ]]; then
        ok "estado error na releitura pos-saneamento aborta antes da secao critica"
    else
        ko "estado error na releitura pos-saneamento aborta antes da secao critica (exit obtido $RC_LAUNCH)"
        printf '      saida: %s\n' "$OUT_LAUNCH"
    fi
else
    printf 'SKIP: releitura pos-saneamento com estado error (launcher ou git indisponivel)\n'
fi

# ── 37. FIND-004: releitura pos-saneamento vazia aborta sem erro cru ───────
# A releitura pode falhar sem produzir NENHUMA saida. O launcher deve
# normalizar esse estado para "error", abortar com a mensagem padronizada e
# nao deixar uma mensagem de shell crua (por exemplo, "command not found").
LAUNCH_EMPTY_HOME="$WORK/home-opentunnel-empty"
LAUNCH_EMPTY_PY_SHIM="$WORK/shim-python-opentunnel-empty"
LAUNCH_EMPTY_PY_COUNT="$WORK/python-opentunnel-empty-count"
LAUNCH_EMPTY_FAKE_BIN_DIR="$WORK/fake-opencode-bin-empty"
LAUNCH_EMPTY_MARKER="$WORK/opentunnel-empty-critical-called"
if [ -f "$LAUNCHER" ] && [ -n "$GIT_FAIL_REAL" ]; then
    mkdir -p "$LAUNCH_EMPTY_HOME/.config/opencode" \
        "$LAUNCH_EMPTY_PY_SHIM" "$LAUNCH_EMPTY_FAKE_BIN_DIR"
    printf '{"%s%s":"%s"}\n' 'RENDER' '_API_KEY' 'literal' \
        > "$LAUNCH_EMPTY_HOME/.config/opencode/opencode.jsonc"
    printf '%s\n' \
        '#!/usr/bin/env bash' \
        'count=0' \
        'if [ -f "${PY_COUNT_FILE:?}" ]; then count=$(<"${PY_COUNT_FILE}"); fi' \
        'count=$((count + 1))' \
        'printf "%s" "$count" > "${PY_COUNT_FILE:?}"' \
        'case "$count" in' \
        '  1) printf "%s\\n" "hash|yes" ;;' \
        '  2) printf "%s\\n" "1" ;;' \
        '  3) exit 1 ;;' \
        '  *) printf "%s\\n" "ERROR|error" ;;' \
        'esac' > "$LAUNCH_EMPTY_PY_SHIM/python3"
    chmod +x "$LAUNCH_EMPTY_PY_SHIM/python3"
    printf '%s\n' \
        '#!/usr/bin/env bash' \
        'printf "%s\\n" "called" >> "${OPENCODE_MARKER:?}"' \
        'exit 1' > "$LAUNCH_EMPTY_FAKE_BIN_DIR/fake-opencode"
    chmod +x "$LAUNCH_EMPTY_FAKE_BIN_DIR/fake-opencode"
    OUT_LAUNCH_EMPTY="$(env \
        HOME="$LAUNCH_EMPTY_HOME" \
        PATH="$LAUNCH_EMPTY_PY_SHIM:$LAUNCH_EMPTY_FAKE_BIN_DIR:$PATH" \
        PY_COUNT_FILE="$LAUNCH_EMPTY_PY_COUNT" \
        OPENCODE_MARKER="$LAUNCH_EMPTY_MARKER" \
        OPENCODE_BIN="fake-opencode" \
        OPENCODE_CONFIG="$SCRIPT_DIR/../opencode.json" \
        OPENCODE_TUNNEL_SECRET_DIR="$WORK/opentunnel-secret-empty" \
        OPENCODE_DB="$WORK/opentunnel-empty.db" \
        bash "$LAUNCHER" 2>&1)"
    RC_LAUNCH_EMPTY=$?
    if [ "$RC_LAUNCH_EMPTY" -ne 0 ] \
        && [ ! -e "$LAUNCH_EMPTY_MARKER" ] \
        && [[ "$OUT_LAUNCH_EMPTY" == *"ABORTANDO"* ]] \
        && [[ "$OUT_LAUNCH_EMPTY" != *"command not found"* ]] \
        && [[ "$OUT_LAUNCH_EMPTY" != *"No such file"* ]]; then
        ok "releitura pos-saneamento vazia aborta sem erro de shell cru"
    else
        ko "releitura pos-saneamento vazia aborta sem erro de shell cru (exit obtido $RC_LAUNCH_EMPTY)"
        printf '      saida: %s\n' "$OUT_LAUNCH_EMPTY"
    fi
else
    printf 'SKIP: releitura pos-saneamento vazia (launcher ou git indisponivel)\n'
fi

# ── 38. §3 do setup.sh: detecção de layout do proot-distro (FIND-001) ──────
# A branch in-proot do §3 é exercitada em modo SIMULADO: AMBOS os overrides
# (SETUP_PD_BASE + SETUP_TERMUX_HOME) apontam para fixtures em $WORK e o HOME
# é isolado em sandbox — NUNCA HOME=/root real (o setup inteiro com HOME=/root
# tocaria o symlink global ~/.config/opencode e o /root/.bashrc do device).
# Layouts conhecidos do proot-distro:
#   - containers/<distro>/rootfs     (proot-distro antigo — layout deste device)
#   - installed-rootfs/<distro>/root (proot-distro novo)
# Sem layout detectável → [WARN] e NENHUMA linha gravada (nunca path morto).
LAYOUT_SBX="$WORK/layout-sandbox"
LAYOUT_SETUP="$LAYOUT_SBX/scripts/setup.sh"
mkdir -p "$LAYOUT_SBX/scripts"
write_portable_script "$SETUP_SH" "$LAYOUT_SETUP"

# <distro> esperado: mesma detecção canônica do setup (ID do /etc/os-release;
# o device mede ID presente e já minúsculo — §12.8).
LAYOUT_DISTRO=""
if [ -r /etc/os-release ]; then
    LAYOUT_DISTRO="$(grep -m1 '^ID=' /etc/os-release 2>/dev/null | cut -d= -f2- | tr -d '"' || true)"
fi
LAYOUT_DISTRO="${LAYOUT_DISTRO:-ubuntu}"

# Linhas esperadas ($SCRIPT_DIR do setup = o sandbox; $PREFIX permanece
# LITERAL na linha — o shell do Termux resolve no source).
# shellcheck disable=SC2016  # $PREFIX deve permanecer literal na linha gravada
LAYOUT_LINE_CONTAINERS='source "$PREFIX/var/lib/proot-distro/containers/'"$LAYOUT_DISTRO/rootfs$LAYOUT_SBX"'/shell/aliases.sh"'
# shellcheck disable=SC2016
LAYOUT_LINE_INSTALLED='source "$PREFIX/var/lib/proot-distro/installed-rootfs/'"$LAYOUT_DISTRO/root$LAYOUT_SBX"'/shell/aliases.sh"'

LAYOUT_OUT=""
LAYOUT_RC=0
run_layout_setup() {
    # <home> <termux-home> <pd-base> — roda a cópia portátil do setup com o
    # HOME isolado e os DOIS overrides de fixture (modo proot simulado).
    LAYOUT_OUT="$(env HOME="$1" SETUP_TERMUX_HOME="$2" SETUP_PD_BASE="$3" \
        bash "$LAYOUT_SETUP" 2>&1)"
    LAYOUT_RC=$?
}

# 38.1 containers/ presente (sem installed-rootfs) → linha com o rootfs
#      'containers/<distro>/rootfs' e $PREFIX LITERAL.
L1_HOME="$WORK/layout-home-containers"
L1_THOME="$WORK/layout-termux-containers"
L1_PDB="$WORK/layout-pd-containers"
mkdir -p "$L1_HOME" "$L1_THOME" "$L1_PDB/containers"
run_layout_setup "$L1_HOME" "$L1_THOME" "$L1_PDB"
if [ "$LAYOUT_RC" -eq 0 ]; then
    ok "layout containers: setup termina com exit 0"
else
    ko "layout containers: setup termina com exit 0 (exit obtido $LAYOUT_RC)"
    printf '      saida: %s\n' "$LAYOUT_OUT"
fi
if [ -f "$L1_THOME/.bashrc" ] && grep -qF "$LAYOUT_LINE_CONTAINERS" "$L1_THOME/.bashrc"; then
    ok "layout containers: linha gravada com o rootfs containers/<distro>/rootfs"
else
    ko "layout containers: linha gravada com o rootfs containers/<distro>/rootfs"
    printf '      saida: %s\n' "$LAYOUT_OUT"
    [ -f "$L1_THOME/.bashrc" ] && printf '      bashrc: %s\n' "$(cat "$L1_THOME/.bashrc")"
fi
# shellcheck disable=SC2016  # literal de proposito: $PREFIX deve estar na linha
LAYOUT_PREFIX_MARK='$PREFIX/var/lib/proot-distro/containers/'
if [ -f "$L1_THOME/.bashrc" ] && grep -qF "$LAYOUT_PREFIX_MARK" "$L1_THOME/.bashrc"; then
    ok "layout containers: \$PREFIX permanece literal na linha gravada"
else
    ko "layout containers: \$PREFIX permanece literal na linha gravada"
fi

# 38.2 installed-rootfs/ presente (sem containers) → linha com
#      'installed-rootfs/<distro>/root'.
L2_HOME="$WORK/layout-home-installed"
L2_THOME="$WORK/layout-termux-installed"
L2_PDB="$WORK/layout-pd-installed"
mkdir -p "$L2_HOME" "$L2_THOME" "$L2_PDB/installed-rootfs"
run_layout_setup "$L2_HOME" "$L2_THOME" "$L2_PDB"
if [ "$LAYOUT_RC" -eq 0 ]; then
    ok "layout installed-rootfs: setup termina com exit 0"
else
    ko "layout installed-rootfs: setup termina com exit 0 (exit obtido $LAYOUT_RC)"
    printf '      saida: %s\n' "$LAYOUT_OUT"
fi
if [ -f "$L2_THOME/.bashrc" ] && grep -qF "$LAYOUT_LINE_INSTALLED" "$L2_THOME/.bashrc"; then
    ok "layout installed-rootfs: linha gravada com o rootfs installed-rootfs/<distro>/root"
else
    ko "layout installed-rootfs: linha gravada com o rootfs installed-rootfs/<distro>/root"
    printf '      saida: %s\n' "$LAYOUT_OUT"
    [ -f "$L2_THOME/.bashrc" ] && printf '      bashrc: %s\n' "$(cat "$L2_THOME/.bashrc")"
fi

# 38.3 nenhum layout → [WARN] de layout e NENHUMA linha gravada (o bashrc-alvo
#      nem chega a ser criado).
L3_HOME="$WORK/layout-home-vazio"
L3_THOME="$WORK/layout-termux-vazio"
L3_PDB="$WORK/layout-pd-vazio"
mkdir -p "$L3_HOME" "$L3_THOME" "$L3_PDB"
run_layout_setup "$L3_HOME" "$L3_THOME" "$L3_PDB"
if [ "$LAYOUT_RC" -eq 0 ]; then
    ok "layout ausente: setup termina com exit 0"
else
    ko "layout ausente: setup termina com exit 0 (exit obtido $LAYOUT_RC)"
    printf '      saida: %s\n' "$LAYOUT_OUT"
fi
case "$LAYOUT_OUT" in
    *"detectar o layout"*) ok "layout ausente: setup emite [WARN] de layout nao detectado" ;;
    *) ko "layout ausente: setup emite [WARN] de layout nao detectado"
       printf '      saida: %s\n' "$LAYOUT_OUT" ;;
esac
if [ ! -e "$L3_THOME/.bashrc" ]; then
    ok "layout ausente: nenhuma linha gravada (bashrc-alvo nao criado)"
else
    ko "layout ausente: nenhuma linha gravada (bashrc-alvo nao criado)"
    printf '      bashrc: %s\n' "$(cat "$L3_THOME/.bashrc")"
fi

# 38.4 WARN layout-aware: com 'containers' detectado, linha morta
#      'installed-rootfs/...' no bashrc-alvo dispara o WARN (e a linha CORRETA
#      nao dispara).
L4_HOME="$WORK/layout-home-warn"
L4_THOME="$WORK/layout-termux-warn"
L4_PDB="$WORK/layout-pd-warn"
mkdir -p "$L4_HOME" "$L4_THOME" "$L4_PDB/containers"
printf '%s\n' "$LAYOUT_LINE_INSTALLED" > "$L4_THOME/.bashrc"
run_layout_setup "$L4_HOME" "$L4_THOME" "$L4_PDB"
case "$LAYOUT_OUT" in
    *"path de rootfs morto"*) ok "warn layout-aware: linha installed-rootfs morta dispara o WARN" ;;
    *) ko "warn layout-aware: linha installed-rootfs morta dispara o WARN"
       printf '      saida: %s\n' "$LAYOUT_OUT" ;;
esac

L5_HOME="$WORK/layout-home-warn-ok"
L5_THOME="$WORK/layout-termux-warn-ok"
L5_PDB="$WORK/layout-pd-warn-ok"
mkdir -p "$L5_HOME" "$L5_THOME" "$L5_PDB/containers"
printf '%s\n' "$LAYOUT_LINE_CONTAINERS" > "$L5_THOME/.bashrc"
run_layout_setup "$L5_HOME" "$L5_THOME" "$L5_PDB"
if [ "$LAYOUT_RC" -eq 0 ] \
    && [[ "$LAYOUT_OUT" != *"path de rootfs morto"* ]] \
    && [[ "$LAYOUT_OUT" == *"Aliases ja configurados"* ]]; then
    ok "warn layout-aware: a linha correta nao dispara o WARN (aliases ja configurados)"
else
    ko "warn layout-aware: a linha correta nao dispara o WARN (aliases ja configurados) (exit obtido $LAYOUT_RC)"
    printf '      saida: %s\n' "$LAYOUT_OUT"
fi

# ── 39. limpar-opencode: gate cmdline-aware + alvo pelo .env ───────────────
LIMPAR="$SCRIPT_DIR/../bin/limpar-opencode.sh"

# limpar_sandbox <nome> — repo temporario com copia portatil do script, HOME
# isolado e stubs. O `.env` do sandbox aponta OPENCODE_TUNNEL_DB para
# <sbx>/db/custom.db; o stub `fake-oc` responde `--version`, `service stop` e
# `stats` — o `stats` imita o CLI real, que le OPENCODE_DB: cria o DB NESTE
# path quando setado, senao no path padrao do HOME.
limpar_sandbox() {
    local sbx="$WORK/limpar-$1"
    mkdir -p "$sbx/repo/bin" "$sbx/home" "$sbx/fakebin" "$sbx/psbin" "$sbx/db"
    write_portable_script "$LIMPAR" "$sbx/repo/bin/limpar-opencode.sh"
    printf 'OPENCODE_TUNNEL_DB=%s\n' "$sbx/db/custom.db" > "$sbx/repo/.env"
    printf '%s\n' \
        '#!/usr/bin/env bash' \
        'case "$1" in' \
        '  --version) printf "opencode v2.4.5\n" ;;' \
        '  stats) if [ -n "${OPENCODE_DB:-}" ]; then : > "$OPENCODE_DB"; else mkdir -p "$HOME/.local/share/opencode" && : > "$HOME/.local/share/opencode/opencode.db"; fi ;;' \
        'esac' \
        'exit 0' > "$sbx/fakebin/fake-oc"
    chmod +x "$sbx/fakebin/fake-oc"
    printf '%s' "$sbx"
}

# limpar_ps <sbx> <ok|v2|v1|v2bin|fp|fail> — instala o `ps` falso: tabela sem
# processos do V2/V1, daemon do service mode vivo (cmdline medido no device),
# binario legado V1, `opencode2-latest` bare, falsos positivos de substring ou
# rc=1.
limpar_ps() {
    local sbx="$1" kind="$2"
    case "$kind" in
        ok) printf '%s\n' '#!/usr/bin/env bash' 'printf "%s\n" "    1 init"' ;;
        v2) printf '%s\n' '#!/usr/bin/env bash' 'printf "%s\n" " 6512 /.l2s/.l2s.opencode0002.0002 serve --service"' ;;
        v1) printf '%s\n' '#!/usr/bin/env bash' 'printf "%s\n" " 9000 /usr/bin/opencode serve"' ;;
        v2bin) printf '%s\n' '#!/usr/bin/env bash' 'printf "%s\n" " 9001 opencode2-latest"' ;;
        fp) printf '%s\n' '#!/usr/bin/env bash' 'printf "%s\n" " 9100 tail -f /root/Projetos/opencode_termux/bin/limpar-opencode.sh" " 9101 grep opencode2 serve" " 9102 vim /root/Projetos/opencode_termux/bin/limpar-opencode.sh"' ;;
        fail) printf '%s\n' '#!/usr/bin/env bash' 'exit 1' ;;
    esac > "$sbx/psbin/ps"
    chmod +x "$sbx/psbin/ps"
}

# limpar_run <sbx> — roda a copia sandbox com `--yes`, HOME isolado e PATH com
# os stubs. `env -i` zera o ambiente herdado (o device/sessao pode exportar
# OPENCODE_DB/OPENCODE_TUNNEL_DB — sem isso o sandbox apontaria para o DB
# REAL); o `ps` falso isola a suite do daemon REAL do device.
limpar_run() {
    local sbx="$1"
    OUT_LIMPAR="$(env -i HOME="$sbx/home" \
        PATH="$sbx/psbin:$sbx/fakebin:$PATH" \
        TMPDIR="${TMPDIR:-/tmp}" \
        OPENCODE_BIN="fake-oc" \
        bash "$sbx/repo/bin/limpar-opencode.sh" --yes 2>&1)"
    RC_LIMPAR=$?
}

# T1 — alvo pelo .env: o relatorio imprime o DB EFETIVO vindo do
# OPENCODE_TUNNEL_DB do .env do repo sandbox.
SBX_T1="$(limpar_sandbox t1)"
limpar_ps "$SBX_T1" ok
limpar_run "$SBX_T1"
if [ "$RC_LIMPAR" -eq 0 ] && [[ "$OUT_LIMPAR" == *"DB EFETIVO    = $SBX_T1/db/custom.db"* ]]; then
    ok "limpar-opencode: relatorio imprime o DB efetivo do .env (OPENCODE_TUNNEL_DB)"
else
    ko "limpar-opencode: relatorio imprime o DB efetivo do .env (OPENCODE_TUNNEL_DB) (exit obtido $RC_LIMPAR)"
    printf '      saida: %s\n' "$OUT_LIMPAR"
fi

# T2 — gate dispara: um processo do V2 (cmdline `.l2s.opencode* serve
# --service`) aborta rc=1 ANTES da confirmacao/remocao — `--yes` nao tem
# efeito. O DB EFETIVO pre-criado (path do `.env`) continua intacto.
SBX_T2="$(limpar_sandbox t2)"
printf 'db\n' > "$SBX_T2/db/custom.db"
limpar_ps "$SBX_T2" v2
limpar_run "$SBX_T2"
if [ "$RC_LIMPAR" -eq 1 ] && [[ "$OUT_LIMPAR" == *"EM EXECUCAO"*"6512"*"ABORTANDO"* ]]; then
    ok "limpar-opencode: gate detecta o daemon via cmdline e aborta (rc=1)"
else
    ko "limpar-opencode: gate detecta o daemon via cmdline e aborta (rc=1) (exit obtido $RC_LIMPAR)"
    printf '      saida: %s\n' "$OUT_LIMPAR"
fi
if [ -f "$SBX_T2/db/custom.db" ] && [ -s "$SBX_T2/db/custom.db" ]; then
    ok "limpar-opencode: gate aborta antes de remover o DB efetivo (--yes nao tem efeito)"
else
    ko "limpar-opencode: gate aborta antes de remover o DB efetivo (--yes nao tem efeito)"
fi

# T3 — gate passa: sem processos do V2 o fluxo sandbox conclui (rc=0), o DB
# EFETIVO (OPENCODE_TUNNEL_DB do .env) e removido e o stub `stats` recria o
# DB vazio no MESMO path (o stub imita o CLI: le OPENCODE_DB).
SBX_T3="$(limpar_sandbox t3)"
printf 'db\n' > "$SBX_T3/db/custom.db"
limpar_ps "$SBX_T3" ok
limpar_run "$SBX_T3"
if [ "$RC_LIMPAR" -eq 0 ] \
    && [ -f "$SBX_T3/db/custom.db" ] \
    && [ ! -s "$SBX_T3/db/custom.db" ] \
    && [ ! -e "$SBX_T3/home/.local/share/opencode/opencode.db" ] \
    && [[ "$OUT_LIMPAR" == *"DB VAZIO"* ]]; then
    ok "limpar-opencode: gate passa e o DB efetivo do sandbox e removido/recriado pelo stub"
else
    ko "limpar-opencode: gate passa e o DB efetivo do sandbox e removido/recriado pelo stub (exit obtido $RC_LIMPAR)"
    printf '      saida: %s\n' "$OUT_LIMPAR"
fi

# T4 — fail-closed: `ps` com rc=1 aborta rc=1 (varredura nao pode ser
# confiada) e o DB EFETIVO pre-criado permanece.
SBX_T4="$(limpar_sandbox t4)"
printf 'db\n' > "$SBX_T4/db/custom.db"
limpar_ps "$SBX_T4" fail
limpar_run "$SBX_T4"
if [ "$RC_LIMPAR" -eq 1 ] && [[ "$OUT_LIMPAR" == *"falhou"*"fail-closed"* ]] \
    && [ -s "$SBX_T4/db/custom.db" ]; then
    ok "limpar-opencode: ps com rc!=0 aborta fail-closed sem tocar no DB"
else
    ko "limpar-opencode: ps com rc!=0 aborta fail-closed sem tocar no DB (exit obtido $RC_LIMPAR)"
    printf '      saida: %s\n' "$OUT_LIMPAR"
fi

# T5 — gate cobre o binario LEGADO opencode (V1, mesmo DB) e o
# `opencode2-latest`; e NAO casa falsos positivos de substring
# (tail/grep/vim com paths/nomes que contem "opencode").
SBX_T5="$(limpar_sandbox t5)"
limpar_ps "$SBX_T5" v1
limpar_run "$SBX_T5"
if [ "$RC_LIMPAR" -eq 1 ] && [[ "$OUT_LIMPAR" == *"EM EXECUCAO"*"9000"*"ABORTANDO"* ]]; then
    ok "limpar-opencode: gate detecta o binario legado opencode (V1) e aborta"
else
    ko "limpar-opencode: gate detecta o binario legado opencode (V1) e aborta (exit obtido $RC_LIMPAR)"
    printf '      saida: %s\n' "$OUT_LIMPAR"
fi
limpar_ps "$SBX_T5" v2bin
limpar_run "$SBX_T5"
if [ "$RC_LIMPAR" -eq 1 ] && [[ "$OUT_LIMPAR" == *"EM EXECUCAO"*"9001"*"ABORTANDO"* ]]; then
    ok "limpar-opencode: gate detecta opencode2-latest bare e aborta"
else
    ko "limpar-opencode: gate detecta opencode2-latest bare e aborta (exit obtido $RC_LIMPAR)"
    printf '      saida: %s\n' "$OUT_LIMPAR"
fi
limpar_ps "$SBX_T5" fp
# Sem `--yes` e com stdin em /dev/null: se o GATE nao dispara, o script chega
# ao prompt de confirmacao e aborta rc=2 ("Abortado pelo usuario") — assim a
# assercao isola o gate (o padrao ESTREITO do `stop_service` nao e exercitado;
# ele casaria o controle `grep opencode2 serve`, comportamento pre-existente).
OUT_LIMPAR="$(env -i HOME="$SBX_T5/home" \
    PATH="$SBX_T5/psbin:$SBX_T5/fakebin:$PATH" \
    TMPDIR="${TMPDIR:-/tmp}" \
    OPENCODE_BIN="fake-oc" \
    bash "$SBX_T5/repo/bin/limpar-opencode.sh" </dev/null 2>&1)"
RC_LIMPAR=$?
if [ "$RC_LIMPAR" -eq 2 ] && [[ "$OUT_LIMPAR" != *"EM EXECUCAO"* ]] \
    && [[ "$OUT_LIMPAR" == *"Abortado pelo usuario"* ]]; then
    ok "limpar-opencode: gate nao casa falsos positivos (tail/grep/vim)"
else
    ko "limpar-opencode: gate nao casa falsos positivos (tail/grep/vim) (exit obtido $RC_LIMPAR)"
    printf '      saida: %s\n' "$OUT_LIMPAR"
fi

# T6 — fail-closed por `ps` AUSENTE do PATH: PATH minimo com symlinks para as
# ferramentas usadas ANTES do gate, SEM `ps` → aborta rc=1.
SBX_T6="$(limpar_sandbox t6)"
mkdir -p "$SBX_T6/minbin"
for limpar_tool in bash env dirname head tr grep cut du sleep; do
    limpar_tool_path="$(command -v "$limpar_tool" 2>/dev/null)" \
        && ln -s "$limpar_tool_path" "$SBX_T6/minbin/$limpar_tool"
done
OUT_LIMPAR="$(env -i HOME="$SBX_T6/home" \
    PATH="$SBX_T6/minbin:$SBX_T6/fakebin" \
    TMPDIR="${TMPDIR:-/tmp}" \
    OPENCODE_BIN="fake-oc" \
    bash "$SBX_T6/repo/bin/limpar-opencode.sh" --yes 2>&1)"
RC_LIMPAR=$?
if [ "$RC_LIMPAR" -eq 1 ] && [[ "$OUT_LIMPAR" == *"'ps' nao encontrado"*"fail-closed"* ]]; then
    ok "limpar-opencode: ps ausente do PATH aborta fail-closed (rc=1)"
else
    ko "limpar-opencode: ps ausente do PATH aborta fail-closed (rc=1) (exit obtido $RC_LIMPAR)"
    printf '      saida: %s\n' "$OUT_LIMPAR"
fi

# ── 40. opencode-update: update hermetico (stubs de npm, node e do binario) ──
# O script roda com REPO e prefixo npm temporarios; `opencode2-latest`, `npm` e
# `node` sao stubs no PATH (nunca tocam o prefixo real nem a rede). O stub do
# binario responde `--version` lendo um arquivo de estado do sandbox; o stub do
# npm registra `pwd`+args e "instala" a nova versao gravando-a no estado; o
# stub de node registra o postinstall manual (cwd/NODE_OPTIONS/args).
UPDATE_SH="$SCRIPT_DIR/../bin/opencode-update.sh"

# update_stubs <sbx> [<npm_install_rc>] [<install_mode>] — (re)escreve os stubs
# do sandbox. `install_mode`:
#   - write (default): "instala" a versao alvo em OPENCODE_UPDATE_INSTALL_TARGET
#     (arquivo; quando ausente/vazio usa a versao do registry/`latest`);
#   - noop: retorna rc=0 SEM mudar a versao do binario (para o gate pos-install).
# O stub de `node` (default rc=0) registra o postinstall: cwd, NODE_OPTIONS e
# args — T7 assere o shim no NODE_OPTIONS e T8 o sobrescreve com falha.
update_stubs() {
    local sbx="$1" npm_rc="${2:-0}" install_mode="${3:-write}"
    {
        printf '%s\n' '#!/usr/bin/env bash'
        printf '%s\n' 'case "$1" in'
        printf '%s\n' '  --version) printf "opencode v%s\n" "$(cat "${OPENCODE_UPDATE_STATE:?}")" ;;'
        printf '%s\n' 'esac'
        printf '%s\n' 'exit 0'
    } > "$sbx/bin/opencode2-latest"
    {
        printf '%s\n' '#!/usr/bin/env bash'
        printf '%s\n' 'printf "pwd=%s args=%s\n" "$PWD" "$*" >> "${OPENCODE_UPDATE_NPM_LOG:?}"'
        printf '%s\n' 'case "$1" in'
        printf '%s\n' '  view) cat "${OPENCODE_UPDATE_LATEST:?}" ;;'
        if [ "$npm_rc" != "0" ]; then
            printf '%s\n' "  install) exit $npm_rc ;;"
        elif [ "$install_mode" = "noop" ]; then
            printf '%s\n' '  install) exit 0 ;;'
        else
            printf '%s\n' '  install) if [ -s "${OPENCODE_UPDATE_INSTALL_TARGET:-}" ]; then cat "${OPENCODE_UPDATE_INSTALL_TARGET}" > "${OPENCODE_UPDATE_STATE:?}"; else cat "${OPENCODE_UPDATE_LATEST:?}" > "${OPENCODE_UPDATE_STATE:?}"; fi ;;'
        fi
        printf '%s\n' 'esac'
        printf '%s\n' 'exit 0'
    } > "$sbx/bin/npm"
    {
        printf '%s\n' '#!/usr/bin/env bash'
        printf '%s\n' 'printf "cwd=%s node_options=%s args=%s\n" "$PWD" "${NODE_OPTIONS:-}" "$*" >> "${OPENCODE_UPDATE_NODE_LOG:?}"'
        printf '%s\n' 'exit 0'
    } > "$sbx/bin/node"
    chmod +x "$sbx/bin/opencode2-latest" "$sbx/bin/npm" "$sbx/bin/node"
}

# update_sandbox <nome> — repo temporario com copia portatil do script, prefixo
# npm com package.json + shim linux + postinstall.mjs dummy (o stub de node nao
# executa o arquivo: a EXISTENCIA e o que o script checa), estado/historico do
# npm/node e HOME isolado.
update_sandbox() {
    local sbx="$WORK/update-$1"
    mkdir -p "$sbx/repo/bin" "$sbx/repo/.config/opencode" "$sbx/bin" "$sbx/prefix" "$sbx/home" \
        "$sbx/prefix/node_modules/@opencode/cli"
    write_portable_script "$UPDATE_SH" "$sbx/repo/bin/opencode-update.sh"
    printf '%s\n' '{"dependencies":{"@opencode/cli":"^1.0.0","@opencode/cli-linux-arm64":"^1.0.0"}}' \
        > "$sbx/prefix/package.json"
    printf '%s\n' '// shim de teste: o stub de node nao executa o postinstall.' \
        > "$sbx/prefix/.termux-os-linux-shim.cjs"
    printf '%s\n' '// postinstall dummy (stub): so a existencia importa.' \
        > "$sbx/prefix/node_modules/@opencode/cli/postinstall.mjs"
    : > "$sbx/npm.log"
    : > "$sbx/node.log"
    update_stubs "$sbx"
    printf '%s' "$sbx"
}

# update_run <sbx> [args...] — roda a copia sandbox com o binario/npm/node
# stubs no PATH e stdin em /dev/null (nao-interativo). Variaveis absolutas
# isolam o teste do device REAL (nunca toca o prefixo real nem o version.txt
# real).
update_run() {
    local sbx="$1"; shift
    OUT_UPDATE="$(HOME="$sbx/home" \
        PATH="$sbx/bin:$PATH" \
        TMPDIR="${TMPDIR:-/tmp}" \
        OPENCODE_BIN="opencode2-latest" \
        OPENCODE_V2_PREFIX="$sbx/prefix" \
        OPENCODE_UPDATE_STATE="$sbx/installed" \
        OPENCODE_UPDATE_LATEST="$sbx/latest" \
        OPENCODE_UPDATE_NPM_LOG="$sbx/npm.log" \
        OPENCODE_UPDATE_NODE_LOG="$sbx/node.log" \
        OPENCODE_UPDATE_INSTALL_TARGET="${UPDATE_INSTALL_TARGET:-}" \
        bash "$sbx/repo/bin/opencode-update.sh" "$@" </dev/null 2>&1)"
    RC_UPDATE=$?
}

# T1 — update disponivel (stdin NAO-terminal: nao pergunta e prossegue): o npm
# install roda NO prefixo com os DOIS pacotes pinados na versao resolvida
# (cli + linux-arm64 @$LATEST) e o version.txt do sandbox (pre-existente, com
# drift) recebe a versao nova.
SBX_U1="$(update_sandbox u1)"
printf '2.2.6\n' > "$SBX_U1/installed"
printf '2.5.1\n' > "$SBX_U1/latest"
printf '2.0.0\n' > "$SBX_U1/repo/.config/opencode/opencode-version.txt"
update_run "$SBX_U1"
UPDATE_INSTALL_LINE="pwd=$SBX_U1/prefix args=install --force --ignore-scripts --no-fund --no-audit @opencode/cli@2.5.1 @opencode/cli-linux-arm64@2.5.1"
if [ "$RC_UPDATE" -eq 0 ] && grep -qF "$UPDATE_INSTALL_LINE" "$SBX_U1/npm.log"; then
    ok "opencode-update: npm install roda no prefixo com os dois pacotes pinados na versao resolvida (rc=0)"
else
    ko "opencode-update: npm install roda no prefixo com os dois pacotes pinados na versao resolvida (rc=0) (exit obtido $RC_UPDATE)"
    printf '      saida: %s\n' "$OUT_UPDATE"
    printf '      npm.log: %s\n' "$(cat "$SBX_U1/npm.log" 2>/dev/null)"
fi
# A versao gravada e a do BINARIO (estado do stub pos-install), nao a do
# registry: comparar com o estado explicita a discriminacao instalada x registry.
if [ "$(cat "$SBX_U1/repo/.config/opencode/opencode-version.txt" 2>/dev/null)" = "2.5.1" ] \
    && [ "$(cat "$SBX_U1/repo/.config/opencode/opencode-version.txt" 2>/dev/null)" = "$(cat "$SBX_U1/installed")" ]; then
    ok "opencode-update: opencode-version.txt recebe a versao do BINARIO (instalada), nao a do registry"
else
    ko "opencode-update: opencode-version.txt recebe a versao do BINARIO (instalada), nao a do registry"
    printf '      version.txt: %s\n' "$(cat "$SBX_U1/repo/.config/opencode/opencode-version.txt" 2>/dev/null)"
    printf '      binario (stub): %s\n' "$(cat "$SBX_U1/installed" 2>/dev/null)"
fi

# T2 — ja atualizado: sai rc=0 sem rodar `npm install` (so o `npm view`).
SBX_U2="$(update_sandbox u2)"
printf '2.5.1\n' > "$SBX_U2/installed"
printf '2.5.1\n' > "$SBX_U2/latest"
update_run "$SBX_U2" --yes
if [ "$RC_UPDATE" -eq 0 ] && [[ "$OUT_UPDATE" == *"Ja atualizado"* ]]; then
    ok "opencode-update: ja atualizado sai rc=0 (sem update)"
else
    ko "opencode-update: ja atualizado sai rc=0 (sem update) (exit obtido $RC_UPDATE)"
    printf '      saida: %s\n' "$OUT_UPDATE"
fi
if ! grep -q 'args=install' "$SBX_U2/npm.log"; then
    ok "opencode-update: ja atualizado NAO roda npm install"
else
    ko "opencode-update: ja atualizado NAO roda npm install"
    printf '      npm.log: %s\n' "$(cat "$SBX_U2/npm.log" 2>/dev/null)"
fi

# T3 — npm install falha (rc!=0): rc=1 e o version.txt NAO e gravado/alterado.
SBX_U3="$(update_sandbox u3)"
printf '2.2.6\n' > "$SBX_U3/installed"
printf '2.5.1\n' > "$SBX_U3/latest"
printf '2.2.6\n' > "$SBX_U3/repo/.config/opencode/opencode-version.txt"
update_stubs "$SBX_U3" 7
update_run "$SBX_U3" --yes
if [ "$RC_UPDATE" -eq 1 ] && [[ "$OUT_UPDATE" == *"npm install falhou"* ]]; then
    ok "opencode-update: falha do npm install aborta rc=1"
else
    ko "opencode-update: falha do npm install aborta rc=1 (exit obtido $RC_UPDATE)"
    printf '      saida: %s\n' "$OUT_UPDATE"
fi
if [ "$(cat "$SBX_U3/repo/.config/opencode/opencode-version.txt" 2>/dev/null)" = "2.2.6" ]; then
    ok "opencode-update: falha do npm NAO altera o opencode-version.txt"
else
    ko "opencode-update: falha do npm NAO altera o opencode-version.txt"
    printf '      version.txt: %s\n' "$(cat "$SBX_U3/repo/.config/opencode/opencode-version.txt" 2>/dev/null)"
fi

# T4 — `--check`: reporta a atualizacao disponivel, NAO instala (npm install
# nao e chamado) e NAO grava o version.txt; rc=0.
SBX_U4="$(update_sandbox u4)"
printf '2.2.6\n' > "$SBX_U4/installed"
printf '2.5.1\n' > "$SBX_U4/latest"
update_run "$SBX_U4" --check
if [ "$RC_UPDATE" -eq 0 ] && [[ "$OUT_UPDATE" == *"Atualizacao disponivel: v2.2.6 -> v2.5.1"* ]]; then
    ok "opencode-update: --check reporta a atualizacao disponivel (rc=0)"
else
    ko "opencode-update: --check reporta a atualizacao disponivel (rc=0) (exit obtido $RC_UPDATE)"
    printf '      saida: %s\n' "$OUT_UPDATE"
fi
if ! grep -q 'args=install' "$SBX_U4/npm.log" \
    && [ ! -e "$SBX_U4/repo/.config/opencode/opencode-version.txt" ]; then
    ok "opencode-update: --check NAO instala e NAO grava o version.txt"
else
    ko "opencode-update: --check NAO instala e NAO grava o version.txt"
    printf '      npm.log: %s\n' "$(cat "$SBX_U4/npm.log" 2>/dev/null)"
fi

# T5 — gate pos-install: o npm install "conclui" (rc=0) mas NAO muda a versao
# do binario → o script aborta rc=1 (dica symlink/prefixo) e o version.txt do
# sandbox NAO e gravado/alterado.
SBX_U5="$(update_sandbox u5)"
printf '2.2.6\n' > "$SBX_U5/installed"
printf '2.5.1\n' > "$SBX_U5/latest"
printf '2.2.6\n' > "$SBX_U5/repo/.config/opencode/opencode-version.txt"
update_stubs "$SBX_U5" 0 noop
update_run "$SBX_U5" --yes
if [ "$RC_UPDATE" -eq 1 ] \
    && [[ "$OUT_UPDATE" == *"Pos-instalacao"*"v2.2.6"*"esperado v2.5.1"* ]]; then
    ok "opencode-update: gate pos-install aborta rc=1 quando o binario nao muda"
else
    ko "opencode-update: gate pos-install aborta rc=1 quando o binario nao muda (exit obtido $RC_UPDATE)"
    printf '      saida: %s\n' "$OUT_UPDATE"
fi
if [ "$(cat "$SBX_U5/repo/.config/opencode/opencode-version.txt" 2>/dev/null)" = "2.2.6" ]; then
    ok "opencode-update: gate pos-install NAO altera o opencode-version.txt"
else
    ko "opencode-update: gate pos-install NAO altera o opencode-version.txt"
    printf '      version.txt: %s\n' "$(cat "$SBX_U5/repo/.config/opencode/opencode-version.txt" 2>/dev/null)"
fi

# T6 — instalada x registry (discriminacao hard): o registry responde 9.9.9,
# mas o binario pos-install reporta 2.5.1 → rc=1 por divergencia e o
# version.txt NUNCA recebe a versao do registry (permanece a antiga).
SBX_U6="$(update_sandbox u6)"
printf '2.2.6\n' > "$SBX_U6/installed"
printf '9.9.9\n' > "$SBX_U6/latest"
printf '2.5.1\n' > "$SBX_U6/install-target"
printf '2.2.6\n' > "$SBX_U6/repo/.config/opencode/opencode-version.txt"
UPDATE_INSTALL_TARGET="$SBX_U6/install-target"
update_run "$SBX_U6" --yes
unset UPDATE_INSTALL_TARGET
if [ "$RC_UPDATE" -eq 1 ] \
    && [[ "$OUT_UPDATE" == *"Pos-instalacao"*"v2.5.1"*"esperado v9.9.9"* ]]; then
    ok "opencode-update: divergencia binario x registry aborta rc=1 (reporta ambos)"
else
    ko "opencode-update: divergencia binario x registry aborta rc=1 (reporta ambos) (exit obtido $RC_UPDATE)"
    printf '      saida: %s\n' "$OUT_UPDATE"
fi
if [ "$(cat "$SBX_U6/repo/.config/opencode/opencode-version.txt" 2>/dev/null)" = "2.2.6" ] \
    && ! grep -q '9.9.9' "$SBX_U6/repo/.config/opencode/opencode-version.txt"; then
    ok "opencode-update: version.txt nunca recebe a versao do registry (9.9.9)"
else
    ko "opencode-update: version.txt nunca recebe a versao do registry (9.9.9)"
    printf '      version.txt: %s\n' "$(cat "$SBX_U6/repo/.config/opencode/opencode-version.txt" 2>/dev/null)"
fi

# T7 — postinstall manual: o npm install usa --force --ignore-scripts, PINA a
# versao resolvida nos dois pacotes (sem `@latest` no argv) e o
# `node ./postinstall.mjs` roda com cwd = node_modules/@opencode/cli e
# NODE_OPTIONS apontando para o shim linux; version.txt recebe a versao.
SBX_U7="$(update_sandbox u7)"
printf '2.2.6\n' > "$SBX_U7/installed"
printf '2.5.1\n' > "$SBX_U7/latest"
update_run "$SBX_U7" --yes
UPDATE_INSTALL_LINE7="pwd=$SBX_U7/prefix args=install --force --ignore-scripts --no-fund --no-audit @opencode/cli@2.5.1 @opencode/cli-linux-arm64@2.5.1"
if [ "$RC_UPDATE" -eq 0 ] \
    && grep -qF "$UPDATE_INSTALL_LINE7" "$SBX_U7/npm.log" \
    && ! grep -q 'args=install.*@latest' "$SBX_U7/npm.log"; then
    ok "opencode-update: npm install pina a versao resolvida nos dois pacotes (sem @latest)"
else
    ko "opencode-update: npm install pina a versao resolvida nos dois pacotes (sem @latest) (exit obtido $RC_UPDATE)"
    printf '      saida: %s\n' "$OUT_UPDATE"
    printf '      npm.log: %s\n' "$(cat "$SBX_U7/npm.log" 2>/dev/null)"
fi
UPDATE_NODE_LINE="cwd=$SBX_U7/prefix/node_modules/@opencode/cli node_options=--require $SBX_U7/prefix/.termux-os-linux-shim.cjs args=./postinstall.mjs"
if grep -qF "$UPDATE_NODE_LINE" "$SBX_U7/node.log"; then
    ok "opencode-update: postinstall roda no @opencode/cli com o shim no NODE_OPTIONS"
else
    ko "opencode-update: postinstall roda no @opencode/cli com o shim no NODE_OPTIONS"
    printf '      node.log: %s\n' "$(cat "$SBX_U7/node.log" 2>/dev/null)"
fi
if [ "$(cat "$SBX_U7/repo/.config/opencode/opencode-version.txt" 2>/dev/null)" = "2.5.1" ]; then
    ok "opencode-update: fluxo completo (install+postinstall) grava a versao (rc=0)"
else
    ko "opencode-update: fluxo completo (install+postinstall) grava a versao (rc=0)"
    printf '      version.txt: %s\n' "$(cat "$SBX_U7/repo/.config/opencode/opencode-version.txt" 2>/dev/null)"
fi

# T8 — postinstall falha (node rc=1): aborta rc=1 citando o postinstall e o
# version.txt do sandbox NAO e gravado/alterado.
SBX_U8="$(update_sandbox u8)"
printf '2.2.6\n' > "$SBX_U8/installed"
printf '2.5.1\n' > "$SBX_U8/latest"
printf '2.2.6\n' > "$SBX_U8/repo/.config/opencode/opencode-version.txt"
{
    printf '%s\n' '#!/usr/bin/env bash'
    printf '%s\n' 'printf "cwd=%s node_options=%s args=%s\n" "$PWD" "${NODE_OPTIONS:-}" "$*" >> "${OPENCODE_UPDATE_NODE_LOG:?}"'
    printf '%s\n' 'exit 1'
} > "$SBX_U8/bin/node"
chmod +x "$SBX_U8/bin/node"
update_run "$SBX_U8" --yes
if [ "$RC_UPDATE" -eq 1 ] && [[ "$OUT_UPDATE" == *"postinstall falhou"* ]]; then
    ok "opencode-update: falha do postinstall aborta rc=1"
else
    ko "opencode-update: falha do postinstall aborta rc=1 (exit obtido $RC_UPDATE)"
    printf '      saida: %s\n' "$OUT_UPDATE"
fi
if [ "$(cat "$SBX_U8/repo/.config/opencode/opencode-version.txt" 2>/dev/null)" = "2.2.6" ]; then
    ok "opencode-update: falha do postinstall NAO altera o opencode-version.txt"
else
    ko "opencode-update: falha do postinstall NAO altera o opencode-version.txt"
    printf '      version.txt: %s\n' "$(cat "$SBX_U8/repo/.config/opencode/opencode-version.txt" 2>/dev/null)"
fi

# T9 — prefixo sem o shim linux: aborta rc=1 ANTES do npm install (mensagem
# cita o shim) e o version.txt do sandbox permanece intacto.
SBX_U9="$(update_sandbox u9)"
printf '2.2.6\n' > "$SBX_U9/installed"
printf '2.5.1\n' > "$SBX_U9/latest"
printf '2.2.6\n' > "$SBX_U9/repo/.config/opencode/opencode-version.txt"
rm -f "$SBX_U9/prefix/.termux-os-linux-shim.cjs"
update_run "$SBX_U9" --yes
if [ "$RC_UPDATE" -eq 1 ] && [[ "$OUT_UPDATE" == *".termux-os-linux-shim.cjs"* ]]; then
    ok "opencode-update: prefixo sem shim aborta rc=1 (mensagem do shim)"
else
    ko "opencode-update: prefixo sem shim aborta rc=1 (mensagem do shim) (exit obtido $RC_UPDATE)"
    printf '      saida: %s\n' "$OUT_UPDATE"
fi
if ! grep -q 'args=install' "$SBX_U9/npm.log" \
    && [ "$(cat "$SBX_U9/repo/.config/opencode/opencode-version.txt" 2>/dev/null)" = "2.2.6" ]; then
    ok "opencode-update: sem shim NAO roda npm install e nao toca o version.txt"
else
    ko "opencode-update: sem shim NAO roda npm install e nao toca o version.txt"
    printf '      npm.log: %s\n' "$(cat "$SBX_U9/npm.log" 2>/dev/null)"
    printf '      version.txt: %s\n' "$(cat "$SBX_U9/repo/.config/opencode/opencode-version.txt" 2>/dev/null)"
fi

# T10 — instalacao QUEBRADA (binario sem `--version`) + prefixo valido: o
# update PROSSEGUE e REPARA (npm install + postinstall chamados), grava a
# versao e emite o WARN de versao ilegivel; rc=0. (O tarball do @opencode/cli
# nao contem o executavel: sem o postinstall nao ha binario.)
SBX_U10="$(update_sandbox u10)"
printf '2.5.1\n' > "$SBX_U10/latest"
printf '2.0.0\n' > "$SBX_U10/repo/.config/opencode/opencode-version.txt"
update_run "$SBX_U10" --yes
if [ "$RC_UPDATE" -eq 0 ] \
    && grep -q 'args=install --force --ignore-scripts ' "$SBX_U10/npm.log" \
    && [[ "$OUT_UPDATE" == *"ilegivel"* ]]; then
    ok "opencode-update: instalacao quebrada nao bloqueia o update (reparo prossegue, rc=0)"
else
    ko "opencode-update: instalacao quebrada nao bloqueia o update (reparo prossegue, rc=0) (exit obtido $RC_UPDATE)"
    printf '      saida: %s\n' "$OUT_UPDATE"
    printf '      npm.log: %s\n' "$(cat "$SBX_U10/npm.log" 2>/dev/null)"
fi
if grep -q 'args=./postinstall.mjs' "$SBX_U10/node.log"; then
    ok "opencode-update: instalacao quebrada e reparada pelo postinstall manual"
else
    ko "opencode-update: instalacao quebrada e reparada pelo postinstall manual"
    printf '      node.log: %s\n' "$(cat "$SBX_U10/node.log" 2>/dev/null)"
fi
if [ "$(cat "$SBX_U10/repo/.config/opencode/opencode-version.txt" 2>/dev/null)" = "2.5.1" ]; then
    ok "opencode-update: reparo grava a versao instalada"
else
    ko "opencode-update: reparo grava a versao instalada"
    printf '      version.txt: %s\n' "$(cat "$SBX_U10/repo/.config/opencode/opencode-version.txt" 2>/dev/null)"
fi

# T11 — mesmo cenario com `--check`: rc=0, reporta ilegivel/reparo disponivel,
# NAO roda npm install e NAO altera o version.txt.
SBX_U11="$(update_sandbox u11)"
printf '2.5.1\n' > "$SBX_U11/latest"
printf '2.2.6\n' > "$SBX_U11/repo/.config/opencode/opencode-version.txt"
update_run "$SBX_U11" --check
if [ "$RC_UPDATE" -eq 0 ] \
    && [[ "$OUT_UPDATE" == *"ilegivel"* ]] \
    && [[ "$OUT_UPDATE" == *"Reparo disponivel: ilegivel -> v2.5.1"* ]]; then
    ok "opencode-update: --check reporta instalacao ilegivel e reparo disponivel (rc=0)"
else
    ko "opencode-update: --check reporta instalacao ilegivel e reparo disponivel (rc=0) (exit obtido $RC_UPDATE)"
    printf '      saida: %s\n' "$OUT_UPDATE"
fi
if ! grep -q 'args=install' "$SBX_U11/npm.log" \
    && [ "$(cat "$SBX_U11/repo/.config/opencode/opencode-version.txt" 2>/dev/null)" = "2.2.6" ]; then
    ok "opencode-update: --check de reparo NAO instala e nao toca o version.txt"
else
    ko "opencode-update: --check de reparo NAO instala e nao toca o version.txt"
    printf '      npm.log: %s\n' "$(cat "$SBX_U11/npm.log" 2>/dev/null)"
    printf '      version.txt: %s\n' "$(cat "$SBX_U11/repo/.config/opencode/opencode-version.txt" 2>/dev/null)"
fi

# T12 — binario quebrado + prefixo INVALIDO (sem package.json): mantem o abort
# antigo (rc=1, mensagem de leitura da versao) e nao roda npm install.
SBX_U12="$(update_sandbox u12)"
printf '2.5.1\n' > "$SBX_U12/latest"
printf '2.2.6\n' > "$SBX_U12/repo/.config/opencode/opencode-version.txt"
rm -f "$SBX_U12/prefix/package.json"
update_run "$SBX_U12" --yes
if [ "$RC_UPDATE" -eq 1 ] && [[ "$OUT_UPDATE" == *"Nao foi possivel ler a versao"* ]]; then
    ok "opencode-update: binario quebrado com prefixo invalido aborta rc=1"
else
    ko "opencode-update: binario quebrado com prefixo invalido aborta rc=1 (exit obtido $RC_UPDATE)"
    printf '      saida: %s\n' "$OUT_UPDATE"
fi
if ! grep -q 'args=install' "$SBX_U12/npm.log" \
    && [ "$(cat "$SBX_U12/repo/.config/opencode/opencode-version.txt" 2>/dev/null)" = "2.2.6" ]; then
    ok "opencode-update: prefixo invalido NAO roda npm install e nao toca o version.txt"
else
    ko "opencode-update: prefixo invalido NAO roda npm install e nao toca o version.txt"
    printf '      npm.log: %s\n' "$(cat "$SBX_U12/npm.log" 2>/dev/null)"
fi

# T13 — guard do `node`: PATH minimo SEM node → aborta rc=1 antes do install.
# O minbin tem symlinks dos utilitarios usados ate o guard (bash/cat/dirname/
# head/tr/grep) + os stubs de npm/binario, mas NAO tem node.
SBX_U13="$(update_sandbox u13)"
printf '2.2.6\n' > "$SBX_U13/installed"
printf '2.5.1\n' > "$SBX_U13/latest"
mkdir -p "$SBX_U13/minbin"
for tool in bash cat dirname grep head tr; do
    ln -s "$(command -v "$tool")" "$SBX_U13/minbin/$tool"
done
cp "$SBX_U13/bin/npm" "$SBX_U13/bin/opencode2-latest" "$SBX_U13/minbin/"
OUT_UPDATE="$(HOME="$SBX_U13/home" PATH="$SBX_U13/minbin" \
    OPENCODE_BIN="opencode2-latest" \
    OPENCODE_V2_PREFIX="$SBX_U13/prefix" \
    OPENCODE_UPDATE_STATE="$SBX_U13/installed" \
    OPENCODE_UPDATE_LATEST="$SBX_U13/latest" \
    OPENCODE_UPDATE_NPM_LOG="$SBX_U13/npm.log" \
    OPENCODE_UPDATE_NODE_LOG="$SBX_U13/node.log" \
    bash "$SBX_U13/repo/bin/opencode-update.sh" --yes </dev/null 2>&1)"
RC_UPDATE=$?
if [ "$RC_UPDATE" -eq 1 ] && [[ "$OUT_UPDATE" == *"'node' nao encontrado"* ]] \
    && ! grep -q 'args=install' "$SBX_U13/npm.log"; then
    ok "opencode-update: guard node ausente aborta rc=1 antes do npm install"
else
    ko "opencode-update: guard node ausente aborta rc=1 antes do npm install (exit obtido $RC_UPDATE)"
    printf '      saida: %s\n' "$OUT_UPDATE"
fi

# T14 — postinstall.mjs ausente (layout do pacote mudou): WARN e segue para a
# verificacao do binario (que decide); rc=0 neste sandbox (npm "materializou" o
# estado) e o node NAO e invocado.
SBX_U14="$(update_sandbox u14)"
printf '2.2.6\n' > "$SBX_U14/installed"
printf '2.5.1\n' > "$SBX_U14/latest"
rm -f "$SBX_U14/prefix/node_modules/@opencode/cli/postinstall.mjs"
update_run "$SBX_U14" --yes
if [ "$RC_UPDATE" -eq 0 ] && [[ "$OUT_UPDATE" == *"postinstall.mjs ausente"* ]] \
    && [ ! -s "$SBX_U14/node.log" ]; then
    ok "opencode-update: postinstall.mjs ausente gera WARN e segue (node nao chamado)"
else
    ko "opencode-update: postinstall.mjs ausente gera WARN e segue (node nao chamado) (exit obtido $RC_UPDATE)"
    printf '      saida: %s\n' "$OUT_UPDATE"
    printf '      node.log: %s\n' "$(cat "$SBX_U14/node.log" 2>/dev/null)"
fi

# ── 41. RENDER_API_KEY: arquivo dedicado + fallback nos shell rc ───────────
# Origens consultadas em ordem: arquivo dedicado ($SECRET_DIR/render-api-key,
# cru em 1 linha), depois /root/.bashrc e /root/.profile (formato `export`).
# No suite um shim de python3 REESCREVE os paths fixos dos rc (/root/...) para
# os equivalentes do sandbox — os REAIS nunca sao abertos — e registra cada
# consulta (probe). O stub do binario registra $1..$4 (NUNCA o valor) e
# captura o valor de `service set env` em arquivo do WORK antes de falhar
# (aborta o launcher sem handoffs/daemon). Valores NUNCA impressos: as
# assercoes comparam por igualdade.
RENDER_KEY_DEDICATED="rnd_$(printf 'D%.0s' {1..20})"
RENDER_KEY_BASHRC="rnd_$(printf 'B%.0s' {1..20})"
RENDER_KEY_PROFILE="rnd_$(printf 'P%.0s' {1..20})"
# T-F: valores citados por aspas (incidente 11/12/2026 — copia dos rc COM aspas).
RENDER_KEY_F_DQ="rnd_$(printf 'F%.0s' {1..20})"
RENDER_KEY_F_SQ="rnd_$(printf 'G%.0s' {1..20})"
RENDER_SUFFIX="_API""_KEY"
RENDER_REAL_PY3="$(command -v python3)"

render_sandbox() {
    local nome="$1"
    local sbx="$WORK/render-$nome"
    mkdir -p "$sbx/home/.config/opencode" "$sbx/secret" "$sbx/rc" \
        "$sbx/bin" "$sbx/pyshim"
    # Config global do sandbox na forma NAO-literal (placeholder): o
    # saneamento nao o altera e o guard de integridade passa.
    printf '{"%s%s":"{env:%s%s}"}\n' \
        'RENDER' "$RENDER_SUFFIX" 'RENDER' "$RENDER_SUFFIX" \
        > "$sbx/home/.config/opencode/opencode.jsonc"
    # Route do sandbox: o stub nao escreve o service.json; `restore_route`
    # persiste a route do arquivo e o guard `check_route_preserved` passa.
    printf 'sandbroute1\n' > "$sbx/secret/route"
    # Stub do binario do V2: `service set password` OK; `service set env`
    # captura o valor (6o arg) e falha — aborta o launcher no ponto medido.
    printf '%s\n' \
        '#!/usr/bin/env bash' \
        'printf "%s %s %s %s\n" "${1:-}" "${2:-}" "${3:-}" "${4:-}" >> "${STUB_LOG:?}"' \
        'if [ "${1:-}" = "service" ] && [ "${2:-}" = "set" ] && [ "${3:-}" = "env" ]; then' \
        '    printf "%s" "${6:-}" > "${STUB_CAPTURE:?}"' \
        '    exit 1' \
        'fi' \
        'if [ "${1:-}" = "service" ] && [ "${2:-}" = "set" ] && [ "${3:-}" = "password" ]; then' \
        '    exit 0' \
        'fi' \
        'exit 1' > "$sbx/bin/fake-opencode2"
    chmod +x "$sbx/bin/fake-opencode2"
    # Shim do python3: redireciona a leitura dos rc (/root/...) para o sandbox
    # e registra a consulta; todo o resto delega ao python3 REAL.
    printf '%s\n' \
        '#!/usr/bin/env bash' \
        'args=("$@")' \
        'if [ "${1:-}" = "-" ] && [ -n "${2:-}" ]; then' \
        '    case "$2" in' \
        '        /root/.bashrc) args[1]="${SBX_BASHRC:?}"; printf "%s\n" "$2" >> "${SBX_RC_PROBE:?}" ;;' \
        '        /root/.profile) args[1]="${SBX_PROFILE:?}"; printf "%s\n" "$2" >> "${SBX_RC_PROBE:?}" ;;' \
        '    esac' \
        'fi' \
        'exec "${REAL_PY3:?}" "${args[@]}"' > "$sbx/pyshim/python3"
    chmod +x "$sbx/pyshim/python3"
    printf '%s' "$sbx"
}

render_rc() {
    # Bloco no formato dos shell rc do device (montado por fragmentos): o
    # `export` em linha PROPRIA — o extractor casa atribuicao no inicio da
    # linha (com indentacao), nao depois de `then` na mesma linha.
    printf 'if [ -z "${RENDER%s:-}" ]; then\n    export RENDER%s=%s\nfi\n' \
        "$RENDER_SUFFIX" "$RENDER_SUFFIX" "$2" > "$1"
    chmod 600 "$1"
}

render_run() {
    local sbx="$1"
    OUT_RENDER="$(env \
        HOME="$sbx/home" \
        PATH="$sbx/pyshim:$sbx/bin:$PATH" \
        REAL_PY3="$RENDER_REAL_PY3" \
        SBX_BASHRC="$sbx/rc/bashrc" \
        SBX_PROFILE="$sbx/rc/profile" \
        SBX_RC_PROBE="$sbx/rc-probe" \
        STUB_LOG="$sbx/stub.log" \
        STUB_CAPTURE="$sbx/capture" \
        OPENCODE_BIN="fake-opencode2" \
        OPENCODE_CONFIG="$SCRIPT_DIR/../opencode.json" \
        OPENCODE_TUNNEL_SECRET_DIR="$sbx/secret" \
        OPENCODE_DB="$sbx/opencode.db" \
        bash "$LAUNCHER" 2>&1)"
    RC_RENDER=$?
}

render_leak_free() {
    local out="$1" val
    for val in "$RENDER_KEY_DEDICATED" "$RENDER_KEY_BASHRC" "$RENDER_KEY_PROFILE" \
        "$RENDER_KEY_F_DQ" "$RENDER_KEY_F_SQ"; do
        [[ "$out" != *"$val"* ]] || return 1
    done
    return 0
}

# T-A — arquivo dedicado presente: chave lida DO ARQUIVO (rc nem consultado).
SBX_RA="$(render_sandbox ra)"
printf '%s\n' "$RENDER_KEY_DEDICATED" > "$SBX_RA/secret/render-api-key"
chmod 600 "$SBX_RA/secret/render-api-key"
render_rc "$SBX_RA/rc/bashrc" "$RENDER_KEY_BASHRC"
render_rc "$SBX_RA/rc/profile" "$RENDER_KEY_PROFILE"
render_run "$SBX_RA"
if [ "$RC_RENDER" -ne 0 ] \
    && [ "$(cat "$SBX_RA/capture" 2>/dev/null)" = "$RENDER_KEY_DEDICATED" ] \
    && [ ! -e "$SBX_RA/rc-probe" ] \
    && [[ "$OUT_RENDER" == *"arquivo dedicado"* ]] \
    && render_leak_free "$OUT_RENDER"; then
    ok "render-api-key: arquivo dedicado vence e o rc nem e consultado (origem reportada)"
else
    ko "render-api-key: arquivo dedicado vence e o rc nem e consultado (exit obtido $RC_RENDER)"
    printf '      saida: %s\n' "$OUT_RENDER"
fi

# T-B — arquivo dedicado ausente: fallback para o shell rc (comportamento
# atual preservado) e o launcher NAO cria o arquivo dedicado.
SBX_RB="$(render_sandbox rb)"
render_rc "$SBX_RB/rc/bashrc" "$RENDER_KEY_BASHRC"
render_rc "$SBX_RB/rc/profile" "$RENDER_KEY_PROFILE"
render_run "$SBX_RB"
if [ "$RC_RENDER" -ne 0 ] \
    && [ "$(cat "$SBX_RB/capture" 2>/dev/null)" = "$RENDER_KEY_BASHRC" ] \
    && [[ "$OUT_RENDER" == *"shell rc"* ]] \
    && [ ! -e "$SBX_RB/secret/render-api-key" ] \
    && render_leak_free "$OUT_RENDER"; then
    ok "render-api-key: ausente cai no shell rc e o launcher nao cria o arquivo dedicado"
else
    ko "render-api-key: ausente cai no shell rc e o launcher nao cria o arquivo dedicado (exit obtido $RC_RENDER)"
    printf '      saida: %s\n' "$OUT_RENDER"
fi

# T-C — arquivo dedicado vazio/só-whitespace: tratado como ausente (fallback
# rc) e o arquivo permanece intocado (o launcher nao move nem apaga).
SBX_RC_T="$(render_sandbox rct)"
printf '   \n\t \n' > "$SBX_RC_T/secret/render-api-key"
chmod 600 "$SBX_RC_T/secret/render-api-key"
render_rc "$SBX_RC_T/rc/bashrc" "$RENDER_KEY_BASHRC"
render_rc "$SBX_RC_T/rc/profile" "$RENDER_KEY_PROFILE"
render_run "$SBX_RC_T"
if [ "$RC_RENDER" -ne 0 ] \
    && [ "$(cat "$SBX_RC_T/capture" 2>/dev/null)" = "$RENDER_KEY_BASHRC" ] \
    && [[ "$OUT_RENDER" == *"tratado como ausente"* ]] \
    && [ -f "$SBX_RC_T/secret/render-api-key" ] \
    && render_leak_free "$OUT_RENDER"; then
    ok "render-api-key: vazio/só-whitespace tratado como ausente e arquivo permanece intocado"
else
    ko "render-api-key: vazio/só-whitespace tratado como ausente e arquivo permanece intocado (exit obtido $RC_RENDER)"
    printf '      saida: %s\n' "$OUT_RENDER"
fi

# T-D — arquivo dedicado E rc files presentes: o arquivo vence (o marker nos
# rc não vaza; probe ausente prova que os rc nem foram consultados).
SBX_RD="$(render_sandbox rd)"
printf '%s\n' "$RENDER_KEY_DEDICATED" > "$SBX_RD/secret/render-api-key"
chmod 600 "$SBX_RD/secret/render-api-key"
render_rc "$SBX_RD/rc/bashrc" "$RENDER_KEY_BASHRC"
render_rc "$SBX_RD/rc/profile" "$RENDER_KEY_PROFILE"
render_run "$SBX_RD"
if [ "$RC_RENDER" -ne 0 ] \
    && [ "$(cat "$SBX_RD/capture" 2>/dev/null)" = "$RENDER_KEY_DEDICATED" ] \
    && [ ! -e "$SBX_RD/rc-probe" ] \
    && render_leak_free "$OUT_RENDER"; then
    ok "render-api-key: com rc files presentes o arquivo dedicado vence (probe sem consulta rc)"
else
    ko "render-api-key: com rc files presentes o arquivo dedicado vence (exit obtido $RC_RENDER)"
    printf '      saida: %s\n' "$OUT_RENDER"
fi

# T-E — nenhuma origem: status missing, `service set env` PULADO e o arquivo
# dedicado nao e criado pelo launcher.
SBX_RE="$(render_sandbox re)"
render_run "$SBX_RE"
if [ "$RC_RENDER" -ne 0 ] \
    && [ ! -e "$SBX_RE/capture" ] \
    && ! grep -q 'service set env' "$SBX_RE/stub.log" 2>/dev/null \
    && [[ "$OUT_RENDER" == *"nao encontrado em nenhuma origem consultada"* ]] \
    && [[ "$OUT_RENDER" == *"render-api-key"* ]] \
    && [ ! -e "$SBX_RE/secret/render-api-key" ] \
    && render_leak_free "$OUT_RENDER"; then
    ok "render-api-key: sem origens o service set env e pulado e o arquivo dedicado nao e criado"
else
    ko "render-api-key: sem origens o service set env e pulado e o arquivo dedicado nao e criado (exit obtido $RC_RENDER)"
    printf '      saida: %s\n' "$OUT_RENDER"
fi

# T-F — arquivo dedicado com ASPAS (incidente 11/12/2026: valor copiado dos rc
# com aspas): aspas externas CASADAS sao removidas no formato cru; só-aspas
# ("") vira vazio e cai no fallback rc (tratado como ausente).
SBX_RF1="$(render_sandbox rf1)"
printf '"%s"\n' "$RENDER_KEY_F_DQ" > "$SBX_RF1/secret/render-api-key"
chmod 600 "$SBX_RF1/secret/render-api-key"
render_run "$SBX_RF1"
if [ "$RC_RENDER" -ne 0 ] \
    && [ "$(cat "$SBX_RF1/capture" 2>/dev/null)" = "$RENDER_KEY_F_DQ" ] \
    && [[ "$OUT_RENDER" == *"arquivo dedicado"* ]] \
    && [ ! -e "$SBX_RF1/rc-probe" ] \
    && render_leak_free "$OUT_RENDER"; then
    ok "render-api-key: aspas duplas externas casadas removidas do arquivo dedicado"
else
    ko "render-api-key: aspas duplas externas casadas removidas do arquivo dedicado (exit obtido $RC_RENDER)"
    printf '      saida: %s\n' "$OUT_RENDER"
fi

SBX_RF2="$(render_sandbox rf2)"
printf "'%s'\n" "$RENDER_KEY_F_SQ" > "$SBX_RF2/secret/render-api-key"
chmod 600 "$SBX_RF2/secret/render-api-key"
render_run "$SBX_RF2"
if [ "$RC_RENDER" -ne 0 ] \
    && [ "$(cat "$SBX_RF2/capture" 2>/dev/null)" = "$RENDER_KEY_F_SQ" ] \
    && [[ "$OUT_RENDER" == *"arquivo dedicado"* ]] \
    && [ ! -e "$SBX_RF2/rc-probe" ] \
    && render_leak_free "$OUT_RENDER"; then
    ok "render-api-key: aspas simples externas casadas removidas do arquivo dedicado"
else
    ko "render-api-key: aspas simples externas casadas removidas do arquivo dedicado (exit obtido $RC_RENDER)"
    printf '      saida: %s\n' "$OUT_RENDER"
fi

SBX_RF3="$(render_sandbox rf3)"
printf '%s\n' '""' > "$SBX_RF3/secret/render-api-key"
chmod 600 "$SBX_RF3/secret/render-api-key"
render_rc "$SBX_RF3/rc/bashrc" "$RENDER_KEY_BASHRC"
render_run "$SBX_RF3"
if [ "$RC_RENDER" -ne 0 ] \
    && [ "$(cat "$SBX_RF3/capture" 2>/dev/null)" = "$RENDER_KEY_BASHRC" ] \
    && [[ "$OUT_RENDER" == *"shell rc"* ]] \
    && [ -f "$SBX_RF3/secret/render-api-key" ] \
    && render_leak_free "$OUT_RENDER"; then
    ok "render-api-key: só aspas no arquivo dedicado e tratado como ausente (fallback rc)"
else
    ko "render-api-key: só aspas no arquivo dedicado e tratado como ausente (fallback rc) (exit obtido $RC_RENDER)"
    printf '      saida: %s\n' "$OUT_RENDER"
fi

# ── Resumo ──────────────────────────────────────────────────────────────────
printf 'Total: %d | PASS: %d | FAIL: %d\n' \
    "$(( PASS_COUNT + FAIL_COUNT ))" "$PASS_COUNT" "$FAIL_COUNT"

if [ "$FAIL_COUNT" -gt 0 ]; then
    exit 1
fi
exit 0
