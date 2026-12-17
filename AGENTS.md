# AGENTS.md — Star Rush

Guia de contexto e convenções para agentes de IA que trabalham neste projeto Godot 4.

## Visão Geral
- **Projeto**: `StarRush` — protótipo de jogo 3D no estilo **Boss Rush**.
- **Engine**: Godot `4.8` (`Mobile` renderer, `D3D12` no Windows, física `Jolt Physics`).
- **Cena principal (`run/main_scene`)**: `res://arenas/debug_hub.tscn`.
- **Addons/Autoloads** (`project.godot`): `res://addons/godot_ai/plugin.cfg`, `res://addons/godot_omni/plugin.cfg`, `_mcp_game_helper`, `GameSettings` (`res://core/game_settings.gd`, preferências/acessibilidade), `AudioManager` (`res://core/audio_manager.gd`, áudio procedural), `PolishOverlay` (`res://core/polish_overlay.gd`, pausa/configurações/ajuda/tutorial/feedback), `MetaProgression` (`res://core/meta_progression.gd`, save/loja) e `DevMode` (`res://core/dev_mode.gd`), nessa ordem.

---

## Estrutura de Pastas

O projeto usa **organização por entidade/funcionalidade** (evite recriar pastas genéricas `scenes/`, `scripts/` ou `models/` na raiz):

```text
res://
├── addons/                     # Plugins do editor (não mover)
├── arenas/                     # Arenas de combate e protótipos de cenário
│   ├── terrain_catalog.gd      # Catálogo de terrenos/fases (duração, boss, unlock, tema)
│   ├── arena.tscn              # Arena simples inicial (movimentação básica)
│   ├── debug_hub.tscn          # Cena principal de debug com obstáculos, alvo e portais
│   ├── boss_arena.tscn         # Arena ampla (140x140m) com obstáculos e combate contra boss
│   ├── natural_plains.tscn     # Cenário natural de teste visual (relevos, rochas, grama)
│   └── shaders/
│       ├── boss_arena_floor.gdshader
│       ├── boss_arena_sky.gdshader
│       ├── natural_terrain.gdshader
│       └── stylized_grass.gdshader
├── core/
│   ├── game_settings.gd        # Autoload de configurações/acessibilidade (user:// separado do save)
│   ├── audio_manager.gd        # Autoload de SFX/música procedurais (pool, anti-spam, crossfade)
│   ├── polish_overlay.gd       # Autoload de pausa/configurações/ajuda/tutorial/feedback visual
│   ├── dev_mode.gd             # Autoload global do Modo Dev [F1] (voo, god mode, atributos, teleporte)
│   ├── meta_progression.gd     # Autoload do save/moeda/loja fora da run (user://)
│   ├── shop_catalog.gd         # Catálogo da loja e dos personagens jogáveis
│   ├── shop_ui.gd              # Painel da loja no hub (abas, compra com confirmação)
│   ├── upgrade_catalog.gd      # Cartas de level up (status + habilidades, unlock_id da loja)
│   ├── run_build.gd            # Build da run: stacks, stats derivados, habilidades automáticas
│   ├── level_up_ui.gd          # Tela de escolha 1 de 3 no level up
│   └── run_manager.gd          # Timer de preparação, spawner, XP/nível e abates da run
├── enemies/
│   ├── run_enemy.gd            # Monstros procedurais da preparação (pool, hurtbox damageable)
│   └── enemy_projectile.gd     # Projétil manual do atirador (cobertura bloqueia)
├── pickups/
│   ├── xp_gem.gd               # Gemas de XP com magnetismo (pool)
│   └── run_item.gd             # Itens consumíveis da run (cura/ímã/nova/escudo/relógio/moedas)
├── bosses/                     # Chefes do Boss Rush (1 subpasta por boss)
│   ├── boss_catalog.gd         # Catálogo de bosses (id, nome, cena, spawn e textos de HUD)
│   ├── slime_king/
│   │   ├── slime_king.tscn
│   │   ├── slime_king.gd          # Controlador/estados do Rei Geleia
│   │   ├── slime_king_visual.gd   # Corpo gelatinoso, coroa, hurtbox e squash
│   │   ├── slime_minion.gd        # Geleinhas invocadas
│   │   └── slime_telegraph.gd     # Círculo de pouso, onda e sombra
│   ├── destroyer_serpent/
│   │   ├── destroyer_serpent.tscn
│   │   ├── destroyer_serpent.gd    # Controlador/fachada e exports de balanceamento
│   │   ├── destroyer_health.gd     # HP e fase atual
│   │   ├── destroyer_body.gd       # Visual procedural, segmentos, hurtboxes, telegraph/laser
│   │   ├── destroyer_movement.gd   # Cabeça, trajetória e posicionamento dos segmentos
│   │   ├── destroyer_attacks.gd    # Máquina de estados e padrões de ataque
│   │   ├── serpent_projectile.gd
│   │   └── shaders/
│   │       └── boss_core.gdshader
│   ├── dance_sisters/
│   │   ├── dance_sisters.tscn
│   │   ├── dance_sisters.gd        # Controlador da batalha/coreografia
│   │   ├── dance_sister_actor.gd   # Visual procedural e hurtbox de cada irmã
│   │   ├── needle_projectile.gd
│   │   └── dance_telegraph.gd
│   └── vesper_weaver/
│       ├── vesper_weaver.tscn
│       ├── vesper_weaver.gd        # Controlador/estados da Tecelã do Eclipse
│       ├── vesper_visual.gd        # Mariposa-aranha procedural, núcleo e hurtbox
│       ├── vesper_anchor.gd        # Âncoras destrutíveis da teia
│       ├── vesper_minion.gd        # Casulos e mariposas menores
│       ├── vesper_projectile.gd    # Agulhas de luz
│       └── vesper_telegraph.gd     # Fios, anéis quebrados e círculos seguros
├── characters/                 # Personagens jogáveis e controlador compartilhado
│   ├── shared/
│   │   ├── player_controller.gd  # Movimento e fachada pública do jogador
│   │   ├── player_health.gd      # HP, dano, invulnerabilidade e god mode
│   │   ├── player_camera_rig.gd  # Mouse look, zoom, captura do mouse e fade anti-oclusão
│   │   ├── player_weapon.gd      # Ataque primário e instanciação do projétil
│   │   ├── player_visual.gd      # Outline, animações e partículas
│   │   └── player_bolt.gd
│   └── tsuba/
│       ├── tsuba.tscn
│       ├── models/             # Modelo ativo (Tsuba_rig.glb) e texturas extraídas
│       └── source/             # Modelo original sem rig (Tsuba.glb) e backup (.bak)
├── README.md                   # Visão geral, controles, estrutura e validação
└── project.godot               # Inclui o InputMap (seção [input])
```

