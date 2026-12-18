# StarRush — Personagens, armas/classes e amuletos

Documento de design criado em 18/12/2026 para revisão do Will; copiado
para o repo na etapa local 28 (`feat/design-catalog`, ainda não publicada).

> Estado (etapa 32): o **Chicote de Invocação virou jogável** (loja,
> 340 moedas, exige Floresta 1; qualquer personagem; `docs/SUMMONING_WHIP.md`).
> Os demais itens seguem como na etapa 28: 5 personagens, 7 armas/classes
> e 15 amuletos catalogados em `core/design_catalog.gd`, com Nilo, Sable,
> as outras 6 armas/classes e os amuletos como prévia **em breve** no códice
> (`available=false`/`playable=false`/`coming_soon=true`, fora de
> loja/seleção/save/pool/run). Tsuba (inicial), Yuna (loja, 300 moedas) e
> Bram (loja após a Floresta 2, 450 moedas) já são jogáveis pelos sistemas
> atuais, com as passivas atuais (Equilíbrio, Cometa, Baluarte) —
> crescimento por nível e passivas novas abaixo são direção futura.

## Estrutura da build

- **Personagem:** como o jogador cresce durante a run.
- **Arma/classe:** como o jogador luta.
- **Amuleto:** como o jogador quebra uma regra pagando um custo explícito.
- **Upgrades padrão:** ajustes de dano, cadência, duração, magnetismo, mobilidade e defesa.
- **Itens comuns:** acúmulo satisfatório de pequenos efeitos durante a run, distinto dos amuletos.

---

# 5 personagens

## 1. Tsuba — A Peregrina Curiosa

- **Fantasia:** exploradora adaptável que aprende mais rápido que os outros.
- **Status base:** equilibrados; vida, dano, velocidade e defesa medianos.
- **Crescimento por nível:** +1% de ganho de XP por nível, acumulativo durante a run.
- **Passiva:** o primeiro upgrade escolhido em cada nível concede também um pequeno bônus de magnetismo temporário.
- **Fraqueza:** não possui especialização ofensiva ou defensiva forte no início.
- **Sinergias:** armas de evolução tardia, Chicote de Invocação, Espada Longa e builds que dependem de alcançar marcos cedo.
- **Desbloqueio:** inicial (já jogável).
- **Silhueta/cor:** capa curta, crista e cachecol; verde-azulado e branco.

## 2. Yuna — A Cometa

- **Fantasia:** duelista veloz que vive de entrar, bater e sair antes da resposta.
- **Status base:** velocidade e cadência altas; vida e defesa baixas.
- **Crescimento por nível:** +0,7% de velocidade de ataque e +0,4% de velocidade de movimento por nível.
- **Passiva:** dash bem-sucedido através de um ataque concede breve aumento de cadência.
- **Fraqueza:** erros de posicionamento são muito punidos.
- **Sinergias:** Ferrão do Eclipse, Adagas Gêmeas, Espada Longa rápida e amuletos de risco.
- **Desbloqueio:** loja/meta-progressão (já jogável: 300 moedas).
- **Silhueta/cor:** halo inclinado, fitas longas e fragmentos orbitais; rosa, violeta e branco.

## 3. Bram — O Baluarte

- **Fantasia:** tanque pesado que transforma proximidade em controle de espaço.
- **Status base:** vida, força e defesa altas; movimento e cadência baixos.
- **Crescimento por nível:** +1,2% de vida máxima e +0,5% de força por nível.
- **Passiva:** começa cada run com escudo temporário; dano bloqueado pelo escudo gera uma pequena onda de empurrão ao expirar.
- **Fraqueza:** perseguir alvos rápidos e fugir de telegraphs grandes.
- **Sinergias:** Espada Longa, Martelo Sísmico, Guardião do Chicote e amuletos defensivos.
- **Desbloqueio:** comprar na loja após concluir a Floresta 2 (já jogável: 450 moedas).
- **Silhueta/cor:** ombros largos, placa dorsal e escudo lateral; laranja queimado, grafite e dourado.

## 4. Nilo — O Cartógrafo do Vazio

