# terminal (app macOS)

## O que eu quero
- Desenhar o terminal em Metal, com fonte, cursor, seleção, links e true color.
- Teclado completo, colagem (texto, caminhos de arquivo e imagem como arquivo temporário), arrastar
  arquivos. A ordem da colagem está em `../../../../docs/spec/terminal.md`.
- Busca dentro do terminal.
- Comportamento de um terminal moderno, e de preferência mais leve.
- Texto nítido: desenhado na resolução real da tela, alinhado aos pixels. SF Mono 13 pt por padrão.

## O que eu não quero
- Modo em blocos e terminal privado.
- Lógica de terminal no app: o estado vem do núcleo.
- Redesenhar a tela inteira quando só uma linha mudou.
- Texto borrado: renderizar numa resolução e escalar depois.
- ⌘K indo para o shell: abre a paleta. Limpar a tela é ⌘L.

## Como eu quero
- Só desenha e repassa entrada; fala com a feature terminal do núcleo.
- Teclado: `KeyEncoding.swift` só decide a rota (edição estilo Mac, tecla para o núcleo via
  `cadex_terminal_key`, ou texto pelo sistema de entrada, que compõe acentos). Sequências de
  terminal só na tabela da edição estilo Mac, que é convenção do app. Option esquerdo como Meta
  pelo default "terminal.optionAsMeta" (desligado; a janela de configurações vai gravá-lo).
- Mouse em `TerminalMouse.swift`: roda e trackpad viram linhas (`TerminalGeometry.swift`,
  ScrollAccumulator), clique e arrasto vão à seleção do núcleo, timer de autoscroll a cada 15 ms.
  `TerminalGeometry.swift` converte pontos em célula (padding e escala).
- Área de transferência: só ⌘C escreve nela. "Copiar ao selecionar" pelo default
  "terminal.copyOnSelect" (desligado); ligado, copia ao soltar o botão com seleção feita.
- Colar e arrastar em `TerminalPaste.swift`; a ordem do ⌘V (arquivos, imagem, texto) em
  `PasteboardContent.swift`. Imagem vira PNG em cadex-paste/ dentro da pasta temporária, apagado
  depois de 7 dias (ao abrir o app), pelo `TempImageStore` compartilhado
  (`../../shared/temp-images/CLAUDE.md`). Várias linhas sem bracketed paste pedem confirmação, que o
  default "terminal.confirmMultilinePaste" desliga.
- Links em `TerminalLinks.swift`: o link sob o ponteiro é sublinhado (o núcleo perguntado uma vez por
  célula); um clique simples, solto sem arrastar, ou ⌘+clique abre a URL no navegador, o arquivo no
  Cadex (pelo `onOpenFile`; o Finder na frente tirava o app da tela cheia, o dono, 2026-12-03) e a
  pasta no Finder; arrastar em cima de um link seleciona (o dono, 2026-11-30). Só no terminal que já
  está em foco: o clique que o foca não abre nada (o dono, 2026-12-09).
- Clique na caixa do Claude (`TerminalCaret.swift`): o Claude Code não pede o mouse, então o clique
  no texto da caixa vira setas para a esquerda ou a direita, contadas do cursor do terminal (onde o
  Claude deixa o dele) até a célula (`caretSteps`, puro e testado), conferidas quando o cursor para de andar e corrigidas no máximo duas vezes, nunca mais que uma
  seta por linha (`TerminalCaretWatch.swift`: olhar após 0,12 s pegava o cursor no meio do caminho
  em texto longo e o jogava pro começo, o dono, 2026-12-03); clique novo ou tecla cancela.
- Imagem colada: `TerminalPastedImages.swift` liga a etiqueta `[Image #N]` que o agente mostra ao
  PNG da colagem (a primeira etiqueta nova em até 30 s; regra pura em `PastedImageTags.swift`,
  testada). Passar o mouse mostra `PastedImageHover.swift`; clique sem modificador abre pelo
  `onOpenFile` de quem segura o terminal. Comandos terminal.open-pasted-image-beside e
  terminal.open-pasted-image-in-tab (só no Mac por enquanto; a última imagem colada na aba).