---

## Sistemas e Contratos Importantes

### Jogador (`characters/shared/player_controller.gd`)
- O nó raiz do jogador entra no grupo `"player"` em `_ready()` e implementa `take_damage(amount, source_pos)` e `reset_health()`. Ele coordena movimento (andar/correr/dash/pulos/wall jump/voo) e é a fachada pública compatível para arena, projéteis e `DevMode`.
- Responsabilidades separadas em nós componentes filhos da cena do jogador: `Health` (`player_health.gd`: HP, dano, knockback, invulnerabilidade, god mode e sinais), `CameraRig` (`player_camera_rig.gd`: mouse look, pitch/yaw, zoom/scroll, sensibilidade/inversão das configurações e fade anti-oclusão), `Weapon` (`player_weapon.gd`: cooldown/dano, mira por raycast da câmera e `PlayerBolt`) e `PlayerVisual` (`player_visual.gd`: outline, `AnimationPlayer`, locomoção/pulo e partículas).
- **Câmera anti-oclusão**: o `SpringArm3D` usa `collision_mask = 0`, então blocos/terreno não puxam mais a câmera para perto e a distância do zoom é mantida. O `CameraRig` faz raycasts da câmera até a Tsuba (mais uma esfera ao redor da câmera para quando ela está dentro de um bloco) e deixa `GeometryInstance3D` de corpos estáticos oclusores semitransparentes (`transparency` alvo padrão 0.68), restaurando suavemente ao sair da linha de visão. Jogador, boss, hurtboxes e projéteis nunca desvanecem. Primeira pessoa ainda não existe; `camera_mode = "third_person"` marca o ponto de extensão futuro. Limitação: o fade é por instância inteira, então um terreno/mesh muito grande pode ficar semitransparente por inteiro enquanto oclui.
- **Prisão/root do jogador**: `apply_root(duration, escape_inputs)`, `clear_root()`, `is_rooted()` e sinal `root_changed` no controlador. Preso, o movimento para mas câmera e disparo continuam livres; apertar dash/pulo/movimento 3 vezes quebra a prisão (dash de escape não desloca). Anel de runas + `Label3D` mostram progresso. `reset_health()` e o restart da arena limpam o root; modo voo também.
- A fachada preserva sinais `hp_changed(current_hp, max_hp)`/`player_defeated` e propriedades dinâmicas delegadas como `current_hp`, `max_hp`, `god_mode`, `attack_damage`, configurações de câmera e outline. Ao ajustar exports de HP/câmera/arma/outline, edite o componente correspondente na cena; o `outline_color` customizado da Tsuba fica no nó `PlayerVisual` de `tsuba.tscn`.
- **Controles definidos no `InputMap` do `project.godot`** (seção `[input]`; não registrar ações em runtime):
  - Movimento: `WASD` / setas (`move_left`, `move_right`, `move_forward`, `move_back`)
  - Pulo, Pulo Duplo e Wall Jump: `Espaço` (`jump`) — inclui *wall slide*, janela *wall coyote* e `max_air_jumps = 1`
  - Dash / Corrida: `Shift` (`dash`) — toque aciona dash com invulnerabilidade; manter pressionado ativa corrida (`sprint_speed`, usando animação `"run"` quando existir no `AnimationPlayer`)
  - Disparo básico: `Clique Esquerdo` (`primary_attack`) — instancia `PlayerBolt` (`player_bolt.gd`) mirando via raycast da câmera
  - Interação com portais: `E` (`interact`); reiniciar combate: `R` (`restart_encounter`); invocar boss antecipado: `B` (`summon_boss`, duas teclas); próximo terreno no resultado: `N` (`next_terrain`); pausa/menu: `Esc`/`P` (`pause_game`); configurações: `F2` (`open_settings`); ajuda: `H` (`open_help`); Modo Dev: `F1` (`toggle_dev_mode`); descer no modo voo: `Ctrl`/`C` (`fly_down`)
  - Câmera: mouse capturado, zoom no scroll, sensibilidade/inversão Y vindas do `GameSettings`; `Esc` abre a pausa (que libera/recaptura o mouse), exceto com loja/terrenos/level up/DevMode abertos, que mantêm prioridade no fechamento
