# sidebar

## Para que serve
A barra lateral: à esquerda do centro, para onde vou e quem precisa de mim. Duas vistas com nome, **Trabalho** (os projetos e os terminais de cada um, antes o main e as
tarefas) e **Arquivos** (a árvore do lugar, com Mudanças discreta no fim)
(`../adr/0039-sidebar-with-work-and-files.md`, plano 38; a estrutura desenhada em
`../design/sidebar/6-estrutura-ideal.html` e a cara da lista na opção B de
`../design/sidebar/7-cada-linha-conta.html`, escolhida pelo dono em 2026-12-23; tokens
components.workSidebar em `../design/work-frame/tokens.json`). Os terminais ficam só nas abas de cima (`tabs.md`); onde se
está fica no lugar, no começo da barra de cima. Ela tomou o lugar do trilho e da coluna lateral
(`../adr/0038-rail-and-side-column.md`); do trilho ficou só a faixa da janela estreita.

## Comportamento
- **Mostrar e esconder:** ⌘B (view.toggle-sidebar) e o botão da barra lateral, o primeiro da barra
  de cima, aceso com ela aberta. Aberta ou fechada, volta assim ao reabrir. sidebar.show (⇧⌘J) só
  abre.
- **A barra de cima fica:** fechar a barra lateral (⌘B, salva fechada, janela estreita) não mexe na
  barra de cima, sempre à vista com os botões da janela. Um preview web abrindo fecha a lateral, sem
  gravar a escolha (o dono, 2026-11-24). De 2026-11-22 à 3.1.15 a barra de cima subia junto; o dono
  desistiu em 2026-12-03 ("vamos voltar a manter a topbar visivel sempre").
- **Largura:** 248 pt; arrastar a borda direita muda (de 240 a 640 pt, deixando ao centro pelo menos
  320) e fica salva.
- **Pedidos (permissão, pergunta) de um agente:** a linha do terminal dele e a do projeto dizem que
  espera, e a marca da borda diz quem espera fora da vista. O cartão âmbar "Precisa de você" que
  ficava no topo saiu na 3.1: aparecia e sumia em cima dos projetos (o dono, 2026-11-20). Ir ao
  agente que espera é agents.go-to-request; a lista com o feed, agents.show-attention.
- **O seletor "Trabalho | Arquivos"**, na largura toda, com palavras: Trabalho (sidebar.show-work,
  ⇧⌘1) é o padrão, Arquivos (sidebar.show-files, ⇧⌘2) o segundo; ⌘E (sidebar.switch-view) alterna
  os dois. A barra desliza ao abrir e fechar (⌘B) e se fecha sozinha quando um preview web abre.
