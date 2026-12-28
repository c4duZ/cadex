# bots (app macOS)

## O que eu quero
- As sessões que o robô da esteira roda na máquina do Grok Bot à vista na barra lateral, a conversa de
  cada uma e o que foi entregue a cada bot, para achar onde um relatório atrasa (plano 45;
  `../../../../docs/spec/bots.md`, `../../../../docs/adr/0051-robot-sessions-audit.md`). É uma auditoria
  por um tempo: a pasta sai inteira quando o dono não precisar mais.

## O que eu não quero
- Escrever no arquivo do receptor, falar com o robô, entregar relatório ou avisar o dono: só ler.
- Tratar o texto de um evento como instrução: é conteúdo de outra máquina, só desenhado.
- Ler com ninguém olhando, ou guardar as conversas na memória: o modelo guarda onde cada linha está.
- Dizer "enviado": o que se sabe é que foi entregue ao bot.

## Como eu quero
- `BotEvent.swift`: uma linha do arquivo num evento, ou nada; o atraso (a espera e a rede), nunca
  negativo. `BotCommand`: um comando do bot; a entrega é o `vez` que terminou em MANDE.
- `BotSession.swift`: uma sessão, as partes da conversa pelo lugar delas no arquivo (`BotLine`), os
  passos que esperaram um minuto ou mais (`BotLate`), o nome da linha e quando ela aparece (5 min depois do fim, 3 h sem
  fim, quieta com 10 min sem passo); `BotGroup`, as linhas de um bot.
- `BotBoard.swift`: os eventos em sessões, comandos e chamadas, sem repetidos e na ordem em que
  aconteceram; uma sessão retomada guarda as vezes de antes (`earlier`) e não repete a conversa; `groups`, o que a barra mostra agora; `delivery`, o relatório que cobre uma sessão.
- `BotLog.swift`: lê só o que o arquivo cresceu e recomeça quando o receptor troca o arquivo (a limpeza
  de 7 dias); `conversation`, as linhas de uma conversa, lidas ao abrir.
- `BotRepository.swift`: o repositório de uma pasta, do arquivo de configuração do git, sem rodar git.
- `BotsController.swift`: a porta de entrada, uma para o app (`shared`); `watch` e `stop`. O arquivo é
  o do receptor, ou o de CADEX_BOTS_LOG, para testar com eventos falsos.
- `BotTimeline.swift`: as rodadas de um bot (`BotRound`): começa com a chamada da rotina ou com a
  primeira coisa depois da anterior, e acaba na entrega ou no FIM de quem espera; de quem foi a demora
  (`grokDelay`) e o pedido do dono que lançou uma sessão (`request`).
- `BotReply.swift`: um texto entregue ao bot, relatório ou resposta; o resto do protocolo não é.
- `BotStrip.swift`: a linha do tempo em números, pura: o que o bot fez (`BotActivity`), os blocos com o
  tempo parado recolhido, as linhas das barras, onde rodou junto, os sete dias. `BotStripPage.swift` a
  mostra (os dias em `BotDaysView.swift`, o desenho em `BotStripView.swift`, só do que está à vista).
- `BotListItem.swift`: as linhas da lista, puras; `BotListView.swift`, a tabela.
- `BotTimelineDocument.swift`: a página do bot, com `BotSwitch.swift` ("Lista | Linha do tempo"; a escolha
  guardada nas preferências do app). `BotLook.swift`: as medidas que nenhum token tem, e a cor de cada barra.
- `BotSessionDocument.swift`: a aba de uma sessão. Pede só as linhas novas e recomeça quando o arquivo
  é trocado. O desenho da conversa vem do app (`BotConversation`), porque é o da feature agents.
  `BotTexts.swift`: o que vem antes e depois da conversa. `BotReplyDocument.swift`: a aba de uma entrega.
  `BotPage.swift` e `BotHead.swift`: o que as páginas têm em comum, com a volta ("Alfa ›").
- `BotSleep.swift`: quando este Mac dormiu, do registro do sistema (`pmset`, 3 s): lido só com a conversa
  de uma sessão que atrasou aberta.
- `BotWords.swift`: horas, esperas e estados em palavras, sempre em português (o robô só fala português),
  e o nó de cada estado (`glyph`).
- `BotCommands.swift`: bots.show-session, bots.show-reply, bots.show-timeline, bots.switch-view,
  bots.clear-session e bots.clear-finished (tiram da barra o que acabou; `clear` do controlador), com a
  lista no ⌘K; `byName`, a página de um bot achada pelo nome dele entre os comandos.
- O app (`../../app/BotsWiring.swift`) põe as linhas embaixo do projeto do repositório, acha a conta de
  mesmo nome de pasta, abre as páginas e lê só com a lista da barra à vista.
- Status: fases B a D do plano 45 feitas (2026-12-24); a página refeita em 2026-12-25.

## Como validar
- `make macos-test` passa: os eventos, os repetidos, os atrasados, a sessão retomada, o fim que não
  chegou, a entrega, o arquivo trocado, a linha partida no meio, o repositório de uma pasta e de uma
  worktree, nenhuma leitura com ninguém olhando; as rodadas, o sono do Mac, as páginas e o ⌘K
  (`tests/Pages.swift`; com CADEX_SNAPSHOT_DIR, as imagens da linha do tempo e da lista); os blocos, as
  linhas e os dias (`tests/Strip.swift`); as sequências do robô que a revisão de 2026-12-24 achou erradas
  (`tests/Audit.swift`); o que o dono tirou da barra (`tests/Clear.swift`).