- **Contorno da personagem**: aplicado dinamicamente por `PlayerVisual.apply_stencil_outline()` duplicando os `BaseMaterial3D` da malha com `BaseMaterial3D.STENCIL_MODE_OUTLINE` (mantém o contorno apenas na silhueta externa, sem linhas internas).
- **Animações de `Tsuba_rig.glb`**: `jump`, `walk`, `run`, `clap`.

### Terrenos e Loop Principal
- **Loop pretendido** (estilo Vampire Survivors/Megabonk): o jogador escolhe um **terreno** (ex.: Floresta 1/2/3/4), passa a fase de preparação derrotando monstros e juntando upgrades de status/habilidades, e então o **boss dono do terreno** surge. O loop é se preparar para o boss. A fundação da run (timer/spawner/monstros/XP), o Rei Geleia, a escolha de upgrades no level up, a transição formal/invocação antecipada/desbloqueio sequencial (item 6) e save/moeda/loja fora da run (item 7) e o quarto boss Vesper/Floresta 4 (item 8) existem.
- `arenas/terrain_catalog.gd` é a fonte única dos terrenos: `id`, `display_name`, `description`, `duration_seconds` (preparação), `boss_id` (catálogo de bosses), `boss_label`, `difficulty_label`, `boss_hp_multiplier`, `unlock_requires` (terreno anterior; `""` = liberado), `available`, `expected_level` (nível esperado da build p/ escala do boss), `base_reward_coins`, `scene_path`, `enemy_pool`/`enemy_density` e `theme`; helpers `get_next_terrain_id()`/`get_terrain_index()` (cores de chão/céu/ambiente/luz/neblina).
- **Terrenos atuais**: Floresta 1 (5 min, Rei Geleia, multiplicador 1.0, liberada), Floresta 2 (10 min, Destroyer, multiplicador 1.10, desbloqueia ao concluir a Floresta 1), Floresta 3 (10 min, Irmãs da Dança, multiplicador 1.20, desbloqueia ao concluir a Floresta 2) e Floresta 4 (10 min, Vesper, multiplicador 1.35, desbloqueia ao concluir a Floresta 3). Os terrenos desbloqueiam em sequência e servem como nível de dificuldade.
- Estado de sessão no autoload `DevMode`: `selected_terrain_id`, `unlocked_terrain_ids`, `completed_terrain_ids`, `last_run_result`, `manual_hp_adjustment`, `is_terrain_unlocked()`, `is_terrain_completed()`, `select_terrain(id, force=false)` (sincroniza `selected_boss_id` — incluindo Troca de Boss comprada em terreno concluído — e `boss_hp_multiplier`; recusa terreno bloqueado/indisponível), `unlock_terrain()`/`unlock_next_terrain()`/`unlock_all_terrains()` (só sessão/teste F1, não gravam no save), `complete_terrain(id)` (sessão), `record_run_result(result)` (delega ao save e retorna outcome) , `reset_progress()` (restaura do save) e sinal `terrain_state_changed`.
- **Save/loja fora da run (item 7)**: autoload `MetaProgression` (`core/meta_progression.gd`) persiste JSON versionado (`version: 1`) em `user://starrush_save.json`: moedas, terrenos concluídos/desbloqueados, compras, personagem selecionado, `expert_enabled`, `boss_swap` por terreno, estatísticas (runs/vitórias/derrotas/abates/moedas ganhas) e `credited_run_ids` (idempotência, últimos 50). Load de arquivo ausente não grava; corrompido tenta `.bak`, senão guarda `.corrupt` e começa do zero; toda gravação copia o anterior para `.bak`; campos faltando ganham padrão (migração). `configure_save_path()` isola o save em smokes. Reset só com confirmação (F1/hub, dois cliques). Recompensa credita **uma vez por `run_id`** (vitória ou derrota parcial); run de debug não credita nem conclui: spawn dev, ajuste manual de HP ≠ 1.0, god/fly ou boss manual sem Troca comprada. `legitimate` (concluir/desbloquear) exige vitória contra o boss dono do terreno.
- **Loja (`core/shop_catalog.gd` + `core/shop_ui.gd`)**: prateleiras Personagens/Habilidades/Opções no hub, saldo visível, compra em dois cliques com feedback. Preços vs recompensas (F1 100/F2 180/F3 260/F4 360): Yuna, a Cometa (personagem, 300; +12% velocidade, dash −15% recarga, −10% HP, mesmo modelo da Tsuba com outline rosa e fragmento de cometa procedural; base de stats via `stat_multipliers` no RunBuild), Corrente Elétrica (180, raio que salta entre alvos), Chuva de Meteoros (240, exige concluir F1; meteoros telegrafados em área) — habilidades compradas **entram no pool** do level up via `unlock_id`, não são ganhas direto —, Modo Expert (250, exige F1; horda densidade ×1,35/HP ×1,20/dano ×1,15/+20 cap, boss +25% HP, recompensa +50%, indicado em hub/HUD/resultado) e Troca de Boss (600, exige F1; só em terreno concluído, recompensa normal, nunca conclui/desbloqueia pela primeira vez), Bram, o Baluarte (personagem tanque, 450, exige F2; +25% HP, +10% dano, escudo inicial de 25 por run via `passive_id=bulwark_shield`, −8% velocidade e disparo 8% mais lento, mesmo modelo com outline laranja e escudo procedural), Drone Companheiro (260, exige F1), Espinhos do Dash (220, exige F1) e Mesa de Estratégia (320, exige F1; opção horizontal com 2 rerolls [Q] e 1 banimento [Shift+1/2/3 ou botão] por run, sem status permanente). Desbloqueios horizontais, sem venda de status permanente. F1: dar +500 moedas (persiste), resetar save com confirmação, leitura de saldo/compras/estatísticas.
- Fluxo: portal de terrenos no `debug_hub` abre cartões Floresta 1/2/3/4 (duração, boss, dificuldade, cadeado/selecionado); selecionar sincroniza o painel de boss, e a troca manual de boss no `OptionButton` continua como override de debug (o terreno/tema permanece). Ao entrar, `boss_hp_multiplier` final = multiplicador do terreno × ajuste manual do hub (0.5x/1.0x/2.0x). A `boss_arena` lê o terreno selecionado, aplica o tema visual (shader do chão, céu, ambiente, neblina e luz — duplicando materiais/ambiente para não vazar entre cenas; `instance_alpha` do fade anti-oclusão intacto) e começa a **preparação** sem boss; quando o timer zera, instancia o boss selecionado (genérico pelo catálogo — nenhum boss é hardcoded por terreno na lógica da run).
- **Run (`core/run_manager.gd`, grupo `run_manager`)**: fases `preparation`/`boss`/`defeated`/`victory`, timer regressivo da duração do terreno, HUD com terreno/tempo/nível/barra de XP/abates e banner ao boss surgir. Spawner em anel ao redor do jogador (fora da visão imediata, dentro da arena, evitando footprints sólidos) com curva por progresso: intervalo 1.15s→0.30s ÷ densidade, lote 1→4, HP ×(1→2.9), dano ×(1→1.75) e velocidade ×(1→1.28), tudo vezes os multiplicadores do terreno; cap de monstros vivos (`max_enemies`, 90–120) e pool de monstros/gemas. Transição formal (item 6): aviso `boss_warning` nos últimos 10s; ao zerar (ou invocar), fase `transition` limpa monstros/projéteis, gemas continuam coletáveis, boss spawna com anel de telegraph e respiro de ~2,2s congelado/sem hurtbox ativa (estados originais das áreas restaurados, ex. Serena), level up pendente abre antes de a luta, e `confirm_boss_active()` entra na fase `boss`. Invocação antecipada legítima com `summon_boss` [B] em duas teclas (armar+confirmar em 4s) após 45s: bônus de até +80% da base proporcional ao tempo restante e boss até +12% HP; `summon_boss_now()` do F1 é debug sem bônus (`summon_mode` = timer/early/dev). Escala do boss = terreno/manual × nível (±3%/nível vs `expected_level`, clamp ×0,85–1,25) × antecipada, visível no HUD/F1. Resultado estruturado (`get_last_run_result()`/`DevMode.last_run_result`): vitória/legitimidade, terreno/boss, tempos, nível, abates, build, escala e moedas (base 100/180/260/360 + bônus; derrota parcial 15–50%); tela de resultado com [R] repetir, [N] próximo terreno desbloqueado e [E] hub. Boss manual de debug não conclui/desbloqueia. `R` reinicia a run inteira. Sinais: `stats_changed`, `phase_changed`, `boss_warning`, `boss_time_reached`, `level_up`. O F1 tem seção Run: timer −60s/10s, spawnar boss (debug), invocar antecipado legítimo, limpar/spawnar monstros (incl. arquétipos novos/elite/eventos/item), +25 XP, forçar level up, abrir escolha, aplicar upgrade aleatório/todos, resetar build, concluir terreno/resetar progresso e leitura de escala/resultado.
- **Monstros (`enemies/run_enemy.gd`)**: 8 arquétipos procedurais com materiais/meshes compartilhados e movimento manual (sem CharacterBody): `chaser` (62 HP, perseguidor), `swift` (36 HP, rápido/frágil), `tank` (265 HP, lento, 5 XP), `shooter` (85 HP; mantém ~15 m, telegrafa 0,55s e dispara projétil de 10 de dano que cobertura bloqueia), `charger` (115 HP; telegrafa a linha 0,65s e investe a 15 m/s com contato ×1,45), `shieldbearer` (195 HP; dano frontal ×0,15 — flanquear ou atacar por trás; habilidades em área com `hit_pos` no centro não contam como frontal), `summoner` (155 HP; fica a ~13 m, invoca até 4 perseguidores próprios a cada 5s e dá +16% de velocidade a aliados num raio de 7 m) e `bomber` (58 HP; pavio telegrafado de 0,8s a ≤3,1 m e explosão de 18 em raio 4,1 — pular alto/dash escapa; autodestruição não concede abate/XP). O pool do terreno mapeia IDs para arquétipos (`forest_slime`→chaser, `forest_sprite`/`forest_wolf`/`eclipse_moth`→swift, `rune_acolyte`/`thread_acolyte`→tank, `forest_spitter`→shooter, `thorn_charger`→charger, `bark_shieldbearer`→shieldbearer, `spore_summoner`→summoner, `ember_bomber`→bomber; desconhecido→chaser com cor do terreno). Cada arquétipo entra num progresso da preparação (bomber 16%, shooter 20%, charger/tank 30%, shieldbearer 40%, summoner 48%) com pesos crescentes e caps vivos por tipo (shooter/charger 18, shieldbearer 14, summoner 3, bomber 20). Separação usa **grade espacial** (célula 4 m, vizinhos 3×3) em vez de O(n²); contato com cooldown por monstro respeita invulnerabilidade/dash. Hurtbox nos grupos `enemy_hurtbox`/`damageable` com `damageable_ref`/`segment_node`; o `PlayerBolt` usa esse contrato genérico além de `boss_hurtbox`.
- **Elites/eventos/itens (item 9)**: elites raros (chance por spawn após 55s: 0,35% +0,15%/terreno +0,25% no Expert; cap 2 vivos, 3 na Floresta 4/Expert) são maiores (×1,55 visual, coroa/aura/`Label3D`), com HP ×7, dano ×1,6, XP ×8+10 e um modificador legível — Veloz (+38% velocidade), Blindado (dano recebido ×0,55), Explosivo (detona ao morrer) ou Regenerador (1,2% HP/s após 2s sem dano) — e recompensa garantida de item + 12 moedas bônus. Eventos de preparação (um por vez, primeiro a ~22% do timer, depois a cada 75–105s, nunca nos últimos 35s): **Enxame** (20s, ondas direcionadas, meta 12 abates), **Caçada** (elite marcado, 45s para matar) e **Chuva de Gemas** (14s, meta coletar 8); sucesso paga item + 8/15 moedas bônus e o HUD mostra objetivo/tempo. Itens consumíveis (`pickups/run_item.gd`, cap 12 no chão, vida 45s) caem de elites/eventos e raramente de monstros (0,6–1,8%): Coração (+30 HP), Ímã de XP (atrai todas as gemas), Nova (90 de dano em 11 m, só na preparação), Escudo (+35 temporário por 20s, absorve antes do HP em `player_health.gd`), Relógio (congela monstros/projéteis por 3s; boss não é afetado) e Moedas (+15 no resultado). Moedas bônus de elite/evento/item entram no `calculate_reward()` e no resultado; transição/restart limpam monstros, projéteis inimigos, itens, evento e congelamento. F1 spawna cada arquétipo, elite, evento e item para teste.
- **Level up/upgrades (`core/upgrade_catalog.gd`, `core/run_build.gd`, `core/level_up_ui.gd`)**: ao subir de nível, a árvore pausa (timer/monstros/boss congelam), o mouse libera e 3 cartas distintas são oferecidas por clique ou teclas 1/2/3; múltiplos `pending_level_ups` enfileiram. Cartas mostram raridade/categoria/nível, tags (`#gelo`, `#elétrico`, `#dash` etc.), requisito de evolução e dica de sinergia. Catálogo declarativo com `id`, nome, descrição, categoria, raridade/peso (comum 100, incomum 55, raro 28, épico 14, especial 1), `max_stacks`, tags, pré-requisitos, `unlock_id` e `evolution_of`; pool esgotado oferece fallbacks repetíveis de cura/moeda permanente. Status por stack: dano +12% (máx. 8), cadência ×0.92 (6), velocidade +6% (5), vida máx. +15 e cura 15 (6), projétil +15% (5), magnetismo +2,5 m (5), dash ×0.88 (5), regeneração +0,6 HP/s (5), armadura +4% (5, teto de redução 75% no Health), XP +12% (5). Habilidades automáticas (máx. 5 cada, dano escala também com o upgrade de dano): Lâminas Orbitais (2–6 lâminas, 18+8/stack extra), Pulso Nova (área 5–7,8 m a cada 4,5–2,6 s, respeita cobertura), Míssil Buscador (alvo até 30 m a cada 2,8–1,6 s, explosão 2,4 m, respeita cobertura), Campo Glacial (pool base; zona sob inimigo a cada 3,6–2,2 s, cap 4, raio 3,2–4,6 m, duração 4–6 s, tick 0,5 s de 9+5/stack extra e lentidão de monstros de 32–52% — elites resistem a 45% da lentidão; boss toma dano, não lentidão) e as da loja — Corrente Elétrica (raio até 16 m saltando para até 2+stack alvos a 8,5 m, 30+12/stack, −15%/salto), Chuva de Meteoros (1–3 meteoros telegrafados, queda 0,9 s, área 4,2 m, 55+22/stack, respeita cobertura), Drone Companheiro (1 drone, +1 nos stacks 3/5, tiro a cada 1,15–0,65 s de 16+7/stack extra até 24 m, respeita cobertura e escudo frontal) e Espinhos do Dash (trilha durante o dash, cap 24 manchas de raio 1,35 m por 2,8–4,4 s, tick 0,45 s de 14+7/stack extra e lentidão de 20% em monstros) — que só aparecem nas cartas após a compra. Zonas de gelo/espinhos usam `hit_pos` no centro do alvo (dano em área não é bloqueado pela frente do escudeiro); drone atira de uma posição. Todas atingem monstros e bosses pelos grupos `damageable`/`boss_hurtbox`.
- **Sinergias/evoluções (item 10)**: `SYNERGIES` no catálogo define conjuntos legíveis e o HUD da build lista as ativas: Circuito Fechado (Corrente ×1 + Cadência ×2: corrente +25% dano e recarga −15%), Terreno Hostil (Campo Glacial + Pulso ou Meteoros: área +20% dano), Passo Cortante (Espinhos ×1 + Dash Recarregado ×2: espinhos +40% dano/duração maior e dash −10% recarga), Esquadrão Orbital (Drone + Lâminas: ambos +20% dano e lâminas giram mais rápido) e Bombardeio Coordenado (Míssil + Meteoros: ambos +25% dano). Evoluções são cartas especiais garantidas como uma das 3 quando elegíveis (uma por oferta, sem passar do `max_stacks` da base): Corona de Lâminas (Lâminas ×5 + Dash Recarregado ×3; +2 lâminas, raio 3,35 m, +60% dano), Tempestade Perfeita (Corrente ×5 + Cadência ×3; +2 saltos, sem perda por salto, +50% dano) e Zero Absoluto (Campo Glacial ×5 + Ímã ×3; raio +1,2 m, +70% dano, lentidão 65% e congelamento breve de monstros uma vez por zona). Mesa de Estratégia comprada dá 2 rerolls e 1 banimento por run: reroll evita repetir as cartas atuais quando o pool permite; carta banida não volta naquela run; nenhum dos dois consome outro level up. A build vive só na run: stats são recalculados de base+stacks nos componentes do player, o HUD mostra resumo/sinergias/estratégia, e `R`/nova run limpa stacks, sinergias, evoluções, banimentos, zonas/trilhas e restaura a base/usos sem vazar para hub/próxima run. F1 monta cada sinergia, prepara cada evolução e concede rerolls/banimento de teste.
- **XP (`pickups/xp_gem.gd`)**: gemas com magnetismo (raio do terreno), coleta por distância, tiers visuais por valor, cap com mescla na gema mais próxima. Curva de nível `5 + (nível-1)*4 + (nível-1)^1.55`; level up acumula `pending_level_ups` e abre a tela de escolha um por vez.

