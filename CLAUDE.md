# CLAUDE.md — ARPG de Anime (Roblox)

Guia para o Claude Code trabalhar neste repositório. Leia antes de qualquer tarefa.
Fonte de verdade de design: o GDD "GDD — ARPG Roblox (PoE + Last Epoch)". Se este arquivo e o GDD divergirem, pergunte antes de seguir.

## 0. Como ler este arquivo

Existem dois escopos, e os dois importam:

- **Escopo do MVP (seção 2):** é o que você vai CONSTRUIR agora. Prazo: **no máximo 2 semanas** de desenvolvimento, até um jogo jogável que testa se a ideia é divertida.
- **Escopo completo (seção 3):** é o que o jogo VAI SER. Você não implementa isso agora, mas a **arquitetura do MVP precisa já suportar tudo isso** sem reescrita. Nada de soluções "só para o MVP" que depois precisem ser jogadas fora.

Regra prática: **implemente pouco, modele para o todo.** Os tipos, os dados e as fronteiras entre módulos seguem o escopo completo; o conteúdo e as telas seguem o MVP.

## 1. O jogo em uma frase

ARPG isométrico de anime para Roblox (público: adolescentes fãs de anime/Roblox). O jogador combina **técnicas** de anime (raio carregado, esfera giratória, clones...) com **suportes** que mudam o comportamento delas (inspirado no Path of Exile) e melhora itens num **forge** previsível (inspirado no Last Epoch). Estilo visual: shonen colorido, arte original.

## 2. Escopo do MVP (2 semanas)

Objetivo do MVP: **testar se a interação entre as técnicas e os suportes é divertida**, com o mínimo de RPG em volta (inimigos, loot, progressão, crafting básico). Prioridades:

- **P0 — obrigatório.** Sem isso não há MVP.
- **P1 — se der tempo.** Entra se o P0 estiver pronto e estável.

### 2.1 Técnicas do MVP (o coração do teste)

| Técnica (nome provisório) | Arquétipo | Tags | Prioridade |
| --- | --- | --- | --- |
| Onda Celeste (`CelestialCannon`) | Raio de energia carregado | Energy, Channelled, Beam | P0 |
| Esfera Turbilhão (`SpiralCore`) | Esfera giratória na mão | Melee, Area | P0 |
| Eco Fantasma (`PhantomEcho`) | Clones que repetem suas técnicas | Minion, Duration | P0 |
| Lua Cortante (`GaleSlash`) | Cortes de espada à distância | Projectile | P0 |
| Passo Cintilante (`FlashStep`) | Teleporte com golpe | Movement, Melee | P0 |
| Postura das Chamas (`FlameStance`) | Respiração elemental | Buff, Conversion | P1 |
| Guardião Ancestral (`AncestralGuardian`) | Avatar espiritual / armadura de energia | Buff, Defense | P1 |
| Despertar (`Awakening`) | Transformação de poder | Transformation, Duration | P1 |
| Território Absoluto (`AbsoluteDomain`) | Zona de domínio | Area, Zone | Pós-MVP (P1 se sobrar tempo) |
| Corpo de Magma (`MagmaBody`) | Corpo elemental | Keystone passivo | Pós-MVP |

**Suportes do MVP (P0, mínimo 6; meta 10):** Espiral (projéteis/feixes giram e perfuram), Selo Elemental (converte o elemento), Sobrecarga (mais custo, muito mais dano), Carga Dupla (canalizadas disparam duas vezes), Multiplicar (projéteis extras), Área Ampliada. A combinação de referência que **tem que funcionar no MVP**: *Eco Fantasma + Onda Celeste* = cada clone também dispara o feixe.

### 2.2 Resto do MVP

**P0**
- 1 classe jogável no início (Lutador, Espadachim ou Místico); o sistema de classes já é data-driven para as 3.
- Barra de 5 técnicas; cada técnica com 2 slots de suporte; cada suporte ativo só uma vez na build; UI mostrando quais técnicas cada suporte afeta.
- Técnicas e suportes desbloqueados por pontos (1 ponto por nível, configurável).
- Combate: fórmula de dano (seção 9), 5 tipos de dano, tags, crítico.
- Rolamento com **esquiva perfeita** (timing certo = invulnerável durante a janela).
- 3 a 4 tipos de inimigo (corpo a corpo, à distância, rápido, raro com modificador) + 1 chefe com ataques telegrafados.
- Loot: itens com raridade (Normal, Magic, Rare) e 4 affixes (2 prefixos, 2 sufixos); 5 slots (Weapon, Helmet, Chest, Gloves, Boots); ~15 affixes.
- Forge básico: shards de affix, potencial de forja (15–40), adicionar/subir affix.
- Hub simples + 1 área de combate (ou 1 ato curto) com o chefe no final.
- Save/load (ProfileStore) e respec gratuito.
- Controles de PC e mobile (analógico à esquerda, técnicas + rolamento à direita).

**P1**
- As outras 2 classes.
- Mais 3 técnicas (Postura das Chamas, Guardião Ancestral, Despertar), mais suportes até 10.
- Árvore passiva pequena por classe (~25 nós, 2 keystones).
- Raridade Exalted e Unique; 2 glyphs e 3 runes no forge; filtro de loot.
- Ato completo (3 áreas) e party até 4 com loot individual.
- Controles de console.

### 2.3 Fora do MVP

Não implemente sem pedido explícito: tudo da seção 3 que não está acima.

## 3. Escopo completo (a arquitetura já deve suportar)

