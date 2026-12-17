# StarRush

Protótipo 3D de **Boss Rush** feito em **Godot 4.8**. Você controla a **Tsuba** em arenas de teste e enfrenta bosses a partir de um hub de debug. Os bosses atuais são o **Destroyer Serpent**, uma serpente metálica procedural com vários ataques e uma fase 2 colossal, e **Aurelia & Serena — Irmãs da Dança**, duelistas procedurais cuja batalha vira coreografia sincronizada na fase 2.

## Requisitos

- Godot **4.8** (renderer `Mobile`, física `Jolt Physics`).
- No Windows, o projeto está configurado para usar `D3D12`.
- Não há etapa de build separada para rodar o protótipo: abra o projeto no Godot e execute a cena principal.

## Como rodar

1. Abra a pasta do projeto no Godot 4.8 (o arquivo `project.godot` fica na raiz).
2. Rode o projeto. A cena principal é `res://arenas/debug_hub.tscn`.
3. No hub, aproxime-se de um portal e pressione **E**.
   - O portal da **Boss Arena** abre a configuração de boss e multiplicador de HP antes de entrar.
   - Os outros portais levam para a planície natural (teste visual) e para a arena inicial.

Fluxo principal de teste:

```text
debug_hub -> configurar boss/HP -> boss_arena -> enfrentar o boss -> R para reiniciar
```

## Controles

As ações ficam no **InputMap** do `project.godot` (`Project Settings > Input Map`), não são registradas em código.

| Ação | Tecla/botão | Uso |
| --- | --- | --- |
| `move_left` / `move_right` / `move_forward` / `move_back` | `A`/`D`/`W`/`S` ou setas | Mover a Tsuba |
| `jump` | `Espaço` | Pular, pulo duplo e wall jump |
| `dash` | `Shift` | Toque: dash com invulnerabilidade. Segurar: correr |
| `primary_attack` | Botão esquerdo do mouse | Disparo mirado pela câmera |
| `interact` | `E` | Usar portais/portas |
| `restart_encounter` | `R` | Reiniciar o combate na Boss Arena |
| `toggle_dev_mode` | `F1` | Abrir/fechar o Modo Dev |
| `fly_down` | `Ctrl` ou `C` | Descer no modo voo do Modo Dev |
| — | Mouse / scroll | Girar a câmera / zoom |
| — | `ESC` | Alternar captura do mouse e fechar painéis |

## Modo Dev (F1)

O autoload `DevMode` (`core/dev_mode.gd`) abre um painel de debug com:

- modo voo e god mode;
- ajuste de velocidade, corrida, pulo, velocidade de voo e dano do disparo;
- cura do jogador;
- controles do boss atual (forçar fase 2, resetar e derrotar), encontrados pelo grupo `"boss"`;
- teleporte rápido entre hub, Boss Arena, planície natural e arena inicial.

## Estrutura do projeto

A organização é por entidade/funcionalidade. Evite criar pastas genéricas como `scenes/`, `scripts/` ou `models/` na raiz.

```text
res://
├── addons/                     # Plugins do editor (não mover)
├── arenas/                     # Hub de debug, Boss Arena e cenários de teste
│   ├── debug_hub.tscn/.gd      # Cena principal, portais e seleção de boss
│   ├── boss_arena.tscn/.gd     # Arena de combate; instancia o boss do catálogo
│   ├── arena.tscn              # Arena simples inicial
│   ├── natural_plains.tscn/.gd # Cenário natural de teste visual
│   └── shaders/
├── bosses/
│   ├── boss_catalog.gd         # Catálogo de bosses disponíveis
│   ├── destroyer_serpent/      # Serpente metálica procedural e projétil
│   └── dance_sisters/          # Irmãs da Dança: controlador, atores procedurais, agulhas e telegraphs
├── characters/
│   ├── shared/                 # Movimento/fachada do jogador e componentes de HP, câmera, arma e visual
│   └── tsuba/                  # Cena e modelos da Tsuba
├── core/
│   └── dev_mode.gd             # Autoload do Modo Dev (F1)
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
- opcionalmente emitir `state_changed(state_name)` e `phase_changed(phase)` para atualizar o HUD.

Depois disso, basta adicionar a entrada do boss no catálogo. Projéteis de boss devem entrar no grupo `"boss_projectile"` para a arena limpar todos no restart. Os detalhes e as convenções completas estão no `AGENTS.md`.

## Bosses

- **The Destroyer (Serpente Metálica):** corpo segmentado procedural, ataques subterrâneos/aéreos, laser e fase 2 colossal com HP recarregado.
- **Aurelia & Serena (Irmãs da Dança):** HP compartilhado de 2200. Na fase 1, Aurelia duela sozinha com investidas telegrafadas, valsa de três passos, agulhas e slam com onda de choque, enquanto Serena observa sem hurtbox ativa. Aos 58% de HP, Serena entra e os ataques viram dança sincronizada: investidas cruzadas em X, chamada e resposta, órbita espelhada, dueto de agulhas e slams duplos escalonados. O visual atual é procedural e pode ser substituído por modelos importados depois.

## Validação

Validação rápida via CLI (Windows), a partir da raiz do projeto:

```powershell
godot --headless --path . --log-file <caminho_log> --quit-after 3
```

Confira se o código de saída é `0` e se não há `ERROR:` ou `SCRIPT ERROR:` no log. Para validar a Boss Arena diretamente, rode a cena `res://arenas/boss_arena.tscn` do mesmo jeito. Headless confirma carregamento e erros de script, mas não substitui playtest de gameplay, câmera e sensação dos ataques.
