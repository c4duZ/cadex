# settings

## Para que serve
Ajustar o Cadex num lugar só: a janela de configurações (⌘,) e o arquivo que guarda as escolhas.

## Comportamento
- ⌘, (ou o comando "Abrir configurações") abre a janela de configurações. Uma só, mesmo chamada
  de novo.
- Páginas, em abas no topo, cada uma com seções; cada opção diz o que muda (refeitas em
  2026-10-20: as explicações estavam mal montadas e o shell estava em Geral):
  - **General / Geral:** Idioma (`general.language`, "en" padrão ou "pt"; vale ao reabrir, e a
    troca oferece "Reabrir agora", com as abas e os projetos de volta; ver
    `../adr/0015-english-default-two-languages.md`). Arquivos: onde abrem, ao lado do painel com
    foco (padrão) ou em nova aba (`general.openFiles`), de que lado fica o arquivo aberto ao lado,
    com metade da aba (`tabs.documentSide`, direita por padrão), e como uma nota Markdown abre
    (`markdown.openAs`), e para onde vai o elemento escolhido no preview, o terminal do agente
    (padrão) ou a área de transferência (`preview.pickTarget`, ver `preview.md`), com print do
    elemento ou não (`preview.pickScreenshot`, ligado), e o tamanho em que a página abre
    (`preview.defaultSize`: "fit", o do painel, padrão; "phone", 390 × 844; "browser", 1920 × 1080), e a tela do tamanho navegador (`preview.browserSize`, `"1920x1080"`; qualquer
    `<largura>x<altura>` de 640x480 a 7680x4320, a janela oferece 1280x800 a 3840x2160), a do tamanho celular (`preview.phoneSize`, `"390x844"`, de 320x240 a 7680x4320); as duas também pelo clique direito nos botões da barra do preview. Árvore de arquivos: seguir o terminal (`explorer.followTerminal`) e
    mostrar os ocultos (`explorer.showHidden`). Agentes: hibernar os agentes parados
    (`agents.hibernateAfterMinutes`, 30 minutos; 0 desliga; ver `agents.md`). Os agentes podem usar o Cadex
    (`agentTools.enabled`) e o preview (`agentTools.browser`), os dois ligados (ver `agent-tools.md`), e outros apps do Mac
    (`computerUse.enabled`, desligado; com `computerUse.allowedApps` e `computerUse.blockedApps`, ver
    `computer-use.md`). Revisão: as linhas de contexto em volta de cada mudança
    (`git.reviewContextLines`, 3), quebrar as linhas (`git.reviewWrap`) e mostrar os espaços
    (`git.reviewShowWhitespace`), os dois desligados, e marcar as linhas que os agentes escrevem
    (`review.authorship`, ligado; ver `review.md`). Memória: a memória do projeto (`memory.enabled`,
    ligada) e compartilhá-la entre as contas (`memory.shareAcrossAccounts`, ligada; desligada, cada
    conta tem a sua; ver `memory.md`), a consolidação na sessão (`memory.consolidateInSession`,
    ligada) e o marco do contexto (`memory.consolidateAtContext`, 70%, de 10 a 95); o agente de
    memória de fundo (`memory.backgroundAgent`, desligado), o teto dele por dia
    (`memory.dailyBudgetUsd`, 0 é sem teto e é o padrão, até 20) e se as propostas esperam aprovação
    (`memory.requireApproval`, ligada). Tarefas: a pasta das tarefas (`worktrees.root`, vazio é ao lado de cada repositório; ver
    `worktrees.md`). Manter acordado: como liga e desliga, o modo
    (`power.mode`), manter a tela acesa, ligar ao abrir (`power.onAtLaunch`) e a tampa fechada
    explicada à parte (ver `power.md`). Numa página própria ficou demais (o dono, 2026-10-20).
  - **Terminal:** Shell (o programa, vazio usa o do usuário; as notificações dos programas,
    `terminal.programNotifications`; manter os terminais quando o Cadex fecha,
    `terminal.keepSessions`, desligado por padrão, ver `terminal.md`; o terminal novo com ⌘D,
    `terminal.newPane`, mosaico ou ao lado, ver `tabs.md`; perguntar antes de fechar um programa rodando; perguntar antes
    de colar várias linhas). Texto e cursor (fonte, tamanho, cursor,
    piscando). Histórico e teclado (linhas, Option esquerdo como Meta, copiar ao selecionar).
  - **Themes / Temas:** modo claro ou escuro, o tema, a opacidade da janela, a vibrância e a imagem de fundo.
  - **Shortcuts / Atalhos:** a lista de comandos com o atalho de cada um, editável, com aviso de
    conflito.
  - **About / Sobre:** o ícone, a versão e uma linha sobre o Cadex; a atualização (atualizado, procurando, versão nova, baixando, pronta para reabrir, falhou) com o botão que cabe (Procurar atualizações, Instalar e reabrir, Reabrir, Tentar de novo); os links Novidades desta versão, Reportar um problema, Código no GitHub, Licença MIT e Componentes de terceiros. Cada botão e link é um comando. Os créditos ficam no NOTICE.