| Feature futura | O que precisa existir na arquitetura desde já |
| --- | --- |
| **Mini-árvore por técnica** (opção C): técnica ganha XP e pontos numa árvore própria de 8–12 nós | `TechniqueInstance` (do jogador) separado de `TechniqueDef` (dado), já com `level`, `xp` e `allocatedNodes` (vazio no MVP). `SupportResolver` aplica modificadores vindos de qualquer fonte (suporte, nó, passiva, item) numa lista única. |
| **Slots de suporte variáveis** (2 a 4) | Número de slots vem do `TechniqueInstance`, nunca fixo no código ou na UI. |
| **3+ classes e Subclasses/Despertares** (estilo ascendência) | `ClassDef` com stats base, visual inicial, `passiveTreeId` e campo `awakenings` (vazio no MVP). |
| **Árvore passiva por classe** com keystones | Árvore como grafo em dados (`nodes`, `edges`, `modifiers`, `keystone`), genérica para qualquer árvore (passiva, técnica, mini-árvore). |
| **Lendários** (único + affixes de exaltado), selamento de affix, LP | `ItemInstance` com `uniqueId?`, `sealedAffix?`, `legendaryPotential?` opcionais desde o schema 1. |
| **Exaltados, tiers 6–7, runes e glyphs extras** | Operações do forge como estratégias registráveis (`ForgeOps`), não um `if` gigante. |
| **Mais slots de equipamento** (offhand, cinto, amuleto, 2 anéis) | Slots definidos em dados (`EquipmentSlots`); UI e stats iteram a lista. |
| **Endgame**: mapas com tier e modificadores, chefes pináculo, dungeon de lendário | Áreas como dados (`AreaDef`: monstros, nível, modificadores, recompensas). Modificadores de área usam o mesmo `Modifier`. Instanciação via TeleportService/servidores reservados isolada no `World/Server/InstanceService`. |
| **Party até 4** | Combate, loot e escalonamento já pensados por jogador desde o MVP (loot individual por `player.UserId`). |
| **Trade só de itens** | Todo item tem `uid` único gerado no servidor; materiais de crafting ficam numa estrutura separada do inventário de itens (nunca negociáveis). |
| **Temporadas com reset** | Perfil com `realm`/`seasonId` (MVP usa `"permanent"`); dados do personagem agrupados por realm. |
| **Monetização cosmética, transmog** | Aparência separada dos stats do item (`appearanceId` no item + override de transmog no perfil). |
| **Localização** | Todo texto de UI em tabelas de strings, nunca hardcoded. |
| **Atos 2+ (campanha de 3 a 6 h), nível 100** | Curva de XP e scaling de monstros por nível em dados, até 100. |

Se, ao implementar algo do MVP, a forma mais rápida bloquear uma linha dessa tabela, **escolha a forma que não bloqueia** e explique em 1 frase.

## 4. Regra de direitos autorais (obrigatória)

- NUNCA use nomes, personagens, símbolos, roupas ou visuais reconhecíveis de animes existentes — nem em código, comentários, IDs, assets ou strings de UI.
- Use arquétipos genéricos com nomes originais (tabela 2.1).
- Se pedirem algo que copie uma obra específica, sugira uma versão original.

## 5. Stack e comandos