- Preview: `TerminalOffer.swift` mostra "Abrir no preview" no canto de baixo por 10 s
  quando o núcleo acha um servidor local na saída (onLocalURL da sessão); só aparece se quem
  segura o terminal pôs `onOpenPreview`. Endereço que não é deste Mac (o núcleo reporta também
  `http://<nome>:<porta>` de um nome que pode ser da tailnet, plano 23) só com o sim do app
  (TerminalView.isOwnHost).
- Colar vindo de outra feature: `TerminalAppPaste.swift` (`pasteFromApp`, o elemento escolhido no
  preview), bracketed e sem Enter, sem perguntar; recusa (false) quando a colagem não é segura e
  quem chamou copia. Imagens vão depois do texto, cada caminho numa colagem própria e ligadas à
  etiqueta `[Image #N]` como as do ⌘V.
- Busca: `TerminalFind.swift` liga o ⌘F (comando edit.find da paleta, que chega pelo
  `showFind(_:)` de quem tem o foco) ao núcleo; `TerminalFindBar.swift` é a barra no canto
  superior direito ("3 de 12", ↩ próxima, ⇧↩ anterior, Esc fecha).
- Redimensionar: um terminal com agente (agentStatus) só recebe o tamanho novo quando ele para de
  mudar por 150 ms (`agentResizeSettle`); o Claude Code redesenha a cada largura que recebe, e a janela
  arrastada deixava na tela as réguas da caixa, linhas quebradas e a status line de cada passo (o dono,
  2026-11-20). Um shell segue na hora. O dressing tira a linha do modo do lugar só no caso limpo
  (inteira, logo abaixo da status line, embaixo só vazio e a lista de agentes do Claude, `isListRow`, e
  tudo cabendo: o modo à direita, o que vem depois dele depois da pasta); em qualquer outro caso o pé
  fica como o Claude desenha, nas cores do tema (o dono, 2026-12-16: os casos difíceis quebravam um a um).
  `ClaudeTopFill.swift`: as linhas que o dress desce são preenchidas com o histórico logo acima da tela
  (`cadex_terminal_history_frame`), o conjunto vestido junto e desenhado `above` linhas acima; as
  linhas do histórico ficam guardadas entre os quadros (`Rows`, pedidas de novo só quando a tela rola),
  porque pedir ao núcleo faz o quadro seguinte refazer todas as linhas.
  No fim da conversa, nada de antes do "Claude Code v" entra (`sinceBanner`): o /clear do modo clássico
  só apaga as linhas da tela, e a conversa antiga voltava do histórico (2026-12-23).
  O /clear, a compactação e o /resume de dentro do Claude apagam a conversa antiga do histórico e devolvem a memória
  dela (`TerminalConversation.swift`, pelos hooks; o dono, 2026-12-27): na hora, e 1,5 s depois o que a
  conversa nova empurrou para cima. Um `claude --resume` digitado no shell não apaga nada.
  O núcleo conta as células da primeira linha da tela: o que se desenha por índice (o sublinhado do
  link) desce `above` linhas (`overlay`), e nas linhas do histórico o mouse não acha link (2026-12-20).
- Programas que pedem mouse recebem cliques, arrastos e a roda (`TerminalMouse.swift`); Shift
  força a seleção local. Foco, título da janela, sino (pisca a view, sem som) e cursor piscando em
  `TerminalSignals.swift`; o timer do cursor só roda com a janela na frente e o programa pedindo.
- Quem segura o terminal (aba, painel) usa `TerminalClose.swift` (hasForegroundProcess,
  currentDirectory, closeSession) e os ganchos onShellExit, onActivity, onProgramTitle e onAgentStatus do
  `TerminalView`; a pergunta ao fechar com programa rodando é da feature tabs. Botão "Cancelar" de
  alerta ganha Esc à mão: o NSAlert só dá Esc a "Cancel".
