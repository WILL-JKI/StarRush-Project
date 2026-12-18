# StarRush

**Versão atual: `0.2.0-alpha`** (exibida também na tela de título e no hub). Histórico em [`CHANGELOG.md`](CHANGELOG.md); build, CI e release em [`CONTRIBUTING.md`](CONTRIBUTING.md).

Protótipo 3D de **Boss Rush** feito em **Godot 4.8**. Você controla a **Tsuba** em arenas de teste e enfrenta bosses a partir do hub. Os bosses atuais são o **Rei Geleia**, uma geleia coroada simples e fácil de acertar para novos jogadores; o **Destroyer Serpent**, uma serpente metálica procedural com vários ataques e uma fase 2 colossal; e **Aurelia & Serena — Irmãs da Dança**, duelistas procedurais com duas barras de vida: Aurelia corpo a corpo e Serena maga à distância, em coreografia sincronizada na fase 2; e **Vesper, a Tecelã do Eclipse**, mariposa-aranha celestial com âncoras destrutíveis que expõem o núcleo e uma fase Eclipse que apaga a arena.

O loop pretendido é estilo Vampire Survivors/Megabonk: escolher um **terreno** (Floresta 1, 2, 3, 4...), se preparar derrotando monstros e juntando upgrades, e então enfrentar o boss dono do terreno. A seleção de terrenos, a fundação da preparação, a escolha de upgrades e a transição formal para o boss já existem: ao entrar, o timer do terreno começa, monstros surgem em horda e dropam XP; subir de nível pausa o jogo e oferece 3 cartas; nos últimos 10 segundos há aviso de contagem e, quando o tempo acaba (ou ao invocar antes com **B**), o boss do terreno surge com telegraph e um breve respiro antes de a luta começar. Derrotar o boss conclui o terreno e desbloqueia o próximo. As moedas da run são permanentes e alimentam a **loja fora da run** no hub (personagens, habilidades novas no pool de level up e opções como Modo Expert e Troca de Boss), com progresso salvo entre sessões. Personagem e **arma inicial** são escolhas horizontais fora da run: a seleção de arma é salva separadamente para cada personagem.

## Requisitos

- Godot **4.8** (renderer `Mobile`, física `Jolt Physics`).
- No Windows, o projeto está configurado para usar `D3D12`.
- Não há etapa de build separada para rodar o protótipo: abra o projeto no Godot e execute a cena principal.

## Como rodar

1. Abra a pasta do projeto no Godot 4.8 (o arquivo `project.godot` fica na raiz).
2. Rode o projeto (F5) ou o executável exportado. A cena principal é a tela de título `res://arenas/main_menu.tscn`; escolha **Jogar**.
3. No hub, aproxime-se de um portal e pressione **E**.
   - O portal de **Terrenos** abre a seleção de terreno (Floresta 1/2/3/4) antes de entrar.
   - Os outros portais levam para a planície natural (teste visual) e para a arena inicial.

Fluxo principal de teste:

```text
main_menu -> Jogar -> hub (debug_hub) -> selecionar terreno -> boss_arena (preparação com timer/monstros/XP) -> boss surge -> R reinicia a run
```

## Build Windows/Linux

Os presets versionados em `export_presets.cfg` geram executáveis x86_64 com o PCK embutido:

| Preset | Saída |
| --- | --- |
| `Windows Desktop` | `build/windows/StarRush.exe` |
| `Linux` | `build/linux/StarRush.x86_64` |

Exportar exige os **export templates do Godot 4.8 stable**, da mesma versão do editor. Instale-os em **Editor > Manage Export Templates** (ou pelo pacote `.tpz` oficial) e depois use **Project > Export**. A pasta `build/` não é versionada. O executável do Windows ainda não tem assinatura digital, então o SmartScreen pode avisar em outras máquinas.

Validação local sem dependências externas (estrutura, versão, presets, workflows e, com `GODOT_BIN` definido, import + cenas principais headless):

```powershell
$env:GODOT_BIN = "C:\caminho\para\Godot_v4.8-stable_win64.exe"
python tools/validate_project.py
```

```bash
GODOT_BIN=/caminho/para/Godot_v4.8-stable_linux.x86_64 python3 tools/validate_project.py
```

No GitHub, `.github/workflows/validate.yml` valida push/PR com o Godot 4.8 fixado e cache; `.github/workflows/export.yml` é manual e publica os builds Windows/Linux como artefatos. Detalhes e comandos de exportação por CLI estão em [`CONTRIBUTING.md`](CONTRIBUTING.md).

## Terrenos

Cada terreno tem duração de preparação, boss próprio e tema visual, e os terrenos desbloqueiam em sequência servindo como nível de dificuldade:

| Terreno | Identidade / hazard | Preparação | Boss | Desbloqueio |
| --- | --- | --- | --- | --- |
| Floresta 1 | Clareira Gelatinosa — Poças de Geleia desaceleram | 5 min | Rei Geleia | Liberada |
| Floresta 2 | Fundição Abandonada — Conduítes Elétricos descarregam | 10 min | The Destroyer | Concluir a Floresta 1 |
| Floresta 3 | Palco do Compasso — círculos buffam dano/cadência | 10 min | Aurelia & Serena | Concluir a Floresta 2 |
| Floresta 4 | Jardim do Eclipse — sombra desacelera, luz acelera | 10 min | Vesper, a Tecelã do Eclipse | Concluir a Floresta 3 |

