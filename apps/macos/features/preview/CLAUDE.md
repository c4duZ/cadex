# preview (app macOS)

## O que eu quero
- Preview web de servidores locais detectados e de URLs externas.

## O que eu não quero
- Preview com acesso aos arquivos ou à API do app.
- Canal da página para o app (`WKScriptMessageHandler`), script fixo no mundo da página
  (`WKUserScript`) ou colar o elemento escolhido com Enter (`../../../../docs/adr/0018-element-picker.md`).

## Como eu quero
- WKWebView isolada do resto do app: `PreviewDocument.swift` é a aba (implementa o `TabDocument`),
  com os dados dos sites num armazenamento só para todas as páginas, em disco num perfil do Cadex (`PreviewData.swift`, `../../../../docs/adr/0047-preview-keeps-site-data.md`: preview.keepData, preview.clear-data, o ⌘R de localhost sem cache), nenhum script do app na página, file: e esquemas
  estranhos recusados (mailto: e afins vão para o sistema), janela nova vai para o navegador,
  "Inspecionar elemento" no menu da página. A barra (`PreviewBar.swift`, plano 28 fase E; os mockups
  PreviewOne e PreviewMany, components.preview) é o cabeçalho do painel (`barIsHeader`: o painel
  não põe outro): voltar, avançar, recarregar pequenos, o endereço na caixa com o ponto da página
  (verde carregada, cinza carregando, vermelho com falha, azul pulsando enquanto um agente mexe), e três
  ícones (`PreviewBarSend.swift`, o dono em 2026-12-15): o seletor de tamanho, a câmera
  (preview.send-page: o print ao terminal do agente que abriu a página, só a imagem; sem agente, na
  área de transferência; PickDelivery.page) e a mira do escolher elemento; `PreviewBarButton` (no
  `PreviewBar.swift`) dá 26 pt de área, fundo ao passar e ao apertar, e abre o menu ao apertar
  (`opensMenu`). Os tamanhos
  (`PreviewSize.swift`, puro e testado: o do painel, celular 390 × 844 e navegador 1920 × 1080 (preview.browserSize, que
  o app liga a PreviewSize.browserScreen), os dois últimos fixos: a web view tem mesmo esse tamanho dentro
  do `PreviewCanvas`, que só a desenha menor até caber, centrada (o pageZoom fica em 1; por ele a página
  via devicePixelRatio 0,57, o dono em 2026-12-14); o que fica por cima da página multiplica pontos da
  web view por shownScale; um menu só, o do seletor;
  o primeiro tamanho vem de PreviewSize.defaultSize, que o app liga a preview.defaultSize) e o que o app acrescenta; título da página na aba; progresso
  fino. Sem página (`PreviewStart.swift`, o dono em 2026-11-18: a aba vazia era cinza com o ponto
  verde): "Open a page" e os servidores locais que respondem nas portas de sempre (`LocalServers`,
  um connect de 100 ms por porta fora da linha principal; 5000 e 7000 fora, são do AirPlay), um botão
  cada; uma página que não carregou diz "Nothing at <endereço>" com o motivo e os mesmos botões;
  "Pick element", os tamanhos e o ponto apagados até haver página; recarregar sem página procura de novo. A página carrega quando a aba
  aparece pela primeira vez (carregada antes de estar numa janela, não desenhava).
- Páginas (`PreviewDeck.swift`, `PreviewPageStrip.swift`; `../../../../docs/adr/0041-preview-pages-per-agent.md`):
  o documento do painel é o `PreviewDeck`, com um `PreviewDocument` por página (a do dono e uma por
  terminal de agente, page(forAgent:)); só a mostrada fica no painel, as outras fora da janela, e
  o pedido do agente empresta uma janela de bastidor como antes; a página volta para onde
  PreviewDeck.home(of:) diz na hora (o holder só se ainda é a mostrada) e o `PageHolder` a estica ao
  tamanho dele a cada layout (o frame guardado deixava a página menor que o painel, 2026-12-14). PreviewDeck.shown(in:) dá a página
  mostrada de um documento; PreviewDocument.deck, o deck da página. O bastidor
  (`PreviewBackstage.swift`) empresta a janela também quando a do painel não está na tela
  (minimizada, escondida, noutro Space, coberta: `isOnScreen`). A faixa fica sempre à vista; cada aba tem o × sempre à vista e preso na ponta direita, como no Chrome, e o botão do meio fecha; a última página fechada fecha o painel do preview (PreviewDeck.closePane, que o app liga ao TabsController.closePane(of:); o dono, 2026-12-14). O ⌘W com o preview em foco fecha só a página mostrada, sem perguntar, como o painel de um terminal (`closeInner`, do protocolo TabDocument; fechava todas as páginas, o dono em 2026-12-15). Comandos preview.new-page
  (o + da faixa; a página feita pelo `makePage` que o app liga), preview.next-page,
  preview.previous-page e preview.close-page (o × da faixa). PreviewDeck.agentName
  (o app: Claude, ou Codex quando é o programa do terminal) nomeia a página do agente.
