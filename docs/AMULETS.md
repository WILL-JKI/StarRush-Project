# Amuletos funcionais (etapa 37)

Os 15 amuletos do catálogo de design deixaram de ser placeholder: são
decisões raras de **benefício + custo reais**, sem efeito inerte.
Implementação: `core/amulet_catalog.gd` (texto/raridade/peso PT/EN),
estado e efeitos no `RunBuild`, ritmo/fila no `RunManager`, escolha em
`core/amulet_choice_ui.gd` integrada pela arena em fila segura.

## Como funcionam

- **Escolha 1 entre 3 ou recuse** por moedas/XP (Floresta 1: 25 moedas
  + 10+2×nível de XP; moedas sobem +10 por terreno). UI pausada, cartas
  com benefício/custo/raridade/sinergias e slots visíveis; mouse,
  teclas 1/2/3 (4 recusa) e gamepad (foco + confirmar) funcionam.
- **Limite de 3 slots**, sem duplicar o mesmo amuleto. Com slots
  cheios, escolher uma carta abre a substituição de um amuleto atual
  (com Voltar) ou a recusa — sem soft-lock.
- **Ritmo**: altares agendados na preparação — o 1º por volta de
  60–90s (Floresta 1: 75s; runs de 10min: 90s), o 2º a ~55% da
  preparação e o 3º a ~82% em runs longas (≥8min). Alvo: **~2
  escolhas na Floresta 1, até 3 em runs longas**. Elite maior,
  objetivo secundário e evento podem **antecipar** o próximo altar
  (nunca antes de 60s, mínimo 90s entre ofertas, >45s restantes),
  sem aumentar o teto. Segmentos curtos (<150s, Boss Rush) não geram
  oferta nova; teto anti-farm de 6 ofertas por run inteira (Endless).
- **Fila segura**: a oferta nunca interrompe boss, level-up ou a
  escolha de caminho do Chicote — level-up/caminho têm prioridade e o
  altar abre no respiro (inclusive na transição, antes do boss ativar).
  XP da recusa pode abrir level-up logo em seguida, na ordem certa.
- **Persistência**: amuletos persistem entre segmentos de Boss
  Rush/Endless (como itens comuns) e somem em nova run/restart. O save
  de meta só registra **descoberta/estatística** (códice, histórico,
  conquistas) — nenhum amuleto atravessa runs normais pelo save.
- HUD limpo mostra chips (Lua com fase, Nome com segundos, Moeda ✓);
  detalhe completo na pausa (Itens comuns), no resultado e no códice
  (aba Amuletos, descoberta ao aceitar em run legítima). F1 força
  escolha/concede/limpa marcando taint.

## Tabela final

| Amuleto | Raridade | Benefício | Custo |
| --- | --- | --- | --- |
| ♛ Anel do Rei | raro | +35% dano causado | +25% dano recebido (inclusive escudo) |
| ⧉ Clone Imperfeito | épico | projétil ganha cópia a 45%; habilidades ecoam a 45%; Chicote +1 espírito (teto 7) ou eco do Guardião | −15% velocidade de ataque da arma |
| 🩸 Pacto de Sangue | raro | invocações/drones +50% dano, 25% mais rápidos | acertos drenam HP (teto 2,5 HP/s, piso 1 HP) |
| ⛓ Coleira Curta | incomum | invocações perto (leash ×0,55), Marca ×2 duração, Guardião −30% dano recebido | −12% movimento |
| ♡ Coração de Vidro | raro | +15% chance crítica, +40% dano crítico | −30% HP máximo (piso 20) |
| ⬢ Botas de Chumbo | incomum | defesa efetiva +45% (dano ×0,69 após armadura), imune a knockback comum | −20% movimento, dash +35% recarga |
| ⧖ Ampulheta Rachada | raro | recargas de habilidade/dash/Chamado ×0,65 | duração de zonas/escudo/marca/efeitos ×0,70 |
| 🧲 Ímã Vivo | incomum | magnetismo XP ×3; gema coletada +18% velocidade/1,2s | monstros próximos puxados levemente |
| ◐ Espelho Faminto | raro | reflete 35% do dano sofrido (incl. escudo) | cura recebida ×0,50 |
| 👁 Olho do Carrasco | incomum | +60% dano em alvo ≤30% HP (+25% boss) | −20% dano em alvo ≥95% HP |
| ♕ Coroa de Espinhos | raro | dash atravessando monstros: 45×mult. dano + sangramento | só 40% iniciais do dash invulneráveis |
| ☾ Lua Partida | épico | ciclo 12s: 5s +30% dano, 5s −35% dano recebido | 1s de transição ×2 vulnerável (+25% recebido, sem bônus) |
| 👛 Bolsa Sem Fundo | raro | 25% item comum coletado em dobro; vender +50% | aceitar outro amuleto consome 1 item (ou 15 moedas) |
| ✦ Nome Verdadeiro | épico | 1º acerto marca 8s: +25% todo dano (+12% boss) | não-marcados −10%; troca exige fim da marca + 6s |
| ◎ Última Moeda | épico | dano fatal → 25% HP + 2s invulnerável (1×) | metade das moedas da run + 1 amuleto destruído |