- Terminais mantidos (terminal.keepSessions, plano 19 fase E2): `TerminalDaemon.swift` (o programa,
  o socket, a pasta da saída gravada (numa instância de teste, ao lado do CADEX_TERMINAL_SOCKET: o
  daemon dela gravava na pasta do dono, 2026-11-19), iniciar uma vez, os nomes `<instância>-<uuid>`,
  `closeUnclaimed` depois de restaurar) e `TerminalKeep.swift` (`openSession`: abrir no daemon, religar
  por `keptID`, um shell novo com a saída gravada quando o daemon não tem mais, PTY próprio se o
  daemon falhar; `detachSession`). O `TerminalView` guarda `keptID`.
- Preferências: `TerminalPreferences.swift` (fonte, cursor, histórico, Option como Meta, copiar ao
  selecionar, perguntas, shell, keepSessions), preenchida pelo app a partir do settings.json; fonte e cursor
  valem na hora, histórico e shell nos terminais novos.
- Cores: `TerminalAppearance.swift` guarda as cores que todo terminal usa (quem aplica o tema
  preenche `current`); cada `TerminalView` passa ao núcleo e usa a cor de seleção do tema.
- Comandos do terminal em `TerminalActions.swift` (terminal.clear,
  terminal.scroll-top, terminal.scroll-bottom): ações da cadeia de responders que o `TerminalView`
  com foco responde, junto com copy:, paste: e selectAll: dos comandos de edição. O
  `performKeyEquivalent` só trata a edição estilo Mac (⌘← ⌘→ ⌘⌫ ⌘⌦), que é entrada para o shell.
- Ações do terminal (limpar, buscar, copiar, colar) registradas como comandos.
- Clique direito (`TerminalContextMenu.swift`): o menu Copiar, Colar, Selecionar tudo, Buscar e
  Limpar, como no TextEdit, cada linha rodando o comando pelo id (`runCommand`); sem nada
  selecionado, seleciona a palavra sob o ponteiro antes. Programa que pediu o mouse recebe o clique.
- GPU compartilhada (`TerminalGPU.swift`): uma fila de comandos e um pipeline por device para o app,
  e um atlas de glifos por fonte e escala, dividido pelos terminais com a mesma fonte e solto quando
  nenhum usa (as letras numa textura de um canal; os emoji noutra, colorida, feita com o primeiro). O `TerminalView` (sessão, teclado, mouse, seleção, busca) desenha numa
  `TerminalCanvas.swift`, a `MTKView` que só existe com ele numa janela (fora dela vão também os
  quadros prontos, `releaseFrames`, aqui e no núcleo): aba escondida solta a
  canvas e o pool de drawables da camada; ao voltar, uma canvas nova desenha o primeiro quadro na
  transação da camada, sem piscar. A canvas não recebe eventos. Cada aba escondida pesava ~43 MB,
  agora 0 a 1 MB (`make perf`, 2026-10-21).
- Leitura (plano 15, fase C): `TerminalFont.swift` monta a fonte com a `Typesetting` (altura de linha,
  espaçamento centrado na célula, recursos OpenType); `TerminalShaders.swift` aplica o contraste
  mínimo no vertex shader, com o fundo de cada letra no `QuadInstance`; com "calt"/"liga",
  `QuadBuilder+Ligatures.swift` acha as sequências de símbolos e o joins do `GlyphAtlas.swift` diz se a fonte as
  junta, e a sequência vira uma imagem só. Mudar fonte refaz o atlas; mudar o contraste, não
  (`fontKey`).