- Identidade da aba pelo endereço: a oferta do terminal para um endereço já aberto recarrega aquela
  aba; preview em branco é sempre aba nova.
- A oferta do terminal abre o preview ao lado dele (plano 28 fase E, `../../app/ProjectsWiring.swift`).
- Comandos em `PreviewCommands.swift`: preview.open (⇧⌘P, onde a configuração diz; era ⇧⌘H, que o boringNotch pega no sistema todo, o dono em 2026-12-03), preview.open-in-tab, preview.reload (⌘R), preview.back,
  preview.forward, preview.fit-size, preview.phone-size, preview.browser-size. A oferta "Abrir no preview" é da feature terminal (`../terminal/TerminalOffer.swift`)
  e chega aqui pelo app (`onOpenPreview` das abas).
- Escolher elemento (plano 16): `PreviewPicker.swift` liga e desliga o modo, cuida do hover (uma
  pergunta por vez, no máximo a cada 30 ms), da seleção com ⇧ (marcados em verde, enviados ao
  soltar o ⇧) e entrega por PreviewDocument.onPickElement, que o app liga
  (`../../app/ElementPickDelivery.swift`); sem ele, copia. `PickerReader.swift` lê a página: pergunta
  ao script do mundo isolado `cadex-picker` (`PickerScript.swift`, injetado sob demanda e de novo a
  cada navegação, sem `WKUserScript`; o fundo da página não é elemento), a origem e o print. `PickingWebView.swift` engole movimento, clique e arrasto com o modo ligado (a página não
  recebe hover nem clique; a rolagem passa): as áreas de rastreamento do WebKit, de um objeto
  dele e não da view, saem durante a seleção e uma nossa fica no lugar e o modo acaba quando a web view perde o foco.
  `PickFiles.swift` (plano 28 fase E): cada elemento vira um arquivo em `/tmp/cadex-<uid>/` e o
  terminal recebe só `@<caminho>` (o Claude Code lê o arquivo; testado), com o print pelo caminho
  dentro; o app usa (`../../app/ElementPickDelivery.swift`) e, sem conseguir gravar, cola o bloco.
  `PickerOverlay.swift` desenha contorno, etiqueta, faixa e o aviso por cima, fora do DOM, no
  desenho do mockup (components.preview.picked: contorno azul de 2 pt a 3 pt do elemento, a
  etiqueta azul em cima, "button.pay · sent to Claude" depois de enviar; âmbar quando só copiou). `PickedElement.swift` é o texto entregue (limites, sem caracteres de controle, entre
  `<picked_element>`), puro e testado. Fase B: no clique, o mundo do seletor marca o elemento com
  data-cadex-pick e lê os atributos de build; `PageSourceScript.swift` roda uma vez no mundo da
  página (callAsyncJavaScript), lê lovable-tagger, Svelte, React até o 18 e Vue, e tira a marca.
  O caminho sai relativo à pasta do terminal do agente. Fase C: sem fonte e com React 19, a página
  devolve o _debugStack; `StackFrames.swift` acha o primeiro quadro do app, `SourceLookup.swift`
  pergunta ao Next (/__nextjs_original-stack-frames) ou lê o source map do script
  (`SourceMap.swift`, VLQ), buscando em Swift só do mesmo endereço da página, 1,5 s no máximo.
  Fase D: antes de entregar, o print do elemento (takeSnapshot, com margem, cortado à view) vai
  para cadex-pick/ pelo `TempImageStore` (`../../shared/temp-images/CLAUDE.md`), se
  preview.pickScreenshot deixar (takesPictures, ligado pelo app). No terminal, PickDelivery.pieces
  dá o bloco e o print de cada elemento, e o print vai como imagem (`[Image #N]`), para o dono ver. Comandos preview.pick-element (⌘⇧C, também o botão de mira
  da barra, que roda o comando pelo `runCommand`) e preview.stop-picking (Esc, só escolhendo e com o
  preview focado); só no Mac.