### Polish, Áudio, Configurações e Tutorial (item 11)
- **Configurações (`core/game_settings.gd`)**: autoload com JSON versionado separado em `user://starrush_settings.json` (backup `.bak`, recuperação de corrupção e `configure_settings_path()` para smokes isolados), sem tocar no save de meta-progressão. Persiste volumes geral/SFX/música + mute, sensibilidade do mouse, inverter Y, tremor de câmera, intensidade de flashes, hitstop, números de dano, escala de HUD/fontes, telegraphs em alto contraste, qualidade de partículas, tela cheia/resolução/VSync e estado do tutorial. UI em `F2`/pausa/hub aplica na hora e tem restaurar padrões; vídeo não é mexido em headless.
- **Áudio procedural (`core/audio_manager.gd`)**: nenhum asset externo; SFX sintetizados em runtime (tiro, acerto, morte de inimigo, XP, item, level up, escolha, compra, dano/escudo/cura do jogador, dash, elite/evento, aviso/spawn/ataque/fase do boss, vitória/derrota e UI) com pool fixo de 24 players, anti-spam por efeito e teto de vozes simultâneas. Música ambiente em loop gerado por contexto (`hub`/`preparation`/`boss`, tom varia por terreno) com crossfade entre dois players; buses `Master`/`SFX`/`Music` criados em runtime e volumes/mute do `GameSettings`. Headless/driver dummy não quebra e players param ao sair da árvore.
- **Pausa/ajuda (`core/polish_overlay.gd`)**: autoload `CanvasLayer` sempre processando, acima de loja/level up/DevMode. `Esc`/`P` pausa de verdade na arena (continuar/configurações/ajuda/reiniciar/hub) e abre menu no hub; `F2` configurações e `H` ajuda funcionam também sobre loja/DevMode, restaurando pausa/mouse anteriores ao fechar. Level up, loja, painel de terrenos e DevMode têm prioridade no `Esc` (fecham nas próprias telas, sem empilhar pausa).
- **Tutorial contextual**: objetivos curtos e não bloqueantes (mover/câmera/portal, loja/terrenos, atirar/dash, XP, cartas, invocação com `B`), avançando pelas ações reais, com `[Enter]` avançar e `[Ctrl+Enter]` pular; estado persiste nas configurações e a ajuda (`H`) reabre o tutorial. Jogador experiente pode pular e nunca fica preso.
- **Feedback/acessibilidade**: números de dano agregados por proximidade com cap por qualidade (tiro e habilidades), partículas em pool para acerto/morte/coleta/cura/level up, flash de tela, shake de câmera e hitstop breve/opcional — tudo respeitando os toggles de acessibilidade. Alto contraste troca materiais de telegraphs (perigo amarelo, seguro ciano) e restaura ao desligar; escala de HUD ajusta fontes preservando tamanhos base; qualidade de partículas escala quantidades preservando os valores originais. Banners têm sombra consistente e textos usam ícone+texto, não só cor.

