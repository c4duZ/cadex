# command-palette

## Para que serve
Fazer tudo pelo teclado a partir de um atalho só. O ⌘K abre uma busca que acha e executa qualquer
ação do app (ADR 0005). Quando existirem, acha também abas, projetos e arquivos.

## Comportamento

### Comandos
- Toda ação do app é um comando: um id estável em inglês (ex.: `tab.new`, `pane.split-right`), um
  título em português, palavras-chave para a busca e uma condição de disponibilidade.
- Menus, atalhos e botões só disparam comandos pelo id. Uma ação que não está no registro não
  existe.
- O menu da aplicação é montado a partir dos comandos, com o atalho de cada um ao lado.

### Paleta
- ⌘K abre a paleta de qualquer lugar do app, inclusive com o foco no terminal. Nada é enviado ao
  shell.
- A paleta aparece no topo da janela, centralizada: um campo de busca e a lista de resultados
  embaixo. Abre na hora, sem animação perceptível.
- Com o campo vazio, lista em seções com título. Primeiro "Abrir", as formas de abrir coisas ao
  lado do terminal, uma forma de cada coisa: Terminal (⌘T), Agente… (⇧⌘A), Nova tarefa… (⌘N),
  Arquivo… (⌘P), Preview web (⇧⌘P). Ao lado, abaixo, em nova aba e nova janela se acham pelo nome (o
  dono, 2026-11-18: sete formas de abrir antes de qualquer coisa, e nenhuma de agente). O "+" das
  abas: Terminal, Agente…, Sessão sem memória (plano 35 I), Tarefa…, Corrida…, uma linha, Arquivo… e Preview web, em nova aba; o "+"
  do painel: só o que abre ao lado (Terminal ao lado, abaixo, Preview web ao lado), sem maximizar e
  fechar, que são botões do cabeçalho. O grafo do git saiu daqui e dos menus "+" (o dono, 2026-10-22);
  continua no ⌘K pelo nome. Depois "Recentes" e uma seção por área (Abas, Painéis, Arquivos,
  Busca, Editor, Terminal, Git, Web e mídia, Projetos e tarefas, Editar, Cadex), cada uma em ordem alfabética.
  O dono sentiu falta das seções e de ter as aberturas primeiro (2026-10-19).
- Comando que não pode rodar agora não aparece, nem na lista nem na busca (o dono, 2026-10-19:
  "então pra que mostrar?"). O menu da aplicação continua com ele apagado.
- O que pode rodar é conferido uma vez, ao abrir a paleta, e não a cada letra; essa resposta não abre
  processo nenhum (o dono, 2026-12-25: a busca travava; eram uns 100 ms por letra, quatro `git` novos em
  cada uma). A lista troca o conteúdo das linhas que já estão na tela.
- Digitar filtra por busca aproximada (fuzzy) no título e nas palavras-chave: "na" acha "Nova aba".
  As letras que casaram aparecem em negrito.
- Digitando, a lista é uma só, pela qualidade da busca.
- Cada linha mostra o ícone da área, o título e, à direita, o atalho do comando desenhado como
  teclas (⇧ ⌘ D), se houver.
- Prefixos no começo do campo trocam a lista sem sair da paleta: `>` comandos, `/` arquivos, `#`
  texto nos arquivos, `@` abas e projetos. O ícone à esquerda do campo mostra a lista da vez.
- Um rodapé mostra as teclas que valem na lista (↩ executar, ↑↓ mover, esc fechar); com o campo
  vazio, também os prefixos.
- Visual com a cara do Cadex: as cores do tema (painel, borda, texto, destaque), cantos de 14 pt,
  a linha selecionada num retângulo arredondado.
- ↑ e ↓ movem a seleção; Enter executa o comando selecionado e fecha a paleta; Esc ou clicar fora
  fecha sem executar. Clicar numa linha executa.
- ⌘K com a paleta aberta fecha a paleta.
- O "+" ao lado das abas abre um menu com as aberturas que saem da aba atual (terminal em nova aba,
  arquivo, preview web em nova aba, nova janela), cada uma com ícone e atalho. O que abre ao lado do
  painel (terminal ao lado e abaixo, preview web ao lado) fica no "+" do cabeçalho de cada painel
  (`tabs.md`), com maximizar e fechar o painel.

### Outras listas
- A mesma paleta mostra arquivos (⌘P) e texto nos arquivos (⌘⇧F), da feature search. O atalho de
  uma lista com ela aberta fecha a paleta; o de outra troca de lista, com o campo vazio.
- À direita do campo, uma nota curta da lista ("Indexando…", "12 resultados").
- Nas listas de arquivos, ↩ abre como a configuração "Abrir arquivos" diz, ⌥↩ abre ao lado e ⌘↩
  abre em nova aba; o rodapé mostra as três. Os arquivos têm o ícone do tipo, como na árvore.

## Estados
- **Vazio:** sem texto, lista recentes e todos os comandos.
- **Sem resultados:** "Nenhum comando encontrado".
- **Pronto:** a lista filtrada, primeiro resultado selecionado.

## Casos de borda
- Busca com acento ou maiúscula: "Divisao" acha "Dividir à direita"; acentos e caixa não importam.
- Comando que falha ao executar: a paleta já fechou; o erro aparece onde a ação aconteceria, não
  na paleta.
- Dois comandos com o mesmo título: os dois aparecem; o id decide qual executa.

## Critérios de aceite
- [x] Todo id usado por menu ou atalho existe no registro.
- [x] Todo comando registrado tem título e é achado pela busca do próprio título.
- [x] A busca "na" ordena "Nova aba" acima de "Abrir nova janela".
- [x] ⌘K com o foco no terminal abre a paleta e não envia nada ao shell.
- [x] Enter executa o comando selecionado; Esc fecha sem executar.
- [x] Comando indisponível não aparece na paleta.
- [x] Campo vazio: "Abrir" primeiro, depois recentes e as seções na ordem da spec.
- [ ] `/` acha arquivos, `#` texto, `@` abas e projetos, `>` volta aos comandos.
- [ ] ⌥↩ num arquivo abre ao lado; ⌘↩, em nova aba.

## ⌘J (plano 29)
- view.jump (⌘J) abre a mesma paleta, com 600 pt e sem o rodapé, para ir ao trabalho pelo que ele
  pede (mockup Switcher): "Jump to a task, or type to start one" e "⌘J" à direita; os grupos
  NEEDS YOU (pede permissão ou resposta, ou falhou), FINISHED (terminou, ou está em revisão) e
  WORKING, cada linha com o estado, o nome em negrito, "projeto · o que espera ou faz" e ⌘1…⌘9;
  as tarefas e os terminais com agente de todos os projetos da janela, e as sessões abertas fora do
  Cadex ("fora do Cadex"). Digitar filtra; o último item, depois de uma linha, é "+ New task in
  <projeto>… ⌘N", que com um texto que não achou nada abre a folha Nova tarefa com ele.
