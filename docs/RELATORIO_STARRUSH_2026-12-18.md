# StarRush — Relatório final das etapas locais 28–32 (QA etapa 33)

**Data:** 18/12/2026 · **Estado:** tudo local, **nada publicado nem mergeado** nesta rodada.
Etapas 04–27 seguem como PRs empilhados abertos #7–#30 (tip publicada `feat/clean-hud`, PR #30).
Etapas 28–33 são snapshots locais em `~/workspace/projects/starrush-stages/`, aguardando o Will voltar e aprovar a publicação.

## Fila concluída (28–32)

| Etapa | Branch futura | PR esperado* | Paths | Entrega |
|---|---|---|---|---|
| 28-design-catalog | `feat/design-catalog` (base `feat/clean-hud`) | #31 | 10 | DesignCatalog seguro: 5 personagens (Nilo/Sable "em breve"), 7 armas/classes e 15 amuletos benefício+custo como prévia PT/EN no códice (nova aba Amuletos); `docs/DESIGN_PERSONAGENS_ARMAS_AMULETOS.md`. Placeholders `available=false/playable=false/coming_soon=true`; loja/seleção/save intactos. |
| 29-balance-pressure-director | `feat/balance-pressure-director` | #32 | 20 | Diretor de pressão (orçamento de ameaça, ondas pico/respiro de 75s, adaptação limitada, entradas ≤2,3/s, caps 52/64/72/80) + rebalance de monstros/XP/bosses; `docs/BALANCE_PRESSURE_DIRECTOR.md`. |
| 30-common-items | `feat/common-items` | #33 | 20 | Itens comuns acumuláveis estilo Risk of Rain 2 (16+4+2), fontes controladas, venda/troca/reroll na pausa; `docs/COMMON_ITEMS.md`. |
| 31-performance-fps | `feat/performance-fps` | #34 | 13 | Fim dos hitches periódicos + overlay de FPS (Desligado/FPS/Detalhado) em Configurações > Vídeo, settings v5; `docs/PERFORMANCE.md`. |
| 32-summoning-whip | `feat/summoning-whip` | #35 | 23 | Chicote de Invocação jogável (1ª arma/classe de design): Marca do Condutor, espíritos, Chamado [F/LT], Matilha vs Guardião no nível 5; `docs/SUMMONING_WHIP.md`. |
| 33-final-qa | `fix/final-qa-28-32` (base `feat/summoning-whip`) | #36 | 1 (só este relatório em `docs/`) | QA final + relatório; nenhum código alterado (nenhum bug real encontrado). |

\* Se publicados em sequência, sem PRs novos no meio. Cadeia de bases: cada etapa tem como base a branch da anterior; todas `status: local_unpublished`, `published: false`.

## Auditoria de snapshots (etapa 33)

- Manifests 28–32: `paths` == arquivos em `files/` em todas (10/20/20/13/23); união = 48 paths.
- Overlay final: para cada path, a cópia da última etapa que o tocou é **byte-idêntica** ao arquivo atual no repo — **0 divergências, 0 deletados, 0 paths em `addons/`**.
- Baseline `baseline-before-33.sha256` (605 arquivos) conferia 100% antes do QA; depois, a única diferença é este relatório novo em `docs/` (snapshot 33). `addons/` limpo no git; save/settings reais não tocados (smokes rodaram com `HOME` isolado em `/tmp`).
- Correções documentais seguras no `PUBLISH_PLAN.json`: `path_count` da etapa 28, ordem de merge/checkout atualizadas para a tip local `feat/summoning-whip` (estavam na tip publicada antiga), entrada da etapa 33 e registro deste QA.

## Validação executada no QA final (Godot 4.8.stable.official.6b1d9928d)

| Comando | Resultado |
|---|---|
| `GODOT_BIN=... python3 tools/validate_project.py` | exit 0 — estrutura/versão/presets/workflows OK, import e cenas principais headless OK |
| Cenas principais headless `--quit-after 180` (main_menu, debug_hub, boss_arena, natural_plains, arena) | 5/5 exit 0, 0 linhas ERROR |
| `smoke_stage29.gd` | exit 0 — 72/72 checks (600 frames no cap 80 em ~9,9s) |
| `smoke_stage30.gd` | exit 0 — 706/706 checks |
| `smoke_stage31.gd` | exit 0 — 45/45 checks |
| `smoke_stage32.gd` | exit 0 — 110/110 checks |
| `smoke_stage28.gd` | exit 1 — 178/181; as 3 falhas são **esperadas pós-etapa 32**: o smoke da 28 afirma que o Chicote é placeholder bloqueado/fora das armas iniciais e que há 5 armas — a etapa 32 o tornou a 6ª arma jogável. Não é regressão; o smoke 32 cobre o estado novo. |
| `--export-pack "Windows Desktop"` e `--export-pack "Linux"` | exit 0 nos dois (~46 MB cada) |
| PCK Linux headless `--main-pack linux.pck --quit-after 180` | exit 0, 0 ERROR |