- **Fantasia:** estrategista que marca rotas, controla distância e pune inimigos agrupados.
- **Status base:** alcance e duração altos; dano direto e vida baixos.
- **Crescimento por nível:** +0,8% de duração de efeitos e +0,5% de área por nível.
- **Passiva:** inimigos marcados ou afetados por controle revelam brevemente sua próxima direção de movimento.
- **Fraqueza:** dano concentrado fraco contra boss sem preparação.
- **Sinergias:** Chicote de Invocação, Cajado de Marés, Arco de Prisma e amuletos de marca/controle.
- **Desbloqueio placeholder:** completar objetivos secundários em três terrenos diferentes.
- **Silhueta/cor:** chapéu de abas assimétricas, mapas enrolados e bússola luminosa; azul profundo, ciano e papel envelhecido.

## 5. Sable — A Colecionadora de Dívidas

- **Fantasia:** caçadora oportunista que fica mais forte quanto mais riscos aceita.
- **Status base:** dano crítico e sorte altos; defesa e regeneração baixas.
- **Crescimento por nível:** +0,6% de chance crítica e +0,8% de dano crítico por nível.
- **Passiva:** amuletos têm custo reduzido em pequena proporção, mas itens de cura são menos eficientes.
- **Fraqueza:** runs longas sem sustain e custos de amuleto mal escolhidos.
- **Sinergias:** Ferrão do Eclipse, Adagas Gêmeas, Clone, Anel do Rei e builds de crítico.
- **Desbloqueio placeholder:** vencer uma run carregando dois amuletos.
- **Silhueta/cor:** véu curto, luvas longas e moedas/talismãs pendurados; preto, vinho e dourado.

---

# 7 armas/classes

## 1. Chicote de Invocação — ✅ jogável (etapa 32)

Protótipo implementado conforme `docs/SUMMONING_WHIP.md`: arco 9m/110°,
Marca do Condutor 5s, 2 espíritos, Chamado [F/LT], escolha Matilha
(4→5→6, teto 6 neste protótipo) ou Guardião (HP/provocação/salto) no
nível 5. Diferenças do design abaixo: espíritos da Matilha são
intocáveis (sem morte em área), mortes não geram espíritos temporários
(marca pula para o vizinho) e amuletos de pacto seguem placeholder.

- **Papel:** invocador/comandante.
- **Ataque principal:** chicote de alcance médio e dano baixo; aplica **Marca do Condutor**. Invocações priorizam o alvo marcado e causam dano extra nele.
- **Especial — Chamado:** reúne as invocações junto ao jogador e ordena um ataque coordenado ao alvo marcado.
- **Início:** 2 invocações fracas.
- **Alcance/ritmo:** médio; jogador marca, reposiciona e renova a ordem.
- **Caminho A — Matilha:** 2 → 4 → 6 → 8 invocações; marca se espalha, mortes geram espíritos temporários e efeitos em área.
- **Caminho B — Guardião:** as invocações se fundem em uma criatura grande com vida própria, provocação, bloqueio e salto sísmico.
- **Fraqueza:** invocações podem morrer em área; sem marca ativa, o dano cai bastante.
- **Escala com:** dano de invocação, duração, velocidade de ataque do chicote, área e magnetismo.
- **Sinergias:** Nilo, Tsuba, amuletos de pacto/marca e itens que fortalecem aliados.
- **Complexidade:** alta — IA, alvo, teleporte de segurança, colisão e performance.

## 2. Ferrão do Eclipse

Inspirado na fantasia de uma lâmina curta, ágil e precisa, sem copiar nome ou visual de Hollow Knight.

- **Papel:** duelista de curtíssimo alcance.
- **Ataque principal:** cortes rápidos em arco estreito; acertar no ar sobre um inimigo concede um pequeno rebote vertical, o **pogo**.
- **Especial — Corte Umbral:** avanço curto atravessando inimigos, com invulnerabilidade breve e dano maior nas costas.
- **Alcance/ritmo:** muito curto, cadência alta e grande mobilidade.
- **Caminho A — Dança:** combos mais longos, rebote renovável e dash ofensivo.
- **Caminho B — Eclipse:** golpes mais lentos e pesados, marcas que explodem ao completar o combo.
- **Fraqueza:** precisa ficar dentro do perigo; horda densa e ataques em área são ameaças constantes.
- **Escala com:** velocidade de ataque, dano crítico, mobilidade e redução de cooldown.
- **Sinergias:** Yuna, Sable, amuletos de risco/crítico e itens de dash.
- **Complexidade:** média-alta — hitboxes curtas, pogo, animação e leitura do alcance.

