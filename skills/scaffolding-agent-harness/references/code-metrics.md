# Métricas de qualidade de código (review e entrega)

Os commands de **review** e de **entrega/deploy** do harness gerado SEMPRE medem e
reportam três métricas, e o **reviewer** as aplica como gate (BLOQUEANTE acima dos
limiares). Como tudo nesta skill: **derive a ferramenta do projeto**, não hardcode.

## As três métricas

| Métrica | O que mede | Por que importa |
|---|---|---|
| **Complexidade Ciclomática** | Nº de caminhos linearmente independentes (quantos `if/else/for/while/case/&&/\|\|`) por função. | Quanto maior, mais difícil de entender e testar. |
| **Índice de Manutenibilidade** (0–100) | Métrica composta de LOC + complexidade + volume de Halstead. | Quão fácil é modificar o código. Quanto **maior**, melhor. |
| **Duplicação de Código** (%) | % de linhas copiadas/coladas no código. | Duplicação multiplica o esforço de manutenção. |

## Limiares padrão (ajustáveis)

O reviewer marca **BLOQUEANTE** quando, no código tocado pelo diff:

- **Complexidade ciclomática** de qualquer função/método **> 10** (atenção entre 8–10).
- **Índice de manutenibilidade** de qualquer arquivo tocado **< 20** (atenção 20–40).
- **Duplicação** introduzida pelo diff **> 5%** das linhas tocadas.

Estes limiares são o **padrão**. Se o projeto declarar outros (em `CLAUDE.md`,
`package.json`, config de lint, `.qualityrc` ou equivalente), **use os do projeto** e
registre a fonte. Materialize os limiares numa rule incondicional
(`rules/metricas-de-codigo.md`) para que reviewer e command de entrega compartilhem a
mesma fonte de verdade, e cite-a no reviewer (CC carrega a rule; OpenCode cita no prompt).

> Escopo do gate: meça preferencialmente o **código tocado pelo diff**, não o repositório
> inteiro — assim você não trava por dívida legada. Se o projeto pedir o modo "bloquear só
> regressão vs. baseline", compare o valor antes/depois do diff em vez do absoluto.

## Detecção de ferramenta por linguagem (deriva, não copia)

Escolha o medidor pela linguagem/stack detectada na Fase 0. Prefira algo já presente no
projeto (devDependency, script de lint). Sugestões por ecossistema — confirme a
disponibilidade antes de usar; se nenhuma existir, proponha adicionar como devDependency
**sob pedido** (o reviewer é read-only e não instala nada sozinho):

| Stack | Complexidade + Manutenibilidade | Duplicação |
|---|---|---|
| JS/TS | `eslint` (`complexity`, `sonarjs`), `ts-complex`, `plato`, `complexity-report` | `jscpd` |
| Python | `radon cc` / `radon mi` | `jscpd`, `pylint` (`R0801`) |
| Go | `gocyclo`, `gocognit` | `dupl` |
| Java/Kotlin | `pmd`, `checkstyle` | `pmd cpd` |
| C#/.NET | `dotnet`/Roslyn metrics, `Metrics.exe` | `jscpd` |
| Rust | `cargo-geiger`/`clippy` (cognitive complexity) | `jscpd` |
| Multi-linguagem | SonarQube/SonarScanner (cobre as três de uma vez) | SonarQube, `jscpd` |

`jscpd` é um bom fallback de **duplicação** para quase qualquer linguagem.

## Como o reviewer reporta

Inclua um bloco de métricas no Summary do review, com os valores reais (saída colada) e o
veredito por métrica. Para violações, emita um achado no formato padrão:

```
[BLOQUEANTE] Complexidade ciclomática acima do limite
File: src/services/pricing.ts:42  (função calcTotal)
Rule: metricas-de-codigo (CC <= 10)
Detail: complexidade 17 (medido com `eslint --rule complexity`). Saída:
  src/services/pricing.ts
    42:1  error  Function 'calcTotal' has a complexity of 17  complexity
Fix: extrair os ramos de cálculo em funções menores; mirar CC <= 10.
```

E no Summary:

```
## Métricas de código (diff)
- Complexidade ciclomática: máx 17 (limite 10) — ❌ 1 função acima
- Índice de manutenibilidade: mín 31 (limite 20) — ✅
- Duplicação introduzida: 2.1% (limite 5%) — ✅
Ferramentas: eslint complexity, ts-complex, jscpd. (saída real colada acima)
Veredito de métricas: BLOQUEADO (1 função excede a complexidade).
```

## Comando de entrega

O command de **entrega/deploy** roda os mesmos medidores junto dos verificadores reais
(test/build/lint/typecheck) **antes** de qualquer publicação, e **não libera** se alguma
métrica estourar o limiar — exatamente como falha em teste/build. Só faz git/deploy sob
pedido explícito, respeitando os hooks/guardas.

## Notas por runtime

- **Claude Code:** o reviewer roda os medidores via Bash (read-only — medir não muta o
  repo). O hook `pre-tool-use.sh` do reviewer já permite runners de verificação; garanta
  que os medidores (eslint/radon/jscpd/etc.) não casem com os padrões mutáveis bloqueados.
- **OpenCode:** idem — o plugin `reviewer-readonly.ts` deixa passar comandos de inspeção;
  os medidores são leitura. O command de entrega chama os medidores como qualquer outro
  verificador.
