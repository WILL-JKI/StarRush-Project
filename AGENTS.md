# AGENTS.md — Star Rush

Guia de contexto e convenções para agentes de IA que trabalham neste projeto Godot 4.

## Visão Geral
- **Projeto**: `StarRush` — protótipo de jogo 3D no estilo **Boss Rush**.
- **Engine**: Godot `4.8` (`Mobile` renderer, `D3D12` no Windows, física `Jolt Physics`).
- **Cena principal (`run/main_scene`)**: `res://arenas/debug_hub.tscn`.
- **Addons/Autoloads** (`project.godot`): `res://addons/godot_ai/plugin.cfg`, `res://addons/godot_omni/plugin.cfg`, `_mcp_game_helper`, e `DevMode` (`res://core/dev_mode.gd`).

---

## Estrutura de Pastas

O projeto usa **organização por entidade/funcionalidade** (evite recriar pastas genéricas `scenes/`, `scripts/` ou `models/` na raiz):

```text
res://
├── addons/                     # Plugins do editor (não mover)
├── arenas/                     # Arenas de combate e protótipos de cenário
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
│   └── dev_mode.gd             # Autoload global do Modo Dev [F1] (voo, god mode, atributos, teleporte)
├── bosses/                     # Chefes do Boss Rush (1 subpasta por boss)
│   ├── boss_catalog.gd         # Catálogo de bosses (id, nome, cena, spawn e textos de HUD)
│   ├── destroyer_serpent/
│   │   ├── destroyer_serpent.tscn
│   │   ├── destroyer_serpent.gd
│   │   ├── serpent_projectile.gd
│   │   └── shaders/
│   │       └── boss_core.gdshader
│   └── dance_sisters/
│       ├── dance_sisters.tscn
│       ├── dance_sisters.gd        # Controlador da batalha/coreografia
│       ├── dance_sister_actor.gd   # Visual procedural e hurtbox de cada irmã
│       ├── needle_projectile.gd
│       └── dance_telegraph.gd
├── characters/                 # Personagens jogáveis e controlador compartilhado
│   ├── shared/
│   │   ├── player_controller.gd  # Movimento e fachada pública do jogador
│   │   ├── player_health.gd      # HP, dano, invulnerabilidade e god mode
│   │   ├── player_camera_rig.gd  # Mouse look, zoom e captura do mouse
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
- Responsabilidades separadas em nós componentes filhos da cena do jogador: `Health` (`player_health.gd`: HP, dano, knockback, invulnerabilidade, god mode e sinais), `CameraRig` (`player_camera_rig.gd`: mouse look, pitch/yaw, zoom/scroll e captura do mouse/ESC), `Weapon` (`player_weapon.gd`: cooldown/dano, mira por raycast da câmera e `PlayerBolt`) e `PlayerVisual` (`player_visual.gd`: outline, `AnimationPlayer`, locomoção/pulo e partículas).
- A fachada preserva sinais `hp_changed(current_hp, max_hp)`/`player_defeated` e propriedades dinâmicas delegadas como `current_hp`, `max_hp`, `god_mode`, `attack_damage`, configurações de câmera e outline. Ao ajustar exports de HP/câmera/arma/outline, edite o componente correspondente na cena; o `outline_color` customizado da Tsuba fica no nó `PlayerVisual` de `tsuba.tscn`.
- **Controles definidos no `InputMap` do `project.godot`** (seção `[input]`; não registrar ações em runtime):
  - Movimento: `WASD` / setas (`move_left`, `move_right`, `move_forward`, `move_back`)
  - Pulo, Pulo Duplo e Wall Jump: `Espaço` (`jump`) — inclui *wall slide*, janela *wall coyote* e `max_air_jumps = 1`
  - Dash / Corrida: `Shift` (`dash`) — toque aciona dash com invulnerabilidade; manter pressionado ativa corrida (`sprint_speed`, usando animação `"run"` quando existir no `AnimationPlayer`)
  - Disparo básico: `Clique Esquerdo` (`primary_attack`) — instancia `PlayerBolt` (`player_bolt.gd`) mirando via raycast da câmera
  - Interação com portais: `E` (`interact`); reiniciar combate: `R` (`restart_encounter`); Modo Dev: `F1` (`toggle_dev_mode`); descer no modo voo: `Ctrl`/`C` (`fly_down`)
  - Câmera: mouse capturado (`ESC` alterna captura) e zoom no scroll
- **Contorno da personagem**: aplicado dinamicamente por `PlayerVisual.apply_stencil_outline()` duplicando os `BaseMaterial3D` da malha com `BaseMaterial3D.STENCIL_MODE_OUTLINE` (mantém o contorno apenas na silhueta externa, sem linhas internas).
- **Animações de `Tsuba_rig.glb`**: `jump`, `walk`, `run`, `clap`.

### Catálogo e Contrato de Bosses
- `bosses/boss_catalog.gd` é a fonte única dos bosses disponíveis: cada entrada tem `id`, `display_name`, `scene_path`, `spawn_position` e textos de HUD/banner (`hud_title`, `phase2_hud_title`, `phase2_banner`, `defeated_banner`, `initial_state_label`). Para adicionar um boss, crie a cena dele e uma entrada no catálogo; não adicione código específico no hub/arena.
- O `debug_hub` popula o `OptionButton` de seleção a partir do catálogo e grava a escolha em `DevMode.selected_boss_id` (junto do multiplicador de HP). A `boss_arena` instancia a cena do boss selecionado em runtime — ela **não** tem um nó de boss fixo na cena — aplica o multiplicador de HP, conecta os sinais que existirem e sincroniza o HUD.
- **Contrato mínimo de um boss** (raiz da cena):
  - entrar no grupo `"boss"` no `_ready()`;
  - expor `current_hp` e `max_hp` (`float`);
  - implementar `take_damage(amount, hit_pos, hit_segment)` e `reset_boss()`;
  - emitir `health_changed(current_hp, max_hp)` e `defeated`;
  - opcionalmente emitir `state_changed(state_name)` e `phase_changed(phase)` para o HUD.
- O `DevMode` encontra o boss atual pelo grupo `"boss"` (não pelo nome do nó) e usa apenas esse contrato, com checagens de método/propriedade antes de forçar fase 2, resetar ou derrotar.
- Projéteis de boss devem entrar no grupo `"boss_projectile"`; a `boss_arena` limpa esse grupo (e os `PlayerBolt`s) no restart com `R`, sem conhecer classes específicas de cada boss.

### Boss (`bosses/destroyer_serpent/destroyer_serpent.gd`)
- Construído proceduralmente com formas geométricas (`MeshInstance3D`) e materiais compartilhados + `boss_core.gdshader`. Entra no grupo `"boss"` no `_ready()` e segue o contrato mínimo acima.
- Cada segmento possui uma `Area3D` no grupo `"boss_hurtbox"` com metadados `boss_ref` e `segment_node` para receber dano de projéteis do jogador e aplicar dano de contato no grupo `"player"`.
- Movimento em 3D baseado em histórico de trajetória (`_path_points`) com espaçamento dinâmico entre segmentos.
- **Estados**: `UNDERGROUND_APPROACH` (com anel de alerta no chão `TelegraphRing`), `AERIAL_ARC`, `COIL_SWEEP` (disparando `SerpentProjectile`), `SKY_LASER` (sobe no céu, mira seguindo o jogador e dispara raio laser contínuo), `ENCIRCLE_TRAP` (cerca o jogador e dispara rajadas em anel), `MULTI_BREACH_SLAM` (sequência de botes rápidos), `METEOR_BARRAGE` (passagem aérea com barragem de projéteis), `PHASE_TRANSITION` e `DEFEATED`.
- **Fase 2**: ao atingir `<= 10%` do HP máximo na Fase 1, o boss entra em `PHASE_TRANSITION`, recarrega o HP até 100%, dobra de tamanho (`scale` e espaçamento dos segmentos) e intensifica o visual/ritmo de combate.
- **Sinais**: `health_changed(current_hp, max_hp)`, `state_changed(state_name)`, `phase_changed(phase)`, `defeated`.

### Boss (`bosses/dance_sisters/dance_sisters.gd`)
- **Aurelia & Serena — Irmãs da Dança** (`dance_sisters`): duelistas procedurais originais inspiradas em batalhas sincronizadas. O controlador (`dance_sisters.gd`) cuida da coreografia/estados; `dance_sister_actor.gd` constrói o visual temporário com primitivas, poses procedurais e hurtbox de cada irmã, para facilitar substituir por modelo importado depois. Telegraphs planos ficam em `dance_telegraph.gd` e agulhas em `needle_projectile.gd`.
- HP compartilhado de 2200, sem refill. Na **fase 1**, Aurelia (verde-azulado/dourado) luta sozinha com Passo Cortante, Agulhas em Compassos, Valsa de Três Passos e Queda da Reverência; Serena (rosa/violeta) observa flutuando ao fundo, visível mas com hurtbox inativa.
- Aos **58% de HP**, entra a fase 2 após reverência/sincronização: Serena ativa a hurtbox e os ataques viram coreografia dupla — Cruzamento em X, Chamada e Resposta, Órbita Espelhada, Dueto de Agulhas e Reverência Dupla (slams escalonados). Dano letal derrota mesmo cruzando o limiar; forçar 10% de HP no DevMode dispara a fase 2.
- Danos iniciais: contato 12, investida 16–18, agulha 10, slam 24. Investidas/slams têm telegraph no chão, pausas de leitura e recuperação vulnerável. Cada irmã ativa tem `Area3D` no grupo `"boss_hurtbox"` com metadados `boss_ref` e `segment_node` apontando para o ator atingido.

### Obstáculos e Projéteis
- `PlayerBolt`, `SerpentProjectile` e `DanceNeedleProjectile` são destruídos ao colidir com `StaticBody3D` (paredes e obstáculos sólidos de `boss_arena.gd` servem como cobertura real além de teste de *wall jump*). Projéteis de boss usam o grupo comum `"boss_projectile"`.

---

## Boas Práticas para Alterações

1. **Ao mover assets (`.glb`, texturas, `.gd`)**: mova sempre junto os arquivos `.import` e `.uid` correspondentes, atualize `source_file=` nos `.import` e rode `godot --headless --import` para atualizar `.godot/imported/`.
2. **Compatibilidade de Renderer**: o projeto usa `renderer/rendering_method="mobile"`. Evite recursos exclusivos de `Forward+` em shaders e materiais.
3. **Orientação `look_at` em 3D**: ao orientar segmentos que mergulham verticalmente, use sempre guarda de vetor `up` (ver `_safe_look_at` em `destroyer_serpent.gd`) para evitar erros quando a direção se alinha a `Vector3.UP`.
4. **Validação rápida via CLI (Windows)**:
   ```powershell
   godot --headless --path . --log-file <caminho_log> --quit-after 3
   ```
   Verifique se o código de saída é `0` e se não há `ERROR:` ou `SCRIPT ERROR:` no log.