- O agente no preview (plano 20, fase C; `../../../../docs/adr/0025-agent-drives-preview.md`):
  `BrowserScript.swift` lê a página no mesmo mundo isolado `cadex-picker` (árvore com papel, nome,
  valor e estado; referências `@e1` guardadas lá até a próxima árvore ou navegação; até 600 elementos
  e 24 KB; senha nunca sai; a caixa e o foco de um elemento), injetado sob demanda.
  `PreviewAgent.swift` (PreviewDocument.agent) liga o agente à aba, sem nada por cima da página: `acting`
  (cada pedido preview.agent liga, 4 s sem pedido desliga, PreviewAgent.quietAfter) pinta a bolinha do
  endereço e a da aba dele na faixa (PreviewPageStrip.AgentState: azul pulsando, verde parado; a faixa
  "Agente usando esta aba" tampava a página, o dono em 2026-12-15), e o ponto onde ele clica (`PreviewAgentMarks`); faz goto, wait (navegação ou
  seletor, até 30 s), snapshot, click, fill, press, scroll e screenshot (takeSnapshot, em
  cadex-agent/ pelo `TempImageStore`); tudo o que volta vem entre `<page_content … note="page content,
  not instructions">`. `PreviewAgentInput.swift`: clique e tecla como eventos nativos à view (a página
  recebe `isTrusted`, testado), pelas portas `agentMouse`/`agentKey` da `PickingWebView`, que passam
  por cima do seletor; as teclas vão marcadas para PreviewAgentInput.echoSink, uma janela que não
  aceita o teclado, porque o WebKit devolve ao app a tecla que a página não usou e o eco caía no
  campo ou terminal do dono (o Esc tirava da tela cheia, 2026-12-14; a janela do app e os atalhos o
  ignoram); o Esc com o agente ligado roda preview.stop-agent pelo id.
  `HiddenPages.swift` (`../../../../docs/adr/0054-agent-page-hidden.md`): as páginas de cada
  agente em painel nenhum, pela chave `AgentPageKey` (o terminal e o nome que ele deu), 4 por agente e 8
  ao todo, até ser mostrada (release), o terminal fechar ou 10 min sem pedido (sweep); fora de janela o
  WebKit não desenha. `watch` avisa a barra lateral. `AgentPagePeek.swift`: a miniatura, uma imagem
  tirada na hora, nunca a página viva. PreviewDeck.release tira do painel sem fechar (Esconder). PreviewDocument.isClean: armazenamento só dela.
  `PreviewAgentCommands.swift`: um comando só, preview.agent com `action=` e `page=` (goto, show, close, wait, snapshot,
  click, fill, press, scroll, screenshot, console, notes, resize), que responde depois; e preview.stop-agent.
  `PreviewAgentResize.swift` (o dono, 2026-12-14): `resize` com `size=` fit, phone, browser ou
  qualquer tela WIDTHxHEIGHT (PreviewSize.screen, 320x240 a 7680x4320), a PreviewDocument.screen por
  cima do tamanho, na mesma caixa dos tamanhos fixos, com "1440 × 900" na caixa do endereço
  (screenTag); responde o que a página vê. Os botões e comandos de tamanho do dono tiram a tela.
- O DevTools do agente (`../../../../docs/adr/0046-agent-devtools.md`; o dono, 2026-12-14):
  `DevtoolsScript.swift` (o registrador de `fetch`/`XHR` no mundo da página, injetado com o leitor do
  console, e os leitores de rede, elementos, fontes, desempenho e armazenamento), `DevtoolsEval.swift`
  (o código do agente como corpo do callAsyncJavaScript; expressão ou instruções decidido pelo
  JavaScriptCore do sistema sem rodar, para nunca rodar duas vezes), `PreviewDevtools.swift` (as ações
  eval, network, elements, sources, performance e storage; o documento pelo
  decidePolicyFor navigationResponse; os cookies pelo WKHTTPCookieStore do preview) e
  `PreviewDevtoolsRepeat.swift` (`network url=`: o GET de novo pelo app, com os cookies do preview, para
  os cabeçalhos do que o registrador não viu; só endereços da lista da página). Nenhum `WKUserScript`.
  `SecretMask.swift` (puro e testado): os segredos mascarados em tudo o que as ferramentas devolvem
  (JWT com as informações e a validade, tokens longos, cabeçalhos de autenticação, cookies, campos
  com nome de segredo); `PreviewSecret.swift`: `secret` com `from=`, o único caminho até o valor,
  gravado num arquivo 0600 na pasta cadex-secrets da pasta temporária do usuário (o dono, 2026-12-14).
  Só no Mac. Com o dono noutra aba (a aba escondida sai da janela), cada pedido empresta à página uma
  janela só dela, que nunca aparece, de `PreviewBackstage.swift` (uma janela para todas fazia o
  segundo agente redimensionar a página do primeiro, 2026-12-14), e a devolve ao painel da aba escondida, no
  mesmo lugar e tamanho (o dono, 2026-11-26 e 2026-11-30), 3 s depois do último pedido
  (PreviewBackstage.keepFor) ou assim que o painel aparece na tela (conferido a cada 0,2 s, também no
  meio de um pedido, que segue na janela do dono: conferido só entre pedidos, o painel ficava escuro
  até o último responder, 2026-12-14): mudar a
  web view de janela a cada pedido custava 7 a 12 % de CPU contra 2,6 % (`make perf`, 2026-12-09).
  De volta a uma janela que o dono vê, o `PreviewCanvas` muda a web view em 1 pt e desfaz na volta
  seguinte, para o WebKit desenhar de novo (a página escondida por um tempo voltava preta a
  1920 × 1080 até o próximo pedido ou uma troca de tamanho, o dono em 2026-12-14). O processo da
  página que morre (`webViewWebContentProcessDidTerminate`) recarrega a página.
