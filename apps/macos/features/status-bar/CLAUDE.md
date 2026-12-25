# status-bar (app macOS)

## O que eu quero
- A barra embaixo da janela, em que cada item responde uma pergunta e o cartão dele começa pela resposta
  (`../../../../docs/adr/0052-status-bar-answers.md`); montada por quem usa: dois lados, em ordem,
  arrastados. De fábrica, StatusBarLayout.defaultLeft e defaultRight.
- Quieta: âmbar só para agente esperando, memória no fim e conta quase no limite; vermelho nunca.

## O que eu não quero
- Item escondido, ou janela fora da tela, pesando: sem timer, sem leitura, sem requisição (regra do
  dono, 2026-10-21).
- Informação que muda a cada tecla causando redesenho da janela.
- Esta feature importando outra: o app faz os outros itens e dá os dados.

## Como eu quero
- `StatusItem.swift`: o item (id, título, linha do Customize, ícone, lado de costume, view) e
  `onVisible`, que liga e desliga a leitura dele; `StatusLabel`, a cara da maioria (ícone, texto, cor de alerta,
  `iconTint` só no ícone, dica, clique), nos tokens da barra.
- `SlidingStack.swift`: cada lado da barra; os itens que mudam de lugar deslizam do lugar antigo
  (transform, sem mexer no layout) e os textos que mudam esmaecem. StatusLabel.maxTextWidth corta
  um texto longo (o branch).
- `StatusBarLayout.swift`: as regras puras: os lados salvos contra os ids conhecidos (desconhecido
  ou repetido sai e vira aviso), mostrar/esconder, a lista Left/Right do Customize e a volta.
- `StatusBarView.swift`: a porta de entrada. Os itens que o app
  dá (`add`), `setLayout` com statusBar.left/right, `onLayoutChange` para o app salvar, o menu do
  botão direito (cada item com marca e "Customize Status Bar…") e a aba Status Bar
  (`customizePage`) da janela única de `../../shared/customize/`, que o app abre. Avisa cada item quando ele pode ser visto (na barra e a janela na
  tela, pela oclusão). `itemView` dá a view de um item (as fotos do CADEX_PERF_CARDS).
- Plano 38 G: `only` mostra só os ids dados (nada aberto) e
  `compact` (janela estreita) guarda o primeiro da esquerda e os dois primeiros da direita, o resto
  no "…" (`folded`, um menu com cada um; escolher abre o cartão dele em cima do "…"); os lados salvos não
  mudam. A regra pura é StatusBarLayout.shown.
- `SystemStats.swift`: RAM (app + wired + comprimida, como o Monitor de Atividade) e CPU (pela
  diferença de ticks), lidas a cada 2 s uma vez para o app inteiro, só com alguém olhando; `isTight`, a
  regra da memória no fim. `MacItem.swift` é o item Este Mac e `MacCard.swift` o cartão: os apps que
  pesam, o que dá para liberar, quanto é o Cadex por terminal (os terminais e as tarefas vêm do app).
- `ProcessTable.swift`: os processos deste usuário (os do sistema exigem admin), CPU pela diferença
  entre duas amostras e a memória (phys_footprint). `AppOwner.swift`: o app responsável por cada processo
  (os ajudantes do navegador somam nele) e a soma por app e por árvore.
- `ForgottenServers.swift`: o servidor que ficou de um terminal já fechado, há mais de um dia, e pará-lo.
- `ListeningPorts.swift`: as portas TCP em LISTEN dos processos de um grupo, pelo libproc, sem lsof; o
  ports.stop (`../../app/PortsCommand.swift`) as lê quando roda.
- `StatusBarCommands.swift`: statusBar.customize, statusBar.toggle-item (a lista no ⌘K) e
  statusBar.activity-monitor (o botão do cartão Este Mac).
- O app (`../../app/StatusBarWiring.swift`) junta os itens, um arquivo para cada, e salva os lados.
- Spec em `../../../../docs/spec/status-bar.md`.
- Fontes e medidas principais da interface vêm de UILooks (`../../shared/looks/CLAUDE.md`): zoom, densidade e fonte da interface, lidos ao montar a tela.

## Como validar
- `make macos-test` passa: as regras dos lados, a lista do Customize e a volta, a memória no
  fim, o servidor esquecido, e que escondido ou fora da tela o medidor não roda. Com
  CADEX_SNAPSHOT_DIR, o teste salva status-bar.png.
