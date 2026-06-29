# Testes e gates de qualidade (cobertura, pirâmide, segurança)

Complementa [code-metrics.md](code-metrics.md). Enquanto aquele cobre **complexidade
ciclomática, manutenibilidade e duplicação**, este cobre mais três dimensões que os
commands de **review** e de **entrega/deploy** SEMPRE medem e reportam, e que o
**reviewer** aplica como gate. Mesmo princípio de sempre: **derive a ferramenta do
projeto**, não hardcode. Meça preferencialmente o **código tocado pelo diff**, não o
repositório inteiro — para não travar por dívida legada.

## As três dimensões adicionais

| Dimensão | O que mede | Por que importa |
|---|---|---|
| **Cobertura de código** | % de linhas/branches do código tocado executadas pela suíte. | Código novo sem teste é regressão esperando acontecer. Mercado: 70–85%. |
| **Pirâmide de testes** | A *distribuição* certa de unit / integração / E2E para o que mudou. | Muito E2E e pouco unit = suíte lenta e frágil; serviço novo sem integração = contrato não verificado. |
| **Segurança & dependências** | Vulnerabilidades em deps, code smells de segurança (SAST), segredos vazados. | A falha mais cara de descobrir tarde; deps são o vetor mais comum. |

> **Fora de escopo (decisão do projeto):** *technical-debt ratio* composto (estilo
> SonarQube) **não** é gate padrão deste harness — pesado e de sinal ruidoso. Não o gere
> a menos que o projeto já o use e o usuário peça.

---

## 1. Cobertura de código

### Limiar padrão (ajustável)
O reviewer marca **BLOQUEANTE** quando, **no código tocado pelo diff**:
- Cobertura de linhas do diff **< 70%** (atenção 70–80%; bom ≥ 80%).
- Arquivo novo de lógica entregue **sem nenhum teste** que o exercite.

Use os limiares do projeto se ele declarar algum (`jest.config`/`vitest.config`
`coverageThreshold`, `.coveragerc`, `pyproject`, `package.json`, `CLAUDE.md`). Registre a
fonte. Materialize na rule `rules/metricas-de-codigo.md` (mesma fonte de verdade do
reviewer e do command de entrega).

> Prefira **cobertura do diff** (patch coverage) à cobertura global — não trave por
> legado não testado. Se o projeto só souber medir global, compare contra o baseline e
> bloqueie **regressão** (cobertura caiu vs. antes do diff).

### Detecção de ferramenta por linguagem

| Stack | Cobertura |
|---|---|
| JS/TS | `jest --coverage`, `vitest --coverage` (`c8`/`istanbul`), `nyc` |
| Python | `coverage.py`, `pytest --cov` |
| Go | `go test -cover` / `-coverprofile` |
| Java/Kotlin | `jacoco` |
| C#/.NET | `coverlet`, `dotnet test --collect:"XPlat Code Coverage"` |
| Rust | `cargo-llvm-cov`, `cargo-tarpaulin` |
| Patch coverage multi-stack | `diff-cover` (sobre o relatório xml/lcov) |

`diff-cover` é um bom modo de transformar um relatório de cobertura global em **cobertura
do diff** para quase qualquer linguagem.

---

## 2. Pirâmide de testes

Não é um número único — é o reviewer verificando que o **tipo certo de teste** acompanha
a mudança, conforme o **domínio tocado**. Derive os tipos reais do projeto (alguns só têm
unit; um app web costuma ter as três camadas).

Heurística de gate (ajuste aos domínios descobertos na Fase 0):

| O que o diff toca | Teste esperado | Severidade se ausente |
|---|---|---|
| Função/lógica pura, util, cálculo | **Unit** isolado | BLOQUEANTE |
| Serviço que fala com banco/fila/API externa, ou contrato entre módulos | **Integração** (pode mockar a borda externa, mas exercita a junção) | BLOQUEANTE |
| Fluxo de UI / rota ponta-a-ponta novo ou alterado | **E2E** do caminho feliz + 1 erro | IMPORTANTE (BLOQUEANTE se o projeto exige E2E) |
| Correção de bug | Teste de **regressão** que falha sem o fix e passa com ele | BLOQUEANTE |

Sinais de **anti-pirâmide** que o reviewer aponta (IMPORTANTE):
- Lógica nova coberta só por E2E lento, sem unit que isole o ramo.
- Cada caso de borda virou um E2E (suíte vai ficar lenta/frágil) em vez de unit.
- Serviço novo sem nenhum teste de integração — só unit com tudo mockado (o contrato real
  nunca é exercido).

O reviewer **classifica** os testes tocados pelo diff (por pasta/sufixo/marcador:
`*.test.*`, `*.spec.*`, `__tests__/`, `e2e/`, `integration/`, `@pytest.mark.integration`,
etc. — derive a convenção real do projeto na Fase 0) e relata a contagem por camada.

---