### Catálogo e Contrato de Bosses
- `bosses/boss_catalog.gd` é a fonte única dos bosses disponíveis: cada entrada tem `id`, `display_name`, `scene_path`, `spawn_position` e textos de HUD/banner (`hud_title`, `phase2_hud_title`, `phase2_banner`, `defeated_banner`, `initial_state_label`). Para adicionar um boss, crie a cena dele e uma entrada no catálogo; não adicione código específico no hub/arena.
- O `debug_hub` popula o `OptionButton` de seleção a partir do catálogo e grava a escolha em `DevMode.selected_boss_id` (junto do multiplicador de HP). A `boss_arena` instancia a cena do boss selecionado em runtime — ela **não** tem um nó de boss fixo na cena — aplica o multiplicador de HP, conecta os sinais que existirem e sincroniza o HUD.
- **Contrato mínimo de um boss** (raiz da cena):
  - entrar no grupo `"boss"` no `_ready()`;
  - expor `current_hp` e `max_hp` (`float`);
  - implementar `take_damage(amount, hit_pos, hit_segment)` e `reset_boss()`;
  - emitir `health_changed(current_hp, max_hp)` e `defeated`;
- opcionalmente emitir `state_changed(state_name)` e `phase_changed(phase)` para o HUD.
  - **Múltiplas barras (opcional)**: `get_health_bars() -> Array` de dicionários `{label, current, max, color, visible}` + sinal `health_bars_changed`. A `boss_arena` renderiza uma barra por entrada visível (boss comum sem o método ganha 1 barra a partir de `current_hp/max_hp`). `current_hp/max_hp` continuam existindo como agregado para compatibilidade.
  - **Multiplicador de HP (opcional)**: `apply_health_multiplier(multiplier)`; sem ele, a arena escala `max_hp/current_hp` diretamente. Bosses com HPs separados devem implementar o método para escalar cada barra.
  - **DevMode (opcional)**: `force_phase_two()` e `defeat_boss()`; sem eles, o DevMode usa dano genérico via `take_damage`.
