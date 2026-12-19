# Changelog

Todas as mudanças relevantes do StarRush são registradas aqui. O projeto ainda está em alpha e usa versionamento semântico adaptado: `0.MINOR.PATCH-pré-lançamento`.

## [Não lançado]

### Corrigido

- Bugs do playtest da ponta #37 (etapa 38): geleinhas do Rei Geleia morrendo escalavam a raiz (pai da Hurtbox) com escala não uniforme e o Jolt recusava a forma (`_try_build_shape`, hitbox tratada como uniforme 1,36); squash de morte agora é só no visual, preservando animação e hitbox. Ímã Vivo quebrava com `bool(null)` ao puxar damageable sem `is_elite` (geleinhas); a checagem de elite agora é segura para qualquer alvo. Sem mudança de balanceamento dos amuletos.

### Alterado

- Balanceamento da preparação e dos bosses (etapa 29): spawn contínuo virou **diretor de pressão** com orçamento de ameaça por arquétipo/elite, ondas de pico/respiro, adaptação limitada ao ritmo de abates, teto de entradas (≤2,3/s, era ~13/s no fim da Floresta 1) e caps de vivos menores (52/64/72/80, teto duro 80). Monstros escalam menos (HP ×2,05 no progresso, era ×2,9), XP por abate e moedas de elite/evento subiram para a economia não colapsar, e os bosses foram recalibrados pelo DPS esperado (Rei Geleia ~69s de luta alvo; demais ~111–123s), sem redesenho. Modelo completo em `docs/BALANCE_PRESSURE_DIRECTOR.md`.

- HUD simplificado: removidos painéis grandes de jogador/run e nome/arma/build textual/controles permanentes; HP/XP compactos, timer em pill, barra do boss substituindo o timer, objetivos no canto inferior direito, chips de build, status contextual, banners/conquistas em fila e resultado em modal limitado com dim, scroll e botões fixos.

- Configurações reorganizadas em abas (Áudio, Vídeo, Câmera, Controles, Acessibilidade e Idioma), navegáveis por mouse, teclado e LB/RB no gamepad. Nova previsão de pouso ligada por padrão: anel ciano no chão estima onde o jogador pousará considerando velocidade, input aéreo, dash, parede e obstáculos; pode ser desligada em Acessibilidade.

- Partículas bem mais legíveis: bursts de impacto/morte/coleta, poeira de passos/pouso, rastro do dash e partículas ambientes ganharam tamanho, duração, brilho e quantidade maiores, com fade/curva de escala e respeito à qualidade configurada.
- Game feel de movimentação do jogador: aceleração/frenagem/reversão separadas e vetoriais, gravidade assimétrica com pulo variável, coyote time e jump buffer, dash com curva de entrada/saída, animação de locomoção em loop com velocidade ligada ao deslocamento, lean por aceleração e squash de pouso. Velocidades máximas, distância/invulnerabilidade do dash e altura útil do pulo foram preservadas.

### Adicionado

- Amuletos funcionais (etapa 37): os 15 amuletos do design viraram gameplay de verdade, cada um com benefício **e** custo reais (Anel do Rei, Clone Imperfeito, Pacto de Sangue, Coleira Curta, Coração de Vidro, Botas de Chumbo, Ampulheta Rachada, Ímã Vivo, Espelho Faminto, Olho do Carrasco, Coroa de Espinhos, Lua Partida, Bolsa Sem Fundo, Nome Verdadeiro e Última Moeda). Altares na preparação oferecem escolha 1 entre 3 ou recusa por moedas/XP (~2 na Floresta 1, 1º por volta de 60–90s; elite/objetivo/evento antecipam sem furar o teto), limite de 3 slots sem duplicar, substituição com slots cheios, fila segura que nunca interrompe boss/level-up, chips de estado no HUD (Lua/Nome/Moeda), detalhe em pausa/resultado/códice com descoberta, estatísticas/histórico e 4 conquistas novas. Persistem entre segmentos e somem em nova run; save só registra descoberta. F1 força/concede/limpa com taint. Números, caps, desvios e riscos em `docs/AMULETS.md`.

