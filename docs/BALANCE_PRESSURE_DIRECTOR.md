# Balanceamento — diretor de pressão e TTK de boss (etapa 29)

Resposta ao playtest: monstros spawnando continuamente acumulavam até
travar o jogador (preparação extremamente difícil) e o boss caía rápido
demais, parecendo ter menos vida que a horda. Esta etapa troca a torneira
de spawn por um **orçamento de ameaça** e recalibra HP de boss pelo DPS
real das armas. Implementação: `core/pressure_director.gd` (funções puras)
+ integração no `core/run_manager.gd`.

## Antes → depois (preparação)

| Item | Antes | Depois |
| --- | --- | --- |
| Entradas no fim da Floresta 1 | lote 4 a cada 0,30s ≈ **13/s** | teto de entradas **≤2,3/s** (token bucket; expert/modo ≤2,8/s) |
| Cap de vivos | 90 / 110 / 120 / 120 (+20 expert, até 160) | **52 / 64 / 72 / 80** (+6 expert, bônus de modo ≤+12, **teto duro 80**) |
| Quem limita a horda | só o cap | **orçamento de ameaça viva** (pico 42/54/60/66) + cap como segurança |
| HP por progresso | ×1 → ×2,9 | ×1 → **×2,05** |
| Dano por progresso | ×1 → ×1,75 | ×1 → **×1,50** |
| Velocidade por progresso | ×1 → ×1,28 | ×1 → **×1,18** |
| Tanque no fim da F1 (referência) | ~768 HP | tanque nem está no pool da F1; perseguidor ~119 HP |
| Elite | HP ×7, XP ×8+10, +12 moedas | HP **×4,5**, XP ×5+10, **+18 moedas**, custo alto no orçamento |
| Caps por papel | atirador/investidor 18, escudeiro 14, invocador 3, explosivo 20 | **10 / 12 / 8 / 2 / 12** |
| Eventos/invocador | spawn sem orçamento | pagam orçamento (folga explícita: enxame +6, caçada +14; invocador máx. 3 crias) |

## Diretor de pressão

- **Custo por arquétipo** = `0,55·√(HP/58) + 0,30·(vel/3,7) + 0,35·(dano/8)
  + peso do papel`. Valores: perseguidor 1,20; rápido 1,38; explosivo 1,62;
  atirador 1,96; investidor 2,17; escudeiro 2,48; invocador 2,80; tanque
  2,83. Elite: custo ×3,2 + 1 (×1,05–1,15 conforme o modificador) — um
  elite tanque custa ~10, ou seja, ~1/4 do orçamento de pico da Floresta 1.
- **Orçamento alvo** = pico do terreno × (30%→100% pelo progresso) × onda ×
  adaptação × densidade de modo (clamp 0,60–1,35) × expert (×1,18) ×
  √(escala Endless). Spawn comum só entra se `ameaça viva + custo ≤
  orçamento` **e** houver vaga no cap; papel caro demais cai para a entrada
  mais barata do pool antes de desistir.
- **Ondas de 75s legíveis**: abertura suave (25s), construção 0–35s
  (×0,85→1,0), **pico** 35–50s (×1,18), **respiro** 50–65s (×0,52 — o
  diretor para de repor e o campo limpa), reagrupar 65–75s (×0,72→0,85).
  Últimos 25s esvaziam; últimos 6s sem spawn comum.
- **Adaptação limitada** (×0,40–1,25, suavizada): sem abate há >6s com o
  campo cheio (ou ritmo <0,25 abates/s) reduz novas entradas e segura
  elites novos — janela de recuperação em vez de parede. Dominando
  (≥1,2 abates/s com campo vazio) sobe orçamento e **composição** (papéis
  especiais ×1,5 de peso, elite 2× mais provável), nunca além dos caps.
- O Modo Dev (F1) mostra a linha do diretor (onda, ameaça/orçamento,
  vivos/cap, adaptação, teto de entradas) para calibrar no playtest.
  Spawn de debug ignora orçamento, mas respeita o cap e marca a run.