- Status: janela com um shell, desenho em Metal (SF Mono, nítido), teclado básico e colagem de
  texto, teclas pelo núcleo (modo de aplicação, F-keys, modificadores, kitty, Option como Meta).
  Rolagem com a barra do mockup (marcas e polegar), seleção (arrastar, duplo e triplo clique, Shift+clique, ⌘A) e ⌘C.
  Colagem de texto (bracketed paste), arquivos e imagem, e arrastar arquivos.
  Links com ⌘ e busca (⌘F) no histórico. Mouse para programas, foco, título, sino e cursor
  piscando. Desempenho medido em 2026-10-19: `cat` de 100 MB em 0,95 s,
  Ctrl+C sob saída contínua em menos de 0,2 s; o redesenho por linha suja ficou para quando
  medir lentidão.

- Integração do zsh (plano 22, fase C; `../../../../docs/spec/terminal.md`):
  `shell-integration/zsh/.zshenv` é a pasta `ZDOTDIR` que o núcleo põe no zsh das abas: devolve o
  `ZDOTDIR` do dono, define a função `claude` (roda `$CADEX_TOOLS claude`, senão o `claude` de
  verdade; antes da tela interativa, uma quebra de linha por linha da tela, para a caixa do Claude
  abrir no pé do painel e não no alto, descendo com a conversa: o dono, 2026-11-22) e lê o `.zshenv` do dono. `TerminalShellIntegration.swift` acha a pasta (Resources do
  pacote, onde o `../../packaging/build.sh` a copia, ou ao lado da fonte) e o app põe
  CADEX_ZSH_INTEGRATION e CADEX_TOOLS no próprio ambiente antes de qualquer terminal e do daemon
  (`../../app/main.swift`). TerminalSession.shellPid (e o do `TerminalView`) é o pid do shell, com que
  o app reconhece um `cadex claude` vindo de uma aba dele (`../../app/TypedClaudeWiring.swift`).
- `ClaudeDress.swift` (plano 33, fases B e C; `../../../../docs/spec/terminal.md`, As cores e as
  formas do Claude Code): enquanto o Claude se reporta pelo OSC 7501, o plano de cada quadro troca
  as cores fixas dele pelas do tema (`Palette`, tirada do `TerminalAppearance`), esconde o mascote (só
  os blocos no laranja dele, nas linhas de "Claude Code": as barras do /usage começam a linha com
  blocos e sumiam, 2026-11-20) e
  a linha do modo, põe o modo à direita da status line e o que vem depois dele ("1 shell · ↓ to manage",
  os shells em segundo plano) logo depois da última palavra dela (escondido, o dono não achava os shells, 2026-11-20), e as formas (a caixa da entrada, o bloco da
  mensagem do dono) vão como retângulos arredondados (quad do tipo 3 no `TerminalShaders.swift`).
  Com a vista no fim, a tela do Claude desce até o pé do painel (`toFoot`): as linhas vazias que o
  renderizador clássico deixa embaixo quando o pé encolhe (o menu do /, um diálogo, a caixa de duas
  linhas enviada) vão para cima, e a caixa não fica flutuando (o dono, 2026-11-22); `rowTop` conta
  esse deslocamento. Com histórico para preencher, quem resolve é o núcleo, que sobe a vista
  (`../../../../core/features/terminal/agent_foot.zig`): deslocada só no desenho, metade do painel
  ficava em branco depois do menu do / (o dono, 2026-12-15).
  O `QuadBuilder.swift` desenha com o plano (DrawOverlay.dressClaude); o texto não muda. As linhas
  que o plano move (a tela inteira uma linha abaixo, para dentro da linha do modo escondida, e não só a caixa, que deixava uma linha vazia a mais acima dela, o dono, 2026-11-24; o banner à esquerda) voltam ao lugar escrito no mouse:
  o `TerminalRenderer.swift` guarda o `shift` do último quadro, ClaudeDress.source o desfaz, e
  cliques, arrastos e seleções vão à célula que o Claude escreveu (`written` em `TerminalMouse.swift`;
  sem isso o clique no meio do texto caía na borda de cima da caixa e o cursor não ia, 2026-11-18).