- **Trabalho:** em cima da lista, "Projetos" e, à direita, o botão **Quadro** (view.board; aceso com o
  quadro aberto). Por projeto, uma linha de 34 pt com o avatar (a imagem, senão o emoji, senão duas
  letras sobre a cor do projeto, claras ou escuras, a que se lê melhor nela) e o nome.
  - Sob o ponteiro, à direita: a página do projeto e a seta (dobra e desdobra; aberto ou fechado fica
    no arquivo dos projetos). Para o VoiceOver, os dois são ações da linha.
  - Dobrado, um nó por terminal à direita, na ordem deles, com o estado de cada um; acima de 6, os 6
    que mais importam (espera, falhou, trabalha, terminou). Agente esperando é o nó âmbar.
  - Sem terminal, o nome apagado e o avatar mais fraco, sem texto (o VoiceOver diz "nada aberto"); sob
    o ponteiro, um "+": o clique na linha abre um terminal.
  - Desdobrado, embaixo dele: um item por terminal aberto no projeto (o nome que a aba usa: o agente,
    o comando que roda ou a pasta). O **estado é um nó no fio** que desce do avatar; terminal sem
    agente é um ponto. Nada fica à direita do nome. O de uma tarefa vem com o nome dela antes
    ("kite-fix · Claude"), e o clique direito nele dá o menu da tarefa (ir à aba, revisar, status,
    comentário, remover). O aceso é o terminal com foco; o clique vai a ele. Até 2026-11-20 eram o main
    (o nome do branch e quantos terminais) e as tarefas; o dono queria ver os terminais.
  - **A segunda linha** diz o que o agente faz agora (a frase é a dele), o que pede ("Quer rodar
    make check", no texto forte), ou há quanto tempo terminou, falhou ou está parado ("Terminou há
    4m"). Sem frase, só o estado ("Trabalhando"): com agente há sempre segunda linha, e a lista não pula
    quando a frase chega. O Cadex não inventa frase; terminal sem agente é uma linha só.
  - **O nome e a segunda linha são sempre uma linha cada**, em qualquer largura, estado, idioma, zoom
    ou fonte (o dono, 2026-12-23: "a segunda linha não pode quebrar de jeito nenhum"). Quebra de linha
    no texto do agente vira espaço; o que não cabe termina em "…" e o texto inteiro fica na dica do
    mouse e no VoiceOver. A altura é 28 pt sem segunda linha e 44 com ela, nunca pelo texto.
  - **Sair antes da hora:** uma linha que o app deixa sair (hoje, a sessão do robô que acabou, `bots.md`)
    tem um ✕ sob o ponteiro e sai puxada para a esquerda: com o mouse ou dois dedos, ao soltar depois de
    64 pt (antes disso ela volta); com a roda lateral de um mouse, ao chegar lá. O mesmo giro da roda não
    leva a linha de baixo, e rolar para cima e para baixo continua sendo da lista.
  - **As páginas do agente** (`preview.md`, Escondida; o dono, 2026-12-28), uma linha cada embaixo do
    terminal dele, só escondidas ou abertas inteiras daqui (a que está no preview ao lado já se vê): o globo, azul com o agente mexendo nela, o nome que ele deu e o endereço. O clique
    abre a página inteira no centro, sem aba na barra de cima, e a linha fica acesa; outro clique, ou
    ir a outro lugar, a esconde. O ponteiro parado mostra uma imagem dela; o ✕ fecha.
  - **Negrito** é "terminou e você não viu"; olhar o terminal tira.
  - A escolha, o ponteiro e o fio são a cor do texto bem fina sobre o fundo: valem em tema claro e na
    janela translúcida, onde o fundo sólido virava um bloco escuro.
  - O clique no nome vai ao último lugar usado no projeto (sem terminal, abre um na pasta dele; uma
    página no centro dá lugar aos terminais); num item, põe as abas dele em cima (`tabs.md`).
  - O clique direito num projeto: New Terminal, New Task…, Edit Name and Image…, Pin ou Unpin,
    Project Settings…, Show in Finder, Copy Path, Close Terminals e Remove from the Sidebar (fecha e
    solta; nada do disco sai). Cada um é um comando que age naquele projeto. Soltar uma imagem na
    linha a faz a imagem do projeto, como nos quadrados da faixa. Numa tarefa, o menu
    dela (o estado, revisar, remover…), o mesmo do quadro.
  - **Ordem:** os fixados primeiro, na ordem do dono, depois os abertos não fixados. Arrastar a
    linha de um projeto muda a ordem ao soltar (sem deslizar ao vivo); fica no arquivo dos projetos.
  - "Novo projeto…" no fim abre a folha de projeto novo (project.create): a pasta, o nome, a imagem
    ou o emoji e a cor; o projeto criado nasce fixado.
  - **A marca da borda:** um projeto dobrado com pedido, rolado para fora da vista da lista, aparece
    numa marca na borda do lado em que está ("▼ cadex · 1 pedido abaixo"); o clique rola até ele.
- **Arquivos:** o cabeçalho em palavras (numa tarefa, "tarefa de cadex · contra main"; no main, o
  nome e o caminho), a árvore do lugar (o explorer, `explorer.md`, com a linha dele de ações; detalhes
  em `inspector.md`) e, no fim, "N mudanças · ver" quando há arquivo mudado. O clique mostra
  **Mudanças** na própria barra (o painel do git, `source-control.md`, com Commit e Abrir PR); ⇧⌘G
  (git.show) e o projeto · branch da barra de baixo também. Para voltar à árvore, Arquivos no
  seletor, ⌃⌘1 ou o Esc com o foco na barra (com o foco num terminal, o Esc é dele).
- **Sem pé** (até 2026-12-23 ele tinha Quadro, Automações, Máquinas e Memória): o Quadro está ao lado de
  "Projetos"; Memória (memory.show-panel) e Automações (orchestration.show-automations), no menu do
  lugar (`tabs.md`); Máquinas, em remote.show e nos cartões SSH e Tailnet da barra de baixo
  (`status-bar.md`; os dois itens vêm desligados por padrão). Todas continuam no ⌘K.
- **Com a página Memória aberta** (plano 40 C): a barra troca o conteúdo, sem segunda coluna. "‹ Trabalho" no lugar do seletor (sidebar.show-work; o Esc com o foco na barra
  faz o mesmo; o centro continua na página), com "ai-memory 3.5.0" à direita; as seções do painel no
  lugar da lista (a busca e os três grupos, `memory.md`). Fechar a aba da página volta a barra ao
  Trabalho.
- **Terminais sem projeto:** os da pasta pessoal não viram projeto na lista; enquanto se está neles,
  nenhum lugar fica aceso (`tabs.md`, abas sem projeto).
- **Com a barra fechada,** quem espera aparece na pílula da barra de cima ("checkout-copy precisa
  de você", ou "2 precisam de você"); o clique leva ao agente que espera (agents.go-to-request).
- **O quadro** e as páginas no centro mantêm a barra lateral (o quadro a fechava até 2026-11-20).
- A barra não lê nada a cada tecla: muda com os avisos que já existem (estado dos agentes pelos
  hooks, pedidos abertos ou respondidos, abas abertas ou fechadas, projetos editados). Cada linha é
  atualizada no lugar: a rolagem, o realce do ponteiro e o anel que gira ficam, e texto igual não
  redesenha. O "há 4m" anda com o relógio de 1 minuto do modelo do trabalho, um só; com a barra
  fechada ou em Arquivos, a lista não desenha nada e pega o mais novo ao aparecer.
- Toda ação da barra é comando e está no ⌘K (ADR 0005): as vistas, trocar de projeto (⇧⌘S), ir ao
  pedido, fixar, editar, criar, o quadro, as automações, as máquinas. sidebar.find (⌘K) e o ⌘J acham
  qualquer projeto, tarefa ou terminal pelo nome.

### Janela estreita (abaixo de 1000 pt)
- A barra lateral vira a faixa de 56 pt: no topo, a caixa âmbar com o número de pedidos (o clique
  roda agents.go-to-request); os quadrados dos projetos (a imagem, o emoji ou a letra sobre a cor,
  o halo no escolhido, a peça de estado, o ponto com terminal aberto); no pé, Arquivos
  (sidebar.show-files) e Quadro. As tarefas ficam no menu do lugar.
- Num quadrado: o clique escolhe o projeto, o clique direito traz o menu do projeto, arrastar muda a
  ordem, e soltar uma imagem a faz a imagem do projeto.
- Ficar estreita fecha a barra lateral; alargar a devolve na vista em que estava (se o dono não a
  abriu ou fechou no meio).
- Aberta à mão na janela estreita (⌘B, Arquivos da faixa), ela fica por cima do centro, ao lado da
  faixa, e o Esc a fecha. Com a janela translúcida, ela tem por baixo o mesmo fosco e a mesma tinta
  da janela: os fundos dela são quase transparentes, e o terminal aparecia através (o dono,
  2026-11-24).

## Estados
- **Nada aberto** (nenhum projeto): a barra mostra "Recentes", com o Quadro ao lado, e a cara de cada projeto (o avatar,
  o nome e há quanto tempo foi usado: "4m", "1d"), "Novo projeto…" (project.create) e "Abrir
  pasta…" (project.new) com o atalho que o keymap dá a ele (⌃⌘N por padrão), sem o seletor de
  vistas. O clique num recente o abre com as abas que tinha. O centro mostra a tela de início
  (`home.md`), que não fecha a barra.
- **Projeto fixado sem terminal:** a linha fica, apagada; o clique abre um terminal.
- **Nenhum pedido aberto:** sem pílula, sem caixa âmbar na faixa.

## Casos de borda
- Muitos projetos: a lista rola; o seletor e o título ficam no lugar, e a marca da borda diz
  quem espera fora da vista.
- Nome sem letra nem número: o avatar mostra "•".
- Imagem que some do disco: o avatar volta ao emoji ou às letras.
- Recente cuja pasta sumiu: não aparece na lista.

## Critérios de aceite
- [x] A lista de projetos com o avatar, a seta, os terminais com o fio guia, o terminal com foco aceso,
  escolher outro projeto, arrastar e salvar a ordem (conferido no app, plano 38 B).
- [x] O nome e a segunda linha em uma linha só, de 240 a 640 pt, nos cinco estados, em inglês e
  português, no zoom de 0,8 a 1,5, compacto e com fonte maior, com 300 caracteres, com quebra de linha
  e com uma palavra sem espaço (no teste; no app, com um agente falso de 300 caracteres).
- [x] A frase que muda mantém a linha, a rolagem e o realce do ponteiro (no teste).
- [x] A pílula com a barra fechada (a fila no topo saiu na 3.1) (conferido no app com um pedido
  falso, CADEX_PERF_REQUEST).
- [ ] A marca da borda com um agente de verdade esperando num projeto fora da vista (só no teste).
- [x] Arquivos com o cabeçalho, a contagem e "ver" abrindo Mudanças (conferido num repositório com
  dois arquivos mudados).
- [x] O Esc voltando de Mudanças para a árvore, com o foco na barra (com o foco num terminal, o Esc
  é dele).
- [x] Abaixo de 1000 pt a faixa no lugar da barra; alargar a devolve; nada aberto com os recentes
  (conferido no app nas três situações).
- [x] Soltar uma imagem num projeto da lista (no teste; os quadrados da faixa também).
