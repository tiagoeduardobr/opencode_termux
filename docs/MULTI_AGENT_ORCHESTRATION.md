# Orquestração Multi-Agente — Guia Completo

> **Última atualização**: 2026-10-17
> **Versão do sistema**: 5 agentes + 50 skills + OpenCode 1.19.3
> **Complementa**: `AGENTS.md` (overview do repositório)

## 1. Visão Geral

### O que é

Sistema de orquestração multi-agente que usa 5 agentes especializados
para executar um pipeline completo: planejar → implementar → revisar → commitar.

> **IMPORTANTE**: Este arquivo é uma referência GLOBAL. NUNCA copie agentes,
> skills ou este doc para projetos alvo. Os agentes e skills já estão
> disponíveis via symlink `~/.config/opencode/` → `opencode_termux/.config/opencode/`.
> Cada projeto só precisa de `opencode.json` (local) + `AGENTS.md` (convenções).

### Quando usar task-build vs. abordagem manual

| Cenário | Abordagem |
| --------- | ----------- |
| Feature complexa (acima do budget de granulação) | `task-build` (pipeline completo) |
| Fix pontual (dentro do budget de granulação) | `dev` + `git-commit` |
| Revisão de código | `code-review` |
| Criar plano antes de implementar | `task-planner` |
| Criar commit | `git-commit` |

> **Critério de roteamento**: a complexidade é medida pelo **budget de granulação**
> (§6.0) — ≤400 linhas · ≤8 bullets de acceptance · ≤1 arquivo novo + ≤3 alterados ·
> ≤10 min de implementação · Verification ≤40 linhas e ≤5 gates · ≤10 funções novas —
> **não** pela contagem de arquivos.

### Princípio de triangulação

Cada agente **triangula** três fontes de informação:

- `task-build`: Tarefa × Plano × Entrega
- `task-planner`: Tarefa × Codebase × Skills
- `dev`: Task × Plano × Skills
- `code-review`: Plano × Skills × Código

## 2. Os 5 Agentes

### Tabela Resumo

| Agente | Modo | Skills Obrigatórias | Responsabilidade |
| -------- | ------ | --------------------- | ------------------ |
| `task-build` | **primary** | `executing-plans` | Orquestra pipeline completo |
| `task-planner` | subagent | `spec-driven-development`, `executing-plans` | Cria planos adaptativos |
| `dev` | subagent | `executing-plans`, `systematic-debugging` | Implementa código |
| `code-review` | subagent | `api-security-best-practices`, `staff-engineer-review`, `code-reviewer`, `agent-restrictions` | Revisa qualidade |
| `git-commit` | subagent | nenhuma | Opera git |

> **Modo `primary`**: `task-build` é o único agente que aparece no TUI Tab.
> Os outros 4 são invocados apenas via Task tool (subagentes).
>
> **Nota sobre `git-commit`**: É o único subagent sem acesso a skills
> (`"skill"` não listado no opencode.json). É intencional — não precisa
> de skills para operações git.

### 2.1 task-build (Orquestrador)

**O que faz**: Recebe tarefa do usuário, delega planejamento, criação de branch,
implementação, review e commit para os subagentes.

**Responsabilidades**:

- `plan-reviewer` é skill obrigatória — sempre carrega antes de qualquer tarefa
- Code review é obrigatório antes de cada commit (individual + consolidado)
- Revisão consolidada final (step 6e) antes do commit final

**Novas capacidades (commit `58fc4ea`, 19/08/2026)**:

- Retry policy unificada com backoff exponencial + jitter (2s→4s→8s, máx. 3 tentativas por delegação)
- Output contracts padronizados para os 5 subagentes (formato fixo de sucesso/erro)
- Routing table com 7 mapeamentos tipo-de-tarefa → agente → pipeline
- Context budgeting: máx. 200 linhas de AGENTS.md por prompt de subagente
- Branch-only delegation guard: criação/deleção de branch exclusivamente via `git-commit`
- Circuit breaker HALF_OPEN (ver seção 6.1) e checkpoints expandidos com `resumivel`, `proximo_passo`, `contexto_necessario` (ver seção 6.3)

> Aplica o gate de tamanho (step 6-pre) e o escopo de re-review (step 6b) antes de delegar.

**O que NÃO faz**:

- Nunca modifica código (delega para `dev`)
- Nunca executa git de escrita (delega para `git-commit`)
- Nunca aprova automaticamente — revisão do plan-reviewer + gate de aprovação obrigatórios antes de apresentar ao usuário
- **SEMPRE lê AGENTS.md** antes de qualquer tarefa para entender convenções e gotchas
- **Guia subagentes** com contexto de AGENTS.md quando delega tarefas

### 2.2 task-planner (Planejador)

**O que faz**: Analisa codebase, gera planos adaptativos salvos em
`.opencode/plans/{timestamp}_{slug}.md`.

**Novas capacidades (commit `68e2b11`, 20/08/2026)**:

- Critérios de aceitação Given/When/Then (**task-planner §3a**)
- Escala numérica de complexidade (**task-planner §6a**) e heurísticas de decomposição (**task-planner §6.1**)
- Matriz de dependências entre tasks
- Framework de risco em 3 dimensões (probabilidade × impacto × mitigação)
- Checkpoints para planos com mais de 6 tasks (**task-planner §6b**)
- Evaluator-optimizer loop: máx. **3** iterações de auto-avaliação do plano (**task-planner §6c**)
- Feature list JSON estruturada (**task-planner §6d**)
- Tabela de 8 anti-padrões de planejamento

> Define o budget de granulação (§6.1) e o aplica na auto-avaliação (Critério 4).

**O que NÃO faz**:

- Nunca modifica código
- Nunca faz commit/push/merge

### 2.3 dev (Implementador)

**O que faz**: Implementa código seguindo o plano, roda verificações internas
(build/test/lint auto-detect), marca tasks no backlog.

**Novas capacidades (commit `609d579`, 19/08/2026)**:

