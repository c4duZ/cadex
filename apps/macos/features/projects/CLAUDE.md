# projects (app macOS)

## O que eu quero
- Os projetos (`../../../../docs/spec/projects.md`; o que eram os spaces, plano 27): cada um é a
  pasta de um repositório com as abas abertas nela, um nome (o que o dono der; senão o da pasta),
  uma cor e uma imagem ou um emoji (plano 36 fase B), alternáveis e restaurados com pastas e
  layouts ao reabrir.

## O que eu não quero
- Perder o layout se o app fechar inesperadamente.
- Mexer no miolo das abas: os projetos usam a porta de entrada da feature tabs (`TabsController`,
  `snapshot()`, `restore(_:makeDocument:)`, `setShown`, `closeAll`).
- Dois projetos da mesma pasta: abrir a pasta de um que já existe vai para ele.

## Como eu quero
- `ProjectsController.swift` é a porta de entrada: cada projeto é um TabsController com nome, pasta
  (a raiz do repositório) e cor; um aparece na janela (`onSwitch`, o app troca a vista e a barra de
  abas), os outros seguem rodando escondidos (`isShown` falso). `open(folder:)` abre o projeto da
  pasta (o do repositório dela) ou mostra o que já existe; `rename` vazio volta ao nome da pasta.
  Salva meio segundo depois de cada mudança (`onStateChange` das abas) e na hora ao sair; restaura em
  `start` (sem nada salvo, o projeto da pasta de abertura; aberto pelo Dock, `openFolder` falso,
  nenhum projeto e `onNone`, a tela de início). Sem `fileURL` (janela do ⇧⌘N, passageira)
  não lê nem grava nada. `closeAll()` ao fechar a janela: salva uma última vez e encerra os shells;
  os que o daemon do terminal mantém (terminal.keepSessions) são soltos e seguem rodando (plano 19,
  fase E2). A última aba de um projeto fecha o projeto; fechar o último (project.close ou a última aba) deixa
  a janela sem projeto e chama `onNone`, que mostra a tela de início (plano 29); a janela do ⌘N
  fecha. `recent`: os projetos usados por último, abertos ou fechados, até 8, salvos no arquivo
  (SavedProjects.Recent, a lista RECENT PROJECTS); cada recente fechado guarda as abas que tinha
  (o retrato tirado antes de os shells acabarem), e `open(folder:)` o devolve com elas; `forgetRecent` tira um; `close(folder:)` fecha um projeto pela pasta (o Clone… da tela de início).
- A página do projeto (plano 30 A): `ProjectPageModel.swift` (o estado e as palavras, puros),
  `ProjectPageParts.swift` (as peças: cartão, linha, chave, etiqueta de conta, `PageFlow` que
  quebra as linhas) e `ProjectPageView.swift` (`ProjectPageDocument`, uma aba-página, isPage: o
  centro inteiro, responsiva). O que ela mostra o app junta (`../../app/ProjectPageWiring.swift`).
- As seções da página do projeto (plano 34 C a E): `ProjectSections.swift` (`ProjectSection`: Visão geral,
  Sessões, Memória, Automações, Configurações, no `SectionSwitch` sob o cabeçalho "Projects › nome";
  `PageListItem`, `PageDetail`) e `ProjectSplit.swift` (a lista com grupos, a escolhida azulada com a
  barra, a busca da Memória, e ao lado o detalhe renderizado: chip, título, a linha com o logo,
  títulos, parágrafos, itens, tags, o relacionado, a parte fechada e os botões). `ProjectFold.swift`
  (plano 35 H): a parte fechada do detalhe (PageDetail.Fold), um título com a seta que abre o
  texto puro em monoespaçada (o briefing que a sessão recebeu) ou, `plain`, uma nota. O que cada seção diz o app dá
  (`../../app/ProjectSectionsWiring.swift`); Automações vem do estado da página; Configurações é a
  view do app (a memória do projeto). `ProjectPageDocument.show(section:item:)`.
- `ProjectsListView.swift` (plano 34 B): a página Projetos (`ProjectsListDocument`, "cadex:projects", isPage):
  o título, quantos, Adicionar projeto e um `ProjectCard` por projeto (nome, pasta e branch, tarefas,
  sessões, memórias, o que acontece agora com o ponto do estado), em 3, 2 ou 1 colunas; o clique
  abre a página do projeto. O app junta (`../../app/ProjectsPageWiring.swift`, project.show-all).
  Texto de página sai de `pageLabel`, que dá a fonte também à célula: sem ela, os títulos saem cortados
  em cima e as etiquetas embaixo (2026-12-23). Cartões e listas usam o token bg.card, o vidro mais fechado da janela translúcida.
  `FlippedPage.show(head:body:)`: página de cabeçalho e corpo, sem colunas.
