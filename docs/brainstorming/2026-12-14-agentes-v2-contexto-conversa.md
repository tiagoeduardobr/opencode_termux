# Relatório de contexto — comportamento real dos agentes OpenCode (10–14/12/2026)

> Relatório gerado pelo task-build a partir da sessão de trabalho de 10–14/12/2026,
> para subsidiar o Claude no design dos agentes v2
> (`docs/brainstorming/2026-12-07-agentes-v2-design.md`). Fatos medidos, com
> commits/datas; nada especulativo.

**Repo**: `opencode_termux` (device: Poco X7 Pro, Android 14, Termux + proot Ubuntu;
OpenCode V2 `2.5.1`, service mode/OpenTunnel).

**Agentes atuais** (prompts em `.config/opencode/agents/*.md`, pt-BR, global via
symlink): `task-build` (orquestrador), `task-planner`, `dev`, `code-review`,
`git-commit`.

**Pipeline usado na prática**: pedido do usuário → spec inline do orquestrador →
branch (git-commit) → dev → code-review → fixes (mesma sessão do dev) → re-review →
commit → gate humano (merge+push sempre perguntado) → relatório.

**Estado final**: main @ `314e45e`, suíte `175/175`, lint:docs 0, todas as branches
preservadas.

## 1. O que funcionou bem (manter no design)

1. **dev → code-review com re-review após fixes** foi o motor de qualidade: reviews
   empíricos pegaram bugs que o dev não viu (detalhes na §2.5). ROI altíssimo; nunca
   pulamos review.
2. **Retomar a MESMA sessão do dev** por sessionID preservou contexto entre
   interrupções ("você foi interrompido, continue de onde parou" + estado no disco).
3. **Template de delegação eficaz**: `Repo + branch base + BUDGET (linhas/arquivos) +
   spec por item + GATES explícitos + "⚠️ PROIBIDO: …"`. O dev produziu relatórios
   consistentes com esse formato.
4. **Gates mecânicos explícitos** (`bash -n`, `shellcheck`, `npm run test:secrets`,
   `npm run lint:docs`, `git diff --stat`) — todos os devs os rodaram; reviewers os
   re-executaram.
5. **Reviews que verificam comportamento, não só diff**: reviewer reproduziu FIND-001
   em sandbox `/tmp` (provar que o re-run abortava antes do install), testou variantes
   de parse, executou `--check` real contra o binário vivo.
6. **Budget de granulação** (~200–400 linhas/task) manteve todos os lotes pequenos e
   reviewáveis; nunca estourou.
7. **Regra "orquestrador não edita"** funcionou: mesmo fixes de 1 linha no device
   foram delegados (o sistema de permissões bloqueou comandos do orquestrador que
   mexiam em arquivos — ver §4).
8. **Gates humanos (question tool)**: merge/push e decisões de escopo sempre
   perguntados; nenhuma decisão foi tomada sem o usuário.

## 2. Problemas recorrentes com os agentes (com evidência)

### 2.1. O dev termina ANTES dos gates terminarem (padrão dominante, ~6 ocorrências)

O `npm run test:secrets` leva ~3,5 min; o timeout foreground do shell é 120s.
Resultado recorrente: o dev lança a suíte em **background**, responde "Status
parcial: aguardando a suíte" e encerra o turno **sem o gate concluído**. O
orquestrador rodou os gates ele mesmo (6×) ou esperou o subagente retomar.

**Implicação de design**: ou os gates longos saem do prompt do dev (passo separado
do orquestrador), ou o dev espera o background concluir antes de encerrar, ou o
timeout foreground precisa ser configurável.

### 2.2. Cap de tempo do dev (600s/10 min) medido de forma enganosa

Vários lotes reportaram "acima do cap" (1413s, 2528s, 3172s, 6087s) — o trabalho
ativo era de 2–8 min; o resto era **espera de infraestrutura** (suíte em background,
suspensão entre turnos, virada de data).

**Implicação**: o cap deve medir trabalho ativo, não wall-clock; ou os gates devem
rodar fora do dev.

### 2.3. Free usage limit matando subagentes no meio da task (2×)

`dev` morreu com "Free usage limit reached" durante `feat/opencode-update` e durante
um commit do `version.txt`. Recuperação: às vezes retomando a mesma sessão; às vezes
sessão nova com contexto completo. Como o trabalho estava no disco, nada se perdeu —
mas o design deve assumir **interrupção como caso comum** (checkpoint em disco +
retomável).

### 2.4. Retomada de sessão por sessionID corrompida (≥5×)

Ao retomar subagentes, o sessionID chegou truncado (`ses` + espaços) em ~metade das
tentativas de resume (git-commit ×2, code-review ×2, dev ×1). Workaround: sessão
nova com contexto completo re-injetado.

**Implicação**: o design não pode depender de resume confiável; o **estado no disco +
prompt de continuação** é o mecanismo robusto.

### 2.5. Reviewer encontrando problemas reais que o dev não viu (taxa de acerto alta)