- Pré-análise com decomposição da task antes de implementar (Decompose Pattern)
- Stop conditions explícitas (blocos PARAR / NÃO PARAR / NÃO FAZER)
- Output template padronizado com 6 seções
- Auto-verificação interna com 3 categorias de erro (sintaxe/tipo, lógica, dependência/config)
- 8 restrições de escopo (não refatorar fora do escopo, não inventar dependências, etc.)
- Citação de arquivos com números de linha ("baseado em {file}:{line}")
- Few-shot pattern: buscar 1–2 exemplos similares no codebase antes de implementar
- Escalation ladder quando bloqueado (auto-resolver → pesquisar → QUESTION TOOL)
- Timeout policy com 4 parâmetros (leitura, implementação, verificação, total)
- Context budget: máx. 5 skills dinâmicas por task
- Tabela de anti-padrões a evitar

> Aplica os 4 failure modes (§3b) e escala via QUESTION TOOL se a task estourar o budget.

**O que NÃO faz**:

- Nunca executa comandos git de escrita
- Nunca modifica arquivos fora do escopo da task

### 2.4 code-review (Revisor)

**O que faz**: Revisa diff, roda quality checks (auto-detect para Python/Node/Makefile),
verifica conclusão de TODOs no backlog, compara plano vs. implementação.

**Novas capacidades (commit `825294a`, 20/08/2026)**:

- Persona Senior Reviewer com rigor técnico
- Structured findings com severidade formal (Critical/High/Medium/Low)
- Context gathering além do diff (5 steps)
- Security scan dedicado (OWASP Top 10)
- Source of truth discipline (plano como referência de aceitação)
- Formato no-findings: Findings / Residual Risks / Gaps
- Checks por framework (Python, Node.js, Shell, Docker)
- Depth tiers: Basic / Standard / Comprehensive
- Output contract com 3 vereditos (Aprovado / Aprovação condicional / Precisa de ajustes)
- Tabela de 10 anti-padrões do reviewer

> Escolhe o tier pelo tamanho do diff e opera em modo re-review a partir da 2ª tentativa.

**O que NÃO faz**:

- Nunca modifica código
- Nunca faz commit

### 2.5 git-commit (Gestor Git)

**O que faz**: Cria commits semânticos (em inglês), gerencia branches, push, merge,
cleanup de branches stale.

**Novas capacidades (commit `5a1bf2b`, 21/08/2026)**:

- Tipos Conventional Commits completos (+style, perf, build, ci, revert)
- Regra 50/72 e modo imperativo nas mensagens
- Staging strategy: `git add -p` com fallback não-interativo
- Atomic commits (sem `git add -A`)
- Validação pré-commit: secrets, .env, build artifacts
- Formato completo de mensagem (body/footer via heredoc)
- Breaking change detection (`!` + footer BREAKING CHANGE)
- Scope auto-detection
- Convenção Co-Authored-By
- Multi-commit workflow
- Output contract para integração com task-build

**O que NÃO faz**:

- Nunca modifica código fonte ou testes (`edit: "deny"` — a chave é umbrella e cobre `write` e `apply_patch`)
- Nunca roda quality checks

> **Idioma**: O `git-commit.md` tem frontmatter em inglês porque as
> mensagens de commit devem ser em inglês (convenção `feat:`, `fix:`, etc.).
> O `description` no frontmatter `.md` está em PT-BR.

## 3. Fluxo de Orquestração

### 3.1 Fluxo Completo (task-build)

```mermaid
graph TD
    A[Usuário: tarefa] --> B[task-build]
    B --> B0[Ler AGENTS.md]
    B0 --> B0b[Iniciar contadores]
    B0b --> B1{Plano existente?}
    B1 -->|Sim| E[Apresentar ao usuário]
    B1 -->|Não| D[task-planner]
    D --> D2[code-review: revisar plano (carrega plan-reviewer)]
    D2 -->|Aprovado| D4{Gate pós-revisão}
    D2 -->|Rejeitado| D4
    D4 -->|Aprovado| E[Apresentar ao usuário]
    D4 -->|Refinamento| D
    E -->|Aprovado| F[git-commit: criar branch]
    E -->|Refinamento| D
    F --> G0[Gate de tamanho 6-pre]
    G0 -->|Dentro do budget| G[Para cada task]
    G0 -->|Estourou budget| D
    G --> H[dev: implementar]
    H --> I[code-review: revisar]
    I -->|Aprovado| J[Próxima task]
    I -->|Ajustes| H
    I -->|3 tentativas| K[QUESTION TOOL]
    J --> L[Todas tasks OK]
    L --> I6e[code-review: revisão consolidada]
    I6e -->|Aprovado| M[git-commit: commit + merge]
    I6e -->|Ajustes| H
    M --> N[Relatório final]
```

### 3.2 Fluxo Simples (sem task-build)

```text
1. dev → entender contexto + implementar
2. git-commit → branch + commit + cleanup
```

### 3.3 Fluxo de Revisão

```text
1. code-review → analisar mudanças
2. dev → aplicar feedback
3. git-commit → commitar fixes
```

## 4. Configuração do Sistema

### 4.1 Estrutura de Diretórios — Modelo Global + Local

**GLOBAL** (em `opencode_termux/`, acessível via symlink `~/.config/opencode/`):

```text
opencode_termux/.config/opencode/
├── opencode.jsonc               ← config global
├── package.json                 ← dependências de skills
├── skills/                      ← 50 skills (composição abaixo)
└── agents/                      ← 5 agentes
    ├── task-build.md
    ├── task-planner.md
    ├── dev.md
    ├── code-review.md
    └── git-commit.md
```