- O `DevMode` encontra o boss atual pelo grupo `"boss"` (não pelo nome do nó) e usa apenas esse contrato, com checagens de método/propriedade antes de forçar fase 2, resetar ou derrotar.
- Projéteis de boss devem entrar no grupo `"boss_projectile"`; a `boss_arena` limpa esse grupo (e os `PlayerBolt`s) no restart com `R`, sem conhecer classes específicas de cada boss. O restart também reinicia a run (timer/monstros/XP/nível) e remove o boss atual.

### Boss (`bosses/slime_king/slime_king.gd`)
- **Rei Geleia — Soberano Gelatinoso** (`slime_king`): boss simples da Floresta 1, inspirado no King Slime, pensado como alvo grande e fácil de acertar para novos jogadores (1550 HP, hurtbox esférica de raio 3.35). O controlador cuida da máquina de estados; `slime_king_visual.gd` constrói o corpo gelatinoso translúcido esverdeado com coroa dourada, olhos, núcleo interno e squash/stretch; `slime_telegraph.gd` mostra círculo de pouso/onda/sombra; `slime_minion.gd` são as geleinhas invocadas (70 HP, perseguição lenta, dano de contato 6, cap 4 na fase 1 e 6 na fase final).
- Padrões legíveis: saltos curtos perseguindo o jogador com telegraph de pouso e onda evitável pulando (12 de dano), salto alto mirado com círculo grande e slam (20), e invocação de geleinhas. Abaixo de **38% de HP** entra na fase final: escala visual 0.84, saltos em sequência de 3, tempos mais curtos e slam invoca geleinhas. Contato 14. Segue o contrato completo, incluindo `apply_health_multiplier()`/`force_phase_two()`/`defeat_boss()`; reset/derrota limpam minions e telegraphs.

