# Problemas conhecidos

O que ainda falta corrigir e testar. O que já foi feito e as próximas fases estão em [`mvp-progress.md`](mvp-progress.md).

| Problema | Como sabemos | Quando |
| --- | --- | --- |
| Dá para passar correndo pelos monstros | Visto no Play | Fase 7 (balanceamento) |
| Portão do chefe quase não aparece | Visto no Play | Antes do teste com jogadores (sugestão) |
| Tiro no chefe de fora da arena não avisa nada | Visto no Play | Antes do teste com jogadores (sugestão) |
| Nome da área nunca aparece | Lido no código | Antes do teste com jogadores (sugestão) |
| Monstro que perde o alvo não volta ao lugar | Visto no Play | Antes do teste com jogadores (sugestão) |
| Mira por toque presa ao trocar de app | Não confirmado | Depois de testar num celular |
| Corpo de jogador morto bloqueia tiros | Lido no código | Depois do MVP |
| Mensagem de expulsão errada | Lido no código | Depois do MVP |
| Trocar de item rende um pouco de regeneração | Lido no código | Só se virar abuso |

## Falta testar

- [ ] **Celular de verdade:** segundo dedo na tela durante o arrastar de um item.
- [ ] **Celular de verdade:** trocar de app com o dedo num botão de técnica (ver a mira por toque, abaixo).
- [ ] **Layout de celular:** arrastar um item para a forja e de volta.
- [ ] **Celular:** andar e lutar no mapa novo.
- [ ] **Place do hub:** rodar os specs com o código novo.
- [ ] **Dois jogadores juntos:** luta do chefe e reinício da área 3 com um dentro e outro fora.
- [ ] **Partida inteira lutando**, do início ao chefe, sem ajuda de teste.

### Celular: correções já feitas (marcar quando testar)

- [ ] **Tooltips de técnicas e suportes (toque longo):** segurar o dedo ~0,4 s num cartão dos painéis de suportes (K) e de desbloqueio (L) mostra o tooltip com números enquanto segura; soltar esconde.
  - [ ] Toque rápido num suporte só o escolhe: nenhum tooltip aparece e o botão de adicionar na técnica fica livre.
  - [ ] Segurar o dedo num suporte e soltar não o escolhe (nem gasta/devolve ponto no painel L).
  - [ ] Colocar o suporte numa técnica não deixa tooltip na tela.
  - [ ] Arrastar o dedo para rolar a lista não abre tooltip; o tooltip cabe na tela deitada.