Pesos de sorteio por raridade: incomum 100, raro 52, épico 20
(ofertas distintas, excluindo possuídos).

## Caps anti-loop / performance

- Clone: pool de projéteis continua 80; eco de habilidade sem
  eco-de-eco nem proc; espíritos teto 7 (pool 7+Guardião).
- Pacto: dreno orçado a 2,5 HP/s, nunca abaixo de 1 HP.
- Espelho: 60/acertos, orçamento 90/s, raio 7m, até 6 alvos, **boss
  fora** (anti-horda, não estratégia passiva de boss).
- Coroa: até 12 alvos/dash, sangramento 4×stacks×mult. a cada 0,5s,
  3s, teto 3 stacks; boss fora do dash/sangramento.
- Ímã: puxão a cada 0,20s, raio 14m (mín. 1,2m), até 24 alvos,
  0,14m/tick (elite 0,07m), boss fora.
- Nome: 1 alvo, marca 8s×duração, cooldown 6s após fim/morte.
- Crítico total teto 65%. Última Moeda intercepta **antes** de
  `defeated`, uma vez só, e não dispara com derrota/vitória já
  registradas.

## Desvios do design original (documentados)

- **Clone** não dobra invocações literalmente (6→12 quebraria
  performance/balanceamento): +1 espírito (teto 7) ou eco do Guardião
  a 45% preserva a fantasia.
- **Ampulheta** não acelera a cadência da arma principal (só
  habilidades/dash/Chamado), para não virar DPS puro.
- **Pacto** inclui drones como invocações.
- **Coleira** beneficia sobretudo o Chicote; o custo vale sempre —
  recusar é a decisão certa sem invocações.
- **Espelho/Coroa** não afetam boss (reflexo/dash passivos contra boss
  seriam estratégia dominante); **Carrasco/Nome** têm eficácia
  reduzida em boss (+25%/+12%).
- **Bolsa** só dobra itens de coleta (elite/evento/objetivo/horda/
  baú/altar), nunca troca/reroll/dev, e o custo tem fallback de
  15 moedas quando não há item.
- **Última Moeda** destrói exatamente 1 amuleto aleatório, podendo ser
  ela mesma; se outro cair, a moeda gasta segue ocupando o slot.

## Riscos de playtest

Anel do Rei virar obrigatório; Clone explodir procs/performance com
Dispersão+itens; Coração de Vidro derreter boss com crítico empilhado;
Botas frustrarem em telegraphs rápidos; Ampulheta criar loop de dash
invulnerável; Ímã acumular a horda no jogador; Espelho premiar apanhar
de propósito; Carrasco encurtar demais o fim do boss; custo da Coroa
ilegível (morrer no fim do dash); fases da Lua ilegíveis no meio da
horda; Bolsa quebrar a economia de itens; Nome virar foco obrigatório
de boss; Última Moeda obrigatória ou rara demais para aparecer.
