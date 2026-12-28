# sidebar (app macOS)

## O que eu quero
- A barra lateral (`../../../../docs/adr/0039-sidebar-with-work-and-files.md`, plano 38; a
  referência `../../../../docs/design/sidebar/6-estrutura-ideal.html`, com a cara da opção B de
  `../../../../docs/design/sidebar/7-cada-linha-conta.html`): o seletor "Trabalho | Arquivos" e a
  vista, com o Quadro ao lado de "Projetos"; sem pé desde 2026-12-23. Cada linha diz algo: o que o
  agente faz, pede ou há quanto tempo terminou. Na janela
  estreita, a faixa (o que ficou do trilho do plano 36).
- O modelo do trabalho (`WorkTree.swift`: os projetos, as tarefas e os terminais com o estado), que
  o app junta e o ⌘J e o sidebar.find leem. A árvore que o desenhava (plano 27) saiu da tela com a
  ADR 0038 e do código no plano 36 (WorkTreeView.swift e WorkTreeRows.swift).

## O que eu não quero
- Esta feature conhecendo terminais, worktrees, projetos ou agentes: o app monta o modelo
  (`WorkTree.swift`) e a barra só desenha e diz o que foi escolhido.
- Clique que faz a ação por conta própria: cada botão roda um comando pelo id (ADR 0005); a linha
  escolhida volta ao app por `onPick`.
- Texto que quebre: o nome e a segunda linha de um terminal são uma linha cada, sempre (o dono,
  2026-12-23: "não pode quebrar de jeito nenhum"). Texto em linha da lista só por
  WorkLook.lineLabel e WorkLook.oneLine; `tests/Lines.swift` cobra.
- A lista refeita a cada mudança, um timer por linha, ou desenho com a barra fechada.
- Frase inventada na segunda linha: é a do agente, ou nenhuma.
- Fundo sólido na escolha ou no ponteiro: a cor do texto bem fina (WorkLook.veil).
- Valor digitado: só `DesignTokens` (components.sidebar; `../../../../tools/check_design_literals.py`).

## Como eu quero
- `WorkSidebar.swift`: o modelo (`WorkProject`: a pasta, o nome, a cor, a imagem ou o emoji, os
  terminais, os pedidos, aberto ou fechado, os lugares; `initials`, as duas letras do avatar; `beads`,
  um estado por terminal com ele dobrado; `WorkPlace`, uma linha sob o projeto, hoje um terminal que o
  app dá, com `says`, a segunda linha, e `unseen`, terminou e ninguém viu; `WorkSidebarMode`).
  `WorkSays.swift`: a segunda linha em palavras, uma função pura (o estado, a frase do agente, o
  pedido, a idade); o app dá as partes (WindowSession.says).
- `WorkSidebarView.swift`: a porta de entrada; `onPickProject`, `onPickPlace`, `onToggle` (a seta),
  `menuFor` (o clique direito), `onMove` (arrastar a linha de um projeto muda a ordem), `onMode` (o
  seletor), `boardOpen` (acende o Quadro); `setFiles` recebe a vista de Arquivos (a coluna de Files e
  Changes do app) e `setFilesActions` os botões dela, no cabeçalho à direita do nome; `arrange` decide
  o que aparece pelo modo. As cores finas não estão no mapa do `repaint` do tema: a barra repinta as
  linhas depois dele (DesignTokens.didChange).
- `WorkSidebarList.swift`: `show` (os projetos e o lugar aceso) atualiza a lista no lugar: cada linha
  guarda a sua view pelo projeto ou terminal, só escreve o que mudou, e o que sai ou entra não mexe no
  resto; fechada ou em Arquivos, espera aparecer (`drawIfSeen`). Também o arrastar e a marca da borda
  (`WorkEdge`: um projeto dobrado com pedido fora da vista diz o nome e o lado; o clique rola até ele).