Cada terreno também tem **3 objetivos secundários opcionais** no HUD (elites, eventos, gemas, abates, itens, nível, uso do hazard ou invocação antecipada), pagando moedas bônus e às vezes um item. Eles aparecem nos cartões do hub e no resultado, mas nunca bloqueiam a conclusão nem o próximo terreno. Props como cogumelos, cristais, pilares e obeliscos são cobertura sólida; só as cortinas da Floresta 3 são decorativas.

Selecionar um terreno sincroniza o boss e o multiplicador de HP de dificuldade; o ajuste manual de HP do hub multiplica por cima (ajuste ≠ 1.0x é debug: a run não credita moedas nem conclui). A troca manual de boss é override de debug, exceto com a **Troca de Boss** comprada em terreno já concluído, quando vira escolha legítima e persistida. Desbloqueios, conclusões, moedas e compras persistem no save (`user://starrush_save.json`); para testar a Floresta 2/3/4 sem jogar a anterior, use **F1** e os botões de desbloquear/concluir terrenos (só na sessão, sem gravar). Concluir a Floresta 4 registra a conclusão no save; não há Floresta 5 por enquanto.

## Preparação (run)

Ao entrar na arena, começa a preparação: HUD limpo com HP, XP/nível, timer, objetivos secundários no canto inferior direito e chips da build no inferior esquerdo. Monstros procedurais surgem em anel ao redor da Tsuba sob um **diretor de pressão**: cada monstro custa ameaça conforme vida, velocidade, dano e papel, e novas entradas só acontecem se couberem no orçamento do momento — ondas de 75s com pico e **respiro** para recuperar, adaptação ao seu ritmo de abates (atrás: menos entradas; dominando: composição mais perigosa) e cap de 52–80 vivos conforme o terreno. Nada de torneira infinita acumulando até travar. Além de perseguidor, rápido e tanque, os arquétipos novos mudam a decisão de posicionamento: **atirador** mantém distância e dispara com telegraph (cobertura bloqueia), **investidor** telegrafa a linha e avança, **escudeiro** quase não toma dano de frente (flanqueie), **invocador** gera perseguidores e acelera aliados próximos, e **explosivo** acende o pavio e detona em área. Cada um entra num ponto da preparação e tem limite de vivos por tipo. **Elites** raros e maiores, com coroa e modificador legível (Veloz, Blindado, Explosivo ou Regenerador), pagam item + moedas bônus. **Eventos** de preparação — Enxame direcionado, Caçada a um elite e Chuva de Gemas — mostram objetivo no HUD e recompensam item + moedas. **Itens comuns acumuláveis** (estilo Risk of Rain 2) caem de fontes controladas — elite e baú (aos 35% da preparação) oferecem **escolha entre 2**, evento/objetivo/altar (70%) dropam 1 e a horda raramente dropa — e empilham sem teto prático com retorno decrescente (16 comuns: dano, cadência, velocidade, dash, vida, escudo, regen, armadura, magnetismo, XP, crítico, projétil, duração, área, proc ao acertar e explosão ao abater). Chips `ícone ×N` ficam no HUD; na **pausa > Itens comuns** dá para vender stacks por moedas da run, trocar 3 comuns por 1 incomum/raro e reroll 2→1, com confirmação e limites anti-farm. **Itens consumíveis** temporários continuam caindo raramente da horda (cura, ímã, nova, escudo, relógio, moedas). Detalhes em `docs/COMMON_ITEMS.md`. Derrotar monstros dropa gemas de XP com magnetismo; subir de nível pausa a run e abre a escolha de 1 entre 3 cartas de upgrade (clique ou teclas **1/2/3**; vários level ups enfileiram). Nos últimos 10 segundos, um aviso conta a chegada do boss. Ao zerar, os monstros e projéteis somem, as gemas de XP continuam coletáveis e o boss surge num anel de telegraph com ~2,2s de respiro (congelado e sem hurtbox) antes de atacar; level up pendente abre a escolha antes de a luta começar. **R** reinicia a run inteira.

### Invocação antecipada, escala e recompensa

Depois de 45s de preparação, **B** arma a invocação antecipada mostrando bônus e custo, e **B** de novo confirma (sem acidente de tecla única). Invocar antes rende bônus de moedas proporcional ao tempo restante (até +80% da recompensa base) e deixa o boss até +6% mais forte. O HP do boss também escala moderadamente com o nível da build versus o nível esperado do terreno (±4% por nível, entre ×0,80 e ×1,30), para build forte não trivializar nem build fraca bater numa parede; a escala continua registrada no resultado/F1, sem ocupar a tela durante a luta. Vitória paga a recompensa base do terreno (100/180/260/360 moedas) + bônus; derrota paga parcial de 15% a 50% conforme o avanço. A tela de resultado resume terreno, boss, nível, abates, build e recompensa, com **R** repetir, **N** ir ao próximo terreno desbloqueado e **E** voltar ao hub. Trocar o boss manualmente no hub é debug e não conclui nem desbloqueia terreno (salvo Troca de Boss comprada em terreno concluído, com recompensa normal). As moedas são permanentes: creditadas uma única vez por run no save, inclusive na derrota parcial; run de debug não credita: qualquer intervenção do F1 na run (timer, spawns, XP, upgrades, cura, atributos, god mode/voo, manipulação do boss, objetivo/hazard/evento/item de teste), HP manual, boss manual ou terreno desbloqueado só na sessão marcam a run como debug — sem moedas, conclusão, estatísticas nem conquistas.