- Chicote de Invocação jogável (etapa 32): primeira arma/classe do catálogo de design a virar gameplay. Loja por 340 moedas (exige Floresta 1), qualquer personagem, seleção salva por personagem sem migração de save; Diário/Boss Rush/Endless e códice acompanham (prévia "em breve" duplicada removida, Arsenal Completo agora pede 6 armas). Ataque em arco de 9m/110° com dano baixo aplica a **Marca do Condutor** (5s, primária no alvo central, vale monstros/boss/segmentos, cobertura e escudo frontal respeitados); 2 espíritos procedurais pooled priorizam o marcado com dano extra e, sem marca, batem fraco/devagar (kit ~164 DPS marcado vs ~27 passivo, na faixa das outras armas). Novo especial **Chamado** em ação remapeável (`F`/`LT`): reúne as invocações, ataque coordenado ao marcado e escudo curto, recarga de 16s alimentada pelos acertos do chicote, com pill compacta no HUD (PT/EN). No **nível 5**, escolha irreversível na run entre **Matilha** (4→5→6 espíritos nos níveis 5/9/13, marca se espalha/pula, respingo no Nv 9+) e **Guardião** (HP próprio, provocação de monstros, salto sísmico, renasce em 9s), persistindo entre segmentos. Escala com dano/cadência/duração/área/magnetismo/itens com caps documentados; F1 força caminhos/Chamado marcando taint. Documento em `docs/SUMMONING_WHIP.md`.
- Performance e overlay de FPS (etapa 31): profiling reproduzível no pior caso (Floresta 4, cap 80, build/itens cheios, partículas altas) achou o hitch dominante — os scans periódicos da PolishOverlay custavam ~110 ms a cada 0,75 s reaplicando fonte em centenas de controles — mais localização varrendo ~1.200 nós de texto por frame (~2,6 ms), `hud_chips()` remontado por frame (~0,57 ms) e alocações na separação/HUD. Correções sem mudar gameplay/visual nem reduzir cap/dificuldade: scans escalonados com skip por mudança, localização desligada por frame em PT (fonte recapturada na troca) e com caminho rápido em EN, caches de chips/sinergias/alvos/vivos-ameaça, buffers reutilizados na separação, HUD com dirty-check e partes pesadas a 10 Hz, visual do pool reusado. Benchmark headless `--fixed-fps`: preparação cap 80 de ~8,9 para ~3,1 ms/frame (pior frame 130–159 → 26–37 ms) e boss de ~5,9 para ~1,0 ms/frame. Novo **Configurações > Vídeo > Desempenho (FPS)** (Desligado/FPS/Detalhado, persistente nas settings v5, PT/EN): overlay compacto no canto superior direito com FPS + 1% low e, no detalhado, frame/process/physics ms, monstros/projéteis/nós/draw calls/memória, atualizado a 3 Hz. Método, números e limites em `docs/PERFORMANCE.md`.

- Itens comuns acumuláveis (etapa 30): 16 comuns + 4 incomuns + 2 raros estilo Risk of Rain 2, empilhando sem teto prático com retorno decrescente hiperbólico e tetos globais por efeito (dano/cadência/movimento/dash/vida/escudo/regen/armadura/magnetismo/XP/crítico/projétil/duração/área/proc ao acertar/explosão ao abater/projétil extra/roubo de vida/recarga de habilidades). Fontes controladas por segmento: elite e baú (35% da preparação) com escolha entre 2, evento/objetivo/altar (70%) com 1, horda rara com cap/cooldown; consumíveis temporários continuam. Chips `ícone ×N` no HUD limpo, detalhe na pausa/resultado/códice (nova aba Itens) e venda/troca/reroll na pausa (vender por moedas da run; trocar 3 comuns por 1 incomum 80%/raro 20%; reroll 2→1; confirmação em dois cliques e limites anti-farm por segmento). Persistem entre segmentos de Boss Rush/Endless, somem em nova run e não entram no save. Documento em `docs/COMMON_ITEMS.md`.
- Catálogo de design (etapa 28): 5 personagens (Nilo e Sable em breve), 7 armas/classes (incl. Chicote de Invocação, jogável desde a 32, e Ferrão do Eclipse em breve) e 15 amuletos benefício+custo (funcionais desde a 37) em `core/design_catalog.gd`, com códice PT/EN (aba Amuletos) e documento em `docs/DESIGN_PERSONAGENS_ARMAS_AMULETOS.md`.
- Menu principal/título como cena inicial do projeto e do exportado: Jogar, Configurações, Ajuda e controles, Sair e versão. Jogar entra no hub com mouse capturado e tutorial contextual; concluir/pular deixa o jogador no hub com objetivo claro do portal de terrenos. Pausa ganhou opção explícita Menu principal.