- `WorkTerminalRow.swift`: a linha de um terminal (o nó no fio, o nome, a segunda linha; 28 ou 44 pt).
  `WorkTerminalRow+Clear.swift`: a linha que pode sair antes da hora (o `clear` do WorkPlace, `onClearPlace`), pelo
  ✕ ou puxada para a esquerda; `WorkSwipe.swift`: os números do arrasto e de quem é cada giro da roda.
  `WorkRows.swift`: o avatar e `WorkRow`, a linha do projeto, de Novo projeto…, de Abrir pasta… e de um
  recente (os nós dobrada; sob o ponteiro, a página, `onOpenProjectPage`, e a seta; sem terminal, o
  "+"). `WorkRowParts.swift`: esses botões (`WorkAct`), os nós (`WorkBeads`) e o ícone no lugar do
  avatar (`WorkIconSlot`). `WorkHead.swift`: "Projetos" e o botão Quadro. WorkLook.swift: as cores
  finas, o texto apagado (que sobe no vidro), o rótulo de uma linha só e `WorkPressView`, a base das
  linhas (ponteiro, clique, clique direito, VoiceOver). O que o quadro também usa está em
  `../../shared/looks/LineLook.swift` e `../../shared/looks/ProjectAvatarView.swift` (2026-12-23). A letra do avatar é DesignTokens.avatar
  (`../../shared/looks/InkOn.swift`), a mesma na barra de cima e no menu do lugar.
- `WorkPageRow.swift`: uma página da web do agente (`WorkPage`, em WorkPlace.pages) embaixo do terminal
  dele, 26 pt: `onPickPage`, `onClosePage` e `peekPage` (a miniatura que o app dá, num cartão à direita;
  a barra não sabe o que é). Tokens: components.workSidebar.page (`tests/Pages.swift`).
- `WorkSidebarParts.swift`: o seletor, a marca da borda e as partes de Arquivos: o cabeçalho em
  palavras (`setFilesHead`, `WorkFilesHead`) e, no fim, "N mudanças · ver" (`setChanges`,
  `WorkChangesLine`; some sem mudança ou com Mudanças à vista; o clique, `onShowChanges`).
  `WorkRequest.swift`: um pedido aberto (`WorkRequest`, quem pede, o pedido em frase, há quanto
  tempo), para a pílula da barra de cima; o cartão âmbar no topo da barra saiu na 3.1 (aparecia e
  sumia em cima dos projetos, o dono, 2026-11-20). Tokens: components.workSidebar.
- `WorkSidebarMemory.swift` (plano 40 C): o modo `.memory` com a página Memória aberta: "‹ Trabalho"
  (`WorkBackRow`, sidebar.show-work; o Esc também) no lugar do seletor, com a versão à direita
  (`setMemoryVersion`), e a vista que o app dá (`setMemory`, as seções da feature memory) no lugar da
  lista. Tokens: components.memoryPanel.nav.
- Uma linha que encabeça outras (o `icon`, a `note` e a `tip` de WorkPlace; plano 45, um bot sobre as sessões
  dele): o ícone no lugar do nó, o nome quieto e a nota à direita, sem estado próprio; dobrado, não
  conta como nó. A barra não sabe o que é. `onSeen` diz quando a lista aparece e some, para o app ler
  o que só ela mostra (`tests/Heads.swift`).
- `WorkRecents.swift` (fase G): nada aberto, `showRecents` lista os recentes (`WorkRecent`: a cara
  do projeto e quando foi usado), Novo projeto… (project.create) e Abrir pasta… (project.new, com o
  atalho que o app dá), sem o seletor e com o Quadro ao lado de "Recentes"; `onPickRecent` diz a pasta; o próximo `show` com projetos
  devolve o seletor e a vista.
- A faixa da janela estreita (fase G) é o `RailView` abaixo: a caixa âmbar dos pedidos no topo
  (`requests`, `RailAsking`), os quadrados e, no pé, Arquivos (sidebar.show-files) e Quadro
  (view.board).