### Boss (`bosses/destroyer_serpent/destroyer_serpent.gd`)
- A raiz é controlador/fachada: mantém exports de balanceamento, contrato mínimo de boss e métodos opcionais `apply_health_multiplier()`/`force_phase_two()`/`defeat_boss()`. Responsabilidades nos componentes filhos da cena: `Health` (`destroyer_health.gd`: HP/fase), `Body` (`destroyer_body.gd`: visual procedural com formas geométricas e materiais compartilhados + `boss_core.gdshader`, segmentos, hurtboxes, telegraph/laser e flash), `Movement` (`destroyer_movement.gd`: cabeça, histórico de trajetória `path_points` e posicionamento dos segmentos com espaçamento dinâmico) e `Attacks` (`destroyer_attacks.gd`: máquina de estados, padrões, laser, projéteis e transição/derrota).
- Cada segmento possui uma `Area3D` no grupo `"boss_hurtbox"` com metadados `boss_ref` (a raiz) e `segment_node` para receber dano de projéteis do jogador e aplicar dano de contato no grupo `"player"`.
- **Estados**: `UNDERGROUND_APPROACH` (com anel de alerta no chão `TelegraphRing`), `AERIAL_ARC`, `COIL_SWEEP` (disparando `SerpentProjectile`), `SKY_LASER` (sobe no céu, mira seguindo o jogador e dispara raio laser contínuo), `ENCIRCLE_TRAP` (cerca o jogador e dispara rajadas em anel), `MULTI_BREACH_SLAM` (sequência de botes rápidos), `METEOR_BARRAGE` (passagem aérea com barragem de projéteis), `PHASE_TRANSITION` e `DEFEATED`.
- **Fase 2**: ao atingir `<= 10%` do HP máximo na Fase 1, o boss entra em `PHASE_TRANSITION`, recarrega o HP até 100%, dobra de tamanho (`scale` e espaçamento dos segmentos) e intensifica o visual/ritmo de combate.
- **Sinais**: `health_changed(current_hp, max_hp)`, `state_changed(state_name)`, `phase_changed(phase)`, `defeated`.

