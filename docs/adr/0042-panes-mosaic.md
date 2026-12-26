# 0042 — Painéis em mosaico: ⌘D refaz a aba, ⌘ + seta muda o foco

Data: 2026-12-06 · Status: aceita (o dono, 2026-12-06: "tudo como na spec e entra agora")

## Contexto
O dono trouxe a spec de um app macOS com painéis que se organizam sozinhos, como um gerenciador de
janelas em mosaico (Hyprland, yabai, Omarchy), escrita a partir de uso. O Cadex já tinha a árvore
de painéis, dividir e fechar com reequilíbrio, maximizar, arrastar o vão e o cabeçalho. Faltavam o
layout automático, a troca de lugar pelo teclado, o visual de janelas soltas e o ajuste por arquivo.

## Decisão
- ⌘D (pane.split-auto) põe o terminal novo logo depois do painel com foco e refaz a aba num mosaico
  mestre-pilha, a partir da ordem dos painéis. Dividir o painel com foco de novo e de novo (espiral)
  acabava num canto pequeno demais. "Dividir à direita" fica na paleta, sem atalho; ⌘⇧D continua.
- ⌘ + seta (pane.focus-*) passa o foco ao vizinho; antes era ⌥⌘ + seta, que agora troca o painel de
  lugar (pane.move-*). Sem vizinho, o comando fica indisponível e a tecla segue para o painel: ⌘← e
  ⌘→ continuam início e fim de linha. ⌘↑ e ⌘↓ já eram terminal.scroll-top e scroll-bottom: um
  atalho passa a ter uma sequência de comandos (`Command.sharesShortcut`, `Keymap.fallbacks`), e o
  primeiro disponível roda.
- O visual da spec: 10 pt entre as caixas e em volta, uma linha fina na cor de destaque no painel
  com foco (1,5 pt a 55%), os outros a 78% (88% desde 2026-12-26, `docs/adr/0053-text-on-glass.md`); o halo do mockup de 2026-11-17 sai, e o modo "glow"
  continua. A linha a 100% gritava.
- O mosaico é o padrão, e `terminal.newPane` "beside" (Configurações › Terminal) volta ao ⌘D que
  divide sempre à direita, com ⇧⌘D para baixo (o dono, 2026-12-06: cada um escolhe).
- Os números ficam em `layout.json`, ao lado do settings.json, como a spec pede, relido quando muda;
  `layout.default.json` mostra o padrão, só leitura.
- As caixas deslizam numa mola; o terminal recebe o tamanho final uma vez só.

## Consequências
- Quem usava ⌘D para dividir à direita ganha o mosaico; com dois painéis o resultado é o mesmo.
- Quem usava ⌥⌘ + seta para mudar o foco agora troca os painéis de lugar.
- Um atalho padrão pode ser repetido só por um comando que declara `sharesShortcut`; o teste de
  atalhos continua recusando os outros.
- `gapsShowDesktop` tira o desfoque do servidor de janelas (ele cobre a janela inteira) e o vidro da
  área dos painéis; o resto da janela fica com o vidro do sistema.