> **Composição das 50 skills**: 24 globais + 14 do
> [obra/superpowers](https://github.com/obra/superpowers): `brainstorming`,
> `dispatching-parallel-agents`, `executing-plans`, `finishing-a-development-branch`,
> `receiving-code-review`, `requesting-code-review`, `subagent-driven-development`,
> `systematic-debugging`, `test-driven-development`, `using-git-worktrees`,
> `using-superpowers`, `verification-before-completion`, `writing-plans`, `writing-skills`
>
> - 10 upstream + 2 unificadas.

| Skill | Categoria | Origem | Uso |
| ------- | ----------- | -------- | ----- |
| `plan-reviewer` | workflow | global | Revisão de planos antes de implementação |

**LOCAL** (em cada projeto):

```text
projeto/
├── opencode.json                ← config do projeto (MÍNIMO: skills.paths + permission.skill)
├── AGENTS.md                    ← convenções específicas do projeto
├── .opencode/plans/             ← planos gerados pelo task-planner
├── docs/PROJECT_BACKLOG_*.md    ← backlog com checkboxes e timestamps
└── README.md
```

### 4.2 Setup em Device Novo

O symlink `~/.config/opencode/` é criado pelo `scripts/setup.sh`:

```bash
git clone <url> opencode_termux
cd opencode_termux
bash scripts/setup.sh          # cria symlink + instala deps npm
source shell/aliases.sh        # ou adicionar ao ~/.bashrc
cp .env.example .env           # e editar
```

O `setup.sh`:

1. Faz backup de `~/.config/opencode/` existente (se não for symlink)
2. Cria symlink: `~/.config/opencode/` → `opencode_termux/.config/opencode/`
3. Instala dependências npm do `.config/opencode/`

### 4.3 opencode.json — Campos Essenciais

- `skills.paths`: onde buscar skills
- `permission.skill`: quais skills são permitidas
- Agentes definidos em markdown em `.config/opencode/agents/` (auto-descobertos)
- Frontmatter YAML: `description`, `mode`, `hidden`, `color`, `temperature`, `permission`
- Permissões no frontmatter: bash (patterns), read, glob, grep, edit, write, question, skill
- NOTA: `permission.task` NÃO funciona no frontmatter .md — ver seção 9.6.3
- `hidden: false` para todos os agentes (visíveis no TUI)
- Cores: task-build=blue, task-planner=green, dev=orange, code-review=purple, git-commit=gray

### 4.4 Arquitetura de Config — Por que Symlink?

O modelo usa um symlink `~/.config/opencode/` → `opencode_termux/.config/opencode/`
para compartilhar agentes e skills entre TODOS os projetos.

**Por que symlink (não cópia)?**

- **Atualização centralizada**: atualizar `opencode_termux` atualiza TODOS os projetos
- **Consistência**: todos os projetos usam as mesmas versões de agentes e skills
- **Economia de espaço**: uma única cópia de 50 skills + 5 agentes

**O que cada projeto mantém LOCALMENTE:**

- `opencode.json`: permissões e config do projeto (MÍNIMO: skills.paths + permission.skill). Agentes definidos em markdown em `.config/opencode/agents/`.
- `AGENTS.md`: convenções, gotchas, e workflow do projeto
- `.opencode/plans/`: planos de implementação
- `docs/PROJECT_BACKLOG_*.md`: backlog de tasks

> **NUNCA copie** prompts `.md` dos agentes ou diretórios de skills para o projeto.
> Eles já estão disponíveis via symlink `~/.config/opencode/`.

### 4.5 Como Adicionar Skills a um Projeto

Quando configurar a orquestração em um projeto novo, siga estes passos para garantir que todas as skills necessárias estejam disponíveis:

#### Passo 1: Ler o diretório de skills disponíveis

```bash
ls ~/.config/opencode/skills/
```

Isso lista todas as 50 skills disponíveis via symlink global.

#### Passo 2: Identificar skills obrigatórias para o projeto

Cada agente tem skills obrigatórias. Verifique quais seu projeto precisa:

| Agente | Skills Obrigatórias |
| -------- | --------------------- |
| `task-build` | `executing-plans`, `plan-reviewer` |
| `task-planner` | `spec-driven-development`, `executing-plans` |
| `dev` | `executing-plans`, `systematic-debugging` |
| `code-review` | `api-security-best-practices`, `staff-engineer-review`, `code-reviewer`, `agent-restrictions` |

#### Passo 3: Adicionar skills ao opencode.json do projeto

No `opencode.json` do projeto, adicione as skills necessárias na seção `permission.skill`:

```json
{
  "permission": {
    "skill": {
      "executing-plans": "allow",
      "plan-reviewer": "allow",
      "systematic-debugging": "allow",
      "spec-driven-development": "allow",
      "api-security-best-practices": "allow",
      "staff-engineer-review": "allow",
      "code-reviewer": "allow",
      "agent-restrictions": "allow"
    }
  }
}
```

#### Passo 4: Adicionar skills dinâmicas (opcional)

Para projetos que precisam de skills adicionais (ex: `frontend-complete`, `python-pro`, `fastapi-expert`), adicione-as também:

```json
{
  "permission": {
    "skill": {
      "executing-plans": "allow",
      "plan-reviewer": "allow",
      "frontend-complete": "allow",
      "python-pro": "allow"
    }
  }
}
```

#### Passo 5: Verificar skills disponíveis

```bash
# Listar todas as skills
ls ~/.config/opencode/skills/

# Verificar se uma skill específica existe
ls ~/.config/opencode/skills/ | grep -i "frontend"
```

> **IMPORTANTE**: Não copie skills para o projeto. Elas já estão disponíveis
> via symlink `~/.config/opencode/`. Apenas declare-as no `opencode.json`.

## 5. Permissões e permission.task

### 5.1 Controle de delegação entre agentes

O OpenCode 1.18.2 usa `permission.task` para controlar quais subagentes um
agente pode invocar via Task tool. Isso substitui o `rbac` custom usado
anteriormente.

**Formato**:

```yaml
permission:
  task: []  # array vazio = não pode chamar ninguém
```

Regras são avaliadas em ordem; a última regra matching vence.

### 5.2 Quem pode chamar quem

| Agente | `permission.task` | Pode chamar |
| -------- | ------------------- | ------------- |
| `task-build` (primary) | Não definido | Todos os subagentes (padrão) |
| `task-planner` (subagent) | `[]` | Ninguém |
| `dev` (subagent) | `[]` | Ninguém |
| `code-review` (subagent) | `[]` | Ninguém |
| `git-commit` (subagent) | `[]` | Ninguém |

> **⚠️ WARN**: `permission.task` funciona apenas no `opencode.json`, NÃO no frontmatter .md.
> No **OpenCode 1.18.2**, subagentes são isolados por padrão (`subagent_depth=0`) —
> não precisam de `permission.task: []` para não chamarem outros subagentes.
> `permission.task` no JSON ainda funciona para controle granular quando necessário.

### 5.3 Regras de Permissão (quem pode chamar quem)

- agentes `primary` (ex: `task-build`) não precisam de `permission.task` —
  podem chamar todos os subagentes por padrão.
- agentes `subagent` têm `task: []` — não podem chamar ninguém.
- Usuário sempre pode invocar qualquer subagente via `@mention`,
  independente de `permission.task`.

> **⚠️ Nota**: `permission.task` funciona apenas no `opencode.json`, NÃO no frontmatter .md.
> Ver seção 9.6.3 para detalhes.
>
> **Novo no 1.18.2**: Subagentes não podem mais lançar subagentes aninhados por padrão.
> A configuração `subagent_depth=0` (default) impede que subagentes chamem outros
> subagentes. Para permitir, configure `subagent_depth` no `opencode.json` do projeto.
>
> **Sintaxe**: `permission.task` aceita um objeto com padrões glob para
> controle granular:
>
> ```json
> "permission": {
>   "task": {
>     "*": "deny",
>     "code-review": "allow"
>   }
> }
> ```
>
> No nosso caso, usamos `task: []` (array vazio) para bloquear tudo.

### 5.4 Gotchas

- `permission.task: []` significa "nenhum subagente permitido"
- Se `permission.task` não for definido, o agente pode chamar TODOS
  (padrão para agentes primários)
- O `rbac` custom antigo foi removido — usar `permission.task`
- Cores dos agentes no TUI: `task-build`=blue, `task-planner`=green,
  `dev`=orange, `code-review`=purple, `git-commit`=gray

> **⚠️ Nota**: As regras acima valem para `permission.task` em `opencode.json`.
> No frontmatter .md, `permission.task` é ignorado pelo parser do OpenCode 1.18.2 (ver 9.6.3).

## 6. Mecanismos de Robustez

### 6.0 Budget de Granulação

Toda task do plano precisa caber **dentro de todos** estes limites:

| Dimensão | Limite |
| ---------- | -------- |
| Linhas de código novas/alteradas | ≤ 400 |
| Bullets de acceptance | ≤ 8 |
| Arquivos | ≤ 1 novo + ≤ 3 alterados |
| Tempo de implementação | ≤ 10 min |
| Bloco `Verification` | ≤ 40 linhas e ≤ 5 gates executáveis |
| Funções/rotinas novas | ≤ 10 |

**Budget canônico (6 dimensões)**: ≤400 linhas de código · ≤8 bullets de acceptance · ≤1 arquivo novo + ≤3 alterados · ≤10 min de implementação · Verification ≤40 linhas e ≤5 gates · ≤10 funções novas

**O que é um gate**: uma asserção executável dentro do bloco `Run`, identificada por marcador canônico
`- **Gate N:**` (ou `OK [N]` na saída). Contar os marcadores `- **Gate N:**` do bloco `Run`.

**Por que linhas e não arquivos**: uma task pode mexer em **1 arquivo** e ainda assim ser gigante
(ex.: um launcher de 1180 linhas). Contagem de arquivos não captura tamanho — o budget de linhas é
o que protege.

**Regra do "2× do budget"**: vale apenas para planos com **≥4 tasks** — nenhuma task pode exceder 2×
o budget por task (≤800 linhas, ≤16 acceptance criteria, ≤10 gates). Planos com **<4 tasks** são
isentos — um plano de 1 task não é falha de decomposição.

**Onde o budget é aplicado** (3 gates, em ordem):

| Gate | Agente | O que faz quando estoura |
| ------ | -------- | -------------------------- |
| **task-planner §6c — auto-avaliação** | `task-planner` | Decompor a task antes de salvar o plano (Critério 4 — Granularidade) |
| **Itens 8 e 9 do checklist** | `plan-reviewer` | `[REJECT]` — task acima do budget é blocker de execução |
| **Step 6-pre** | `task-build` | NÃO delegar ao `dev`; delegar ao `task-planner` para decompor; se não der, QUESTION TOOL |

**Custo real de ignorar o budget** (medido no incidente de 16/11/2026: a task tinha 21 bullets de
acceptance, 16 gates e 1180 linhas): consumiu **11 rodadas de code review** e ~66 achados, com
severidade decrescente (Critical → Low) mas custo constante. O orçamento global de 20 tentativas
foi estourado (~27) sem escalada. A task consumiu o orçamento de review do build inteiro.

**Regra do `dev`**: se a implementação exigir estourar o budget, o `dev` **para e escala** via
QUESTION TOOL (header `"Task acima do budget de granulação"`) em vez de implementar assim mesmo.

### 6.1 Circuit Breaker

Se 3+ tasks consecutivas receberem veredito "Precisa de ajustes" do code-review:

- Transição para estado **HALF_OPEN** com recovery timeout de 30s
- Retry 1x com prompt modificado (instruir dev a usar abordagem diferente)
- Se retry em HALF_OPEN for bem-sucedido → circuit breaker FECHA (volta ao normal)
- Se retry em HALF_OPEN falhar → circuit breaker reabre (QUESTION TOOL novamente)
- **Limite**: Máximo 2 ciclos HALF_OPEN → se falhar novamente, "Parar build" automático (sem QUESTION TOOL)

### 6.2 State Hashing (Detecção de Loops)

Após cada tentativa de dev + code-review:

1. Gerar hash do output do dev (100 chars do resumo + arquivos alterados)
2. Comparar com hash da tentativa anterior
3. Se idêntico 3 vezes → transição para **HALF_OPEN** com recovery timeout de 30s
   - Retry 1x com prompt modificado (instruir dev a usar abordagem diferente)
   - Se retry em HALF_OPEN for bem-sucedido → circuit breaker FECHA
   - Se retry em HALF_OPEN falhar → reabre (QUESTION TOOL novamente)
   - **Limite**: Máximo 2 ciclos HALF_OPEN → se falhar novamente, "Parar build" automático

### 6.3 Crash Recovery

Se agent crashar (timeout/erro API):

1. Retry 1x automático com o mesmo prompt
2. Se falhar → salvar checkpoint expandido com campos:
   - `task_id`, `tentativa`, `output_partial`, `hash_ciclo`, `retries_contador`, `branch`, `timestamp`
   - **resumivel**: true/false — indica se a task pode ser retomada
   - **proximo_passo**: qual step do workflow retomar (6a, 6b, etc.)
   - **contexto_necessario**: dados que o agente precisa ao retomar (branch, plano, task_id)
3. QUESTION TOOL → continuação via task_id em sessão futura

**Distinção entre Checkpoint e Dead Letter Queue**:

- **Checkpoint** = recuperação intermediária — permite retomar task interrompida (schema com `resumivel`, `proximo_passo`, `contexto_necessario`)
- **Dead Letter Queue** = falha permanente — registro para análise futura (schema distinto com `Agente`, `Plano`, `Erro`)

### 6.4 Orçamento Global

- **ORÇAMENTO_GLOBAL:** 20 tentativas (ciclos dev→review) no total do build. Planner, branch e commit são delegações e não consomem o orçamento.
- **Aritmética**: um plano de N tasks consome N tentativas no caminho feliz (1 ciclo dev→review por task) + 1 por retry.
- **Contador**: `TENTATIVAS_GLOBAL`, inicializado no step 0b do `task-build` e incrementado **antes de
  cada ciclo dev→review** (1 task = 1 tentativa por ciclo)
- **Delegações**: `DELEGACOES_GLOBAL`, inicializado no step 0b e incrementado **antes de cada
  delegação** (task-planner, dev, code-review, git-commit) — exibido no log, fora do orçamento
- **Checagem**: o `task-build` verifica o contador **antes de cada ciclo dev→review**
- **Ao atingir 20** → QUESTION TOOL ("Aprovar entregas parciais" / "Parar build")
- **Nunca ultrapassar 20 sem escalar.** Um build que estoura o orçamento silenciosamente é um bug de
  orquestração, não uma task difícil.
- O contador aparece no log de cada delegação (`[HH:MM] dev → task 2/5 (tentativa 1, global 7) → OK`;
  planner/branch/commit usam `global {N} (delegação)`) e no relatório final
  (`Tentativas globais: {N}/20`)

### 6.5 Timeouts

| Agente | Timeout | Ação |
| -------- | --------- | ------ |
| `task-planner` | 5 min | QUESTION TOOL |
| `plan-reviewer` | 3 min | Retry 1x → QUESTION TOOL |
| `dev` | 10 min/task | QUESTION TOOL |
| `code-review (plano)` | 10 min | QUESTION TOOL |
| `code-review (código)` | 5 min | QUESTION TOOL |
| `git-commit` | 5 min | Retry 1x → reportar |

> **O timeout do `dev` é um cap verificável** — tempo contínuo da task, não por arquivo. Ao estourar,
> o `dev` reporta `"Bloqueado — timeout"` com o progresso parcial (o que foi implementado, o que falta,
> o que já foi verificado) em vez de continuar silenciosamente.

### 6.6 Modo Re-Review (escopo por tentativa)

O `code-review` opera em 2 modos, conforme o `task-build` passe o escopo no prompt. O contrato é a
linha `ESCOPO DESTA REVISÃO: modo={MODO} · task={TASK_N} · tentativa={TENTATIVA}`, seguida da linha
`Achados da tentativa anterior: {LISTA_FINDINGS_ANTERIORES}`:

| Tentativa | Modo | O que revisar | Achados novos |
| ----------- | ------ | --------------- | ---------------- |
| **1ª** | **Adversarial completo** (`modo=completo`) | Todos os checks, leitura integral do diff | Todos (Critical/High/Medium/Low) |
| **2ª+** | **Escopado** (`modo=escopado`) | (a) achados anteriores corrigidos · (b) regressão nas linhas alteradas · (c) acceptance atendido | **Só Critical/High** bloqueiam; Medium/Low vão para "Observações" |

**Passos obrigatórios em modo escopado**: 1 (skills), 4 (plano vs execução), 5 (quality checks),
5b (security scan). O step 3 (contexto além do diff) fica restrito às linhas alteradas.

**Por que**: uma passada adversarial completa a cada rodada sobre um arquivo grande é um **gerador de
achados**, não um filtro — consome o orçamento de review sem valor proporcional. O re-review escopado
corta o custo sem perder a garantia de que os achados anteriores foram corrigidos.

**Regra**: na 2ª tentativa em diante, o revisor **não relê o arquivo inteiro** como se fosse a 1ª revisão.

**Veredito**: em modo escopado, achados listados em "Observações" **não** alteram o veredito —
permanece "Aprovado".

## 7. Logging e Auditoria

### 7.1 Structured Logging (JSON)

Cada delegação gera um log JSON:

```json
{
  "timestamp": "2026-06-22T14:30:00Z",
  "agent": "dev",
  "task_id": "1/3",
  "input_summary": "Implementar autenticação JWT",
  "output_summary": "3 arquivos alterados, auth implementado",
  "duration_ms": 15000,
  "status": "ok",
  "tentativa": 1,
  "tentativas_global": 7,
  "trace_id": "build-20260622-001-task-1"
}
```

Campos obrigatórios: `timestamp`, `agent`, `task_id`, `input_summary`,
`output_summary`, `duration_ms`, `status`, `tentativa`, `tentativas_global`,
`trace_id`.

### 7.2 Audit Trail

Log imutável (append-only) de todas as ações:

```text
[2026-06-22T14:30:00Z] task-build → delegou para dev (task 1/3) → ok [global 1]
[2026-06-22T14:30:15Z] dev → implementou auth JWT → ok (15s) [tentativa 1, global 1]
[2026-06-22T14:30:20Z] task-build → delegou para code-review (task 1/3) → ok [global 1]
[2026-06-22T14:30:25Z] code-review → revisou task 1/3 → "Aprovado" (5s) [tentativa 1, global 1]
```

### 7.3 Quando usar cada formato

| Formato | Quando usar | Uso |
| --------- | ------------- | ----- |
| **Structured Logging (JSON)** | Cada delegação de task-build | Rastreabilidade automatizada, debugging, métricas |
| **Audit Trail** | Visão humana do pipeline | Relatório final, compliance, revisão pós-mortem |
| **Debug (texto simples)** | Step 8 do relatório | Formato compacto para o usuário final |

**Regra**: task-build SEMPRE gera os 3 formatos. Subagentes NÃO geram logs (apenas retornam resultado para task-build logar).

## 8. Templates Prontos

### 8.1 Template opencode.json (mínimo funcional)

```json
{
  "$schema": "https://opencode.ai/config.json",
  "skills": {
    "paths": [".config/opencode/skills"]
  },
  "permission": {
    "skill": {
      "executing-plans": "allow",
      "systematic-debugging": "allow",
      "spec-driven-development": "allow",
      "api-security-best-practices": "allow",
      "staff-engineer-review": "allow",
      "code-reviewer": "allow"
    }
  }
}
```

> **NOTA**: Este é o MÍNIMO necessário. Agentes são resolvidos via symlink global
> `~/.config/opencode/` — NÃO re-declare os 5 agentes no `opencode.json` do projeto.
> Se precisar de permissões customizadas de agente, adicione a seção `"agent"` apenas
> para sobrescrever configurações globais.

### 8.2 Template de Agente Subagent

```markdown
---
description: {descrição curta}
mode: subagent
hidden: false
color: {cor}
temperature: 0.2
permission:
  bash:
    "*": allow
    {comandos proibidos}: deny
  read: allow
  edit: deny
  question: allow
  skill: allow
---

> **NOTA**: `permission.task` NÃO é suportado no frontmatter .md — ver seção 9.6.3.

# {Nome} Agent

{O que faz}. **Triangula** {A} × {B} × {C}.

## Workflow

### 1. Carregar skills obrigatórias
Sempre carregar: {skill1}, {skill2}.

### 2. Carregar skills dinâmicas (varredura automática)
Listar TODAS as skills instaladas nos diretórios:
- `~/.config/opencode/skills/`
- `.opencode/skills/`

### 3. {Workflow específico}
...

### N. Relatório (português)
```

### 8.3 Template de Plano Simples (1-2 arquivos)

```markdown
# Plano: {tarefa}

## Objetivo
{O que será feito}

## Tasks
- [ ] {task}
  - Acceptance: {critério Given/When/Then}
  - Files: {arquivos}
  - Estimativa: ~{N} linhas · {N} bullets · {N} gates · ~{N} min
  - Verification:
    - Run: {comando}
    - Expected: {resultado}

## Verificação
{Como confirmar que funcionou}
```

### 8.4 Template de Plano Complexo (6+ arquivos)

```markdown
# Plano: {tarefa}

## Objetivo
## Escopo
- Dentro: {o que será feito}
- Fora: {o que NÃO será feito}

## Assumptions
## Dependências
- Pré-requisitos: {o que precisa existir}
- Ordem: {sequência de implementação}

## Tasks
- [ ] {task}
  - Acceptance: {critério Given/When/Then}
  - Files: {arquivos}
  - Estimativa: ~{N} linhas · {N} bullets · {N} gates · ~{N} min
  - Verification:
    - Run: {comando}
    - Expected: {resultado}

## Riscos
- {Risco} → {Mitigação}

## Ordem de Implementação
## Verificação Final
```

### 8.5 Template de Backlog

```markdown
# Backlog — {Projeto}

## Fase 1: MVP

- [ ] **TODO-B-01:** Criar estrutura do projeto — Backend
- [ ] **TODO-F-01:** Implementar interface de login — Frontend
- [ ] **TODO-SEC-01:** Configurar autenticação JWT — Segurança

## Fase 2: Features

- [ ] **TODO-UX-01:** Design do dashboard — UX
- [ ] **TODO-I-01:** Integração com API externa — Integração
```

Formato de conclusão:

```text
- [x] **TODO-B-01:** Criar estrutura do projeto – Concluído em [23/06/2026:14:30]
```

> **IMPORTANTE**: O timestamp deve ser gerado via `date '+%d/%m/%Y:%H:%M'` —
> nunca digitado manualmente.

### 8.6 Template de AGENTS.md (para Projetos Alvo)

O template completo para criação de `AGENTS.md` em projetos alvo está disponível em [`docs/AGENTS_TEMPLATE.md`](AGENTS_TEMPLATE.md).

**Resumo do template**:

- Cabeçalho com nome e descrição do projeto
- Estrutura de diretórios do projeto
- Lista de skills e subagentes disponíveis (5 agentes + 50 skills via symlink)
- Convenções do projeto (código, quality checks, commits, testes, branches, backlog)
- Workflow de orquestração (qual agente usar, padrões, regras de delegação)
- Anti-padrões e gotchas específicas do projeto
- Comandos úteis e leitura recomendada

**Uso**: Copie o template para `AGENTS.md` na raiz do projeto e preencha todos os `{PLACEHOLDERS}`. Consulte também `docs/SESSION_CONTEXT_20260618.md` para contexto da sessão de criação.

## 9. Gotchas e Práticas Recomendadas

### 9.1 Erros Comuns

| Problema | Solução |
| ---------- | --------- |
| `rbac` custom removido | `permission.task` funciona apenas no `opencode.json`, NÃO no frontmatter .md — ver seção 9.6.3 |
| Agent editando código sendo que shouldn't | Verificar `edit: "deny"` no frontmatter .md |
| Git commit sem branch feature | task-build cria branch antes do pipeline |
| Review não roda quality checks | code-review auto-detecta stack (Python/Node/Makefile) |
| Plano sem gate de aprovação | plan-reviewer revisa + QUESTION TOOL obrigatório após plano |
| Timestamp manual errado | Usar `date '+%d/%m/%Y:%H:%M'` — nunca digitar |
| task-build editando código | Nunca — delegar para dev |
| Skills dinâmicas não carregadas | Varredura automática em `~/.config/opencode/skills/` |
| Indirect file editing via bash | Usar padrões de negação no frontmatter .md (sed, python -c, etc.) + lista explícita nos prompts |
| YAML frontmatter mal formatado quebra o parser | Ver seção 9.6 — hex colors, `*` alias, `permission.task`, validação, delimitadores |

### 9.2 Anti-padrões

> **Nota**: O template `AGENTS_TEMPLATE.md` referencia esta lista para anti-padrões gerais.
> Projetos individuais podem adicionar anti-padrões específicos no próprio AGENTS.md.

- ❌ **Pular explore** → implementar sem entender contexto causa erros
- ❌ **Não usar skill** → re-inventar wheel quando skill já resolve
- ❌ **Commitar sem review** → code quality degrada
- ❌ **Assumir flags** → sempre confirmar na doc local antes de modificar scripts
- ❌ **Não verificar versão** → `cloudflared version`, `proot-distro list` contra doc local

### 9.3 Checklist de Setup (Projeto Novo)

- [ ] Verificar symlink: `ls -la ~/.config/opencode/` (deve apontar para opencode_termux)
- [ ] Criar `opencode.json` local a partir do template (8.1) — MÍNIMO: skills.paths + permission.skill
- [ ] Criar `AGENTS.md` do projeto a partir do template (8.6) — convenções locais
- [ ] Criar `.opencode/plans/` (opcional, para planos do task-planner)
- [ ] Verificar permissões com `opencode debug agent <name>`
- [ ] Testar pipeline com tarefa simples

### 9.4 task-build nunca edita arquivos

task-build é um orquestrador puro. Mesmo para tarefas de documentação,
task-build delega a edição para `dev`. Se precisar modificar um arquivo
durante o pipeline, delegar: `task(subagent_type="dev", ...)`.

**Isso inclui métodos indiretos**: sed, awk, python -c, node -e, tee, echo redirect, cp, mv, install, patch, git checkout -b*
Todos estão bloqueados por padrões de negação no frontmatter `.md`.

### 9.5 Proibições de Edição Indireta

**Problema**: Instruções de prompt dizendo "NUNCA editar" não são suficientes.
Agentes podem usar métodos alternativos (sed, python -c, tee) para modificar arquivos.

**Solução**: Duas camadas de proteção:

1. **Prompt instructions**: Lista explícita de métodos proibidos nos prompts dos agentes
2. **Permission system**: Padrões de negação no frontmatter `.md` que bloqueiam comandos específicos

**Métodos bloqueados para `task-build` e `task-planner`**:

- `sed` / `awk` — edição via regex em shell
- `python -c` / `python3 -c` — edição via Python inline
- `node -e` — edição via Node.js inline
- `tee` — redirecionamento de saída para arquivos
- `ruby -e` / `perl -e` — edição via outras linguagens inline
- `cp` / `mv` — substituição de arquivos inteiros
- `install` — instalação de pacotes/modificação do filesystem
- `patch` — aplicação de patches
- `git checkout -b*` — criação de branch (delegado para git-commit)

**Exceção**: `task-planner` pode salvar planos em `.opencode/plans/` (via `edit` com allow por caminho — a chave `edit` é umbrella e cobre `write` e `apply_patch`; regras `write:` no frontmatter não são consultadas na autorização).

**Limitação conhecida**: Redirecionamento shell (`echo "content" > file`,
`cat file1 > file2`) é difícil de bloquear via pattern matching no frontmatter .md.
A camada de prompt instructions cobre isso, mas a camada de permissão não.
Agentes ainda podem usar `echo "content" > file` mesmo com deny patterns.

**Verificação**: Usar `opencode debug agent <name>` para verificar permissões aplicadas.

### 9.6 YAML Frontmatter Gotchas

> **Lição aprendida em 15/07/2026**: Edição manual dos frontmatters dos agentes
> causou quebras no OpenCode 1.18.1. Estas são as armadilhas conhecidas.

#### 9.6.1 Hex colors precisam de aspas

| Correto | Incorreto | Problema |
| --------- | ----------- | ---------- |
| `color: "#FFA500"` | `color: #FFA500` | `#` é início de comentário YAML — valor fica null |

**Regra**: Qualquer cor hex DEVE estar entre aspas duplas: `color: "#HEXCODE"`.
Cores nomeadas (purple, orange, gray, etc.) não precisam de aspas.

#### 9.6.2 `*` é alias YAML — usar aspas na chave

| Correto | Incorreto | Problema |
| --------- | ----------- | ---------- |
| `"*": allow` | `*: allow` | YAML tenta resolver como alias de referência |

**Regra**: Chaves com `*` DEVEM ter aspas: `"*": allow`, `"git add *": deny`.

#### 9.6.3 `permission.task` NÃO funciona no frontmatter .md

| Campo | Suportado no frontmatter .md | Suportado no opencode.json |
| ------- | :---: | :---: |
| `permission.bash` | ✅ Sim | ✅ Sim |
| `permission.read` | ✅ Sim | ✅ Sim |
| `permission.edit` | ✅ Sim | ✅ Sim |
| `permission.write` | ✅ Sim | ✅ Sim |
| `permission.skill` | ✅ Sim | ✅ Sim |
| `permission.question` | ✅ Sim | ✅ Sim |
| **`permission.task`** | **❌ Não** | **✅ Sim** |

**Problema**: O parser YAML do OpenCode 1.18.2 ignora `task` dentro de `permission:` no frontmatter .md.

**Workaround**: Configurar `permission.task` no `opencode.json` do projeto (seção `"agent"`),
não no frontmatter .md. Ou aceitar que subagentes podem chamar outros subagentes.

> **NOTA para 1.18.2**: Com a atualização para OpenCode 1.18.2, subagentes são
> isolados por padrão (`subagent_depth=0`). O workaround acima é menos crítico
> agora, mas `permission.task` no `opencode.json` ainda funciona para controle
> granular quando necessário.

#### 9.6.4 Validar YAML antes de aplicar

Sempre validar o frontmatter YAML após edição manual:

```bash
# Validar frontmatter de um agente específico
python3 -c "
import yaml
content = open('.config/opencode/agents/arquivo.md').read()
fm = content.split('---')[1]
yaml.safe_load(fm)
print('YAML válido')
"

# Validar TODOS os agentes de uma vez
for f in .config/opencode/agents/*.md; do
  python3 -c "
import yaml
content = open('$f').read()
fm = content.split('---')[1]
yaml.safe_load(fm)
print('$f: OK')
" 2>&1 || echo "$f: FALHA"
done
```

**Alternativa**: `opencode debug agent <nome>` para verificar parsing pelo OpenCode.

#### 9.6.5 Delimitadores `---` no body do markdown

| Correto | Incorreto | Problema |
| --------- | ----------- | ---------- |
| `### Seção` | `---` (isolado no body) | Parsers YAML ingênuos interpretam como fim do frontmatter |

**Regra**: O body do markdown NÃO deve conter `---` isolados como separadores de seção.
Usar `###` ou `####` em vez disso. O parser do OpenCode é robusto, mas parsers YAML
genéricos (como `python3 -c "import yaml; ..."`) podem falhar.

## 10. Melhorias Recentes

Melhorias recentes incluem: git delegado, permission.task, quality checks agnósticos, state hashing, circuit breaker, orçamento global, crash recovery, structured logging, audit trail, skills do obra/superpowers, plan-reviewer para revisão de planos, steps 4b/4c (revisão + gate), timeouts padronizados por agente, subagent_depth.

- **Lote de consistência dos prompts (17/11/2026)**: budget de granulação multi-dimensional (6 dimensões) como critério de roteamento e gate 6-pre no `task-build`, re-review escopado por tentativa, contadores operacionais de tentativas/delegações, failure modes (posse, ordem de efeitos, modo do arquivo, comportamento real da CLI) no `dev`.

### Reforço dos prompts dos agentes (19–21/08/2026)

Cinco rodadas de melhorias nos prompts dos 5 agentes (~870 linhas adicionadas),
uma por agente, em ordem cronológica:

| Data | Commit | Agente | Rodada de melhorias |
| ------ | -------- | -------- | --------------------- |
| 19/08/2026 | `58fc4ea` | `task-build` | 10 melhorias no workflow: retry policy com backoff exponencial + jitter, output contracts, routing table, context budgeting, branch-only delegation guard |
| 19/08/2026 | `609d579` | `dev` | 12 melhorias de prompt engineering: decomposição pré-análise, stop conditions, escalation ladder, timeout policy, context budget |
| 20/08/2026 | `68e2b11` | `task-planner` | Templates estruturados, framework de risco, checkpoints, anti-padrões |
| 20/08/2026 | `825294a` | `code-review` | Melhorias baseadas em pesquisa 2025–2026: severidade formal, security scan OWASP Top 10, depth tiers |
| 21/08/2026 | `5a1bf2b` | `git-commit` | Best practices da comunidade: Conventional Commits completos, regra 50/72, atomic commits |

> Detalhes por agente nas seções 2.1–2.5. As seções 6.1–6.3 (circuit breaker,
> state hashing, crash recovery) já haviam sido atualizadas no commit `58fc4ea`.

## 11. Referências

### 11.1 Arquivos do Sistema

| Arquivo | Descrição |
| --------- | ----------- |
| `.config/opencode/agents/task-build.md` | Prompt do orquestrador |
| `.config/opencode/agents/task-planner.md` | Prompt do planejador |
| `.config/opencode/agents/dev.md` | Prompt do implementador |
| `.config/opencode/agents/code-review.md` | Prompt do revisor |
| `.config/opencode/agents/git-commit.md` | Prompt do gestor git |
| `opencode.json` | Config do projeto (permissões) |
| `AGENTS.md` | Overview do repositório |

### 11.2 Skills Relevantes

| Skill | Usado por |
| ------- | ----------- |
| `executing-plans` | task-build, task-planner, dev |
| `systematic-debugging` | dev |
| `verification-before-completion` | dev |
| `spec-driven-development` | task-planner |
| `plan-reviewer` | task-build (revisão de plano) |
| `api-security-best-practices` | code-review |
| `staff-engineer-review` | code-review |
| `code-reviewer` | code-review |
| `agent-restrictions` | code-review |

### 11.3 Skills de Workflow

Skills que orquestram fluxos de trabalho:

| Skill | Descrição | Uso |
| ------- | ----------- | ----- |
| `executing-plans` | Executa planos existentes | Pipeline de implementação |
| `plan-reviewer` | Revisa planos antes de implementação | Gate de qualidade |
| `spec-driven-development` | Cria specs antes de código | Projetos novos |
| `writing-plans` | Escrita de planos | Planejamento |
| `subagent-driven-development` | Desenvolvimento com subagentes | Multi-agent |
| `requesting-code-review` | Solicita review | Pré-merge |
| `receiving-code-review` | Processa feedback de review | Pós-review |
| `finishing-a-development-branch` | Finaliza branch | Pós-implementação |
| `using-git-worktrees` | Isolamento de branch | Desenvolvimento |
| `verification-before-completion` | Verificação pré-commit | Qualidade |

### 11.4 Agentes Built-in do OpenCode 1.18.2

O OpenCode 1.18.2 inclui 5 agentes built-in que complementam nossos agentes customizados:

| Agente | Tipo | Descrição |
| -------- | ------ | ----------- |
| **Build** | primary | Agente padrão com todas as ferramentas habilitadas |
| **Plan** | primary | Análise e planejamento sem modificar código (read-only) |
| **General** | subagent | Propósito geral, full tools (exceto todo). Invocável via `@general` |
| **Explore** | subagent | Fast read-only para explorar codebase. Invocável via `@explore` |
| **Scout** | subagent | Read-only para pesquisa de dependências. Invocável via `@scout` |

Além destes, há 3 agentes ocultos do sistema de uso interno: **compaction**, **title**, **summary**.

#### Relação com nossos agentes customizados

Nossos 5 agentes (`task-build`, `task-planner`, `dev`, `code-review`, `git-commit`) são especializados em orquestração de entrega e **não substituem** os built-ins:

| Built-in | Nosso equivalente? | Uso recomendado |
| ---------- | ------------------- | ----------------- |
| **Build** | Parcial (task-build) | Uso geral/build manual. task-build é mais especializado |
| **Plan** | Parcial (task-planner) | Análise ad-hoc rápida. task-planner gera planos SDD estruturados |
| **General** | Não | Tasks complexas autônomas sem orquestração |
| **Explore** | Não | Busca rápida na codebase pelo usuário |
| **Scout** | Não | Pesquisar docs de dependências externas |

> **Recomendação**: Built-ins e agentes customizados são complementares. Use `@explore` para buscas rápidas, `@general` para tasks autônomas, e nossos agentes para pipelines orquestrados.

### 11.5 Links Externos

- OpenCode Docs: <https://opencode.ai>
- obra/superpowers: <https://github.com/obra/superpowers>