### Boss (`bosses/dance_sisters/dance_sisters.gd`)
- **Aurelia & Serena — Irmãs da Dança** (`dance_sisters`): duelistas procedurais originais com **duas barras de vida e estilos próprios**. O controlador (`dance_sisters.gd`) cuida da coreografia/estados; `dance_sister_actor.gd` constrói o visual temporário com primitivas, poses procedurais (incl. `cast`) e hurtbox de cada irmã, para facilitar substituir por modelo importado depois. Telegraphs planos ficam em `dance_telegraph.gd` e feitiços em `needle_projectile.gd` (generalizado com escala/rotação).
- **Aurelia (1500 HP, verde-azulado/dourado)** é corpo a corpo: Passo Cortante, Valsa de Três Passos, Queda da Reverência e Círculo Cortante (circula o jogador e avança com a lâmina). Ela não usa mais projéteis.
- **Serena (1300 HP, rosa/violeta)** observa flutuando na fase 1, com hurtbox inativa e sem barra visível. Quando Aurelia chega a **50% de HP**, Serena entra após reverência, a segunda barra aparece cheia e ela luta à distância circulando o jogador: Leque de Feitiços, Runas do Compasso (círculos que explodem após telegraph), Órbita Arcana (orbita lançando feitiços) e Passo de Véu (reposiciona longe com telegraph e dispara). Contato dela é fraco (8); o perigo é ranged.
- **Combinados na fase 2**: Prisão de Runas + Investida (Serena telegrafa círculo sob o jogador; quem ficar dentro é preso por até 1.8s e precisa apertar dash/pulo/movimento 3x para soltar antes da investida telegrafada de Aurelia), Chamada e Resposta (lâmina x magia), Órbita Espelhada (Aurelia orbita perto, Serena orbita longe lançando feitiços, depois corte) e Queda e Runas (slam + runas escalonadas).
- Dano vai para a irmã atingida (`segment_node`); cada uma pode cair separadamente (pose de derrota, hurtbox/contato off, sai da coreografia) e a sobrevivente continua solo no seu estilo, sem combinados e com recuperação um pouco mais rápida. `defeated` só emite quando as duas caem. Se Aurelia morrer ainda na fase 1, Serena entra mesmo assim. Dano genérico letal/`defeat_boss()` derruba as duas; `force_phase_two()` leva Aurelia a 50% e ativa Serena; multiplicador da arena escala as duas barras via `apply_health_multiplier`.
- Danos iniciais: contato Aurelia 12 / Serena 8, investida 16–18, feitiço 9, runa 16, slam 24. Telegraphs, pausas de leitura e recuperação vulnerável em todos os ataques. Cada irmã ativa tem `Area3D` no grupo `"boss_hurtbox"` com metadados `boss_ref` e `segment_node` apontando para o ator atingido.

### Boss (`bosses/vesper_weaver/vesper_weaver.gd`)
- **Vesper — Tecelã do Eclipse** (`vesper_weaver`): quarto boss e dona da Floresta 4, com look de controle de arena/posicionamento. Mariposa-aranha celestial procedural âmbar/violeta (3300 HP base; multiplicador do terreno 1.35), asas com olhos de eclipse, coroa de agulhas, pernas longas e núcleo luminoso. O controlador cuida dos estados; visual, âncoras, casulos/mariposas, agulhas e telegraphs ficam em scripts próprios.
- **Âncoras e núcleo**: 4 âncoras destrutíveis (280 HP base, escalam com o multiplicador do boss, refazem em 14s/11s no Eclipse) sustentam fios até o núcleo. O boss sempre toma dano; com 2/3/4 âncoras quebradas o dano recebido sobe para ×1.35/×1.60/×2.00, o HUD de 1 barra mostra âncoras/núcleo exposto e quebrar as 4 atordoa a Vesper por 3s. Âncoras/casulos/mariposas usam o contrato `damageable`, então `PlayerBolt` e habilidades automáticas acertam.
- **Padrões**: leque de 7/9 agulhas de luz (13), fios cruzados rotativos telegrafados (18; pular/dash/posicionar evita), anéis quebrados concêntricos com espaços seguros (16), casulos destrutíveis que eclodem em mariposas perseguidoras (contato 9, cap 5/7) e mergulho telegrafado (22). Contato 18.
- **Fase 2 Eclipse** abaixo de 45% HP: arena escurece de forma legível (ambiente/luz/neblina capturados e restaurados em reset/derrota/saída), 3 círculos de luz segura se reposicionam e um pulso periódico telegrafado causa 15 fora da luz; fios/agulhas ficam mais rápidos. Segue o contrato completo, incluindo `get_health_bars()`/`health_bars_changed`, `apply_health_multiplier()`, `force_phase_two()` e `defeat_boss()`; reset/derrota limpam âncoras/fios/casulos/minions/projéteis/ambiente.

### Obstáculos e Projéteis
- `PlayerBolt`, `SerpentProjectile`, `DanceNeedleProjectile` e `VesperProjectile` são destruídos ao colidir com `StaticBody3D` (paredes e obstáculos sólidos de `boss_arena.gd` servem como cobertura real além de teste de *wall jump*). Projéteis de boss usam o grupo comum `"boss_projectile"`.

---

## Boas Práticas para Alterações

1. **Ao mover assets (`.glb`, texturas, `.gd`)**: mova sempre junto os arquivos `.import` e `.uid` correspondentes, atualize `source_file=` nos `.import` e rode `godot --headless --import` para atualizar `.godot/imported/`.
2. **Compatibilidade de Renderer**: o projeto usa `renderer/rendering_method="mobile"`. Evite recursos exclusivos de `Forward+` em shaders e materiais.
3. **Orientação `look_at` em 3D**: ao orientar segmentos que mergulham verticalmente, use sempre guarda de vetor `up` (ver `_safe_look_at` em `destroyer_movement.gd`/`destroyer_body.gd`) para evitar erros quando a direção se alinha a `Vector3.UP`.
4. **Validação rápida via CLI (Windows)**:
   ```powershell
   godot --headless --path . --log-file <caminho_log> --quit-after 3
   ```
   Verifique se o código de saída é `0` e se não há `ERROR:` ou `SCRIPT ERROR:` no log.