### Upgrades da run

O pool mistura status e habilidades automáticas, com raridades (comum/incomum/raro/épico/especial), limite de stacks por carta e tags visíveis nas cartas (`#gelo`, `#elétrico`, `#dash`...); o HUD mostra chips curtos da build/sinergias e a pausa traz o detalhe completo. Status: dano, cadência, velocidade, vida máxima, velocidade do projétil, magnetismo de XP, recarga do dash, regeneração, armadura e ganho de XP. Habilidades do pool base: **Lâminas Orbitais**, **Pulso Nova**, **Míssil Buscador** e **Campo Glacial** (zonas que ferem e desaceleram monstros; bosses tomam o dano, mas não a lentidão). Habilidades compradas na loja (**Corrente Elétrica**, **Chuva de Meteoros**, **Drone Companheiro** e **Espinhos do Dash**) entram nesse pool; sem comprar, nunca aparecem. Todas ferem monstros e bosses e escalam com stacks.

**Sinergias** recompensam montar conjuntos: Circuito Fechado (Corrente + Cadência), Terreno Hostil (Gelo + área), Passo Cortante (Espinhos + recarga do dash), Esquadrão Orbital (Drone + Lâminas) e Bombardeio Coordenado (Míssil + Meteoros). **Evoluções** aparecem como carta especial garantida quando a habilidade está no máximo e o parceiro certo foi pego: Corona de Lâminas, Tempestade Perfeita e Zero Absoluto. A build é só da run: reiniciar com **R** limpa upgrades, sinergias, evoluções e banimentos e restaura os stats base do personagem.

## Personagens e armas iniciais

Tsuba, Yuna e Bram compartilham o modelo rigado por enquanto, mas têm silhueta procedural, cores e arma flutuante próprias no hub e na arena. Passivas: **Tsuba — Equilíbrio** (+6% velocidade de projétil, sem penalidade; recomenda Bolt), **Yuna — Cometa** (+12% velocidade, dash 15% mais rápido, −10% HP; recomenda Rajada) e **Bram — Baluarte** (+25% HP, +10% dano, escudo inicial de 25; mais lento e projétil 6% mais lento; recomenda Orbe). A recomendação é só guia: qualquer personagem pode equipar qualquer arma desbloqueada, e a escolha fica salva por personagem.

**Chicote de Invocação (etapa 32, primeira arma/classe de design jogável):** chicote em arco de 9m e dano baixo aplica a **Marca do Condutor**; 2 espíritos priorizam o marcado e causam dano extra nele (sem marca, batem fraco — a classe não joga sozinha). **Chamado [F/LT]** reúne os espíritos, ordena ataque coordenado e dá escudo curto; no **nível 5** você escolhe, para o resto da run, entre **Matilha** (4→5→6 espíritos, marca se espalha) e **Guardião** (1 criatura grande com HP próprio, provocação de monstros e salto sísmico). Loja: 340 moedas, exige concluir a Floresta 1; qualquer personagem equipa. Detalhes e números: `docs/SUMMONING_WHIP.md`.

**Amuletos funcionais:** durante a preparação, altares oferecem **1 amuleto entre 3 ou recusa por moedas/XP** (~2 escolhas na Floresta 1, 1ª por volta de 60–90s). São 15 amuletos de benefício+custo reais, limite de 3 por run sem duplicar (com substituição quando cheio), persistindo entre segmentos e sumindo em nova run. Números/caps em `docs/AMULETS.md`. **Design futuro (em breve):** Nilo, o Cartógrafo do Vazio, Sable, a Colecionadora de Dívidas, e 6 armas/classes (incl. **Ferrão do Eclipse**) seguem como prévia **em breve** no códice, fora de loja/seleção/save. Documento completo: `docs/DESIGN_PERSONAGENS_ARMAS_AMULETOS.md`.

DPS teórico abaixo usa personagem base, sem upgrades/hazard/modificadores/tempo de mira. Dispersão pressupõe os 3 projéteis acertando; Lança/Orbe mostram alvo único (perfurar/área somam contra grupos, com falloff/teto):

| Arma | Dano | Cadência | Vel. projétil | Alcance | Especial | DPS teórico | Desbloqueio |
| --- | ---: | ---: | ---: | ---: | --- | ---: | --- |
| Bolt Equilibrado | 35 | 0,20s | 48 | ~96m | Preciso e versátil | 175 | Inicial |
| Dispersão Tripla | 3×15 | 0,27s | 38 | ~24m | Leque de 7° | 167 (3 acertos) | 160 moedas |
| Rajada Cometa | 10 | 0,055s | 52 | ~70m | Leve dispersão | 182 | 220 moedas + concluir Floresta 1 |
| Lança Perfurante | 105 | 0,62s | 34 | ~82m | Perfura +4, falloff ×0,78 | 169 | 300 moedas + concluir Floresta 1 |
| Orbe do Eclipse | 78 | 0,46s | 27 | ~59m | Explosão 3,6m, até 8 alvos | 170 | 380 moedas + concluir Floresta 2 |
| Chicote de Invocação | 14 (arco) | 0,42s | — | arco 9m/110° | Marca do Condutor + 2 espíritos; Chamado [F]; Matilha/Guardião no Nv 5 | ~164 kit marcado (~27 sem marca) | 340 moedas + concluir Floresta 1 |