| Lote | Achado do review | Severidade |
| --- | --- | --- |
| `limpar-opencode` | gate "servidor em produção" cego (`pgrep -x opencode` não via daemon com `comm=.l2s.opencode00`); `remove_db` removia o path errado enquanto o relatório falava de outro | High + Medium |
| `opencode-update` | precedência do setup ineficaz no fluxo real (Termux nativo); README drift; sem teste do gate pós-install | 3 Medium |
| fix EBADPLATFORM | falha do postinstall deixa o prefixo **sem binário** e o script sem auto-reparo; `@latest` independente nos 2 pacotes pode divergir | High + Medium |
| docs | 8 drifts entre 3 camadas, incluindo referência a **ADR-010 que nunca existiu** ("criado na T16" — falso) | 5 Medium + 3 Low |
| AI_HANDOVER | prompts dos agentes (git-commit.md) mandavam **deletar branch** pós-merge — contradizendo a política real do usuário | Medium (OBS-002) |

**Implicação**: o par dev+review com verificações empíricas é o coração do pipeline —
o design v2 deve preservá-lo e formalizar a "verificação comportamental" como
obrigação do reviewer.

### 2.6. Drift prompt ↔ realidade do usuário (motivo direto do agentes v2)

Os prompts dos agentes estavam desatualizados vs. as decisões reais do usuário:
política de merge mudou (fast-forward → `--no-ff` + branch preservada) e só em
14/12/2026 os prompts foram alinhados (`314e45e`). O AI_HANDOVER tinha decisões
marcadas "(vigentes)" que não eram mais. **Fontes de verdade competindo**:
AGENTS.md, migration notes, ADRs, prompts dos agentes, histórico do git.

**Implicação**: o design de "context-map" precisa resolver quem é a fonte da verdade
de cada tipo de decisão e como os prompts sincronizam com ela.

## 3. Desvios do workflow teórico vs. prática real (transparência)

1. **`.opencode/plans/` nunca foi usado nesta sessão** — todas as tasks vieram como
   pedido do usuário + spec inline do orquestrador. O caminho formal (task-planner →
   plan-reviewer → gate de aprovação do plano) foi pulado 100% das vezes; o budget de
   granulação orientou o sizing informalmente. O design v2 precisa decidir: spec
   inline é um caminho de 1ª classe (com gates próprios) ou sempre passa pelo planner.
2. **Revisão consolidada (6e)** nunca rodou como passo separado — em lotes de 1 task,
   o re-review cobria o diff inteiro; declarou-se a equivalência e seguiu.
   Formalizar essa equivalência no design.
3. **Structured logging JSON + audit trail append-only** (exigidos pelo
   task-build.md) — **não foram mantidos** nesta sessão. A conversa em si é o
   registro. O design v2 deve tornar o audit trail automático (plugin/step) ou
   abandoná-lo como exigência.
4. **Crash recovery / dead-letter queue / circuit breaker**: nunca acionados
   formalmente. A retomada prática foi "estado no disco + sessão nova/retomada".
   Simplificar esses mecanismos no design ou torná-los automáticos.
5. **Marcação de backlog com `date`**: nunca usada (sem plan checkboxes existentes).

## 4. Aprendizados técnicos do device (contexto necessário)

- **npm do Termux é `os=android`** dentro do proot (não existe npm linux) → qualquer
  install exige `--force --ignore-scripts` + postinstall manual com
  `.termux-os-linux-shim.cjs` (patches `os.platform()` → `"linux"`); pin único da
  versão resolvida (não `@latest` independente); npm 11 tem gate `allowScripts`.
- **DNS do proot**: `getaddrinfo` (SSH) falha quando o resolver perde AAAA →
  `single-request-reopen` no resolv.conf + `AddressFamily inet` no ssh config.
  (proveniência: migration notes §12.16)
- **Ambiente NÃO propaga** pelo `proot-distro login` — todo runtime config via
  `.env` do repo lido pelo launcher.
- **DB compartilhado** túnel/TUI (decisão 07/12/2026); daemons com
  `comm=.l2s.opencode*`.
- **Permissões do orquestrador**: comandos shell com `sed`/leitura de `.env`/
  modificação de arquivos de sistema foram **bloqueados** (Permission denied) de
  forma aparentemente não-determinística — mitigação: fatiar comandos e delegar
  modificações ao dev.

## 5. Preferências do usuário (constraints para o design v2)

- Sempre perguntar nos gates (merge/push, escopo, decisões); nunca decidir sozinho.
- Commits em inglês; relatórios e conversa em pt-BR.
- Orquestrador nunca edita — tudo via dev; branches preservadas (nunca deletar);
  sem PRs; merge `--no-ff` com mensagem descritiva.
- Prompts/formato: logs `[INFO]/[OK]/[WARN]/[ERRO]`, proveniência (datas + fatos
  medidos) em comentários, anotações bracketed em vez de reescrever história.
- TDD quando aplicável (RED→GREEN confirmado num lote); validação empírica em
  sandbox, nunca no estado real do device.

## 6. Perguntas abertas para o Claude considerar no design

1. Quem roda os gates longos (suíte ~3,5 min): dev, orquestrador, ou um agente
   dedicado "gate-runner"?
2. Spec inline vs task-planner: quando cada caminho é válido, e que gates a spec
   inline precisa para ser segura?
3. Como os prompts dos agentes sincronizam com as políticas do usuário sem drift
   (fonte única + regeneração, ou auditoria periódica como a que fizemos)?
4. Resume de sessão é confiável o suficiente para constar no design, ou o design
   deve assumir sessão nova sempre?
5. O audit trail/logging vira obrigatório automático ou sai da spec?