- `ClaudeFootPin.swift`: com a vista rolada num painel do Claude, a caixa de entrada e a status line
  ficam no pé do painel, vivas, como na tela cheia do próprio Claude (que o Cadex desliga para a
  conversa ficar no histórico; o dono, 2026-11-24). O `TerminalView` pede ao núcleo o fim da tela a
  cada quadro (`setWantBottom`, `bottomFrame` em `TerminalSession+View.swift`); a junção põe o pé
  dele sobre as últimas linhas do histórico e o `TerminalRenderer.swift` veste o resultado como se
  estivesse no fim (`pinnedFrom`). Um clique no pé fixado volta ao fim antes (`returnToPinnedFoot`
  em `TerminalMouse.swift`). Sem caixa no fim (um diálogo, o menu do /), nada fica fixo.
  `TerminalFootDivider.swift`: sobre o pé fixado, uma linha fina entre o histórico e ele e, na
  ponta direita, "Voltar ao fim", que roda terminal.scroll-bottom pelo `runCommand` que as abas
  ligam (`../tabs/TabsController.swift`); só o botão recebe o clique.
- `TerminalMessageStrip.swift`: a mensagem do dono que gerou o trecho, presa no alto enquanto a vista está
  rolada com o pé fixado. O `TerminalRenderer.swift` pergunta a cada quadro (`takesFirstRow`), o núcleo acha a
  mensagem (`cadex_terminal_message_above`) e a primeira linha não é desenhada; o clique roda
  terminal.scroll-message (teste num terminal vivo em `tests/Held.swift`).
- `GlassText.swift`: o texto direto no vidro: o contraste por letra e os véus da mensagem, da caixa e do
  diff (`../../../../docs/adr/0053-text-on-glass.md`).
- O texto que você escreve como numa caixa de texto (`../../../../docs/spec/terminal.md`, Seleção):
  `TerminalInputField.swift` acha, puro e testado, a caixa de entrada do Claude (uma linha de "─",
  linhas começando em "❯", outra de "─"), o que foi digitado no shell (as células CADEX_CELL_INPUT
  da linha do cursor, que o núcleo marca depois do OSC 133 B que a integração do zsh põe no fim do
  prompt) e o parágrafo sob uma linha; `TerminalInputSelection.swift` liga o ⌘A (o texto primeiro,
  tudo no segundo), o duplo clique no vazio e o triplo clique (antes de o clique ir ao programa) e,
  com o texto selecionado, o Delete e a letra que o troca, apagando pelas teclas do programa.
- `TerminalScrollbar.swift` (plano 28 fase D): a barra de rolagem do mockup Pane, uma coluna de 8 pt
  que o painel põe na borda da caixa (`scrollbar`), com o polegar e as marcas: cinza onde o dono
  mandou uma mensagem ao agente (Enter com agente rodando), âmbar onde o agente passou a esperar;
  clique e arrasto levam a vista até lá. A barrinha Metal de antes, que só aparecia rolando, saiu do
  `QuadBuilder.swift`. `footBar`: uma barra no pé do painel (o Review e Pick winner de um concorrente). `footCard`: um cartão que o app põe no pé do painel (o aviso de limite da conta, plano 33).
  `rowTop(_:)` e `cursorRow`: onde fica uma linha e a do cursor, para o cartão do pé ficar acima da caixa de entrada do agente (plano 33). `innerPadding`: o respiro que o terminal guarda em volta do texto, que a caixa desconta.
- `screenLines()` (em `TerminalPastedImages.swift`): o texto da tela, linha a linha, do mesmo quadro
  do desenho; para os testes e o CADEX_PERF_DUMP_SCREEN (a captura da janela não pega o Metal).