Todas respeitam cobertura sólida, escudo frontal do escudeiro (flanquear continua valendo), mira de mouse/gamepad com assistência leve e os upgrades de dano/cadência/velocidade de projétil. Projéteis são reutilizados em pool (teto de 80) e limpos na transição/restart sem destruir o pool. O Desafio Diário fixa uma arma entre as desbloqueadas pela seed do dia.

## Loja fora da run e save

No painel de terrenos do hub, **Abrir Loja** mostra saldo, personagem e estatísticas, com abas **Personagens / Armas / Habilidades / Opções** e compra com confirmação:

| Item | Preço | Efeito |
| --- | ---: | --- |
| Yuna, a Cometa (personagem) | 300 | +12% velocidade, dash recarrega 15% mais rápido, −10% vida máxima |
| Corrente Elétrica (habilidade) | 180 | Entra no pool: raio que salta entre inimigos |
| Chuva de Meteoros (habilidade) | 240 | Entra no pool: meteoros telegrafados em área (exige concluir a Floresta 1) |
| Modo Expert (opção) | 250 | Orçamento de ameaça +18% e monstros mais fortes, boss +25% HP, recompensa +50% (exige concluir a Floresta 1) |
| Troca de Boss (opção) | 600 | Em terreno concluído, enfrentar outro boss com recompensa normal (exige concluir a Floresta 1) |
| Bram, o Baluarte (personagem) | 450 | Tanque: +25% vida, +10% dano, escudo inicial de 25 por run; mais lento (exige concluir a Floresta 2) |
| Drone Companheiro (habilidade) | 260 | Entra no pool: drone orbital que atira; stacks 3/5 adicionam drones (exige concluir a Floresta 1) |
| Espinhos do Dash (habilidade) | 220 | Entra no pool: dash deixa trilha que fere e desacelera monstros (exige concluir a Floresta 1) |
| Mesa de Estratégia (opção) | 320 | Por run: 2 rerolls de cartas **[Q]** e 1 banimento **[Shift+1/2/3]** no level up (exige concluir a Floresta 1) |
| Dispersão Tripla (arma) | 160 | 3 projéteis em leque, curto alcance |
| Rajada Cometa (arma) | 220 | Cadência extrema, dano baixo (exige concluir a Floresta 1) |
| Lança Perfurante (arma) | 300 | Tiro pesado que perfura alvos/segmentos (exige concluir a Floresta 1) |
| Orbe do Eclipse (arma) | 380 | Explosão em área (exige concluir a Floresta 2) |
| Chicote de Invocação (arma/classe) | 340 | Marca + espíritos invocados, Chamado [F], caminho no Nv 5 (exige concluir a Floresta 1) |

A loja vende desbloqueios horizontais, não status permanente. O **Modo Expert** liga/desliga no hub ou na loja e aparece no HUD e no resultado. A **Troca de Boss** nunca conclui nem desbloqueia terreno pela primeira vez. Tudo persiste em `user://starrush_save.json` (JSON versionado, com backup `.bak`, migração de saves antigos e recuperação de arquivo corrompido); o **F1** tem dar moedas de teste e resetar o save com confirmação.

## Modos de jogo

No painel do portal, escolha o modo antes do terreno (teclado/gamepad navegam nos botões):

- **Normal** (sempre disponível): um terreno, preparação e o boss dele. É o único modo que conclui/desbloqueia terreno.
- **Desafio Diário** (após concluir a Floresta 1): a seed da data local fixa terreno, personagem e arma entre os desbloqueados, 3 modificadores legíveis (positivo/desafio/misto, ex.: XP Abundante, Horda Densa, Canhão de Vidro, Dash Infinito, Cartas Raras) e 2 cartas iniciais. Recompensa normal + **bônus de 150 moedas só na primeira vitória do dia**; repetir no mesmo dia é treino. Melhor score/data ficam salvos, sem servidor.
- **Boss Rush** (após concluir as 4 Florestas): os 4 bosses em sequência, cada um no seu terreno/hazard, com preparação curta (90s, depois 75s), build mantida, cura de 35% entre bosses e timer total. Paga 55% da base de cada terreno por boss + 250 ao completar; morrer encerra (parcial do segmento atual + acumulado).
- **Endless** (após concluir a Floresta 4): ciclos de 3 minutos de preparação + boss, girando pelos terrenos, com escala de inimigos/boss de +12% por ciclo, cura de 25% ao avançar e build mantida. Paga 50 + 30×ciclo moedas por boss; o objetivo é sobreviver — morrer encerra e grava o recorde de ciclo/tempo/abates.

Modos especiais aceitam o Modo Expert empilhado, mostram recordes no hub/códice, entram no histórico com modo/seed/ciclo e têm conquistas próprias. Runs de debug (F1, HP manual, god/fly, modo ainda bloqueado) não creditam moedas nem recordes.

## Conquistas, códice e estatísticas

No painel de terrenos do hub, **★ Códice / Conquistas / Estatísticas** abre um painel com abas (mouse, foco de teclado ou teclas **1–9**; **Esc** fecha):

