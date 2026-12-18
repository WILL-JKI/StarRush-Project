# Performance e overlay de FPS (etapa 31)

Resposta ao playtest: com a horda acumulada o jogo travava um pouco. A
etapa 29 já limitou a quantidade (cap duro 80); esta etapa mediu **onde**
o tempo de frame ia no pior caso e removeu os custos que não eram
gameplay — sem reduzir cap, dificuldade ou qualidade visual.

## Como medir (reproduzível)

Benchmark em `benchmark_stage31.gd` (pasta da etapa, fora do projeto):

```bash
godot --headless --fixed-fps 60 --path . \
  --script <benchmark_stage31.gd> -- depois 600 3
```

Cenários de pior caso, seed fixa, save/settings isolados:

- **Preparação cap 80**: Floresta 4 no fim da preparação, 80 vivos
  (arquétipos mistos respeitando caps por papel + elites), build completa
  (todos os upgrades ×3 + itens comuns ×10 = 220 stacks, 37 chips),
  habilidades automáticas, tiro primário segurado, partículas altas,
  números de dano ligados. Reposição até o cap a cada 60 frames.
- **Boss**: Vesper (Floresta 4) com a mesma build atirando.
- **Micro-benchmarks** dos hot paths suspeitos.

Com `--fixed-fps` não há espera de relógio/vsync: tempo de parede por
frame físico ≈ custo de CPU do frame. 600 frames × 3 repetições,
warmup de 120 frames. Headless **não renderiza**: draw calls = 0 e GPU
não entram na conta — no Windows (D3D12, renderer Mobile) some o custo
de renderização real; os números absolutos mudam, os relativos
(antes/depois no mesmo método) são a evidência.

## Antes → depois (mesma máquina, mesmo benchmark)

| Cenário | Antes | Depois |
| --- | --- | --- |
| Preparação cap 80, média | **8,9 ms/frame** (8,4–9,3) | **3,1 ms/frame** (2,6–3,5) |
| Preparação cap 80, p50 / p95 | 4,5 / 26 ms | 2,2 / 9,4 ms |
| Preparação cap 80, pior frame | 130–159 ms | 26–37 ms |
| Preparação cap 80, 1% low | ~7,8 FPS | ~37 FPS |
| Boss (Vesper), média | **5,9 ms/frame** (5,5–6,2) | **1,0 ms/frame** (0,9–1,1) |
| Boss, pior frame | 124–173 ms | 4–28 ms |
| Nós na cena (cap 80) | ~2.850 | ~2.750–3.150 (pool cresce igual) |
| Memória estática | ~227 MB | ~231 MB (caches) |

Variância entre repetições: ±15% na média da preparação (spawn/morte/
gemas mudam o campo); o pior frame restante é reposição em lote do
benchmark + coleta de gemas, não um scan periódico.

## Hot paths reais encontrados (micro-benchmarks, cap 80)

| Custo | Antes | Depois | Correção |
| --- | --- | --- | --- |
| Scans da PolishOverlay (HUD/partículas/contraste a cada 0,75 s) | **~110 ms** por ciclo | ~0,5 ms | `_apply_hud_scale` reaplicava fonte em centenas de controles invalidando tema/layout; agora cada controle guarda o tamanho aplicado e só muda se diferir. Scans escalonados (um por vez), contraste desligado nem varre a cena, partículas só aplicam em mudança/novo emissor |
| Localização por frame (~1.208 nós de texto) | ~2,6 ms/frame | ~0 em PT; ~1,4 ms em EN (micro direto) | Em PT (fonte) não há o que traduzir por frame; nós novos entram pelo `node_added` e a fonte é recapturada ao trocar de idioma. Em EN: caminho rápido texto inalterado, UI escondida pulada, nós pulados fora da lista |
| `hud_chips()` (build cheia, todo frame de HUD) | ~571 µs | ~1,3 µs | Cache invalidado pelo conteúdo da build |
| Update de HUD da arena | ~710 µs | ~96 µs forçado; ~10 Hz no `_process` | Texto de label só quando muda, partes pesadas a 10 Hz (sinais forçam), StyleBox de painel cacheado, nó Health cacheado |
| Separação da horda (grade espacial) | ~754 µs/frame físico | ~475 µs | Buffers reutilizados, chave de célula int, sem `get(key, [])` alocando |
| `_target_areas()` por habilidade | ~145 µs/chamada | ~0,4 µs | Cache por frame físico |
| `alive_threat()+alive_enemy_count()` | ~43 µs | ~0,7 µs | Cache por frame físico, invalidado em spawn/morte/limpeza (cap/orçamento nunca furam) |
| `item_effect()` | ~4,7 µs | ~0,4 µs | Lia duplicando o dicionário inteiro a cada chamada |
| `active_synergies()` | ~9 µs | ~0,5 µs | Cache por stacks |
| Visual do pool de monstros | ~6 MeshInstance recriadas/spawn | reusado | Mesmo arquétipo/elite/terreno não reconstrói |
| Flags de arquétipo | string + array literal/monstro/frame | pré-computadas | `_bob_speed` etc. no `configure` |

O hitch dominante era o scan de 110 ms a cada 0,75 s — é o "travava um
pouco" do playtest, mais que a horda em si. A separação continua o maior
custo físico restante (~0,48 ms no cap); o resto é IA dos 80 monstros,
habilidades/projéteis/gemas e física Jolt das áreas.

## Overlay de desempenho

**Configurações > Vídeo > Desempenho (FPS)**: Desligado (padrão) / FPS /
Detalhado. Persistente nas configurações v5 (chave nova
`performance_overlay`, migração por default preservando o resto),
PT/EN, mesmo OptionButton focável das outras opções (mouse, teclado e
gamepad). Compacto no canto superior direito, abaixo do status
contextual/toast, sem mouse e fora do HUD limpo; continua visível em
pausa/configurações/menus para conferir ao alternar.

- **FPS**: `FPS 60 · 1% 45` — média e 1% low dos últimos ~240 frames.
- **Detalhado**: FPS/1%/frame ms, process/physics ms (monitores do
  Godot), monstros vivos, projéteis ativos, nós, draw calls e memória.
- Texto recalculado a **3 Hz**; amostragem é um float por frame num anel
  — custo desprezível mesmo desligado (só o timestamp).

## Limites honestos

- Headless não mede GPU/draw calls (screenshot Xvfb/OpenGL por software
  roda a ~4 FPS e também não representa o Windows). No PC do Will, o
  overlay detalhado é a ferramenta: se `proc/phys` estiverem baixos e o
  FPS cair, é renderização (partículas/resolução); se `phys` subir, é
  horda/habilidades.
- Em EN a varredura de localização ainda custa ~1,4 ms/frame no cap 80
  (micro em loop apertado; em jogo, parte é cache frio). Próximo passo
  se incomodar: registrar só nós dinâmicos de HUD.
- Nada de cap/dificuldade/qualidade foi reduzido para ganhar FPS.