## 3. Espada Longa

- **Papel:** lutador pesado de área frontal.
- **Ataque principal:** golpes lentos em arco largo, com knockback e pequeno avanço corporal.
- **Especial — Juramento:** ataque carregado que consome movimento para liberar uma onda cortante.
- **Alcance/ritmo:** curto-médio; cada golpe é um compromisso.
- **Caminho A — Muralha:** bloqueios temporários, contra-ataque e controle de espaço.
- **Caminho B — Carrasco:** dano concentrado, execução de elites e ondas maiores.
- **Fraqueza:** errar deixa o jogador exposto; alvos rápidos escapam entre golpes.
- **Escala com:** força, área, duração do carregamento e defesa.
- **Sinergias:** Bram, Tsuba, Yuna rápida e amuletos de força/defesa.
- **Complexidade:** média.

## 4. Arco de Prisma

- **Papel:** atirador de precisão e ricochete.
- **Ataque principal:** flechas que atravessam o primeiro alvo e ricocheteiam para inimigos próximos.
- **Especial — Chuva Refratada:** marca uma área e dispara uma salva vertical após breve atraso.
- **Alcance/ritmo:** longo; recompensa alinhamento e posicionamento.
- **Caminho A — Refrator:** mais ricochetes e dano em cadeia.
- **Caminho B — Perfurador:** menos projéteis, dano concentrado e marcas de vulnerabilidade.
- **Fraqueza:** pressão corpo a corpo e obstáculos bloqueando linhas de tiro.
- **Escala com:** dano, projéteis, velocidade de ataque e chance crítica.
- **Sinergias:** Nilo, Sable, Clone e itens de ricochete/proc.
- **Complexidade:** média.

## 5. Cajado de Marés

- **Papel:** controle de área e manipulação de posição.
- **Ataque principal:** projéteis lentos que criam poças gravitacionais temporárias.
- **Especial — Refluxo:** puxa inimigos para o centro das poças e depois os repele com dano.
- **Alcance/ritmo:** médio-longo; prepara o terreno antes de causar dano máximo.
- **Caminho A — Abismo:** poças maiores, lentidão e dano contínuo.
- **Caminho B — Tsunami:** ondas móveis, empurrões e dano de impacto contra paredes/obstáculos.
- **Fraqueza:** boss resistente a controle e inimigos muito rápidos escapam das zonas.
- **Escala com:** área, duração, dano contínuo e redução de cooldown.
- **Sinergias:** Nilo, Bram, amuletos de duração/área e itens de lentidão.
- **Complexidade:** média-alta.

## 6. Adagas Gêmeas

- **Papel:** assassino móvel de dano sustentado.
- **Ataque principal:** sequência rápida alternando as lâminas; o terceiro golpe aplica sangramento.
- **Especial — Passo Fantasma:** teleporte curto para trás do alvo marcado, renovável ao derrotar um inimigo.
- **Alcance/ritmo:** curto, cadência altíssima e reposicionamento constante.
- **Caminho A — Hemorragia:** sangramentos acumuláveis e explosão ao atingir o limite.
- **Caminho B — Tempestade:** velocidade extrema, clones breves e dano por acertos consecutivos.
- **Fraqueza:** dano em área limitado e grande exposição a contato.
- **Escala com:** velocidade de ataque, crítico, mobilidade e duração de sangramento.
- **Sinergias:** Yuna, Sable, Clone e itens de proc.
- **Complexidade:** média.

## 7. Martelo Sísmico

- **Papel:** controle pesado, atordoamento e dano em área.
- **Ataque principal:** impactos lentos que criam fissuras e pequenas ondas no chão.
- **Especial — Terremoto:** salto com impacto amplo; quanto maior a altura, maior a área.
- **Alcance/ritmo:** curto-médio; poucos golpes, cada um altera o campo.
- **Caminho A — Falha:** fissuras persistentes, lentidão e dano contínuo.
- **Caminho B — Impacto:** atordoamento, dano contra elites/boss e ondas secundárias.
- **Fraqueza:** cadência baixa, recuperação longa e dificuldade contra alvos aéreos/rápidos.
- **Escala com:** força, área, defesa e duração.
- **Sinergias:** Bram, amuletos de defesa/força e itens de escudo/impacto.
- **Complexidade:** média.

---

# 15 amuletos