- **Conquistas**: 38 objetivos de longo prazo — primeira vitória, cada boss, todos os terrenos, Modo Expert, invocação antecipada, elites, eventos, objetivos secundários, evolução, sinergias, compras, elenco completo, nível alto, boss sem tomar dano e mais. Cada uma mostra progresso, paga moedas uma única vez ao desbloquear (com toast na tela) e algumas concedem um **título cosmético** equipável.
- **Estatísticas**: runs/vitórias/derrotas por terreno, boss, personagem e arma inicial; abates por arquétipo e elites por modificador; gemas, itens, eventos e objetivos; invocações antecipadas e vitórias Expert; moedas ganhas/gastas; tempo jogado/preparação/boss; maior nível; dano causado/recebido; sinergias e evoluções usadas.
- **Histórico**: as últimas 20 runs legítimas com data, terreno, personagem, resultado, arma, nível, abates, moedas e build.
- **Códice** (Bosses / Inimigos / Habilidades / Terrenos / Personagens / Armas / Itens / Amuletos): descrição, dicas, stats base e contadores de encontros/abates/vitórias. Entradas começam como **???** e revelam ao encontrar, derrotar, comprar ou concluir; entradas **em breve** (Nilo/Sable e armas/classes de design) são prévia consultável, fora da contagem de desbloqueadas; amuletos revelam ao aceitar num altar.

Runs de debug (qualquer intervenção do F1 na run, ajuste manual de HP, boss manual sem Troca comprada, terreno desbloqueado só na sessão) não contam para moedas, estatísticas, conquistas nem códice. Abrir o painel F1 sem intervir, e a invocação antecipada legítima, não marcam debug.

## Controles

As ações ficam no **InputMap** do `project.godot` (`Project Settings > Input Map`), não são registradas em código.

| Ação | Tecla/botão | Uso |
| --- | --- | --- |
| `move_left` / `move_right` / `move_forward` / `move_back` | `A`/`D`/`W`/`S` ou setas | Mover a Tsuba |
| `jump` | `Espaço` | Pular (segurar = alto, soltar cedo = curto), pulo duplo e wall jump; coyote time e jump buffer perdoam o timing |
| `dash` | `Shift` | Toque: dash com invulnerabilidade. Segurar: correr. Aceleração, frenagem e reversão têm inércia curta e firme, sem patinar |
| `primary_attack` | Botão esquerdo do mouse | Disparo mirado pela câmera (com o Chicote: chicotada em arco que marca) |
| `weapon_special` | `F` | Especial da arma: Chamado do Chicote de Invocação (remapeável) |
| `interact` | `E` | Usar portais/portas; voltar ao hub no resultado |
| `summon_boss` | `B` | Armar/confirmar invocação antecipada do boss |
| `next_terrain` | `N` | Ir ao próximo terreno na tela de vitória |
| `restart_encounter` | `R` | Reiniciar o combate na Boss Arena |
| `toggle_dev_mode` | `F1` | Abrir/fechar o Modo Dev |
| `fly_down` | `Ctrl` ou `C` | Descer no modo voo do Modo Dev |
| — | Mouse / scroll | Girar a câmera / zoom (em 1ª pessoa, scroll ajusta o FOV) |
| `toggle_camera` | `V` | Alternar primeira/terceira pessoa |
| `pause_game` | `Esc` ou `P` | Pausar (arena) / abrir menu (hub); fecha painéis abertos primeiro |
| `open_settings` | `F2` | Configurações de áudio, câmera, acessibilidade e vídeo |
| `open_help` | `H` | Ajuda, controles e rever tutorial |
| `reroll_cards` / `ban_card` | `Q` / `Shift` (+`1/2/3`) | No level up com Mesa de Estratégia: reroll das cartas / banir carta focada ou numerada |

### Gamepad e remapeamento

Teclado/mouse e controle funcionam **juntos**, e os prompts na tela (HUD, tutorial, ajuda, botões) seguem o último dispositivo usado:

| Gamepad | Uso |
| --- | --- |
| Analógico esquerdo / D-pad | Mover (magnitude analógica) |
| Analógico direito | Câmera (deadzone, curva, sensibilidade e inversão Y próprias) |
| `RT` | Atirar/chicotear, com mira assistida leve configurável |
| `LT` | Especial da arma (Chamado do Chicote); no level up, banir a carta focada |
| `A` / `B` | Pular/confirmar • Dash-correr/cancelar |
| `X` / `Y` | Interagir/portal • Invocar boss (2×) / próximo terreno |
| `LB` / `RB` | Zoom −/+ ou FOV em 1ª pessoa (no códice, cicla as abas; `LB` também é reroll) |
| `Share` | Alternar primeira/terceira pessoa |
| `Back` / `Start` / `R3` | Reiniciar run • Pausa • Ajuda |
| D-pad/analógico + `A`/`B` | Navegar em menus, loja, códice, configurações e cartas |

Em **Configurações (F2) > Remapear**, clique numa ação e aperte a nova tecla/botão/eixo (Esc/B cancela a captura). Cada ação tem binding primário de teclado/mouse e de gamepad, além de alternates fixos (setas, D-pad, `P`...). Se a nova entrada já for de outra ação do mesmo contexto, elas **trocam** de lugar; pausa, confirmar e cancelar são protegidas e nunca ficam sem botão. Dá para restaurar os controles padrão sem mexer no resto das configurações. Vibração (dano, boss, vitória) tem intensidade própria e pode ser desligada. Conectar um controle avisa na tela; desconectar o que está em uso pausa a arena com segurança.