- Presets de exportação para Windows Desktop e Linux x86_64, com PCK embutido.
- Workflows de validação headless e exportação manual no GitHub Actions.
- Metadados de aplicação, versão visível no hub, ícone próprio e documentação de build/release.
- Localização português/inglês com modo automático pelo idioma do sistema, troca imediata nas configurações e fallback para português; painel DevMode permanece em português.
- Câmera em primeira pessoa opcional (V/Share ou preferência nas configurações), com transição suave, viewmodel procedural por arma/personagem, FOV e balanço de cabeça configuráveis e indicadores direcionais de dano/ameaça; terceira pessoa continua o padrão.

## [0.2.0-alpha] - 2026-12-17

### Adicionado

- Loop completo de preparação estilo Vampire Survivors/Megabonk: escolher terreno, sobreviver à horda, coletar XP, montar build e enfrentar o boss do terreno.
- Quatro terrenos sequenciais com identidade, hazards, objetivos secundários e bosses próprios:
  - Floresta 1 — Clareira Gelatinosa e Rei Geleia.
  - Floresta 2 — Fundição Abandonada e Destroyer Serpent.
  - Floresta 3 — Palco do Compasso e Aurelia & Serena.
  - Floresta 4 — Jardim do Eclipse e Vesper, a Tecelã do Eclipse.
- Oito arquétipos de inimigo, elites com modificadores, eventos de preparação e itens consumíveis.
- Level up com escolha de três cartas, upgrades de status, habilidades automáticas, sinergias e evoluções.
- Invocação antecipada do boss, escala por nível da build, recompensas e desbloqueio sequencial.
- Save persistente, moedas permanentes e loja fora da run com personagens, armas, habilidades e opções horizontais.
- Três personagens jogáveis e cinco armas iniciais com seleção persistida por personagem.
- Modos Normal, Desafio Diário, Boss Rush e Endless, com modificadores e recordes.
- Conquistas, códice, estatísticas detalhadas e histórico de runs.
- Áudio procedural, pausa, configurações, acessibilidade, tutorial contextual e revisão visual de legibilidade.
- Suporte a gamepad, mira assistida leve, vibração, prompts dinâmicos e remapeamento de controles.

### Alterado

- Player, Destroyer e bosses separados em componentes/catálogos, com contratos genéricos para arena, HUD e Modo Dev.
- InputMap centralizado no `project.godot`, incluindo teclado, mouse e gamepad.
- Câmera mantém distância atrás de obstáculos e usa fade anti-oclusão.

### Corrigido

- Integridade de runs de debug: intervenções do Modo Dev não creditam moedas, conclusão, recordes, estatísticas nem conquistas.
- Ofertas de evolução deixaram de ser praticamente inalcançáveis.
- Sobreposições e textos cortados em HUD, loja, códice e configurações.
- Telegraphs e projéteis com forma/direção mais honestas em relação às áreas de dano.

## [0.1.0-alpha] - 2026-12-16

### Adicionado

- Protótipo inicial de Boss Rush 3D em Godot 4.8.
- Hub de debug, arena de boss, personagem Tsuba e Destroyer Serpent procedural.
- Fundação do projeto, catálogo de bosses e separação inicial do jogador em componentes.