Integração conferida por smoke/código: menu → hub (`change_scene_to_file` para `debug_hub`), settings FPS persistente separada do save (`performance_overlay` nas settings v5; save `user://starrush_save.json` ≠ settings `user://starrush_settings.json`), códice com abas Design/Amuletos/Itens, run sob diretor de pressão, venda/troca de itens na pausa, seleção e caminhos do chicote, save/settings isolados nos smokes.

## Números — balanceamento (etapa 29)

- Preparação: caps de vivos 52/64/72/80 por terreno (teto duro 80), entradas ≤2,3/s (era ~13/s), ondas de 75s com respiro, adaptação limitada ao ritmo de abates.
- Monstros escalam menos (HP ×2,05 no fim), XP/moedas compensados; nível esperado ao fim da preparação: 11/16/16/16.
- Bosses pelo modelo DPS/uptime: Rei Geleia 23.000 HP (~69s), Destroyer 26.000 com refill (~111s), Irmãs 31.000+26.000 (~120s), Vesper 56.000 + âncoras 1.800 (~123s). **É modelo, não medição de playtest** (ver riscos).

## Números — performance (etapas 31/32)

Benchmark reproduzível headless `--fixed-fps 60`, Floresta 4 cap 80 + build/itens cheios + partículas altas:
- Etapa 31: preparação ~8,9 → ~3,1 ms/frame (pior frame 130–159 → 26–37 ms; 1% low ~7,8 → ~37 FPS); boss ~5,9 → ~1,0 ms/frame. Hitch dominante removido: scans da PolishOverlay (~110 ms a cada 0,75s).
- Etapa 32 (chicote, cap 80, 600 frames): Matilha cheia avg 5,15 ms/frame (p50 2,68); Guardião avg 3,93 (p50 2,07); scan de candidatos 308 µs a cada 0,12s; pool fixo 7, caps 6 invocações/10 alvos/16 marcas.
- Overlay novo: Configurações > Vídeo > Desempenho (FPS) — Desligado/FPS/Detalhado, PT/EN, canto superior direito a 3 Hz (FPS+1% low; detalhado: frame/proc/phys ms, monstros/projéteis/nós/draw/memória), visível em menus/pausa.

## Catálogos e itens

- **Design (28):** 5 personagens (Tsuba, Yuna, Bram jogáveis; Nilo e Sable em breve), 7 armas/classes (Chicote jogável desde a 32; Ferrão do Eclipse, Espada Longa, Arco de Prisma, Cajado de Marés, Adagas Gêmeas e Martelo Sísmico em breve), 15 amuletos benefício+custo **só como prévia — ainda não funcionais** (não compráveis/obtíveis).
- **Itens comuns (30):** 16 comuns + 4 incomuns + 2 raros, stacks até 999 com retorno decrescente hiperbólico `teto·n/(n+meia_vida)` e teto global por efeito; efeitos reais (dano/cadência/movimento/dash/vida/escudo/regen/armadura/magnetismo/XP/crítico/projétil/duração/área/proc/explosão ao abater/projétil extra/roubo de vida/recarga). Fontes por segmento: elite e baú (35%) com escolha entre 2; evento/objetivo/altar (70%); horda rara com cap/cooldown. Pausa > Itens comuns: vender por moedas da run (4/10/22, máx. 8/segmento), trocar 3 comuns por incomum 80%/raro 20% (máx. 4), reroll 2→1 (máx. 4), confirmação em dois cliques, PT/EN. Persistem entre segmentos Boss Rush/Endless, limpam em nova run, fora do save.

## Chicote de Invocação (32)

6ª arma da loja (340 moedas, exige Floresta 1, qualquer personagem, save v4 sem migração; Arsenal Completo agora pede 6 armas). Arco 9m/110°, 14 dano/0,42s, teto 10 alvos; Marca do Condutor 5s (primária central; monstros/boss/segmentos; cobertura/escudeiro respeitados). 2 espíritos pooled priorizam o marcado (48/0,85s; sem marca ×0,40 e intervalo ×1,70 — kit ~164 DPS marcado vs ~27 passivo: não joga sozinho). Chamado em ação remapeável `weapon_special` (F/LT), recarga 16s alimentada por acertos, coordenado 3,5s + escudo curto. Escolha irreversível no nível 5: **Matilha** 4→5→6 espíritos (Nv 5/9/13, marca espalha/pula, respingo Nv9+) vs **Guardião** (HP próprio, provocação de monstros, salto sísmico, renasce em 9s); persiste entre segmentos. Escala com dano/cadência/duração/área/magnetismo/itens com caps em `docs/SUMMONING_WHIP.md`.