## Idioma (português/inglês)

Em **Configurações (F2) > Idioma**, escolha **Automático**, **Português** ou **English**. Automático usa o idioma do sistema (português vira PT; inglês e demais idiomas viram EN). A troca é imediata, inclusive com menus abertos, e fica salva nas configurações — não no save de progresso. Hub, HUD, cartas, loja, códice, conquistas, pausa, ajuda, tutorial e nomes/descrições de terrenos, bosses, inimigos, itens e modificadores são traduzidos; nomes próprios (Tsuba, Yuna, Bram, Aurelia, Serena, Vesper) são preservados e títulos descritivos são traduzidos (ex.: Rei Geleia → Slime King). O painel DevMode (**F1**) permanece em português por ser ferramenta interna de debug. Texto sem tradução cai para o português.

## Áudio, configurações, pausa e tutorial

O jogo tem **áudio 100% procedural**, sem arquivos de som: efeitos sintetizados em runtime (tiro, acertos, mortes, XP, level up, compra, dash, elites/eventos, boss, vitória/derrota) com limites anti-spam, e música ambiente em loop que muda entre hub, preparação e boss, com tom levemente diferente por terreno.

**Esc/P** (ou **Start**) pausa de verdade na arena (continuar, configurações, ajuda, reiniciar ou voltar ao hub) e abre o menu no hub. **F2** abre as configurações: idioma automático/português/inglês, câmera preferida (terceira pessoa é o padrão), FOV e balanço de cabeça da primeira pessoa, indicadores direcionais, volumes geral/SFX/música e mute, sensibilidade do mouse, inverter Y, deadzone/curva/sensibilidade do gamepad, mira assistida, vibração, remapeamento de controles, tremor de câmera, intensidade de flashes, hitstop, números de dano, tamanho do HUD/fontes, telegraphs em alto contraste, qualidade de partículas, desempenho (overlay de FPS desligado/FPS/detalhado no canto da tela), tela cheia, resolução e VSync — tudo aplicado na hora, persistido separado do save de progresso e com botão de restaurar padrões. **H** abre a ajuda com objetivo, controles e leitura de combate.

Na primeira vez, um **tutorial contextual** curto acompanha os primeiros passos (mover/câmera, terrenos/loja, atirar/dash, XP, cartas e invocação do boss com **B**), avançando pelas suas ações sem bloquear o jogo; dá para pular com **Ctrl+Enter** e rever depois pela ajuda.

## Direção visual e legibilidade

O visual é 100% procedural (sem modelos ou assets externos): cada terreno tem paleta própria de céu, neblina, luz, chão, flora e props — Clareira Gelatinosa verde, Fundição azul-aço, Palco violeta/rosa e Jardim do Eclipse âmbar — com fundo escuro e contido para monstros, bosses e telegraphs saltarem da tela. A grade do chão é sutil, a borda da arena é listrada e os portais do hub têm faixa/anel coloridos e nomes legíveis de longe.

A leitura de combate usa código redundante (cor + forma, nunca só cor): **perigo** é laranja/vermelho com anel forte e forma honesta (o explosivo telegrafa um disco do tamanho real da explosão); **suas habilidades** têm anel interno ciano/branco; **área segura** é verde/ciano com anel espesso. Elites mostram símbolo + nome do modificador, o jogador tem contorno colorido e anel no chão para não sumir na horda, e cada boss muda de forma/cor na fase final. Nas configurações em abas, **telegraphs em alto contraste** trocam perigo para amarelo e seguro para ciano, a **escala do HUD** ajusta as fontes e a **qualidade de partículas** controla a quantidade/custo visual, mantendo tamanho legível mesmo na qualidade baixa.

## Modo Dev (F1)

O autoload `DevMode` (`core/dev_mode.gd`) abre um painel de debug com:

- modo voo e god mode;
- ajuste de velocidade, corrida, pulo, velocidade de voo e dano do disparo;
- cura do jogador;
- controles do boss atual (forçar fase 2, resetar e derrotar), encontrados pelo grupo `"boss"`;
- terreno atual/desbloqueados/concluídos e botões para desbloquear/concluir na sessão (teste, sem gravar) ou restaurar o progresso do save;
- save/loja/conquistas: saldo, compras, personagem/arma, expert, estatísticas, ciclar arma de teste (debug, sem crédito), dar +500 moedas (teste), conceder a próxima conquista sem moedas, somar +100 abates de teste e resetar o save com confirmação (limpa conquistas/histórico também);
- controles da run: timer −60s/10s, spawnar o boss agora (debug, sem bônus), invocar antecipado legítimo (com bônus), limpar/spawnar monstros (arquétipos/elite/eventos/item), dar XP, upgrades, sinergias/evoluções/estratégia de teste, ativar o hazard do terreno, completar o próximo objetivo (run vira debug), trocar para o próximo terreno e leitura de escala/último resultado;
- teleporte rápido entre hub, Boss Arena, planície natural e arena inicial.

## Estrutura do projeto

A organização é por entidade/funcionalidade. Evite criar pastas genéricas como `scenes/`, `scripts/` ou `models/` na raiz.

