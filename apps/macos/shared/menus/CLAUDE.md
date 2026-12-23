# menus (compartilhado do app)

## O que eu quero
- Os menus que abrem por cima do app (clique direito, o "+" das abas, as pastas da barra de status)
  com a cara do ⌘K: cores do tema, ícones Phosphor, seleção arredondada e atalhos como teclas. O
  menu do sistema era translúcido e destoava do resto (o dono, 2026-10-20).

## O que eu não quero
- `NSMenu` em menu que abre pelo clique: só a barra de menus do macOS continua do sistema.
- Ação no menu que não seja um comando registrado ou uma escolha da própria lista (ADR 0005).

## Como eu quero
- `HoverHighlight.swift`: o fundo arredondado sob o ponteiro dos itens clicáveis da barra de status
  (status-bar, agents, ssh).
- `MenuEntry.swift`: uma linha (título, ícone ou imagem com a cor dela, o detalhe à direita, a seta
  de lista, atalho, ativa ou não, a ação; `isChosen`, o ✓ na ponta direita de quem é o atual entre as
  linhas com ícone ou imagem próprios; `imageSide`, uma imagem maior que os ícones, como o avatar), o título de um
  grupo (`caption`) ou separador; o desenho é o `.menu` da proposta aprovada em 2026-11-18 (300 pt, cantos de 12, linhas de 32, a escolhida azulada,
  o atalho numa tecla fina);
  `tidy` tira separadores sobrando; MenuStyle.current são as cores, que o app troca junto com o
  tema.
- `PopupMenu.swift`: `PopupMenu.show(_:at:in:)`, `show(_:below:)` (menu de botão) e `show(_:above:)`
  (barra de status, embaixo da janela); `MenuLayout`
  são as medidas e as setas, separadas do desenho para os testes.
- `PopupMenuPanel.swift`: a janela do menu, que nunca pega o teclado da janela de baixo, como o menu
  do sistema (pegar apagava o título e o cursor do terminal e dizia ao Claude Code que o foco saiu, a
  cada menu: o dono em 2026-12-15, "o clique está duro"), e a lista desenhada à mão.
  `PopupMenuEvents.swift`: monitores locais dão as setas, Return e Esc (um atalho com ⌘ fecha e
  segue; outra tecla fica no menu), acendem a linha sob o ponteiro, fecham no clique fora ou na
  troca de app, e o clique no botão que abriu o menu só fecha (reabria); aberto por um aperto
  (`openedByPress`), soltar sobre uma linha a escolhe. Ao escolher, a linha pisca e o menu esmaece
  (0,1 s e 0,15 s; na hora com Reduzir movimento), e a ação roda.
  `show(_:below:)` e `above:` alinham pela direita do botão quando o menu passaria da janela (ia para
  a borda da tela), escondem a dica do botão e o deixam aceso enquanto o menu está aberto
  (HoverHighlight.hold). Com a janela translúcida, a lista vai numa
  caixa com o vidro (Glass, de `../looks/`), como o popover do `AnchoredPanel.swift`. O cartão
  (`HoverCard.swift`) desenha o próprio fundo com a seta: sob o vidro, o fosco recortado no formato
  dele e a cor na opacidade de Glass.panelTint; com o desfoque forte também o fosco recortado, porque o desfoque da janela seria um quadrado em volta
  da seta e dos cantos (Glass.blursWindow).
- `PopupMenuAccessibility.swift`: cada linha da lista desenhada para o VoiceOver (o título, "escolhido"
  na do ✓, apertar roda a linha); antes o menu não dizia nada a ele (2026-12-23).
- `HoverTip.swift`: o nome de um botão de ícone, embaixo dele 0,2 s depois de o ponteiro chegar (o
  do sistema levava cerca de 1 s e tinha outra cara; o dono, 2026-10-20), nas cores dos menus. Some
  ao sair, no clique, numa tecla ou na rolagem. Uma linha tem 22 pt, como sempre; texto maior quebra
  em até 360 pt e cresce para baixo (os commits do histórico na barra lateral, 2026-10-21).
  `HoverTip.attach(_:to:)` troca o toolTip do sistema; numa view com `HoverCard`
  (`yieldToCard`) só o cartão aparece, a dica vira só o texto de acessibilidade (eram dois popovers
  no item da memória da barra de status, o dono, 2026-11-20);
  o toolTip fica só para textos longos de linhas (caminhos, datas).
- `HoverCard.swift` (`onOpenChange` avisa quando abre e fecha, para quem só lê com o cartão aberto, as máquinas da tailnet): o cartão sobre um item da barra de status (uso das contas, hosts SSH, portas),
  como popover (seta embaixo apontando o meio do item, a ponta encostada nele). Entra suave 0,18 s
  depois de o ponteiro parar no item (sobe 4 pt aparecendo, 0,15 s), ou na hora no clique; fica
  enquanto o ponteiro está no item, no cartão ou na faixa entre eles, e sai no instante em que não
  está em nenhum (some em 0,1 s). Aberto, olha o ponteiro 30 vezes por segundo; fechado, não custa
  nada. A primeira versão esperava avisos de saída com atrasos encadeados: piscava ao entrar e ficava
  quase 1 s ao sair (o dono, 2026-10-21). `refresh` troca o conteúdo no lugar, sem reabrir. Nas cores
  dos menus, nunca pega o teclado. `HoverRow`, a linha clicável dele, com fundo ao passar.
- `StatusCard.swift`: o conteúdo de todo cartão da barra de status (cabeçalho, número grande,
  barra em partes, legenda, seções de linhas clicáveis, nota, ações no pé que quebram a linha quando
  não cabem, e `.meter`, uma linha com a barra e uma nota num bloco só que acende inteiro), nos tokens da moldura;
  cada item só dá os blocos (`../../../../docs/spec/status-bar.md`, Os cartões). O `HoverCard` abre
  também embaixo do item (`below`, a seta em cima), para a conta da barra de título.
- `MenuTableView.swift`: tabela cujo clique direito abre o PopupMenu; `menuRow` é a linha clicada
  enquanto o menu está aberto e a ação roda (source control e histórico do git).
- Fontes e medidas de MenuLayout e da dica vêm de UILooks (`../looks/CLAUDE.md`).

## Como validar
- `make macos-test` passa: separadores, setas, medidas, atalhos, o ✓ (desenhado e dito) e a posição da dica.