## Monstros, XP e moedas

Stats base um pouco menores (perseguidor 62→58 HP, rápido 36→32 — agora
morre em 1 tiro da arma base —, tanque 265→230, escudeiro 195→175,
invocador 155→140, investidor 115→105, atirador 85→78, explosivo 58→52) e
multiplicadores de terreno mais suaves (HP 1,0/1,35/1,60/1,90; dano
1,0/1,20/1,35/1,50). Com menos monstros vivos, o XP por abate subiu
(perseguidor/rápido 2, explosivo/atirador 3, investidor 4, escudeiro 5,
invocador 6, tanque 7) e a curva de nível ficou mais íngreme
(`9 + 7·(nível−1) + ⌊(nível−1)^1,6⌋`): nível esperado no boss
**11 / 16 / 16 / 16** (antes 7/12/13/14), com XP acumulado de
535 / 1266 / 1266 / 1266. A simulação determinística do smoke (eficiência
de horda 0,42, coleta de 78% das gemas) chega a nível 14/20/17/15: o nível
esperado é o piso de build mediana, e a escala por nível compensa o resto. Moedas: elite 12→18, eventos 8/15→12/20, chance
de item da horda ~+65% relativa. Objetivo da Floresta 3 virou nível 14.

## Bosses — modelo de DPS e TTK

Arma base ≈175 de DPS teórico (catálogo de armas). Build esperada: +9% de
DPS de arma por nível em escolhas ofensivas médias + habilidades
automáticas ≈5% da base por nível em alvo único
(`PressureDirector.expected_dps`). Uptime = fração que vira dano no boss
com mira manual, esquiva e distrações.

| Boss | Nível esp. | DPS esp. | Uptime | HP efetivo | TTK calculado | Alvo |
| --- | --- | --- | --- | --- | --- | --- |
| Rei Geleia | 11 | 502 | 0,66 | 23.000 | **~69s** | 60–90s |
| Destroyer | 16 | 769 | 0,58 | 26.000 ×1,9 (refill da fase 2) = 49.400 | **~111s** | 90–150s |
| Aurelia & Serena | 16 | 769 | 0,62 | 31.000 + 26.000 = 57.000 | **~120s** | 90–150s |
| Vesper | 16 | 769 | 0,60 | 56.000 (núcleo ×1,22 médio) + ~6 âncoras ×1.800 | **~123s** | 90–150s |

Antes: 1.550 / 2.400 (×1,9) / 1.500+1.300 / 3.300 HP — poucos segundos de
DPS real, menos que limpar a horda acumulada. O multiplicador de HP por
terreno virou 1,0 (o HP base já embute o terreno; sem dupla contagem).
Minions/âncoras acompanharam: geleinha 70→240 HP, mariposa 95→320, âncora
280→1.800. Sem redesenho de boss: fases, janelas (núcleo exposto ×1,35–2,0),
refill e duas barras continuam sendo o que sustenta a duração.

Escalas: nível ±4%/nível vs esperado (clamp ×0,80–1,30; antes ±3%,
×0,85–1,25), invocação antecipada até +6% HP (antes +12%) — invocar aos
2 min na F1 com nível 7 dá TTK ~88s em vez de ~69s: risco real, sem
esponja. Expert mantém boss +25% HP (TTK ~87–154s com a mesma build;
pressupõe build/meta mais forte). Build forte (nível 14 na F1) ainda
encurta para ~57s: recompensa, não trivialização instantânea.

## Validação e limites

Simulações determinísticas no smoke da etapa (orçamento/cap nunca
excedidos em 5/10 min, respiros, adaptação atrás/dominando, XP esperado,
TTK, expert/modos, cap máximo por 600 frames). O modelo de DPS/uptime é
uma hipótese de calibração: só o playtest diz se ~69s de Rei Geleia e o
respiro de 15s **sentem** certos. Se o boss ainda cair rápido, o ajuste é
uptime/HP nesta tabela — não voltar à torneira de spawn.