```text
res://
├── addons/                     # Plugins do editor (não mover)
├── arenas/                     # Hub de debug, Boss Arena e cenários de teste
│   ├── terrain_catalog.gd      # Catálogo de terrenos (duração, boss, unlock, tema, hazard, objetivos)
│   ├── terrain_identity.gd     # Props e hazard próprios de cada terreno
│   ├── main_menu.tscn/.gd      # Tela de título (cena principal)
│   ├── debug_hub.tscn/.gd      # Hub jogável/testes, portais e seleção de terreno/boss
│   ├── boss_arena.tscn/.gd     # Arena de combate; aplica tema e instancia o boss do terreno
│   ├── arena.tscn              # Arena simples inicial
│   ├── natural_plains.tscn/.gd # Cenário natural de teste visual
│   └── shaders/
├── bosses/
│   ├── boss_catalog.gd         # Catálogo de bosses disponíveis
│   ├── slime_king/             # Rei Geleia: controlador, visual gelatinoso, geleinhas e telegraphs
│   ├── destroyer_serpent/      # Destroyer: fachada + componentes de HP, corpo, movimento e ataques
│   ├── dance_sisters/          # Irmãs da Dança: controlador, atores procedurais, agulhas e telegraphs
│   └── vesper_weaver/          # Vesper: controlador, visual, âncoras, casulos/mariposas, agulhas e telegraphs
├── characters/
│   ├── shared/                 # Movimento/fachada do jogador e componentes de HP, câmera, arma e visual
│   └── tsuba/                  # Cena e modelos da Tsuba
├── core/
│   ├── game_settings.gd        # Configurações/acessibilidade/controles persistentes
│   ├── localization.gd         # Autoload de idioma PT/EN (auto/pt/en, troca imediata)
│   ├── localization_catalog.gd # Chaves estáveis + mapa PT->EN das superfícies existentes
│   ├── input_manager.gd        # Dispositivo atual, prompts, vibração e hot-plug
│   ├── audio_manager.gd        # SFX e música procedurais
│   ├── polish_overlay.gd       # Pausa, configurações, ajuda, tutorial e feedback
│   ├── dev_mode.gd             # Autoload do Modo Dev (F1)
│   ├── meta_progression.gd     # Autoload do save/moeda/loja fora da run
│   ├── weapon_catalog.gd       # Armas iniciais (stats/DPS/preço/requisito)
│   ├── design_catalog.gd       # Design: 5 personagens/7 armas-classes/15 amuletos (Chicote e amuletos jogáveis)
│   ├── amulet_catalog.gd       # Amuletos funcionais (etapa 37): 15 benefício+custo, raridades/pesos PT/EN
│   ├── amulet_choice_ui.gd     # Escolha de amuleto 1/3 ou recusa, substituição com slots cheios
│   ├── shop_catalog.gd         # Catálogo da loja e dos personagens
│   ├── shop_ui.gd              # Painel da loja no hub
│   ├── achievement_catalog.gd  # Catálogo de conquistas
│   ├── codex_catalog.gd        # Descrições/dicas do códice
│   ├── codex_ui.gd             # Conquistas/estatísticas/histórico/códice no hub
│   ├── upgrade_catalog.gd      # Cartas de level up
│   ├── run_build.gd            # Build da run e habilidades automáticas
│   ├── level_up_ui.gd          # Escolha 1 de 3 no level up
│   ├── pressure_director.gd    # Diretor de pressão: orçamento de ameaça, ondas, adaptação, modelo DPS/TTK
│   ├── common_item_catalog.gd  # Itens comuns acumuláveis: catálogo, fórmulas, venda/troca (etapa 30)
│   └── run_manager.gd          # Timer, spawner sob o diretor, XP/nível, transição, escala e recompensa
├── enemies/                    # Monstros procedurais da preparação + projétil do atirador
├── pickups/                    # Gemas de XP, itens consumíveis e pickups de itens comuns
├── docs/                       # Design, balanceamento, itens comuns e performance (PERFORMANCE.md)
├── tools/
│   └── validate_project.py     # Validação estrutural + Godot headless (só stdlib)
├── .github/workflows/          # CI de validação e exportação manual
├── export_presets.cfg          # Presets Windows Desktop/Linux x86_64
├── CHANGELOG.md                # Histórico de versões
├── CONTRIBUTING.md             # Ambiente, build, CI e release
├── AGENTS.md                   # Convenções e contratos para agentes de IA
└── project.godot
```

## Catálogo e contrato de bosses

Os bosses disponíveis ficam em `bosses/boss_catalog.gd`. Cada entrada tem `id`, `display_name`, `scene_path`, `spawn_position` e os textos de HUD/banner usados pela Boss Arena. O `debug_hub` popula a lista de seleção a partir do catálogo, e a `boss_arena` instancia a cena do boss escolhido em `DevMode.selected_boss_id`.

Para um novo boss funcionar no hub, na arena e no Modo Dev, a cena raiz dele deve seguir este contrato mínimo:

- entrar no grupo `"boss"` no `_ready()`;
- expor `current_hp` e `max_hp` (`float`);
- implementar `take_damage(amount, hit_pos, hit_segment)` e `reset_boss()`;
- emitir `health_changed(current_hp, max_hp)` e `defeated`;
- opcionalmente emitir `state_changed(state_name)` e `phase_changed(phase)` para atualizar o HUD;
- opcionalmente fornecer `get_health_bars()` (lista de `{label, current, max, color, visible}`) + sinal `health_bars_changed` para bosses com múltiplas barras — a arena renderiza uma barra por entrada e bosses comuns continuam com uma só;
- opcionalmente implementar `apply_health_multiplier(multiplier)`, `force_phase_two()` e `defeat_boss()` para HPs separados e controles do Modo Dev.