- [ ] **Rolamento (PR #36):** o botão de rolar do `MobileControls` continua rolando (a troca Shift → Espaço só mexe no teclado).
- [ ] **Comparar com toque longo (PR #37):**
  - [ ] Inventário sozinho: segurar o dedo ~0,4 s num item da mochila mostra o tooltip com a comparação; soltar esconde e não seleciona o item.
  - [ ] Inventário + forja (layout compacto): toque curto num item o põe na forja **sem** abrir o tooltip de comparação.
  - [ ] Inventário + forja: toque longo mostra o tooltip por cima da tela da forja (nunca atrás), cabe na tela, e soltar não manda o item para a forja.
  - [ ] Segurar e arrastar o dedo vira arrastar (sem tooltip de comparação) e soltar na forja funciona.
  - [ ] Segundo dedo (analógico) durante o toque longo não dispara nem cancela nada de errado.
- [ ] **Corte Vendaval + Espiral (PR #38):** tocar no botão da técnica faz o anel girar em volta do personagem enquanto ele anda (analógico) e some depois de ~2,5 s; com Multiplicar as lâminas ficam espaçadas; sem queda de FPS perceptível com vários monstros.

## Dá para passar correndo pelos monstros

- **O que acontece:** no nível 1 e sem atacar, só o último pacote antes do chefe matou o personagem.
- **Causa:** o jogador anda a 16 studs/s, e Grunt (12) e Spitter (10) são mais lentos. Só o Skitter (18) alcança.
- **Decidir no balanceamento:** monstros mais rápidos, pacotes que fecham o caminho, ou aceitar, já que quem pula os monstros chega fraco ao chefe.

## Portão do chefe quase não aparece

- **O que acontece:** na câmera do jogo, o portão da arena mal se vê, aberto ou fechado. O jogador bate numa parede que não percebe.
- **Causa provável:** o material `ForceField` com transparência alta (0,8 aberto; 0,2 fechado) sobre o chão claro da área 3.
- **Correção provável:** mudar o material ou as cores de `Workspace.Area3.BossGate` e os Attributes `LockedTransparency` e `OpenTransparency`. Não precisa de código.

## Tiro no chefe de fora da arena não avisa nada

- **O que acontece:** o tiro para no chefe sem número nem flash. A regra está certa (de fora ele não leva dano), mas parece defeito.
- **Correção provável:** mostrar "Imune".

## Nome da área nunca aparece

- **O que acontece:** as três áreas têm nome em `pt-BR.luau`, mas nenhuma tela o mostra. O jogador não sabe que mudou de área.
- **Correção provável:** uma faixa curta com o nome ao ativar o checkpoint de entrada da área.

## Corpo de jogador morto bloqueia os tiros dos aliados

- **O que acontece:** projéteis e feixes param no corpo de um jogador morto, como se fosse uma parede.
- **Causa:** `CombatQuery.refreshWallFilter` tira do raycast de paredes só os combatentes vivos. O corpo fica no mapa até o jogador escolher onde renascer.
- **Correção provável:** excluir do filtro os personagens de todos os jogadores, vivos ou não.

## Mensagem de expulsão errada com save mais novo que o servidor

- **O que acontece:** quem entra num servidor antigo com um save de uma versão mais nova lê "Sua sessão foi aberta em outro servidor." em vez do aviso de versão. O save não é alterado.
- **Causa:** `PlayerDataService.onPlayerAdded` conecta o `OnSessionEnd` (que expulsa com essa mensagem) antes de checar a migração. Na recusa, `EndSession()` dispara essa expulsão antes da certa.
- **Correção provável:** expulsar com a mensagem certa antes de `EndSession()`, ou conectar o `OnSessionEnd` só depois da migração.

## Trocar de item ainda rende um pouco de regeneração

- **O que acontece:** trocar de item mantém a fração de vida e energia, então a troca em si não dá nada. Mas a regeneração é um valor fixo por segundo: tirar um item de vida máxima, esperar e equipar de novo enche um pouco mais rápido do que esperar com ele equipado.
- **Exemplo:** com 10 de vida por segundo, 5 s valem 50% de um máximo de 100, mas só 33% de um máximo de 150.
- **Causa:** `ProgressionRules.keepFraction` guarda a fração, e `SustainRules.regen` soma um valor fixo.
- **Correção provável, se virar abuso:** impedir a troca de equipamento em combate.

## Mira por toque pode ficar presa ao trocar de app (não confirmado)

- **O que pode acontecer:** no celular, trocar de app com o dedo num botão de técnica pode deixar a mira ligada na volta.
- **Causa provável:** `TouchAimController` não trata a perda de foco da janela (`WindowFocusReleased`).
- **Falta:** testar num celular de verdade; o Studio não simula a troca de app.

## Monstro que perde o alvo perto de casa não volta ao lugar

- **O que acontece:** visto no Play. Um monstro que perde o alvo a menos de 70 studs de casa para onde está, e o grupo fica espalhado.
- **Causa:** `MonsterAI.step` só volta para casa além de `MonsterConfig.LEASH_RADIUS`; dentro dele o monstro fica `Idle`.
- **Correção provável:** voltar para casa depois de alguns segundos sem alvo.

## Tooltip de comparacao do item clicado com o item equipado faz overlap com a forja

- **O que acontece:** Ao abrir a forja e clicar no item do inventario, ele abre o tooltip para comparar com o item equipado, porém ao mesmo tempo ele coloca o item na forja.
- **Correção provável:** Desabilitar o tooltip de comparacao ao clicar quando a forja esta aberta, apenas usando shift funciona pra comparar (pensar numa solução para mobile que não tem shift).

## Segurar shift para comparar item no inventário faz com que o personagem role (dodge)

- **Correção provável:** Tirar dodge do shift.

## Corte vendaval com "Espiral" não gira em torno do personagem

- **O que acontece:** Ao adicionar o suporte "Espiral" a habilidade "Corte vendaval" ela deveria girar em torno do personagem mas na verdade o que acontece é sair como uma onda.

- **Correção provável:** Investigar o que causa isso. Perguntar qualquer duvida.

## As alterações de tooltip não estão aparecendo na main.

- **O que acontece:** Mesmo ja estando mergeado, as alteracoes de tooltip nas habilidades adicionadas na branch `feat/technique-tooltips-ui`, nao aparecem na main.
- **Possivel Causa:** Erro no merge conflict.
- **Correção provável:** Fazer um git diff entre `feat/technique-tooltips-ui` e `main` para achar a possivel diferenca
## Animações de técnicas dos outros jogadores podem pesar no celular (decisão de design, não é defeito)

- **Decidido:** no retrabalho das técnicas (`docs/plans/technique-rework-code.md`), cada cliente toca a animação de quem lançou, para todos os jogadores (opção A).
- **Possibilidade futura (opção B):** no celular, tocar só a animação do próprio jogador e mostrar os efeitos dos outros sem o gesto, se a opção A pesar com 4 jogadores, monstros e clones do Eco Fantasma.
- **Como ficaria:** uma configuração em `ReplicatedStorage.Config` (Attribute) lida pelo `TechniqueAnimator`, ligada pela plataforma do jogador. A regra de decisão (quem anima, por plataforma) fica numa função pura com teste.
- **Quando:** só se o teste em celular real mostrar queda de FPS.

## Esfera Turbilhão: só o primeiro golpe usa rewind (decisão de design, quando for implementada)

- **O que acontece:** os golpes seguintes ao primeiro são julgados onde o monstro está no servidor naquele instante. O primeiro continua julgado onde o jogador o via.
- **Efeito:** com latência alta, um golpe tardio pode errar um monstro que o jogador viu dentro da área. Aceito para manter a conta simples.
- **Mudar se:** testes com jogadores mostrarem que os golpes tardios erram demais.