Regras propostas:

- Limite de **3 amuletos** por run.
- Fonte principal: elite, objetivo maior, altar ou troca especial.
- Ao encontrar, escolher **1 entre 3** ou recusar por moedas/XP.
- Custos percentuais ou mecânicos, evitando números crus que perdem sentido com a escala.
- Amuletos não são itens comuns acumuláveis; são decisões raras e transformadoras.

## 1. Anel do Rei

- **Benefício:** +35% de dano causado.
- **Custo:** +25% de dano recebido.
- **Raridade:** raro.
- **Sinergias:** Bram, Espada Longa, Martelo Sísmico, builds com escudo.
- **Risco:** pode virar escolha obrigatória se defesa/escudo anular o custo.

## 2. Clone Imperfeito

- **Benefício:** projéteis e invocações ofensivas são duplicados.
- **Custo:** cada cópia causa 45% do dano original e o jogador perde 15% de velocidade de ataque.
- **Raridade:** épico.
- **Sinergias:** Arco de Prisma, Chicote de Invocação, procs por acerto.
- **Risco:** performance e explosão de efeitos por acerto; exige caps de proc.

## 3. Pacto de Sangue

- **Benefício:** invocações causam +50% de dano e atacam 25% mais rápido.
- **Custo:** ataques das invocações drenam uma pequena fração da vida do jogador, com teto por segundo.
- **Raridade:** raro.
- **Sinergias:** Chicote de Invocação, regeneração, escudo e Bram.
- **Risco:** sustain excessivo pode apagar o custo.

## 4. Coleira Curta

- **Benefício:** invocações permanecem próximas, recebem +30% de defesa e nunca perdem o alvo marcado.
- **Custo:** jogador perde 12% de velocidade de movimento.
- **Raridade:** incomum.
- **Sinergias:** Guardião, builds defensivas.
- **Risco:** pode deixar o jogador lento demais para telegraphs se combinado com outros custos.

## 5. Coração de Vidro

- **Benefício:** +40% de dano crítico e +15% de chance crítica.
- **Custo:** vida máxima reduzida em 30%.
- **Raridade:** raro.
- **Sinergias:** Sable, Ferrão do Eclipse, Adagas Gêmeas.
- **Risco:** crítico alto demais pode derreter boss sem interação.

## 6. Botas de Chumbo

- **Benefício:** +45% de defesa e imunidade a empurrões comuns.
- **Custo:** -20% de velocidade de movimento e dash recarrega 35% mais devagar.
- **Raridade:** incomum.
- **Sinergias:** Bram, Martelo Sísmico, Espada Longa defensiva.
- **Risco:** mobilidade baixa pode frustrar mais do que desafiar.

## 7. Ampulheta Rachada

- **Benefício:** cooldowns 35% menores.
- **Custo:** duração de efeitos positivos e zonas reduzida em 30%.
- **Raridade:** raro.
- **Sinergias:** especiais frequentes, Ferrão, Adagas e Cajado de Marés agressivo.
- **Risco:** loops de invulnerabilidade/dash precisam de teto.

## 8. Ímã Vivo

- **Benefício:** magnetismo de XP triplicado e gemas coletadas concedem breve velocidade.
- **Custo:** inimigos também são atraídos levemente em direção ao jogador.
- **Raridade:** incomum.
- **Sinergias:** Tsuba, builds de área e Matilha.
- **Risco:** atração inimiga pode gerar acúmulo e piorar performance.

## 9. Espelho Faminto

- **Benefício:** parte do dano recebido é refletida aos inimigos próximos.
- **Custo:** cura recebida reduzida em 50%.
- **Raridade:** raro.
- **Sinergias:** Bram, escudo, Martelo Sísmico.
- **Risco:** refletir dano de boss precisa de teto para não virar estratégia passiva.

## 10. Olho do Carrasco

- **Benefício:** dano muito maior contra inimigos abaixo de 30% de vida e elites marcados.
- **Custo:** dano contra inimigos com vida cheia reduzido.
- **Raridade:** incomum.
- **Sinergias:** Espada Longa Carrasco, Arco Perfurador, Sable.
- **Risco:** pode acelerar demais o fim de lutas de boss; aplicar eficácia reduzida em boss.

## 11. Coroa de Espinhos