Depois disso, basta adicionar a entrada do boss no catálogo. Projéteis de boss devem entrar no grupo `"boss_projectile"` para a arena limpar todos no restart. Os detalhes e as convenções completas estão no `AGENTS.md`.

## Bosses

- **Rei Geleia (Soberano Gelatinoso):** boss de entrada da Floresta 1, inspirado no King Slime. Corpo gelatinoso grande e fácil de acertar (23.000 HP; luta alvo de ~60–90s com build esperada), coroa dourada, saltos telegrafados perseguindo o jogador, salto alto com slam e geleinhas invocadas que dá para derrotar. Abaixo de 38% de vida fica um pouco menor e mais rápido, com sequência curta de saltos.
- **The Destroyer (Serpente Metálica):** corpo segmentado procedural, ataques subterrâneos/aéreos, laser e fase 2 colossal com HP recarregado. Internamente é dividido em componentes de HP/fase, corpo visual, movimento/trajetória e ataques/estados, com a raiz como fachada do contrato de boss.
- **Aurelia & Serena (Irmãs da Dança):** duas barras de vida e estilos próprios. Aurelia (31.000 HP) é corpo a corpo — investidas telegrafadas, valsa de três passos, slam e círculo cortante — enquanto Serena observa sem hurtbox ativa. Quando Aurelia chega a metade da vida, Serena (26.000 HP) entra como maga à distância: leque de feitiços, runas que explodem, órbita arcana e reposicionamento com véu, sempre circulando o jogador. Na fase 2 há combinados, como a Prisão de Runas: Serena prende o jogador (aperte Shift/Espaço/WASD 3x para soltar) enquanto Aurelia telegrafa e avança. Cada irmã pode cair separadamente e a outra continua solo. O visual atual é procedural e pode ser substituído por modelos importados depois.

- **Vesper (Tecelã do Eclipse):** quarto boss, dona da Floresta 4, focada em controle de arena e posicionamento. Mariposa-aranha celestial flutuante (56.000 HP base) ligada por fios a 4 âncoras destrutíveis: quebrar âncoras expõe o núcleo e aumenta o dano recebido (até ×2.00 com as quatro, além de atordoar), sem deixar o boss invulnerável. Ela dispara leques de agulhas de luz, gira fios cortantes telegrafados, tece anéis quebrados com espaços seguros, planta casulos que viram mariposas perseguidoras e mergulha sobre o jogador. Abaixo de 45% de vida, o Eclipse escurece a arena e círculos de luz segura passam a importar: o pulso periódico pune quem ficar fora da luz.

## Câmera

A câmera mantém a distância do zoom ao passar por blocos/terreno: em vez de ser puxada para perto, o objeto entre a câmera e a Tsuba fica semitransparente até sair da linha de visão.

**Primeira pessoa é opcional** e terceira pessoa continua o padrão: aperte **V** (gamepad: **Share**, remapeável) ou escolha a câmera preferida em **Configurações (F2) > Câmera**. A troca é suave; o corpo some da câmera mas mantém a sombra, e a arma inicial vira um viewmodel procedural no canto da tela, com a cor do personagem. Em primeira pessoa o scroll/`LB/RB` ajusta o **FOV** (60–100) em vez da distância, o balanço de cabeça pode ser reduzido ou desligado, e setas direcionais avisam de onde veio o dano (vermelha) e ameaças próximas fora da visão (laranja) — tudo configurável e salvo nas preferências. Movimento, dash, pulo duplo, wall jump, tiro e mira assistida funcionam nos dois modos.

## Validação

Validação rápida via CLI (Windows), a partir da raiz do projeto:

```powershell
godot --headless --path . --log-file <caminho_log> --quit-after 3
```

Confira se o código de saída é `0` e se não há `ERROR:` ou `SCRIPT ERROR:` no log. Para validar a Boss Arena diretamente, rode a cena `res://arenas/boss_arena.tscn` do mesmo jeito. Headless confirma carregamento e erros de script, mas não substitui playtest de gameplay, câmera e sensação dos ataques.

O caminho recomendado é `python tools/validate_project.py` com `GODOT_BIN` apontando para o Godot 4.8: ele também confere versão/metadados, presets, workflows e abre hub, Boss Arena, planície natural e arena inicial. Exportação de verdade continua exigindo os templates 4.8 e teste do executável fora do editor.


A **previsão de pouso** vem ligada por padrão e mostra um anel ciano no chão onde você deve cair; desligue em Configurações > Acessibilidade se preferir a tela limpa. LB/RB troca as abas de configurações no gamepad.

## HUD limpo

Durante o gameplay ficam só o essencial: HP/XP no canto superior esquerdo, timer ou barra do boss no topo central, objetivos no canto inferior direito, chips da build no inferior esquerdo e evento/bônus/hazard ativo no superior direito quando relevante. Controles ficam no tutorial, ajuda e pausa; banners e conquistas entram em fila sem se sobrepor, e o resultado é um modal limitado com botões sempre visíveis.