- `Rail.swift`: o modelo puro da faixa (`RailProject`: a pasta, o nome, a cor, a imagem ou o emoji,
  o estado, se tem terminal aberto e se é fixado; `mark`, a letra até haver imagem; `badge`, o
  estado que se mostra). `RailView.swift`: a porta de entrada; `show` recebe os projetos e o
  escolhido e redesenha só quando mudam; `onPick` diz a pasta clicada; `menuFor`, o clique direito
  (as linhas vêm do app, cada uma um comando); `onDropImage`, uma imagem solta num quadrado (plano 36
  B; na lista Trabalho, a linha do projeto também aceita, o onDropImage da WorkSidebarView). O quadrado
  mostra a imagem do projeto, senão o emoji, senão a letra; os fixados primeiro e, depois de uma
  linha, os abertos não fixados. `RailParts.swift`: `RailTile` (o quadrado, o halo, a peça de
  estado, o ponto; `droppedImage`, o arquivo de imagem arrastado), `RailButton` (os do pé) e
  `RailAsking`. Tokens: components.rail. `RailDrag.swift` (plano 36 E): arrastar um quadrado passa
  dos 4 pt e vira arrasto (`RailPress`; sem laço de eventos próprio, os cliques de teste mandam o
  soltar logo depois); os outros abrem caminho ao vivo; ao soltar, `onMove` (a pasta, a ordem e se
  ficou acima da linha, fixado). Um projeto sem terminal não passa da linha para baixo.
- `WorkTree.swift`: o modelo puro (`WorkTreeProject`, `WorkTreeTask`, `WorkTreeTerminal`) e
  `WorkTreePick` (projeto, tarefa ou terminal).
- `WorkTreeFind.swift`: sidebar.find, os projetos, as tarefas e os terminais do modelo no ⌘K
  (`WorkTreeFindSource(projects:pick:)`; escolher volta ao app pelo `pick`).
- O app (`../../app/TreeWiring.swift`) junta o modelo: os projetos e as abas deles, as worktrees de
  cada projeto (o git fora da linha principal), o estado do agente de cada terminal, a conta do
  agente na pasta da tarefa; redesenha a barra quando uma aba, um projeto, uma tarefa ou um agente
  muda. Os comandos place.go e project.go (as linhas do menu do lugar, com a pasta) também. O menu de uma tarefa (`treeMenu`) está no clique direito da linha dela na barra lateral (`menuForPlace`) e no quadro.
- A faixa rola: os projetos ficam numa área que rola quando não cabem; o pé fica no lugar (a altura
  dos projetos tem prioridade abaixo da da janela, senão eles seguravam a janela aberta).
- Status: a barra lateral (plano 38) é a feature; spec em `../../../../docs/spec/sidebar.md`.

- `WorkTreeJump.swift` (plano 29 fase C): as linhas do ⌘J tiradas do modelo da árvore (`JumpRow`:
  PRECISA DE VOCÊ, com o que pede ou falhou; TERMINOU, com o terminado e o em revisão; TRABALHANDO;
  o parado fica de fora), na ordem da árvore dentro de cada grupo, e o filtro por palavras; as
  sessões de fora do Cadex entram pelo `init(session:)`. O app faz delas a lista da paleta
  (`../../app/JumpWiring.swift`).
- `PlaceMenu.swift` (2026-12-23): as linhas do menu do lugar da barra de cima (PlaceMenu.entries, uma
  função pura: os projetos, o atual, as tarefas dele e onde se está; `run` recebe o id do comando e a
  pasta), com as regras de `../../../../docs/spec/tabs.md`; `WorkAvatar.image(of:)`, o avatar da barra
  lateral como imagem, para uma lista que desenha imagens. Fica aqui porque o modelo e o avatar são daqui.
- `WorkLiveAvatar.swift`: `showLive` põe na linha do projeto o avatar que está sendo cortado na folha
  de edição (nil devolve o dele) e `lineFrame(of:)` diz onde a linha está, para a folha a deixar acesa.

## Como validar
- `make macos-test` passa: uma linha só em qualquer caso, a lista no lugar (`tests/Lines.swift`,
  `tests/Speed.swift`), a cara aprovada (`tests/Look.swift`; com CADEX_SNAPSHOT_DIR,
  `tests/Pictures.swift` desenha a barra em cada estado), a lista Trabalho (as linhas, o lugar aceso, os cliques, o menu da tarefa,
  a imagem solta), o seletor, a fila, os recentes, o modo Memória; a faixa (um quadrado por projeto, o escolhido com
  o halo, a peça de estado só fora de parado, o ponto, o clique, o pé com os comandos; arrastar), o sidebar.find
  achando pelo nome no modelo, o ⌘J, o menu do lugar (`tests/PlaceMenu.swift`; com CADEX_SNAPSHOT_DIR,
  as imagens dele a 1x e 2x).