- **Rojo** (arquivos ↔ Studio), **Rokit** (versões das ferramentas), **Luau `--!strict`**.
- **Frameworks e bibliotecas de terceiros são permitidos, gerenciados pelo [pesde](https://pesde.dev)** (`pesde.toml`, versão fixada no `rokit.toml`). Pacotes do registro do pesde e do índice do Wally (`pesde add wally#autor/pacote`) são instalados em `roblox_packages/` → `ReplicatedStorage.Packages` (pacotes só de servidor, como o ProfileStore, em `roblox_server_packages/` → `ServerScriptService.ServerPackages`, invisível para o cliente). Nunca copie código de pacote para dentro de `src/`.
  - **Pergunte antes de adicionar** um pacote novo: diga o que ele resolve, a alternativa sem ele e o impacto na arquitetura.
  - A base atual (bootstrap único, módulos `init`/`start`, `Net` próprio — seções 6 a 8) continua valendo até o usuário decidir trocar; um framework que substitua essas peças é uma mudança de arquitetura e precisa de plano aprovado.
  - Pacotes entram pelas fronteiras certas (§6): o que é lógica pura continua testável em `shared/Domains`; não espalhe chamadas de biblioteca pela lógica de jogo sem necessidade.
- **Pacotes em uso:**
  - `trove` (sleitnick/trove): limpeza de conexões/instâncias por dono (jogador, personagem, monstro). Use um Trove por dono em vez de guardar `RBXScriptConnection` soltas.
  - `profilestore` (lm-loleris/profilestore, só servidor): persistência com session lock (§9, regra 9).
- **Qualidade (rodam no CI, `.github/workflows/ci.yml`):** **StyLua** (formatação, `stylua.toml`), **selene** (lint, `selene.toml`), **luau-lsp** (checagem de tipos `--!strict` com sourcemap) e os **testes unitários** no Lune (`scripts/run-tests.luau`, o mesmo `TestRunner` do Play sobre o place do `rojo build`). Na CI são dois checks separados, `lint` e `test` (`bash scripts/check.sh lint|test`). Tudo junto: `bash scripts/check.sh` — tem que terminar em `OK` antes de dar uma mudança por pronta. No Studio (Play) os specs continuam rodando com a engine de verdade; só lá rodam `tests/studio` (assets do place) e os poucos testes de física listados em `NEEDS_ENGINE` no `run-tests.luau`.

```bash
rokit install              # instala rojo e pesde nas versões do rokit.toml
pesde install              # instala os pacotes do pesde.toml (gera roblox_packages/, .pesde/; pesde.lock é versionado)
pesde add <escopo/pacote>  # adiciona pacote do registro do pesde (wally#autor/pacote para o Wally)
rojo serve                 # sincroniza com o Studio (plugin Rojo → Connect)
rojo build -o build.rbxl   # gera um place local
stylua src tests           # formata
bash scripts/check.sh      # StyLua --check + selene + luau-lsp + testes (o mesmo que o CI)
```

Configuração completa: `SETUP.md`.

## 6. Arquitetura

O código é organizado **por domínio do jogo** (Combat, Techniques, Items...), não por tipo de arquivo. Cada domínio tem até três partes:

| Parte | Onde | O que contém | Regras |
| --- | --- | --- | --- |
| **Shared** | `src/shared/Domains/<Domínio>/` | Dados (`Data/`), tipos e lógica pura | Sem rede, sem Instances, sem serviços do Roblox. Testável. Usado pelo servidor E pela UI (ex.: tooltips usam a mesma conta do servidor). |
| **Server** | `src/server/Domains/<Domínio>/` | Serviço do domínio (`<Nome>Service`) e sistemas de runtime | Dono do estado e das regras. Valida tudo que vem do cliente. |
| **Client** | `src/client/Domains/<Domínio>/` | Controlador (`<Nome>Controller`), UI e VFX do domínio | Só envia intenções e desenha o resultado. |

### Estrutura de pastas

```
src/
  shared/                          -> ReplicatedStorage.Shared
    Core/
      Types.luau                   # tipos globais (Modifier, Tag, DamageType...)
      Constants.luau               # balanceamento global (curva de XP até 100...)
      Signal.luau                  # evento simples (sem dependências)
      Lifecycle.luau               # carrega módulos, chama init() e start() (usado pelos dois lados)
      Net/
        Net.luau                   # wrapper de RemoteEvents/RemoteFunctions
        Remotes.luau               # ÚNICA lista de eventos e seus payloads
      Strings/Strings.luau, Strings/pt-BR.luau
      Attributes.luau              # leitura segura de Attributes do Studio (seção 16)
      Tagged.luau                  # ancestral com uma tag do CollectionService
      PlaceConfig.luau             # o que cada place declara no Workspace: HasMonsters, AllowsTechniques (seção 17)
    Domains/
      Combat/        DamageCalculator.luau, ModifierStack.luau, TagMatcher.luau, HitShapes.luau, ProjectileRules.luau, CombatRules.luau, TeamIndex.luau (hostis por time em cache), DefenseRules.luau (armadura, resistências), SustainRules.luau (regeneração, roubo de vida), AilmentRules.luau + Data/Ailments.luau (Burn, Chill, Shock), Data/ElementPalette.luau (cor dos efeitos por elemento), ImpactRules.luau (peso do golpe na tela: congelada e tremor), PositionHistory.luau + RewindRules.luau + Data/RewindConfig.luau (rewind), StrikeJudgeRules.luau (golpe de monstro julgado pela pose do jogador), FlashDedupe.luau
      Techniques/    Data/Techniques.luau, Data/Supports.luau, SupportResolver.luau, TechniqueTypes.luau, TechniqueRules.luau, AnimationRules.luau + Data/TechniqueAnimations.luau (quais clipes cada técnica toca), EnergyRules.luau, EffectGeometry.luau, PredictionRules.luau + Data/PredictionConfig.luau (previsão do próprio lançamento)
      Progression/   Data/Classes.luau, Data/Trees/*.luau, TreeRules.luau, PlayerModifiers.luau (modificadores de nível + equipamento, os mesmos no servidor e na previsão do cliente), StatAggregator.luau (ficha de atributos), StatText.luau (linhas da coluna Atributos), XpCurve.luau
      Items/         Data/ItemBases.luau, Data/Affixes.luau, Data/Rarities.luau, Data/EquipmentSlots.luau, ItemTypes.luau, ItemFactory.luau, InventoryRules.luau (grade + equipamento, mesma regra no servidor e no arrastar), ItemText.luau (texto do tooltip), Materials.luau (shards do realm, fora do inventário)
      Forge/         Data/ForgeConfig.luau, ForgeTypes.luau, ForgeRules.luau (validar, prévia de custo, aplicar), ForgeOps/init.luau (registro) + ForgeOps/<Op>.luau (AddAffix, UpgradeAffix, Salvage)
      Loot/          Data/LootTables.luau (itens + shards por fonte), LootRoller.luau (itens; `rollShards`), LootScatter.luau, GroundLootRules.luau (validade do item no chão), PickupRules.luau (inclui a coleta automática de shards)
      World/         Data/Areas.luau, Data/Monsters.luau, Data/MonsterConfig.luau, WorldTypes.luau, MonsterAI.luau (IA pura), MonsterLocomotion.luau (animação), MonsterSteering.luau (movimento sem Humanoid), MonsterScheduler.luau (fatias de IA, sono, coleira), PathFollow.luau, SpatialHash.luau, MonsterSnapshot.luau (formato binário da réplica), MonsterInterpolation.luau, TelegraphTiming.luau (aviso no relógio dos monstros), InteractionRules.luau (objetos interativos; o prompt visível vence a técnica na mesma tecla), Data/Places.luau + TravelRules.luau (places da experiência e viagem entre eles)
      Movement/      Data/MovementConfig.luau, DodgeRules.luau (rolamento, esquiva perfeita), PoseRules.luau (pose do jogador, mira dos monstros), MovementCheck.luau (checagem anti speed hack)
  server/                          -> ServerScriptService.Server
    Bootstrap.server.luau          # único Script do servidor
    Core/
      RateLimiter.luau
      Validate.luau                # checagem de tipos/valores vindos do cliente
    Domains/
      Player/        PlayerDataService.luau (ProfileStore, schema, migrações, realm)
      Progression/   ProgressionService.luau (XP, níveis, pontos, árvores, respec)
      Techniques/    TechniqueService.luau (barra, slots de suporte, uso de técnica)
      Combat/        CombatService.luau (registro de combatentes, dealHit, dealDot), AilmentService.luau (efeitos elementais: aplica, queima, lentidão), ProjectileSim.luau, Effects/<EffectKind>.luau (estratégias)
      Items/         InventoryService.luau
      Forge/         ForgeService.luau
      Loot/          LootService.luau
      World/         AreaService.luau, MonsterService.luau (monstros só como dados), MonsterRecord.luau, MonsterNavigator.luau (PathfindingService), MonsterReplicator.luau (interesse + snapshots), Spawner.luau, MonsterStressTest.luau (só Studio), TravelService.luau (portais: teleporte entre places; embrião do InstanceService), (futuro) InstanceService.luau
      Party/         PartyService.luau (P1)
      Movement/      MovementService.luau (autoridade do rolamento, poses do jogador e checagem de deslocamento; resolveIncomingHit, poseCoverage, positionAt, aimPosition, isRolling, teleported)
  client/                          -> StarterPlayer.StarterPlayerScripts.Client
    Bootstrap.client.luau          # único LocalScript do cliente
    Core/
      State.luau                   # espelho local do estado replicado (somente leitura)
      VfxTemplates.luau            # acha templates em ReplicatedStorage.Assets.VFX
      PaintedEffect.luau           # toca efeitos pintados (traços com estágios + partículas), com pool e versão reduzida no celular
      VfxRules.luau                # contas puras dos efeitos pintados (estágio no tempo, detalhe, teto do pool)
      MonsterRegistry.luau         # monstros desenhados por este cliente (id → modelo local)
      CharacterBody.luau           # caixa das peças do personagem que colidem (rolamento e colisores dos monstros)
    Domains/
      Input/         InputController.luau (teclado, mouse, gamepad -> ações), TouchAimController.luau (mira por arrasto no mobile), PinchTracker.luau (gesto de pinça → zoom da câmera)
      Camera/        CameraController.luau, CameraConfig.luau, CameraMath.luau (contas puras)
      Movement/      MovementController.luau (rolamento, predição local), AutoWalk.luau (andar até o item clicado)
      Techniques/    TechniqueController.luau, AimMath.luau (contas puras de mira), OwnCastPredictor.luau (meu lançamento desenhado na hora), TechniqueAnimator.luau (animações das técnicas no meu personagem; o Roblox replica para os outros), VFX/<TechniqueId>.luau
      Combat/        CombatFeedbackController.luau (números de dano, hit flash), ImpactFeel.luau + ImpactConfig.luau (congelada e tremor dos meus golpes grandes; Config.ImpactFeel)
      World/         MonsterRenderer.luau (pool de modelos, interpolação, barra de vida, colisor local), MonsterCollision.luau (colisor só fica sólido com o personagem fora dele), InteractionController.luau (ProximityPrompt do NPC da forja e dos portais)
      Items/         InventoryController.luau (espelho do inventário, da ficha e dos materiais), InventoryPanelController.luau (StarterGui.InventoryPanel: grade, equipamento, tooltip com imagem no hover + comparação com Shift (o rolamento é no Espaço), arrastar e soltar), DropTarget.luau (alvo do arrastar + pedido validado), DragPointer.luau (de qual dedo é o evento do arrastar), TooltipFocus.luau (hover mostra, clique fixa), TooltipLayout.luau (posição dos tooltips; `isCompact`: inventário ao lado da forja no celular, sem atributos nem tooltip)
      Loot/          LootController.luau (item no chão só do dono, rótulo clicável; shard coletado sozinho ao passar perto), PickupFeed.luau (lista de coletas à esquerda: agrupa o mesmo shard, máximo de linhas)
      Forge/         ForgeController.luau (pedido ForgeCraft e respostas), ForgePanelController.luau (StarterGui.ForgePanel: abre com G, inventário encaixado à direita, clique no item o põe na forja), ForgeView.luau (modelo puro da tela: linhas +/↑, lista de shards, prévia de custo)
      HUD/           HUDController.luau, UI/
      Audio/         AudioController.luau
  character/Health.server.luau     # -> StarterCharacterScripts.Health (vazio: desliga a regen padrão do Roblox)
roblox_packages/                   # -> ReplicatedStorage.Packages; gerado por `pesde install` (não versionado, não editar)
roblox_server_packages/            # -> ServerScriptService.ServerPackages; pacotes só de servidor (ProfileStore)
scripts/check.sh                   # StyLua + selene + luau-lsp + testes (mesmo do CI)
scripts/run-tests.luau             # roda tests/ fora do Studio, no Lune
tests/                             # -> ServerStorage.Tests; specs de toda regra importante (seção 9, regra 11)
  TestRunner.luau                  # roda todos os *.spec no Play (só no Studio)
  shared/ server/ client/          # espelham src/ (ex.: tests/shared/Domains/Combat/DamageCalculator.spec.luau)
  studio/StudioAssets.spec.luau    # contrato com os assets do Studio (seção 16)

# Fora do Rojo (feito no Studio, salvo no place): ReplicatedStorage.Config, ReplicatedStorage.Assets,
# ServerStorage.Assets, Workspace, StarterGui — ver seção 16.
```

## 7. Ciclo de vida (bootstrap próprio)

- Cada serviço/controlador é um ModuleScript que retorna uma tabela com este contrato:

```lua
--!strict
export type Module = {
	name: string,
	init: (self: Module, ctx: Context) -> (),  -- criar estado, registrar remotes; NÃO chamar outros módulos aqui
	start: (self: Module) -> (),                -- começar a rodar; pode usar outros módulos
}
```

- `Bootstrap` lista os módulos **explicitamente, em ordem** (nada de varrer pastas por mágica), chama `init` em todos e depois `start` em todos.
- `ctx` dá acesso a `ctx.net` e a `ctx.get("TechniqueService")` para pegar outro módulo. Dependências ficam explícitas no topo do `start`.
- Erro em um módulo deve aparecer claramente no Output com o nome do módulo; o bootstrap não engole erros.

## 8. Rede (módulo `Net` próprio)

- **Todos os eventos estão declarados em `shared/Core/Net/Remotes.luau`**, com nome, direção, tipo do payload e se é confiável ou não. Nada de criar RemoteEvent solto em outro lugar.
- O servidor cria as instâncias numa pasta `ReplicatedStorage.Remotes` no `init`; o cliente espera por elas.
- API sugerida: `net.onServer(name, handler)`, `net.fireClient(player, name, payload)`, `net.fireAllClients(name, payload)`, `net.fireServer(name, payload)`, `net.onClient(name, handler)`.
- Todo handler do servidor passa por `Validate` (tipos e limites) e `RateLimiter` antes de chegar ao serviço.
- Eventos só visuais (VFX, números de dano) usam `UnreliableRemoteEvent`. Estado importante (inventário, nível, resultado de craft) usa RemoteEvent confiável.
- Preferir eventos a RemoteFunctions; RemoteFunction só cliente → servidor, nunca servidor → cliente.

## 9. Regras de arquitetura

0. **Sempre crie uma nova branch.** Ao implementar uma nova feature ou fazer uma correção, sempre crie uma nova branch.  
   - **Nunca apague branches do MVP** (locais ou remotas), nem depois do merge: elas são o histórico do desenvolvimento e vão virar material de um dev-vlog. Não sugira apagá-las.
   - **Nunca apague testes** Nunca apague testes sem antes consultar que pode.
1. **Servidor é a autoridade.** Cliente envia intenções (`UseTechnique(slot, direction)`, `Dodge(direction)`, `ForgeCraft(itemUid, op)`). O servidor valida recarga, energia, alcance, posse do item, potencial restante e taxa de chamadas. Nunca confie em dano, acerto ou resultado de craft vindos do cliente.
2. **RNG só no servidor**, via `Random.new(seed)` injetado na lógica pura. Registre a seed de cada craft.
3. **Data-driven.** Nenhum número de balanceamento solto no código. Adicionar técnica/suporte/affix/monstro/área = mexer em `Data/` (e no asset do Studio, se for visual novo). Valores visuais/de apresentação ficam em Attributes no Studio (§16).
4. **Lógica pura em `shared/Domains`.** Serviços são finos: validam, chamam a lógica pura, salvam estado e replicam.
5. **Domínios conversam por funções públicas do serviço**, nunca acessando o estado interno de outro domínio.
6. **Um único sistema de modificadores.** Suportes, passivas, itens, nós de mini-árvore e modificadores de área produzem `Modifier`s e passam pelo mesmo `ModifierStack`. Nunca crie um caminho de cálculo paralelo.
7. **VFX no cliente**, em módulos por técnica (`client/Domains/Techniques/VFX/<TechniqueId>.luau`) que **clonam templates feitos no Studio** (`ReplicatedStorage.Assets.VFX.<TechniqueId>`), nunca montam o visual em código (§16). O servidor replica eventos de combate; o cliente desenha.
8. **Performance:** pooling, projéteis no servidor via raycast/shapecast simplificado, `RunService.Heartbeat` com delta (nada de `while true do wait()`).
9. **Persistência:** ProfileStore com session lock. `dataVersion` desde o schema 1 e migrações ao mudar. Itens compactos: `{ uid, baseId, rarity, affixes = { {id, tier, roll} }, forgePotential, seed, uniqueId?, sealedAffix?, legendaryPotential?, appearanceId? }`.
10. **`--!strict` em todo arquivo**, tipos explícitos em funções públicas.
11. **Toda regra importante tem teste unitário — sem exceção.** Nenhuma regra de jogo é criada ou alterada sem um spec em `tests/` que a cubra, **na mesma mudança**. Código sem o teste da regra não está pronto.
    - **Regra importante** = tudo que decide resultado de jogo, economia ou segurança: fórmulas (dano, stats, XP, scaling), modificadores, tags/compatibilidade de suporte, recargas, custos e janelas de tempo (ex.: esquiva perfeita), validação e rate limit de rede, RNG, forge, loot, progressão/pontos/respec, migrações de save e invariantes dos dados em `Data/` (ex.: tiers em ordem, janelas menores que a duração).
    - **Para ser testável, a regra vive numa função pura** (`shared/Domains` ou extraída do serviço/controlador). Tempo (`now`) e RNG (`Random.new(seed)`) são sempre injetados; nunca chame `os.clock()`/`math.random` dentro da regra.
    - Teste os casos de borda (limites de janela, caps, zero, negativo, lista vazia), não só o caminho feliz.
    - **Bug corrigido ganha um teste** que reproduz o bug antes da correção.
    - Fica de fora do teste unitário só a "cola" de runtime (VFX, layout de UI, bind de input, física aplicada), e qualquer conta dentro dela (ex.: clamp de zoom) vai para uma função pura testada.
    - Os testes rodam no `bash scripts/check.sh` (e no CI) e no Studio ao apertar Play (`tests/TestRunner.luau`, só em `RunService:IsStudio()`); a saída deve ser `[Tests] N passed, 0 failed`. Fora do Studio, `Random` não repete a sequência da engine: um spec não pode depender de um valor específico sorteado.

### Fórmula de dano (fonte única: `Combat/DamageCalculator.luau`)

```
dano = (base + adicionado) × (1 + Σ aumentado) × Π(1 + mais) × crítico × (1 + Choque do alvo) × (1 − mitigação)
```
"Increased" soma entre si; "More" multiplica. Nunca duplique essa fórmula.

### Compatibilidade de suporte

`Combat/TagMatcher` decide se um suporte afeta uma técnica. A UI usa a MESMA função para mostrar quais técnicas cada suporte afeta.

## 10. Modelo de domínio (resumo)

- **Tags**: `Projectile`, `Area`, `Melee`, `Energy`, `Minion`, `Duration`, `Channelled`, `Beam`, `Movement`, `Buff`, `Defense`, `Conversion`, `Transformation`, `Zone`, `Attack` (técnicas de golpe: velocidade de ataque reduz a recarga).
- **DamageType**: `Physical`, `Fire`, `Ice`, `Lightning`, `Shadow`. Efeitos: Bleed, Burn, Chill/Freeze, Shock, Corrosion. Implementados (`AilmentRules`): Burn (Fogo, 30% do golpe em 3 s), Chill (Gelo, −20% de velocidade por 2 s), Shock (Raio, +15% de dano recebido por 3 s); só a instância mais forte de cada vale.
- **TechniqueDef** (dado): `id`, `displayNameKey`, `tags`, `damageType`, `baseDamage`, `energyCost`, `cooldown`, `range`, `castType` (Instant/Channel/Charge), `miniTreeId?` (futuro).
- **TechniqueInstance** (do jogador): `techniqueId`, `level`, `xp`, `supportSlots: {SupportId?}`, `allocatedNodes: {NodeId}`.
- **SupportDef**: `id`, `displayNameKey`, `requiredTags`, `modifiers`, `costMultiplier`.
- **Modifier**: `{ stat, kind = "Flat" | "Increased" | "More", value, conditionTags?, source }`.
- **Requisito para equipar**: o maior `levelReq` entre a base e os tiers dos affixes (`ItemFactory.levelReq`). Tiers altos saem menos no drop (`weight` do tier).
- **AffixDef**: `id`, `slotType` ("Prefix" | "Suffix"), `stat`, `kind`, `allowedSlots` (grão do MVP para o `allowedBases`: qualquer base desses slots), `weight`, `step?`, `displayKey`, `tiers = { {min, max, levelReq} }` (tiers 6–7 marcados `dropOnly`). Valor = lerp(min, max, `roll`) com `roll` 0–1 guardado no item.
- **Stats do jogador** (além de dano/crítico/energia): `Armor` (só Physical), `Fire/Ice/Lightning/ShadowResistance` (teto 75%), `MoveSpeed`, `HealthRegen` (por segundo), `LifeLeech` (fração do dano, teto 10% da vida por segundo), `AttackSpeed`. Ficha calculada no servidor (`StatAggregator`) e replicada em `CharacterStats`.
- **TreeDef**: `nodes = { [id] = { modifiers, cost, keystone?, unlocks? } }`, `edges`, `root`.
- **AreaDef**: `id`, `level`, `monsterPool`, `modifiers`, `boss?`, `rewards`.

## 11. Glossário (jogo → código)

| No jogo | No código |
| --- | --- |
| Técnica | Technique |
| Suporte | Support |
| Árvore de técnicas | TechniqueTree |
| Árvore passiva | PassiveTree |
| Mini-árvore da técnica | TechniqueMiniTree |
| Despertar (subclasse) | Awakening |
| Energia | Energy |
| Potencial de forja | ForgePotential |
| Shard de affix | AffixShard |
| Glyph / Rune | Glyph / Rune |
| Esquiva perfeita | PerfectDodge |
| Baú | Stash |

Código em **inglês**; textos para o jogador em **português**, em tabelas de strings.

## 12. Estilo de código

- PascalCase para módulos/tipos, camelCase para variáveis e funções locais, UPPER_SNAKE para constantes.
- Funções pequenas, sem efeitos colaterais escondidos. Comentários explicam o *porquê*.
- Formatação com StyLua (`stylua.toml`), lint com selene, tipos com luau-lsp, testes no Lune: `bash scripts/check.sh` sem erros.
- Acesso a outro módulo é tipado: `type X = typeof(require(caminho))` (só para o checador, não executa) e chamadas com ponto (`Service.fn(...)`), nunca `:` em função que não usa `self`.
- Eventos de rede são referenciados por `Remotes.events.<Nome>` (payload tipado), nunca por string.
- Eventos só visuais vão para quem está perto (`net.fireNear`), não para o servidor inteiro.

## 13. Como trabalhar neste repo

- **Skill `roblox-game` sempre que for escrever código.** Antes de implementar código novo ou alterar código existente (Luau, assets pelo MCP, rede, performance, segurança), invoque a skill `roblox-game` (ferramenta Skill) e siga as boas práticas dela. Se ela divergir deste arquivo, este arquivo vence. Para áreas específicas (profiling, testes, docs da API), carregue também a skill do MCP do Studio correspondente (`list_roblox_skills` → `get_roblox_skill`).
- **Skill `new-game-skill` sempre que for criar ou alterar uma técnica ou um suporte do jogo** (`Data/Techniques`, `Data/Supports`, novo tipo de efeito). Ela exige o tooltip com os números (TechniquePreview/TechniqueText) na mesma mudança e traz o mapa de arquivos e as informações a levantar antes de codar.
- **Skill `roblox-character-animation` sempre que for criar, alterar ou exportar uma animação de personagem R15** (clipes das técnicas, idle, andar, reações). Ela traz o método aprovado (poses-chave → aprovação do usuário → intermediários → checagens → teste no Studio), as regras de tempo e de corpo, e os scripts em `art/tools`.
- Prazo curto: prefira a solução mais simples **que não bloqueie a seção 3**. Não faça polimento antes de o P0 estar jogável.
- Antes de implementar algo grande, apresente um plano curto e espere confirmação.
- Mudanças pequenas e testáveis; uma feature por vez seguindo o plano abaixo.
- Toda regra importante nova ou alterada ganha teste unitário em `tests/` na mesma mudança (seção 9, regra 11). Ao apresentar um plano, liste os testes que serão escritos.
- Não edite pacotes (`roblox_packages/`, `roblox_server_packages/`); atualize pela versão no `pesde.toml`.
- Servidor que move um personagem de propósito chama `MovementService.teleported(player)` depois, senão a checagem de deslocamento desfaz o movimento.
- Frameworks e bibliotecas entram só pelo pesde e só depois de perguntar (§5).
- Decisão de design em aberto no GDD: pergunte em vez de inventar.

## 14. Plano de 2 semanas (MVP)

| Dias | Entrega (P0) | Resultado jogável |
| --- | --- | --- |
| 1–2 | `Bootstrap` + `Lifecycle` + `Net`, `Core/Types`, `ModifierStack`, `DamageCalculator`, movimento, câmera isométrica, rolamento com esquiva perfeita | Personagem anda e rola |
| 3–4 | 1 inimigo com IA simples, `CombatService`, primeiras técnicas (Corte Vendaval, Núcleo Espiral), barra de técnicas, energia | Dá para lutar |
| 5–6 | `SupportResolver`, `TagMatcher`, slots de suporte, Canhão Celeste, Eco Fantasma, Passo Relâmpago, 6 suportes | **Combinações funcionando (teste principal)** |
| 7–8 | Mais inimigos (3–4 tipos), chefe, área de combate, XP e níveis, pontos para desbloquear técnicas/suportes | Loop de progressão |
| 9–10 | `LootRoller`, itens com affixes, inventário e equipamento (5 slots), save/load | Loot e equipamento |
| 11–12 | Forge básico (shards + potencial), hub, controles mobile | Crafting e mobile |
| 13–14 | Balanceamento, bugs, tooltips com números e compatibilidade de suporte, teste com jogadores | **MVP pronto para teste** |

Itens P1 entram no lugar de polimento só se o P0 do bloco estiver pronto.

**Muitos inimigos no mapa (decidido nos dias 7–8):** monstros são **renderizados no cliente**. No servidor cada monstro é só dados (`MonsterRecord`: posição, IA, vida) e um combatente virtual no `CombatService` (`registerVirtual`); não existe Model nem Humanoid no servidor. O `MonsterReplicator` manda a cada jogador só os monstros no raio de interesse: cadastro confiável (`MonsterSpawned`/`MonsterDespawned`/`MonsterDied`) e snapshots binários não-confiáveis (~10 Hz, só o que mudou + keyframe). O cliente (`MonsterRenderer`) desenha com pool de rigs enxutos (sem Humanoid, `ReplicatedStorage.Assets.Monsters`) e interpola. Monstros sem jogador perto dormem; IA em fatias; caminho (PathfindingService) só sem linha de visão; colisor local bloqueia só o personagem do próprio cliente. Combate e acerto continuam no servidor, sempre por `combatant.getPosition()` (nunca `root.Position`). Teste de carga: Attribute `MonsterStressTest` no Workspace (só Studio).

## 15. Em aberto (use placeholders)

- Nome do jogo, do mundo e da energia → `Energy` + strings placeholder.
- Nomes dos materiais de crafting → `AffixShard`, `Glyph`, `Rune`.
- Pontos da árvore de técnicas → 1 por nível (configurável em `Constants`).
- Se suportes também dropam → por enquanto não; manter possível via `LootRoller`.
- Biblioteca de UI (Instances puras, Vide, Fusion ou React) → MVP com Instances e componentes simples por domínio; decidir antes de crescer a UI.
- **Netcode de combate (implementado: rewind dos golpes do jogador + golpes de monstro julgados pelo relógio de quem viu).** Tudo que um monstro faz (modelo, aviso, golpe, projétil) é desenhado num relógio só: o relógio de desenho dos monstros do cliente (`MonsterRegistry.renderTime`, em tempo de servidor, `SnapshotClock`). O servidor julga cada interação nesse relógio e continua a autoridade (§9, regra 1); o cliente mostra o próprio resultado na hora com as mesmas funções puras e o servidor confirma e vence em divergência. (1) *Golpes do jogador*: `UseTechnique`/`TechniqueRelease` levam `renderTime`; `RewindRules.clampTime` o limita a `RewindConfig.MAX_REWIND` e `CombatService.positionAt` lê o `PositionHistory` do monstro (preenchido em `MonsterService.think`); `MeleeArea`, `Beam`, `FlickerStrike` e projéteis do jogador julgam nesse instante, e o cliente já pisca o acerto (`EffectGeometry`, `FlashDedupe`). (2) *Golpes de monstro*: `MonsterTelegraph` leva `windupStart`/`strikeAt` e `ProjectileFired` leva `launchedAt` (o cliente desenha aviso e projétil no relógio dos monstros, `TelegraphTiming`); o cliente manda a própria pose (`PlayerPose`, ~20 Hz, `t` = relógio dos monstros) e o `Dodge` leva `t`; o servidor guarda as poses no `MovementService` (tempo limitado por `PoseRules.resolveTime`, posição conferida contra o personagem com tolerância pela velocidade vista no servidor) e `CombatService.judgeHit` espera a pose cobrir o instante do golpe (até `RewindConfig.JUDGE_TIMEOUT`, depois usa a posição do servidor, `StrikeJudgeRules`); projéteis de monstro são simulados no passado (`ProjectileSim`, `launchedAt`); a esquiva perfeita compara o instante do rolamento com o do golpe (`DodgeRules.resolveHitAt`). Quando o relógio dos monstros alcança o golpe, o cliente roda a mesma geometria (`MonsterAttacks.hits`) contra si e mostra flash ou "Esquiva perfeita!" na hora. (3) *Meu lançamento na hora*: o cliente dá um `castId` ao lançamento e o desenha ao apertar (`OwnCastPredictor`: golpe, projéteis com as contas de `EffectGeometry.projectilePlan`, feixes, orbe da carga); os projéteis previstos andam contra os monstros desenhados e param no acerto. `UseTechnique`/`TechniqueRelease` levam `castId` e `origin` (posição do personagem no cliente); o servidor usa a `origin` se plausível contra o personagem (`PoseRules.castOrigin`, tolerância de `MovementService.positionTolerance`) e sem parede no meio, senão a posição dele. `TechniqueCast`/`ProjectileFired`/`BeamFired`/`TechniqueRejected` devolvem o `castId`: o dono não desenha de novo (`PredictionRules`), o projétil do servidor adota o previsto e a recusa desfaz a previsão. Limites aceitos: Passo Relâmpago e Eco Fantasma continuam esperando o servidor (alvo/clones escolhidos por ele); só `MeleeArea` e `Beam` têm previsão de acerto do jogador em monstros no instante do lançamento (projéteis: no percurso); o golpe em linha previsto no cliente ignora parede; corpo a corpo entre jogador e monstro continua local (só bloqueia o próprio personagem). Buffer de desenho: o `SnapshotClock` mede o atraso de cada pacote em relação ao anterior (não o buraco cru entre chegadas) e o servidor manda uma batida só com o tempo quando nenhum monstro mexeu (`MonsterSnapshot.heartbeat`); assim o buffer fica ~0,2 s em vez de preso em `MAX_BUFFER`; nos primeiros `CLOCK_WARMUP` s depois do primeiro pacote o relógio segue o alvo direto (ao entrar o buffer começa no máximo). A tolerância da pose usa a ida e volta medida (`Player:GetNetworkPing` + `Pose.replicaDelay`, `PoseRules.lagBound`) e nunca menos que a velocidade de andar (`PoseRules.allowedSpeed`). A animação do monstro também segue o relógio dos monstros (`MonsterInterpolation.pushChange`/`indexAt`), não a chegada do pacote. *Mira dos monstros*: a IA mira pela pose mais nova do jogador enquanto ela tiver chegado há até `Pose.aimFreshness` (`MovementService.aimPosition`, `PoseRules.aimPosition`), senão pela posição do servidor (alvo, perseguição, mira, linha de visão, ativação); medido: aviso a ~1,5 stud de onde o jogador estava, contra ~3,4 pela réplica. *Folga de chegada*: o servidor mede recargas (rolamento, técnicas), fim do rolamento e carga mínima pela chegada dos pacotes, que varia com o jitter; aceita até `RewindConfig.ARRIVAL_GRACE` antes e a recarga seguinte conta do fim da anterior (crédito, `DodgeRules.start`, `TechniqueRules.commitUse`), então a média nunca encurta. A carga leva `chargeId` (`TechniqueChargeStart`/`TechniqueRelease` → `ChargeEnded`/`TechniqueRejected`): o fim ou a recusa de uma carga já solta não encerra a seguinte (`PredictionRules.endsCurrentCharge`). *Ajuste (Fase 4, medido com 150 ms + 50 ms de jitter + 0,5% de perda em cada sentido)*: `SNAPSHOT_INTERVAL` 0,05 (buffer ~0,22 s, 643 B/s por jogador); idade da pose mediana ~0,62 s, pico ~0,87 s, então `MAX_REWIND` = `JUDGE_TIMEOUT` = 1 s (0,75 recusava poses honestas). Ao entrar, a rede ainda atrasada (~0,4 s só de ida nos primeiros ~3 s) faz algumas poses serem recusadas por velhas; o golpe cai na posição do servidor. Atributos de diagnóstico: `RenderBuffer` (pasta ClientMonsters); no personagem, no servidor: `RewindMs`/`RewindClamped` (idade do `renderTime` de cada lançamento / quantos passaram do `MAX_REWIND`), `JudgeWaitMs`/`JudgeSource`, `PoseAgeMs`, `DodgeAgeMs`, `DodgeBeforeStrikeMs` (perfeita: 0 até `perfectWindow`), `DodgeRefused`, `PoseRejectedOld`, `PoseRejectedFar`/`PoseFarBy`, `CastOriginSource` (Client/Server).
- **Confirmação de golpes em jogadores (resolvida pelo item acima).** A espera por RTT medido + `REPLICATION_DELAY` (`HitConfirmRules`, sonda `LatencyProbe`/`LatencyEcho`) foi removida: o golpe agora é julgado contra a pose do jogador no instante em que ele o viu.

## 16. Assets e configuração no Studio (obrigatório)

Objetivo: tudo que é visível ou ajustável por um designer pode ser visto e alterado **no Studio, sem mexer no código**.

**Assets visíveis são feitos no Studio, nunca por código.**
- Parts, Models, VFX (Highlight, partículas, beams), UI (ScreenGui, botões, BillboardGui), luzes, sons e animações são criados **no Studio, pelo MCP do Roblox Studio** (ou à mão), para que o usuário veja e edite.
- O código **nunca** cria asset visível com `Instance.new`. Ele só **clona templates** (`Assets.X:Clone()`), **encontra objetos posicionados** pela tag do CollectionService ou **liga eventos** na UI que já existe.
- Exceções (invisíveis, de infraestrutura): constraints de física em runtime (ex.: `LinearVelocity` do rolamento), `RemoteEvent`s/pasta `Remotes`, pastas vazias de organização.
- Ao criar ou alterar assets pelo MCP: agrupe numa gravação do `ChangeHistoryService` (o usuário pode desfazer), reuse o que já existe em vez de duplicar e diga ao usuário onde cada asset ficou.

**Valores ajustáveis são Attributes** (o equivalente às variáveis públicas do Unity: aparecem em Properties → Attributes e podem ser mudados até durante o Play).
- Todo Attribute é lido por `shared/Core/Attributes.luau` com um `SPEC` (tipo, faixa, valores permitidos, reserva). O valor do Studio sempre vence; o `default` do SPEC só cobre asset faltando ou inválido e gera aviso no Output.
- Quando faz sentido, o código escuta `AttributeChanged` para o ajuste valer ao vivo no Play.
- Texto em asset não é fixo: o asset tem um Attribute `StringKey` e o código preenche com `Strings.get` (localização, §3).

**Divisão Studio × código**
| No Studio (Attributes/instâncias) | No código (`Data/`, versionado e testado) |
| --- | --- |
| Visual e apresentação: câmera, VFX (cores, durações), UI, sons, luz, objetos posicionados no mapa (posição, tamanho, timing de um perigo) | Regras e balanceamento: técnicas, suportes, dano, crítico, janelas de tempo (rolamento, esquiva perfeita), affixes, loot, XP |

**Onde ficam** (sempre FORA das pastas do Rojo — `Shared`, `Server`, `Client`, `Tests` são sobrescritas pelo Rojo e apagariam o asset):
```
ReplicatedStorage.Config/<Nome> (Configuration)   # Attributes de configuração (ex.: Config.Camera)
ReplicatedStorage.Assets/<Domínio>/...            # templates que o cliente e o servidor clonam (ex.: Assets.VFX.PerfectDodge, Assets.Monsters.Grunt)
ReplicatedStorage.Assets/Animations/<TechniqueId>/<Clipe>  # Animation publicada (e a parceira <Clipe>_Legs, só quadril e pernas)
ServerStorage.Assets/...                          # templates só do servidor
ServerStorage.Assets/AnimationSources/...         # KeyframeSequences editáveis dos clipes (fonte do que é publicado)
Workspace/<Área>/...                              # objetos posicionados, achados por tag (ex.: Workspace.Arena.MonsterSpawn1, tag "MonsterSpawn")
StarterGui/<Tela>                                 # UI (ex.: StarterGui.MobileControls)
```

**Contrato testado:** `tests/studio/StudioAssets.spec.luau` verifica que todo asset que o código espera existe, tem os filhos certos e Attributes válidos. Ao criar um asset novo usado pelo código, adicione o caso nesse spec (§9, regra 11).

**Versionamento:** esses assets vivem no **place** (salvo na nuvem do Roblox, com histórico de versões em Asset Manager/Version History), não no git. Depois de criar/alterar assets, salve o place (File → Save to Roblox ou `save_place` pelo MCP).

## 17. Places (hub e atos)

O jogo é **uma experiencia com vários places**: o hub e cada ato ficam num place próprio (experiencia `10779082322`). Todos rodam o **mesmo código do Rojo**; o que muda entre eles é o que vive no place (Workspace, mapa, assets do Studio, §16).

**Nome do place = papel dele.** O hub se chama `Hub`, o ato 1 `Act1`, o ato 2 `Act2`, e assim por diante.
- Quando o usuário disser **"edit hub"**, **"edit act1"** (ou "edita o act2"…), o alvo é o Studio cujo nome de place é esse: chame `list_roblox_studios` e use o `id` da instância cujo `name` começa com o nome pedido (sem diferenciar maiúsculas). Todas as chamadas do MCP daquela tarefa vão para esse `studio_id`.
- Se o place pedido não estiver aberto no Studio, peça para o usuário abri-lo; nunca edite outro place no lugar dele. Se dois places casarem com o nome, pergunte.
- Sem place nomeado na tarefa e com mais de um Studio aberto, pergunte qual.
- O Rojo sincroniza só com o Studio conectado: código novo só chega aos outros places quando o usuário conectar o plugin do Rojo neles. Confira antes de testar (ex.: procure no `Source` do módulo alterado).

**Cada place declara no Workspace** (Attributes, lidos por `shared/Core/PlaceConfig.luau`, no servidor e no cliente):
- `HasMonsters` (boolean): o place tem monstros (áreas de combate de `Data/Areas` montadas a partir de `Workspace.<AreaId>`)? `false` no hub. Faltando, vale `true` com aviso; `StudioAssets.spec` exige que todo place declare. Com `false`, os testes do greybox das áreas não se aplicam.
- `AllowsTechniques` (boolean): `false` = zona segura (hub): o servidor recusa técnicas (`"SafeZone"`) e o cliente esconde a barra e os botões delas; o rolamento continua. Faltando, vale `true` com aviso; `StudioAssets.spec` exige que todo place declare.

**Celular (cada place, fora dos Packages):** `StarterPlayer.DevTouchMovementMode = DynamicThumbstick` e `StarterGui.ScreenOrientation = LandscapeSensor` (só deitado; as telas não têm layout em pé). O `StudioAssets.spec` exige os dois e confere que os botões de toque cabem no menor celular sem se sobrepor.

**Mapas gerados** (`docs/plans/map-generation.md`): um place com o Attribute `MapTheme` no Workspace (`PlaceConfig.map`, com `MapSeed` e `MapLevel`) monta o mapa em vez das áreas fixas, assim que os saves do grupo carregam. O nível da zona é o maior do grupo (`MapLevel` > 0 força outro, só no Studio); vida por grupo, raros e limite de loot em `World/RunScalingRules`. `World/LayoutRules`, `DressingRules`, `BuildRules` e `PopulationRules` são puros; `World/Server/InstanceService` clona os templates de `ServerStorage.Assets.Map.<tema>` em `Workspace.Run`, com os mesmos filhos de uma área fixa; dados em `World/Data/Themes`. O grupo de uma partida vem de `Party/PartyService` (quem está no `Pad`) e chega ao servidor reservado pelo MemoryStore (`PartyRules`); baús em `World/ChestService` + `ChestRules`.

**Objetos interativos** (NPC, portais): Model ou Part com a tag `Interactable`, o Attribute `Interaction` (`InteractionRules.INTERACTIONS`: `Forge`, `Travel` + `Destination`, `Run` = portal de partida com um filho `Pad`, `Chest` = baú de mapa gerado) e um `ProximityPrompt` chamado `Prompt` (tecla E) com os Attributes `ActionKey`/`ObjectKey` (tabela de strings). Enquanto um prompt está visível, a tecla dele não lança técnica. No hub ficam em `Workspace.Hub`.

**Portais:** `Interaction = "Travel"` e `Destination` = chave de `World/Data/Places.luau` (onde fica o placeId de cada place; ato novo = uma linha lá + o portal no Studio). O `TravelService` teleporta no servidor (`TeleportAsync`, com novas tentativas). Hub: `Workspace.Hub.PortalAct1`. Ato 1: `Workspace.Area1.PortalHub` (entrada) e `Workspace.Area3.BossPortal` (arena; só existe entre a vitória e o reinício da área).

**Assets compartilhados são Roblox Packages** (AutoUpdate ligado): `ReplicatedStorage.Config`, `ReplicatedStorage.Assets` e as telas do `StarterGui` (`StudioAssets.spec` exige o `PackageLink`). O grupo de colisão `Spectre` não entra em Package: crie-o em cada place.
- Mudar um asset compartilhado = editar num place e **botão direito → Publish to Package**; os outros places recebem ao abrir (AutoUpdate). Depois de editar pelo MCP, lembre o usuário de publicar.
- Tela nova: crie num place, **Convert to Package** (usuário; não há API), ligue o AutoUpdate, copie para os outros places e acrescente o nome em `SHARED_SCREENS` do `StudioAssets.spec`.
- O aviso "This object has 3D content but is not a Model" ao converter a pasta `Assets` pode ser aceito: ela não é movida no mundo, e clonar templates não altera o Package.

**Places atuais** (ainda com os nomes antigos; renomear em Game Settings → Places):
| Place | placeId | Conteúdo | `HasMonsters` |
| --- | --- | --- | --- |
| Act1 | 106869900862585 | três áreas seguidas (layout C): `Workspace.Area1` a `Area3`, chefe na `Area3` | true |
| Run | 133445037140091 | mapa gerado (Attribute `MapTheme`), sem áreas fixas | true |
| Hub_Dojo | 87518660558431 | mapa do Blender `Map_Act1_ShatteredDojo` e personagem `StarterCharacter` (Swordsman, ×0,22) | false |