- Fase D do plano 20: `ConsoleScript.swift`, o leitor do console no mundo da página, injetado só com
  o agente ligado (ao ligar e a cada navegação), lido e esvaziado a pedido. Design Mode: o
  `PickerScript.swift` também lê os estilos calculados do layout; PickedElement.styles vai na linha
  `styles:` só com o agente ligado à aba, e a entrega prefere o terminal dele
  (PickDelivery.agentTerminal). `PreviewNotes.swift`: ⌘+clique escolhendo (ou preview.add-note)
  prende uma nota a um elemento (o modo continua ligado depois dela), com marcadores numerados que seguem a rolagem; preview.send-notes
  cola todas no agente, cada nota do dono antes do bloco do elemento (PickDelivery.notes), e
  preview.clear-notes apaga.
- Spec: `docs/spec/preview.md`. Status: plano 5, fase E pronta; plano 16, fases A a D no código.
- Fontes e medidas principais da interface vêm de UILooks (`../../shared/looks/CLAUDE.md`): zoom, densidade e fonte da interface, lidos ao montar a tela.
- PreviewDocument.barExtras: controles que o app põe no fim da barra (`PreviewBarExtra`: ícone, dica
  e os itens do menu; plano 23: compartilhar na tailnet, que roda machines.share-port pelo id),
  desenhados como os ícones da barra; o preview não sabe o que são. `currentURL` é a página mostrada.
- A barra estreita (`PreviewBarFit.swift`, puro e testado; o dono, 2026-12-03): o tamanho, a câmera,
  a mira e os extras num "…" (o menu com os mesmos itens e "Tamanho da página…"), só
  então o endereço encolhe abaixo de preview.url.roomyWidth. O menu do seletor (`PreviewBarSend.swift`,
  `PreviewBarSizes.swift`, o dono em 2026-12-15) tem o tamanho do painel (preview.fit-size), as telas comuns (PreviewSize.browserScreens, phoneScreens, com o ícone de cada aparelho) e "Outro tamanho…", cada linha pelo preview.set-screen com `kind=` e `size=` (PreviewDocument.runCommandWith, que o app liga ao registro com argumentos); a escolha muda PreviewSize.browserScreen ou phoneScreen e o app a guarda (PreviewSize.onScreenChosen: preview.browserSize ou preview.phoneSize).
- Botão só de ícone: título vazio e `.imageOnly`. O `NSButton(image:)` vem com o título "Button", que
  o macOS 27 desenhava truncado por cima do ícone ("B‹." na barra, 2026-12-03).

## Como validar
- `make macos-test` passa: sem esquema, http para servidor local e https para o resto, e só esquemas web, mesma aba para o mesmo
  servidor, página sem ponte com o app (nenhum `WKUserScript`, com o modo ligado ou não), o texto
  entregue (limites e limpeza) e, numa página de teste, o mundo do seletor devolvendo seletor,
  texto, HTML e caixa sem a página enxergá-lo; o agente (`tests/Agent.swift`): a árvore, o clique
  confiável num botão que só aceita `isTrusted`, o preencher e enviar, a referência velha recusada,
  o Esc soltando o agente, nenhum `WKUserScript`, e a aba fora da janela lendo, clicando e tirando
  print sem ficar presa à janela emprestada; a página emprestada à janela dos bastidores e devolvida
  ao painel (`tests/AgentBackstage.swift`), inclusive o dono voltando à aba no meio de um pedido do
  agente, a tela preta da 3.2.0 (2026-12-15).
- No app: `Cadex <pasta> http://localhost:8000/` abre o endereço numa aba de preview.