## 3. Segurança & dependências

Três checagens, todas **read-only** (cabem no reviewer e no command de entrega):

1. **Audit de dependências** — vulnerabilidades conhecidas (CVE) nas deps.
2. **SAST / code smells de segurança** — padrões perigosos no código tocado (injeção,
   `eval`, secret hardcoded, desserialização insegura, etc.).
3. **Secret scanning** — credenciais/chaves vazadas no diff.

### Limiar padrão (ajustável)
BLOQUEANTE quando, **introduzido pelo diff**:
- Qualquer vulnerabilidade **HIGH/CRITICAL** em dependência nova ou atualizada.
- Qualquer **segredo** detectado no diff.
- Qualquer finding de SAST de severidade **error/high** no código tocado.

Vulnerabilidade **pré-existente** em dep não tocada → IMPORTANTE (reporta, não bloqueia),
salvo se o projeto rodar em modo "zero-vuln". Não invente política de segurança que o
projeto não tem — mas as três checagens acima são baratas e valem por padrão.

### Detecção de ferramenta por linguagem

| Stack | Audit de deps | SAST / smells de segurança |
|---|---|---|
| JS/TS | `npm audit` / `pnpm audit` / `yarn npm audit`, `osv-scanner` | `eslint` (`security`, `sonarjs`), `semgrep` |
| Python | `pip-audit`, `safety`, `osv-scanner` | `bandit`, `semgrep` |
| Go | `govulncheck`, `osv-scanner` | `gosec`, `semgrep` |
| Java/Kotlin | `osv-scanner`, OWASP Dependency-Check | `semgrep`, `pmd` (regras de segurança) |
| C#/.NET | `dotnet list package --vulnerable`, `osv-scanner` | `semgrep`, Roslyn analyzers |
| Rust | `cargo-audit`, `osv-scanner` | `cargo-geiger`, `semgrep` |
| Secret scan (qualquer) | — | `gitleaks`, `trufflehog`, `detect-secrets` |
| Multi-linguagem | `osv-scanner` (deps), `semgrep` (SAST), `gitleaks` (segredos) | idem |

`osv-scanner` + `semgrep` + `gitleaks` cobrem as três checagens em quase qualquer stack e
são um bom default quando o projeto não traz nada próprio.

---

## Como o reviewer reporta

Inclua os resultados no Summary do review com **valores reais (saída colada)** e veredito
por dimensão. Para violações, use o formato padrão de achado:

```
[BLOQUEANTE] Cobertura do diff abaixo do limite
File: src/services/pricing.ts  (novas linhas 42–96)
Rule: metricas-de-codigo (cobertura do diff >= 70%)
Detail: 48% das linhas novas cobertas (medido com `vitest --coverage` + `diff-cover`).
Fix: adicionar unit tests para os ramos de calcTotal não exercitados.
```

```
[BLOQUEANTE] Dependência com vulnerabilidade CRITICAL introduzida
File: package.json  (lodash 4.17.20 → 4.17.20, transitiva via X)
Rule: metricas-de-codigo (sem HIGH/CRITICAL em deps tocadas)
Detail: `npm audit` → CVE-XXXX-XXXX (prototype pollution), CRITICAL. Saída:
  <colar a linha do audit>
Fix: subir para a versão corrigida ou aplicar override.
```

E no Summary (junto do bloco de [code-metrics.md](code-metrics.md)):

```
## Testes & qualidade (diff)
- Cobertura do diff: 81% (limite 70%) — ✅
- Pirâmide: 6 unit, 2 integração, 1 E2E — ✅ (serviço novo tem integração)
- Deps: 0 HIGH/CRITICAL introduzidas — ✅   | SAST: 0 error — ✅ | Segredos: 0 — ✅
Ferramentas: vitest --coverage + diff-cover, osv-scanner, semgrep, gitleaks. (saída colada acima)
Veredito: LIBERADO.
```

## Comando de entrega

O command de **entrega/deploy** roda estes medidores junto dos verificadores reais
(test/build/lint/typecheck) e dos três de [code-metrics.md](code-metrics.md) **antes** de
qualquer publicação, e **não libera** se algum gate estourar — igual a falha em
teste/build. Só faz git/deploy sob pedido explícito, respeitando os hooks/guardas.

## Notas por runtime

- **Claude Code:** o reviewer roda os medidores via Bash (read-only — medir não muta o
  repo). O `pre-tool-use.sh` do reviewer já permite runners de verificação; garanta que
  `npm audit`/`coverage`/`semgrep`/`gitleaks`/`diff-cover` não casem com os padrões
  mutáveis bloqueados (alguns geram relatório em arquivo — prefira stdout ou um diretório
  ignorado, e não conte isso como "mutação do repo").
- **OpenCode:** idem — o plugin `reviewer-readonly.ts` deixa passar comandos de inspeção;
  os medidores são leitura. O command de entrega os chama como qualquer outro verificador.
