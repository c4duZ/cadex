# 0040 — A barra de cima na tela cheia do sistema, como a do Chrome

Data: 2026-11-30 · Status: aceita (o dono, 2026-11-30, depois de testar: "Assim funciona [...] eu
prefiro ficar assim, mas, se tiver como tirar, melhor")

## Contexto
O dono quer na tela cheia a barra de cima como a do Chrome: com os botões da janela no começo dela,
sempre à vista, e descendo junto com a barra de menus quando o ponteiro chega ao topo; recolhida pelo
⌘B, ela só aparece junto com a barra de menus. E a tela cheia tem de ser a do sistema, num Space só
dela: a do Cadex, que cobre a tela no Space da mesa, não serve ("ela tá na tela cheia no desktop.
Essa porra não serve").

Na tela cheia do sistema o macOS põe a área de título da janela numa janela dele
(NSToolbarFullScreenWindow), por cima do app. Pôr a barra dentro dessa área (acessórios da linha de
título, como o Chrome fazia antes) foi tentado um dia inteiro e não fechou: uma faixa escura de 36 pt,
a barra de ferramentas do macOS cobrindo a barra, mudanças que só valiam no próximo ciclo do menu.

## Decisão
O mesmo caminho da tela cheia nova do Chromium (lida, não copiada; `docs/adr/0004-clean-rewrite.md`),
provado num protótipo antes de entrar no app (`apps/macos/app/WorkspaceFullScreenRow.swift`):
- a barra fica na janela do Cadex, como fora da tela cheia;
- depois da transição, a janela de título do macOS fica transparente (API privada do contêiner da
  linha de título) e só os três botões dela aparecem, por cima do começo da barra;
- a barra segue o lugar da linha de título a cada movimento dela, então desce e sobe com a barra de
  menus numa peça só;
- a camada "NSOpaqueBackstop", que o macOS põe atrás da linha numa janela não opaca (a do vidro do
  Cadex), é escondida: era a faixa escura sobre a barra;
- a janela de título ignora o mouse fora dos três botões, porque cobre a barra e engolia os cliques;
- a moldura da janela (`apps/macos/app/CadexWindowFrame.swift`) dá a altura da linha (44 pt), centra
  os botões nela e os mantém à vista com a barra aberta.

Tudo isso depende de métodos internos do AppKit, procurados antes de usados: num macOS que os mude, a
tela cheia volta ao comportamento do sistema, com a linha de título dele, e nada mais quebra.

## O que fica como está (aceito pelo dono)
- Ao entrar na tela cheia, durante a animação, as duas linhas (a do macOS e a barra) piscam antes de
  a do macOS ficar transparente: a transparência só pode ser ligada depois da transição, ou o macOS
  põe no lugar uma janela opaca.
- Com o ⌘B na tela cheia, a linha do macOS só era recolhida no próximo ciclo da barra de menus.
  Desde 2026-12-03 a barra de cima não recolhe mais com o ⌘B nem com o preview (o dono: "desisti.
  vamos voltar a manter a topbar visivel sempre?"), e isso deixou de acontecer.

Se houver como tirar os dois, melhor; se não, fica assim.

## Consequências
- Testar a descida com a barra de menus exige o mouse de verdade: nem o ponteiro movido por programa
  nem `NSMenu.setMenuBarVisible` fazem o macOS revelá-la na tela cheia.
- Uma instância de teste da tela cheia usa arquivos próprios (projetos, sessões, sockets), para não
  abrir os terminais do dono.
