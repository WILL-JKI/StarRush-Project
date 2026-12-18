# Chicote de Invocação — protótipo jogável (etapa 32)

Primeira arma/classe do catálogo de design (`docs/DESIGN_PERSONAGENS_ARMAS_AMULETOS.md`)
a virar gameplay. Implementação: `core/summoning_whip.gd` (sistema),
`core/weapon_catalog.gd` + `core/shop_catalog.gd` (seleção/loja),
`core/run_build.gd` (stats/caminho), `arenas/boss_arena.gd` (HUD/modal).

## Como obter e equipar

- Loja do hub, aba **Armas**: **340 moedas**, exige concluir a Floresta 1
  (mesma faixa de Rajada/Lança; complexidade maior, preço entre Lança e Orbe).
- Qualquer personagem (Tsuba/Yuna/Bram) equipa; seleção salva por personagem
  no save existente (sem migração). Comprar equipa no personagem atual.
- Diário pode sortear o Chicote se desbloqueado; Boss Rush/Endless carregam
  arma + caminho entre segmentos. Códice mostra a entrada jogável (a prévia
  "em breve" duplicada saiu); conquista Arsenal Completo agora pede 6 armas.
- F1 cicla até o Chicote como arma de teste (debug, sem crédito) e tem
  botões para forçar Matilha/Guardião no nível 13 e liberar o Chamado —
  tudo marcando taint.

## Controles

| Ação | Teclado/mouse | Gamepad |
| --- | --- | --- |
| Chicotear (arco + marca) | Clique esquerdo (`primary_attack`) | `RT` |
| **Chamado** (especial) | **`F`** (`weapon_special`, remapeável) | **`LT`** (remapeável) |
| Escolha de caminho (Nv 5) | Clique ou foco + Enter | D-pad/analógico + `A` |

`LT` também é banir carta no level up e descer no voo Dev — contextos
separados (menu aberto bloqueia gameplay). Mira do chicote segue a câmera;
no gamepad há assistência leve (mesma configuração das outras armas) que
puxa o arco para o alvo válido mais central dentro de ~14°.

## Ataque principal e Marca do Condutor

- Arco legível de **9 m / 110°** na direção da câmera, visual em leque +
  linha do chicote até o alvo primário. **14 de dano a cada 0,42 s**
  (dano baixo de propósito), falloff até −35% na borda do arco, teto de
  **10 alvos por chicotada**.
- Todo atingido ganha **Marca do Condutor por 5 s** (anel + losango;
  primária âmbar maior = alvo mais central; secundárias verde-azuladas).
  Teto de 16 marcas. Vale para monstros, elites, boss e **segmentos**
  (chave alvo+segmento, igual ao contrato de dano existente).
- Cobertura sólida bloqueia por alvo (raycast até a hurtbox); escudeiro
  de frente reduz o dano do chicote — flanquear continua valendo.
- Acertar alimenta o Chamado: **−0,25 s de recarga por alvo, teto
  −0,90 s por chicotada**. Errar tudo não alimenta nada.

## Espíritos (invocações)

- Começa com **2 espíritos-lobo procedurais pooled** (pool fixo de
  6 espíritos + 1 Guardião criados uma vez; sem colisão — não bloqueiam
  jogador nem projéteis, e projéteis inimigos passam por eles).
- IA simples e barata: varredura de alvos a cada 0,12 s, retarget por
  espírito a cada ~0,15 s, cobertura só no instante da mordida.
  Prioridade: **marca primária** > outras marcas > monstro próximo do
  jogador (raio de agressão ~12 m + magnetismo). Seguem o jogador em
  formação quando não há alvo; teleportam de volta se ficarem a mais de
  ~33 m ou presos por 1,2 s.
- Mordida: **48 de dano a cada 0,85 s no marcado**. **Sem marca: dano
  ×0,40 e intervalo ×1,70** — a classe não joga sozinha; sem renovar a
  marca o DPS passivo cai para ~27 (ver tabela). Espírito não tem HP
  (intocável neste protótipo; quem tem HP é o Guardião).

## Especial — Chamado (F / LT, recarga 16 s)

- Reúne as invocações e ordena **ataque coordenado por 3,5 s**
  (dano ×1,20, intervalo ×0,70) focando a marca primária: espíritos
  avançam para um anel ao redor do marcado; o Guardião salta nele.
- Concede **escudo curto** (14 + 2/espírito, ou 30 no Guardião; +10 se
  usado sem marca, virando reagrupar + escudo).
- HUD compacto (pill inferior) mostra espíritos/Guardião, tempo da marca
  e recarga/pronto do Chamado com o prompt do dispositivo atual.

## Caminhos (escolha no nível 5, irreversível na run)

Ao atingir o **nível 5** (depois de resolver level ups pendentes) abre um
modal pausado com as duas opções; a escolha vale o resto da run, persiste
entre segmentos de Boss Rush/Endless e limpa em run nova/restart.

### Matilha

- **4 espíritos no Nv 5 → 5 no Nv 9 → 6 no Nv 13** (teto do protótipo;
  o design futuro prevê 8). Dano por espírito cai com o tamanho
  (×1,0/×0,62/×0,56/×0,50 para 2/4/5/6) para o total não explodir linear.
