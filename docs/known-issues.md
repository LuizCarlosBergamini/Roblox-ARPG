# Problemas conhecidos

Confirmados lendo o código (não reproduzidos no Play) e deixados para depois do MVP.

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