- `TerminalCommand.swift` (plano 29): o comando que roda e o último (TerminalView.command), lido do
  núcleo a cada mudança de título e carimbado com a hora, o endereço local que ele mostrou
  (`served`) e `openServed`; `shortName` ("npm run dev" de `PATH=… /usr/bin/npm run dev`; um `cd <pasta> &&` na frente sai, o
  comando com que o app traz o Claude de volta), a
  duração e a porta. A integração do zsh manda as marcas OSC 133 por add-zsh-hook. A captura de
  teste desenha o terminal por `snapshotImage` (TerminalRenderer.image, fora da tela).
- `TerminalTypeAhead.swift` (plano 24, fase F): `typeWhenReady`, o texto que o app digita numa aba
  (o agente do New Task, um despacho, uma automação, o ssh) espera a primeira saída do shell e
  300 ms de silêncio, no máximo 5 s desde a abertura: o zsh descarta a entrada pendente ao montar a
  linha de edição, e um shell rápido perdia o comando (achado pelo `make perf`, 2026-11-16).
- `TerminalNotify.swift`: a notificação que um programa pediu (OSC 777, OSC 9) sai como o aviso
  TerminalView.programDidNotify; o app posta, pela regra
  dele de quem olha (`../../app/OwnerPresence.swift`)
  (`../../app/ProgramNotifications.swift`).
- Retomar o agente, em `TerminalAgent.swift`: `agentResume` (o que traz o agente de volta,
  preenchido pelo app pelos hooks), e `agentQuietSince` (desde quando está done ou
  idle); `TerminalOffer.swift` mostra "Reiniciar" (`offerRestart`, roda
  `onRestartAgent`), que digitar tira; e "Mover para <projeto>" (`offerMove`, o app diz quando e o que
  roda), que fica enquanto o terminal está na pasta daquele projeto.
- `TerminalPhone.swift` (plano 41 D): o terminal no Cadex Web. `setPhoneSize` dá ao terminal o
  tamanho que o telefone pediu enquanto ele olha (o `gridSize` da aba devolve esse) e
  `clearPhoneSize` devolve o dela; `phoneLinks` acha os links de uma linha (o núcleo perguntado só
  onde um link pode começar, `linkStarts`) e `phoneLink` o do toque; `phoneScreen` é a tela em linhas de trechos com a mesma cor e
  estilo (sem o meio de um caractere largo, sem os brancos do fim, branco sem fundo junto do trecho
  de antes); `phoneType`, `phoneKey`, `phoneControl` e `phoneScroll` entram como o teclado e a roda
  do Mac; `phoneHistory` lê uma tela do histórico pelo número da primeira linha sem mover a vista
  (`cadex_terminal_history_frame`, plano 43 F); `phonePrompt` cola a mensagem da Leitura de uma vez e dá Enter um instante depois (plano 43 E).
- `TerminalAgent.swift` e `TerminalAgentStatus.swift` (plano 19): o que o agente disse ao terminal
  pelo OSC 7501 (TerminalSession.agentStatus; um "working" com só "N shell(s) still running" vale
  como done: o Claude 2.1.331 segue dizendo working depois do turno com um shell em segundo plano, e
  a linha girava para sempre, o dono, 2026-11-24), só enquanto um programa roda em primeiro plano, e
  "terminou sem você ver" até o terminal ganhar o foco. Um Claude que nunca se reporta (a resposta à
  pergunta dele chegou tarde) vale pelo arquivo de sessão, que o app entrega em `noteAgentRecord`
  (2026-12-20); o relato do próprio agente sempre ganha.

- Visto (plano 44, o dono, 2026-12-24): o fim de um agente com o dono longe (`ownerAway`, que o app
  diz) fica não visto mesmo com o foco; sair do terminal (ou o telefone sair, `phoneLeft`) vê.
  `agentEndedUnseen` conta também a falha, para o Terminou do telefone.

## Como validar
- `make macos-test` passa. TerminalTests roda um zsh de verdade com a pasta da integração: os
  arquivos do dono (no `$HOME` e num `ZDOTDIR` próprio) e o `claude` chegando ao `cadex`; e o texto
  digitado num zsh recém-aberto esperando o prompt e rodando.