- A marca **se espalha** do primário para 1 vizinho (2 no Nv 13) a 60%
  da duração, e **pula para o vizinho mais perto quando o primário cai**.
- No Nv 9+, mordida no marcado **respinga 35%** em até 3 vizinhos
  num raio de 2,6 m (cobertura respeitada).

### Guardião

- Os espíritos se fundem em **1 criatura grande com HP próprio**
  (420 + 25/nível + bônus de vida da build; regenera 1,2%/s após 5 s sem
  dano; se cair, **renasce em 9 s** junto ao jogador). HP no HUD e em
  rótulo 3D sobre ele.
- **Provocação**: monstros da preparação num raio de 12 m perseguem e
  batem no Guardião em vez do jogador (atirador continua mirando no
  jogador; **bosses ignoram provocação**).
- Mordida pesada **105 a cada 1,15 s** e **salto sísmico** no marcado
  (150 em área de 4,2 m, até 8 alvos, recarga 6,5 s; janela de 4,5–16 m).
  Dano cresce +4%/nível após o 5 (teto +32%) para acompanhar a Matilha.
- Sem marca, mordida também cai (×0,40 / intervalo ×1,70) e não salta.

## Escala com upgrades e itens comuns (caps)

| Fonte | Efeito no kit |
| --- | --- |
| Dano (upgrade/item/personagem/hazard) | Chicote, mordidas e salto na mesma proporção |
| Cadência | Chicote direto; intervalo das mordidas com expoente 0,7 (piso 0,50 s espírito / 0,62 s Guardião) |
| Duração (item, teto +60%) | Marca 5 s → até 8 s; coordenado e escudo do Chamado |
| Área (item, teto +45%) | Alcance/ângulo do arco (parcial), respingo e raio do salto |
| Magnetismo (upgrade/item) | Coleira/retorno e raio de agressão maiores (tetos +7 m/+5 m) |
| Velocidade de projétil | Velocidade de movimento dos espíritos (teto ×1,35) |
| Recarga de habilidade (item, teto −35%) | Recarga do Chamado 16 s → até ~10,4 s |
| Crítico/proc/roubo de vida | Rolam por acerto do chicote e das mordidas (caps existentes) |
| Cometa Gêmeo (projétil extra) | Chance de segunda chicotada de 50% no primário |
| Vida máxima/vitalidade | HP do Guardião (+50% do bônus) |

## Balanceamento inicial (personagem base, alvo único)

DPS teórico das outras armas: 167–182. Kit do Chicote:

| Cenário | Chicote | Invocações | Salto | Chamado* | Total |
| --- | ---: | ---: | ---: | ---: | ---: |
| Início, marcado | 33 | 113 | — | ~18 | **~164** |
| Início, sem marca (passivo) | 0 | 27 | — | 0 | **~27** |
| Matilha Nv 13, marcado | 33 | 169 | — | ~27 | **~229** |
| Guardião Nv 13, marcado | 33 | 121 | 31 | ~19 | **~204** |

\* Chamado amortizado na recarga cheia; acertar o chicote encurta a
recarga, mas exige ficar a ≤9 m do boss renovando a marca — o risco é o
preço do uptime alto dos espíritos. Contra o modelo de TTK da etapa 29
(arma base ~175), o kit marcado fica na mesma faixa: boss não deve cair
nem muito mais rápido nem virar esponja só pela troca de arma. Em horda,
o arco marca até 10, mas o dano por alvo é baixo e os espíritos são de
alvo único (respingo só na Matilha Nv 9+): limpar grupo continua sendo
trabalho de Dispersão/Orbe/habilidades. Sem invencibilidade: escudo do
Chamado é curto e o jogador precisa se expor no alcance médio.

## Performance

Pool fixo (7 criaturas + 12 visuais de marca), zero colisão nas
invocações, varredura de alvos a 0,12 s compartilhada, retarget
escalonado, raycast só em chicotada/mordida/salto. Caps: 6 espíritos (7 com Clone Imperfeito),
10 alvos/chicotada, 16 marcas, 8 alvos/salto, 3 respingos. Nada muda no
diretor de pressão, cap de monstros ou overlay de FPS (etapas 29–31).

## Limitações honestas do protótipo

- Espíritos da Matilha são intocáveis (sem HP/morte em área do design);
  só o Guardião tem HP e pode cair.
- Matilha para em 6 (design previa 8) e mortes não geram espíritos
  temporários; o espalhar/pular da marca + respingo ocupam esse papel.
- Provocação vale só para monstros da preparação; atirador mira no
  jogador e bosses ignoram o Guardião.
- Amuletos funcionais desde a etapa 37 interagem com o Chicote
  (Pacto de Sangue, Coleira Curta, Clone Imperfeito +1 espírito,
  Ampulheta no Chamado — ver `docs/AMULETS.md`); personagem novo
  continua fora: Nilo segue "em breve".
- Sensação de comando (tempo de marca, velocidade dos espíritos,
  legibilidade do arco) só o playtest valida.