- `ProjectLook.swift` (plano 36 fase B): `ProjectLook` (nome, cor, imagem, emoji), `look(of:)` e
  `setLook(_:for:)` (nome vazio volta ao da pasta; a imagem trocada sai da pasta), `storeImage(from:)`
  (cortada no meio) e `storeImage(_:crop:)`: em `imagesFolder`, project-images ao lado do
  projects.json, vão o quadrado que se desenha (até 1024 px, sem ampliar), a original (até 2048) e o
  corte em JSON, com nome novo a cada corte; `original(of:)` os devolve para editar; e `ProjectPicture`, o quadrado que as páginas
  desenham. `ProjectEditForm.swift`: o formulário da folha "Edit project" (nome, imagem, emoji, cor;
  ao criar, a pasta); `onChange` avisa o app, que mostra o avatar ao vivo na barra lateral.
  `ProjectPictureEditor.swift`: Cortar ou Inteira, o zoom, o fundo, Choose Image… e Remove;
  `PictureCropView.swift`: o quadrado que se arrasta; `PictureCrop.swift`: o corte e o desenho dele
  (`render`) e a leitura do arquivo (`PictureSource`);
  `ProjectEditParts.swift`: a prévia (`ProjectPreview`, também nos cartões da página Projetos e no
  cabeçalho da página do projeto) e a bolinha de cor. O app mostra a folha e aplica
  (`../../app/ProjectEditWiring.swift`).
- `ProjectsPinned.swift` (plano 36): o projeto fixado fica no trilho sem terminal (a última aba
  fechando não o tira: `keepEmpty`, e se era o mostrado, aparece outro com terminais ou a tela de
  início); `setPinned` (solto e sem terminal, sai), `closeTerminals(folder:)` (fixado fica),
  `removeFromRail(folder:)`. Aberto pelo ⌘O não nasce fixado; criado pela folha, sim; o arquivo de
  antes (sem "pinned") volta tudo fixado. O seletor ⇧⌘S mostra a imagem e o emoji. `arrange`
  (plano 36 E): a ordem arrastada no trilho, o mostrado continua o mostrado, acima da linha fixa
  (um vazio nunca se solta por arrasto).
- `ProjectSettingsLook.swift` (plano 36 E; 2026-12-23): a primeira seção das Settings do projeto,
  Barra lateral: "Name, image and color" com Editar… (project.edit) e Fixado (project.pin), nas peças de
  `../../shared/customize/SettingGroup.swift`. As Settings moram só na página do projeto (seção
  `.settings`, na largura de um formulário); o projeto já está no cabeçalho dela. A página Projects não edita nada (ADR 0038); a página do projeto tem Open
  terminal (ProjectPageActions.openTerminal).
- `ProjectsMemoryOff.swift` (plano 35 I): as pastas com a memória do projeto desligada neste Mac
  (`memoryOff`, `isMemoryOff`, `setMemoryOff`, que salva e avisa `onMemoryOffChange`); valem com o
  projeto aberto ou fechado. O app as passa à memória (`../../app/MemoryOffWiring.swift`).
- `ProjectsFile.swift`: o JSON em Application Support/Cadex/projects.json (gravação atômica), com os
  projetos (nome, pasta, abas, cor, imagem, emoji, fixado), o ativo, a pasta do workspace, os
  recentes e `memoryOff` (as pastas com a memória desligada; sem nenhuma, a chave não vai); uma lista vazia
  (a tela de início) é um arquivo bom. Arquivo ilegível vai para
  projects.bad-<data>.json e o app começa do zero. CADEX_PROJECTS_FILE aponta para outro arquivo:
  conferir o app em teste não pode apagar os projetos do dono. O spaces.json de antes do plano 27
  é lido uma vez (`ProjectsLegacy.swift`; tinha saído no plano 28 e voltou em 2026-11-20, quando o
  dono pulou da 2.2.1 de outubro direto para o plano 40 e as abas dele sumiram): cada pasta das abas
  antigas vira um projeto fixado ao lado dos que o projects.json tem, a aba vai para o projeto do seu
  primeiro painel, e o arquivo vira spaces.migrated.json. `repositoryRoot`: o repositório de uma pasta pelos arquivos
  (`.git`; a worktree de uma tarefa pertence ao repositório principal), sem rodar o git.
- Comandos em `ProjectsCommands.swift`: project.switch (⇧⌘S, a lista na paleta com a pasta de cada
  um), project.new (⌃⌘N, Abrir projeto: a pasta pelo seletor do sistema), project.rename,
  project.close, project.next (⌃⌘→) e project.previous (⌃⌘←); os space.* de antes saíram no plano 28.
  project.set-color fica no app
  (`../../app/WorkColors.swift`).
- O app (`../../app/ProjectsWiring.swift`) cria as abas de cada projeto, reabre os documentos
  salvos e devolve a pasta do workspace quando o app abre sem pasta; o daemon do terminal mantém o
  nome que tinha com os spaces (do caminho do spaces.json), para religar as sessões.
- Status: planos 27, 34, 36 e 38 no código. Os projetos aparecem na barra lateral da feature
  sidebar (ADR 0039) e, na janela estreita, na faixa.

## Como validar
- `make macos-test` passa: a memória desligada salva, avisada, mantida com o projeto fechado e lida
  de um arquivo de antes; o briefing da sessão fechado no detalhe e aberto no clique; o visual do projeto (nome, cor, imagem quadrada e pequena, emoji; salvo e
  de volta; a imagem trocada sai), primeira abertura, salvar e restaurar igual, arquivo corrompido, abrir
  pasta (nova e de um projeto que existe), próximo, renomear, fechar, a migração do spaces.json e o
  repositório de uma worktree.
- No app: `CADEX_PROJECTS_FILE=<arquivo de teste> CADEX_BACKGROUND=1`, abrir um projeto, dividir,
  sair e abrir de novo e conferir as abas, a divisão e o projeto ativo.