## Screenshots (nas pastas dos snapshots)

28: `item28_codex_amulets.png`, `item28_codex_characters.png` · 29: `item29_preparation_horde.png`, `item29_boss.png` · 30: `item30_inventory_hud.png`, `item30_sell_trade_pause.png` · 31: `item31_overlay_fps.png`, `item31_overlay_detailed.png`, `item31_settings_video.png` · 32: `item32_whip_mark.png`, `item32_whip_path.png`, `item32_guardian.png`. (1280×720 Xvfb/OpenGL; servem de leitura de UI, não de sensação de gameplay.)

## Ordem de publicação quando o Will voltar

1. Playtestar a ponta local inteira primeiro (estado atual do repo = etapa 33).
2. Publicar na ordem 28 → 29 → 30 → 31 → 32 → 33, cada uma como PR empilhado sobre a branch anterior (bases nos manifests/`PUBLISH_PLAN.json`); PRs esperados #31–#36 se nada entrar no meio.
3. Merge só com aprovação dele, na ordem numérica da pilha inteira (#1 em diante), retargetando cada PR para `main` conforme a base mergear. Não mergear fora de ordem.
4. Workflows pendentes: adicionar `.github/workflows/export.yml` e `validate.yml` manualmente (pacote em `~/workspace/your_files/starrush/workflows-manual/`), idealmente em `chore/export-ci-version` antes de mergear a pilha, ou em `main` depois — o app do GitHub não tem permissão Workflows (403 na etapa 19).
5. Depois de publicar: `git fetch origin && git switch feat/summoning-whip && git pull --ff-only` (ajustar para a tip publicada).

## Playtest prioritário (o que só o Will valida)

1. **Sensação da horda (29):** Floresta 1 completa — pico/respiro legível? O respiro (~15s/75s) dá para coletar gemas? A horda para de acumular quando o DPS fica atrás?
2. **TTK de boss (29):** Rei Geleia com build normal cronometrado (alvo 60–90s) — virou esponja ou ainda cai rápido? Idem um boss tardio.
3. **Chicote (32):** comprar (340, Floresta 1), equipar em cada personagem; arco de 9m obriga aproximar na medida? Marca de 5s confortável de renovar? Sem chicotear, espíritos fracos de verdade? Matilha vs Guardião no Nv5 — escolha clara e divertida dos dois lados?
4. **Itens (30):** quantos caem numa Floresta 1 (esperado ~4–7)? Escolha entre 2 legível no meio da horda? 5+ stacks do mesmo item satisfazem? Vender/trocar/reroll claros com mouse/teclado/gamepad?
5. **Performance (31):** ligar o overlay detalhado numa horda cheia na máquina real — FPS/1% low e fim do travamento periódico.
6. **Códice (28):** abas Amuletos/Personagens/Armas — prévia "em breve" clara, sem parecer conteúdo jogável?

## Limitações e riscos honestos

- **HP de boss é modelo** (DPS/uptime e eficiência de horda 0,42 são hipóteses); simulação chega a nível 14/20/17/15 vs esperado 11/16/16/16. Só playtest cronometrado calibra.
- **Localização EN tem custo:** caminho rápido em EN ainda custa ~1,6 ms/refresh de localização no benchmark; textos novos das etapas 28–32 entraram PT/EN, mas qualquer string futura sem tradução cai para PT — manter a disciplina de traduzir ao adicionar.
- **Placeholders:** Nilo, Sable, 6 armas/classes e os 15 amuletos são só design/prévia; **amuletos ainda não funcionais**. Baú/altar dos itens são drops temporizados com banner, sem prop físico; venda/troca só na pausa.
- **Chicote:** espíritos da Matilha intocáveis (sem HP), Matilha para em 6 (design previa 8), sem espíritos temporários por morte, provocação só em monstros da preparação (bosses ignoram).
- **Workflows do GitHub pendentes** (export/validate) — CI não roda até o Will adicionar manualmente.
- Screenshots e benchmarks são de ambiente headless/Xvfb por software; não provam sensação nem FPS na máquina do Will.
- Pilha grande de PRs abertos não mergeados (#1–#30 publicados + 28–33 locais): publicar/mergear fora de ordem quebra as bases.
