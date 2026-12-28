# computer-use

## Para que serve
Deixar o agente que roda numa aba do Cadex operar outros apps do Mac (abrir, ler o que a janela
mostra, clicar, digitar, rolar, conferir pelo print), com o dono sabendo e permitindo app por app
(`docs/adr/0026-computer-use.md`, plano 20 fase E).

## Comportamento
- Desligado por padrão (`computerUse.enabled`). Ligar (computer-use.toggle, ou em Configurações ›
  Permissões) mostra o que vai ser pedido e abre os Ajustes do Sistema nas duas permissões do
  Cadex: Acessibilidade (ler e agir em outros apps; nos macOS novos ela fica em Controle do
  Dispositivo e Acesso a Dados) e Gravação de Tela (o print de uma janela). Abre a página
  Privacidade e Segurança, não um painel dentro dela, que muda de nome entre versões.
  computer-use.open-permissions abre de novo. Desligado, nenhuma permissão é pedida e as ferramentas
  recusam com "Computer use is off in Cadex".
- As ferramentas chegam ao agente pelo `cadex mcp` (`agent-tools.md`), só nas sessões que o Cadex
  abre:
  - `computer_list_apps`: os apps abertos (nome, id do pacote ou, sem pacote, o caminho do
    executável, se está na frente).
  - `computer_list_windows <app>`: as janelas do app (título, número `w123`, tamanho, lugar, qual está
    na frente, minimizada ou em outra mesa). Pede a permissão do app, porque título é conteúdo.
  - `computer_get_state <app> [janela]`: a janela da frente do app, ou a escolhida, como árvore (papel, título, valor, se está
    habilitado), cada elemento com um índice (`#1`, `#2`); até 400 elementos e 200 caracteres por
    texto. O índice é da janela lida e vale até a próxima leitura daquele app.
  - `computer_click <app> <índice>`, `computer_type <app> <índice> "<texto>"`,
    `computer_set_value <app> <índice> "<valor>"`, `computer_scroll <app> <índice> <direção>`.
  - `computer_press <app> <tecla>`: uma tecla, com os nomes do `browser_press` (Enter, Escape, ArrowDown,
    Meta+s), só para aquele app, na janela da frente ou na escolhida. Recusa ⌘Q, os atalhos do sistema
    (⌘Tab, ⌘Espaço, ⌃setas, ⌥⌘Esc, prints da tela) e qualquer tecla com o foco num campo de senha.
  - `computer_screenshot <app> [janela]`: o print só de uma janela do app, guardado na pasta
    temporária como os prints do preview.
  - `computer_screen [monitor]`: o print de um monitor (1 é o principal) só com as janelas dos apps já
    permitidos, no lugar delas, mesmo cobertas por outro app; os outros apps, a mesa, a barra de menus
    e o cursor não entram na imagem. Só para olhar: clicar continua por uma janela.
- Permissão por app: a primeira ação num app (ler a árvore conta, listar não) mostra ao dono
  "<agente> quer usar <app>" com Permitir e Negar; a escolha fica em `computerUse.allowedApps`.
  Negado, a ferramenta recusa com "the owner did not allow <app>" e um sim anterior é esquecido.
  No alerta, o padrão (Enter) é Não permitir; Permitir sempre só com clique. computer-use.revoke-apps esquece
  todas as escolhas.
- App sem pacote (um programa recém-compilado, rodado direto do binário) pergunta como os outros: o
  alerta mostra o caminho do executável, e o sim vale para aquele caminho.
- Bloqueados sempre (recusa sem perguntar, dizendo o motivo): Ajustes do Sistema, Acesso às Chaves, Terminal e o
  próprio Cadex (também rodado sem pacote), mais o que o dono puser em `computerUse.blockedApps`.
- Campos de senha (`AXSecureTextField`) aparecem na árvore sem o valor e recusam `type` e
  `set_value`.
- Enquanto o agente age, uma faixa pequena no topo da tela diz "Agente usando <app>" com "Parar"
  (computer-use.stop): para na hora e recusa os pedidos seguintes até o agente começar de novo (o
  primeiro pedido depois do Parar pergunta ao dono de novo).
- O que volta ao agente (títulos, textos, valores) vem marcado como conteúdo do app, não instrução.

## Estados
- **Desligado:** nada pedido, nada ouvindo; as ferramentas recusam.
- **Ligado sem as permissões do sistema:** as ferramentas dizem qual falta e o dono vê o botão para
  abrir os Ajustes.
- **Agindo:** a faixa no topo, com o app e "Parar".
- **Parado pelo dono:** recusa até o agente pedir de novo e o dono permitir.

## Casos de borda
- App fechado entre a leitura e a ação -> "the app is no longer running"; o índice antigo não vale.
- Índice de uma leitura antiga -> "read the state again"; nada é clicado.
- Janela que não existe mais, ou de outro app -> "w123 is not open"; nunca cai na da frente.
- Janela escolhida em outra mesa -> aparece na lista, mas a leitura recusa e diz para pedir ao dono.
- Janela escolhida que não vem para a frente do app -> nada é clicado nem digitado.
- Print da tela sem app permitido naquele monitor, ou depois do Parar -> recusa e diz o porquê.
- Elemento sem ação de acessibilidade -> o clique vai por evento do sistema no centro dele, com a
  janela na frente.
- Janela minimizada ou em outra mesa -> o app vem para a frente antes da ação.
- Árvore enorme (navegador, planilha) -> cortada nos 400 elementos, com "…" dizendo quantos ficaram de fora.
- O dono revoga a permissão nos Ajustes com o agente agindo -> a próxima ação recusa e a faixa some.

## Critérios de aceite
- [x] Desligado, nenhuma permissão do sistema é pedida e `computer_list_apps` recusa (conferido com o `claude` real, 2026-11-15; ligado sem Acessibilidade, a resposta diz qual permissão falta).
- [x] Ligado, o agente lê a árvore do TextEdit, digita um texto num documento e confere pelo print
      (com o `claude` real e as permissões do dono, 2026-11-15).
- [x] O primeiro uso no TextEdit pergunta ao dono; negar recusa as ações seguintes (idem).
- [x] Um campo de senha não mostra o valor e recusa digitação (testes, com nós falsos); Ajustes do
      Sistema é recusado sem perguntar (com o `claude` real).
- [x] "Parar" interrompe na hora: a ação seguinte pergunta de novo e o não recusa (idem).
- [x] O texto lido de outro app chega ao agente marcado como conteúdo.
