# Itens comuns acumuláveis (etapa 30)

Itens estilo Risk of Rain 2: pequenos efeitos que **empilham sem teto
prático** durante a run, distintos dos upgrades de level up (cartas com
teto baixo) e dos amuletos funcionais da etapa 37 (benefício+custo,
3 slots; ver `docs/AMULETS.md` — a Bolsa Sem Fundo interage com a
coleta/venda daqui). Implementação: `core/common_item_catalog.gd` (dados e
fórmulas puras) + inventário/efeitos no `RunBuild` + fontes no
`RunManager` + pickup legível em `pickups/common_item_pickup.gd`.

## Fórmula

Todo efeito usa retorno decrescente hiperbólico:

```
bônus(n) = teto · n / (n + meia_vida)
```

O 1º stack já é legível (~2–4% nos comuns), o 10º ainda soma e nenhum
item sozinho trivializa a run. Efeitos de itens diferentes com a mesma
chave somam e respeitam um **teto global** por chave (ex.: dano de itens
≤ +85%, crítico ≤ 60%, cadência −45%). Cap de segurança: 999 stacks/item.

## Catálogo (16 comuns + 4 incomuns + 2 raros)

Comuns (peso de sorteio 75–100, venda 4 moedas da run):

| Item | Efeito (teto · meia-vida) |
| --- | --- |
| ✦ Estilhaço Estelar | dano +40%·n/(n+9) |
| ≫ Engrenagem Cometa | cadência −28%·n/(n+13) |
| » Fita do Vento | velocidade +30%·n/(n+14) |
| ↯ Faísca do Dash | recarga do dash −35%·n/(n+11) |
| ♥ Coração de Nebulosa | vida máxima +120·n/(n+11), cura o ganho |
| ◈ Pétala Égide | escudo +90·n/(n+8) + regen. após 5s sem dano |
| + Frasco de Orvalho | regeneração +2,4·n/(n+11)/s |
| ⬢ Placa de Casca | armadura +18%·n/(n+8) |
| ◎ Semente Ímã | magnetismo de XP +14·n/(n+13)m |
| ◆ Lente Curiosa | XP +35%·n/(n+16) |
| ◇ Prisma Crítico | crítico +35%·n/(n+16) chance, +80%·n/(n+15) dano (base +75%) |
| ➶ Filamento Veloz | velocidade de projétil +45%·n/(n+14) |
| ◷ Pavio Longo | duração de projéteis/zonas +45%·n/(n+14) |
| ◉ Flor Ampla | área de explosões/habilidades +45%·n/(n+14) |
| ♧ Conta de Espinho | ao acertar: 30%·n/(n+14) p/ +90·n/(n+9) de dano |
| ☄ Mariposa Brasa | ao abater: 45%·n/(n+10) p/ explosão de 110·n/(n+10) |

Incomuns (venda 10; troca/altar): Cometa Gêmeo (chance de projétil
extra + dano), Botas de Fase (velocidade/dash), Semente Vampírica
(roubo de vida com teto de cura/s), Capacitor de Tempestade (proc ao
acertar + recarga de habilidades).

Raros (venda 22; troca): Núcleo do Eclipse (dano/dano crítico/explosão
ao abater) e Coração Crono (recarga de habilidades/cadência/duração).

Crítico vale para projéteis e habilidades automáticas; proc ao acertar
também (com guarda anti-recursão). Área/duração afetam explosão do Orbe,
Pulso Nova, Campo Glacial, Espinhos do Dash e raio das Lâminas Orbitais.

## Fontes controladas (por segmento)

| Fonte | Recompensa | Cap/segmento |
| --- | --- | --- |
| Elite derrotado | **escolha entre 2** comuns (coletar um some com o outro) + 18 moedas | 6 |
| Evento completo | 1 comum + moedas do evento | 3 |
| Objetivo com `reward_item` | 1 comum | 3 |
| Baú (aos 35% da preparação) | **escolha entre 2** comuns perto do jogador | 1 |
| Altar (aos 70%) | 1 item (25% incomum) | 1 |
| Horda (drop raro existente) | às vezes vira comum em vez de consumível | 2, cooldown 40s |

Cap estourou → cai o consumível temporário de sempre (cura/ímã/nova/
escudo/relógio/moedas), que continua existindo. Pickup mostra ícone,
nome e cor do item (forma por raridade), expira em 60s piscando no fim,
e a coleta entra na fila de banners com o efeito atual. Nada disso
spawna monstro: o orçamento do diretor de pressão (etapa 29) não muda.

Expectativa numa Floresta 1: ~5–8 stacks até o boss (elites + evento +
baú + altar + objetivo/horda), espalhados pelo catálogo — poder extra
perceptível sem apagar o TTK calibrado na etapa 29.

## Venda, troca e reroll (pausa)

Pausa → **Itens comuns — vender / trocar**: lista com stacks, efeito
atual e descrição (PT/EN), botões focáveis por mouse/teclado/gamepad e
**confirmação em dois cliques**.

- **Vender 1**: comum 4, incomum 10, raro 22 moedas da run
  (`run_coins`, creditadas no resultado como o fallback de level up).
  Máx. 8 vendas/segmento; após 6, o valor cai pela metade.
- **Trocar ×3** (mesmo item) ou **troca mista** (prévia dos mais
  abundantes): consome 3 comuns → 1 incomum (80%) ou raro (20%).
  Máx. 4 trocas/segmento.
- **Reroll**: 2 comuns → 1 comum novo (evita os consumidos).
  Máx. 4/segmento.

Sem compra de volta e sem fonte infinita: vender/trocar só recicla o
que as fontes controladas deram.

## Persistência e HUD

- Inventário vive no `RunBuild`: **persiste entre segmentos** de Boss
  Rush/Endless (export/restore da build, limites de venda/troca renovam
  por segmento) e **some** em nova run/restart/hub. Não entra no save
  permanente.
- HUD limpo: chips compactos `ícone ×N` na cor do item (tooltip com
  efeito); detalhe na pausa, no resultado (itens + vendas/trocas/
  rerolls) e no códice (aba **Itens**, referência completa).
- F1: dropar item comum/escolha/conceder stack — tudo marca taint.

## Limites conhecidos

- Sensação de acúmulo e ritmo de fontes só o playtest valida; números
  são hipótese de calibração sobre o modelo da etapa 29.
- Baú/altar são drops anunciados perto do jogador (sem prop físico
  interativo ainda); se invocar o boss antes dos 35%/70%, eles não vêm.