- Toda mudança vale na hora, em todas as janelas, sem botão de salvar.
- As escolhas ficam num arquivo só, `settings.json` em Application Support/Cadex, que o usuário
  também pode editar à mão. Os atalhos personalizados moram nele, na seção `shortcuts`.
- Editar o arquivo com o Cadex aberto também vale na hora.
- Um agente configura o Cadex editando o arquivo: a referência de cada chave, com o tipo, o padrão e
  os limites, está em `../guides/settings.md` e chega à sessão por `cadex skills get settings` (o
  dono, 2026-11-22).

- Plano 15: Temas ganha escuro e claro, cor de destaque, alto contraste e painéis sem foco;
  Terminal ganha a seção Leitura (contraste mínimo, altura de linha, espaçamento, ligaduras,
  recursos da fonte); Geral ganha Interface (zoom, densidade, fonte e tamanho da interface:
  appearance.uiZoom, appearance.density, appearance.uiFont, appearance.uiFontSize), que valem ao
  reabrir o Cadex, como o idioma. settings.open-themes e settings.open-terminal abrem essas páginas
  pelo ⌘K.

### A janela organizada (plano 32)
- Uma lista de seções à esquerda (Geral, Aparência, Terminal, Arquivos e preview, Git e revisão,
  Agentes e contas, Notificações, Memória, Muitos agentes, Máquinas e SSH, Barra de status,
  Atalhos, Sobre), a seção aberta marcada, e a página à direita. Em cima da lista, a busca: cada
  linha de todas as seções que tem as palavras digitadas (no nome ou na explicação, sem ligar para
  maiúsculas e acentos) aparece sob o nome da seção; vazia, volta à seção aberta.
- A barra de status (os itens, arrastar entre Esquerda e Direita, ligar e desligar) e as contas
  (mostrar, esconder, a ordem) ficam aqui; o "Personalizar" da barra e o das contas abrem a seção.

## Estados
- **Sem arquivo:** valem os padrões; o arquivo nasce na primeira mudança.
- **Arquivo com erro:** valem os padrões para o que estiver errado; o aviso vai para o log e o resto
  do arquivo continua valendo.

## Casos de borda
- Tamanho de fonte fora de 8 a 32 pt: ajustado para o limite mais próximo.
- Histórico acima de 100 mil linhas: limitado a 100 mil (memória).
- Fonte que não existe no sistema: volta para SF Mono, com aviso no log.

## Critérios de aceite
- [x] Preferências salvas e relidas dão os mesmos valores.
- [x] Mudar o tamanho da fonte redesenha os terminais abertos com as novas métricas.
- [x] Um `settings.json` editado à mão com o app aberto vale na hora.
- [x] Um `settings.json` quebrado não impede o app de abrir.
- [x] Sem `general.openFiles` no arquivo, arquivos abrem ao lado; "tab" abre em nova aba.