- **Benefício:** dash atravessando inimigos causa dano e aplica sangramento.
- **Custo:** dash perde parte da invulnerabilidade.
- **Raridade:** raro.
- **Sinergias:** Yuna, Adagas Gêmeas, Ferrão do Eclipse.
- **Risco:** custo precisa ser legível para não parecer bug de dano.

## 12. Lua Partida

- **Benefício:** alterna periodicamente entre bônus ofensivo e defensivo fortes.
- **Custo:** durante a transição, o jogador fica brevemente vulnerável e sem o bônus anterior.
- **Raridade:** épico.
- **Sinergias:** jogadores que planejam janelas de ataque/defesa.
- **Risco:** complexidade de leitura; exige ícone e som claros.

## 13. Bolsa Sem Fundo

- **Benefício:** itens comuns têm chance de vir em dobro e vender itens rende mais.
- **Custo:** amuletos futuros custam um slot adicional de escolha: ao aceitar outro, um item comum aleatório é consumido.
- **Raridade:** raro.
- **Sinergias:** economia, troca de itens e runs longas.
- **Risco:** pode quebrar economia se venda/troca não tiver limites.

## 14. Nome Verdadeiro

- **Benefício:** marcar um inimigo revela fraqueza e aumenta todo dano contra ele.
- **Custo:** apenas um alvo pode estar marcado; trocar de alvo consome cooldown longo.
- **Raridade:** épico.
- **Sinergias:** Chicote de Invocação, Arco Perfurador, Nilo.
- **Risco:** dano concentrado contra boss precisa de cap e janelas.

## 15. Última Moeda

- **Benefício:** ao sofrer dano fatal, sobrevive com pouca vida e ganha breve invulnerabilidade.
- **Custo:** perde metade das moedas da run e um amuleto aleatório é destruído; só funciona uma vez.
- **Raridade:** épico.
- **Sinergias:** builds de risco e primeira tentativa em terreno novo.
- **Risco:** pode virar item obrigatório; fonte deve ser rara e custo real.

---

# Direção para balanceamento e itens comuns

## Pressão da horda — implementado na etapa 29

- ✅ Spawn contínuo trocado por **orçamento de ameaça**: cada inimigo custa pontos conforme vida, velocidade, dano e papel (`core/pressure_director.gd`).
- ✅ Ondas de 75s com pico e respiro, em vez de torneira infinita; teto de entradas ≤2,3/s.
- ✅ Cap de vivos menor e legível (52/64/72/80, teto duro 80); dificuldade cresce por composição, elites e padrões.
- ✅ Atrás no ritmo de abates, o diretor reduz entradas e abre janela de recuperação; dominando, aumenta composição/ameaça sem ultrapassar caps.
- ✅ XP por abate, curva de nível e moedas de elite/evento acompanharam a nova quantidade.
- Detalhes e números: `docs/BALANCE_PRESSURE_DIRECTOR.md`. Resta calibrar a sensação no playtest (respiro, adaptação, densidade do pico).

## Duração do boss — implementado na etapa 29

- ✅ Floresta 1: ~69s calculados com build esperada (alvo 60–90s).
- ✅ Demais terrenos: ~111–123s calculados (alvo 90–150s), contando refill do Destroyer, duas barras das Irmãs e âncoras/exposição da Vesper.
- ✅ Fases, janelas de dano e invocações controladas existentes sustentam a duração; HP foi recalibrado pelo modelo de DPS/uptime, sem redesenho.
- ✅ Invocação antecipada segue arriscada (até +6% HP e nível abaixo do esperado), sem esponja injusta.

## Itens comuns acumuláveis — implementado na etapa 30

- ✅ 16 comuns + 4 incomuns + 2 raros empilháveis sem teto prático, retorno decrescente hiperbólico e tetos globais por efeito.
- ✅ Fontes controladas: elites e baú com escolha entre 2; eventos, objetivos, altar e drop raro da horda com caps por segmento.
- ✅ Inventário compacto em chips no HUD e detalhe na pausa/resultado/códice.
- ✅ Venda por moeda da run, troca de 3 comuns por 1 incomum/raro e reroll 2→1 na pausa, com limites anti-farm.
- Itens comuns geram satisfação por acúmulo; amuletos (ainda placeholder) devem gerar decisões raras e transformadoras.
- Detalhes e números: `docs/COMMON_ITEMS.md`. Resta calibrar ritmo de fontes/satisfação no playtest.
