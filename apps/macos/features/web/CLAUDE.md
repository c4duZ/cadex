# web (app macOS)

## O que eu quero
- O Cadex Web: uma página que o app serve na tailnet e o telefone abre como um app, para ver os
  projetos e os terminais abertos, abrir terminal e Claude novos e usar o terminal sem app de
  terminal no telefone
  (`../../../../docs/spec/web.md`, `../../../../docs/adr/0043-cadex-web-on-the-tailnet.md`, plano
  `../../../../docs/plans/41-cadex-web.md`).

## O que eu não quero
- Escutar fora da tailnet ou aceitar aparelho de outro usuário: quem escuta é o `TailnetListener`
  da feature machines, ligado pelo app no 100.x deste Mac, com WhoIs.
- Importar a feature machines (ou outra): o app liga o listener e entrega cada conexão a `accept`.
- Framework, biblioteca ou emulador de terminal na página: HTML, CSS e JavaScript escritos do zero.
- Servir arquivo do disco por caminho: a página são os arquivos de uma lista fixa.
- Ação da página que não seja um comando registrado, rodado pelo id. A exceção é trocar a conta de
  um terminal (`account`), conferida contra a `home` que a página recebeu.

## Como eu quero
- `WebSocketWire.swift`: puro. A chave do aperto (`acceptKey`), os quadros do servidor (sem
  máscara) e os do telefone (sempre com máscara; sem ela, recusado), até 1 MB.
- `WebGzip.swift`: puro. Os arquivos de texto da página vão com gzip quando o telefone aceita (72 KB
  viraram 22 KB, 2026-12-15): o DEFLATE do sistema entre a cabeça e o CRC-32 do gzip.
- `WebHTTP.swift`: a cabeça do pedido, o upgrade em /ws, a resposta inteira. `sameOrigin`: o socket
  só abre para a própria página (a Origin igual ao Host), porque outra página aberta no telefone do
  dono também passaria pelo WhoIs.
- `WebConnection.swift`: um telefone conectado. Lê numa thread própria; qualquer thread manda
  (`send`, JSON). Um minuto calado (a página pinga a cada 20 s) e a conexão fecha.
- `WebServer.swift`: a porta de entrada (`shared`, porta 47102). `accept(fd)` serve a página
  (a lista fixa `files`) ou abre o WebSocket, manda `hello` (o nome do Mac, a `version` e o `page`, o hash dos arquivos da página: a página aberta que religa num Cadex com outros arquivos se recarrega) e
  responde o `ping`; o resto vai a `onMessage`. `broadcast` e `closeAll`.
- `WebHome.swift`: puro. A tela Projetos (projetos, terminais com o estado, a conta e se roda um
  Claude, quem espera você, as contas) e a mensagem `home` que a página desenha.
- `WebAccounts.swift`: as contas do Claude que a página oferece (`WebAccount`: id, nome, uso e as janelas
  da sessão e da semana com o reinício; nunca login, token ou e-mail) e `accountAnswer`, o `{type: "account", terminal, account, new, carry}` da página:
  só um terminal e uma conta que a última `home` mostrou, e `new` (continuar num terminal novo) e
  `carry: "briefing"` (conversa nova do briefing da memória, em vez da mesma) só num terminal com
  Claude; responde `switched` com o texto do aviso ou o erro, e `opened`, a chave do
  terminal novo.
- `WebRequests.swift`: o `{type: "request", action, id, option}` da página (ADR 0049): Permitir e
  Negar só num pedido de permissão com hook, uma opção só de uma pergunta, os dois só como a última
  `home` mostrou; o app responde pelo mesmo caminho do sino e do ⌘K (`respond`); a resposta é `answered`.
  `startAnswer`: o `{type: "start", project, account, text}` da folha Novo, só num projeto e numa conta
  que a última `home` mostrou, com palavras; o app abre o agente com o pedido (`start`); a resposta é
  `started`. Como a troca de conta, é conferido contra a `home`, não rodado como comando.
- `WebHomeMerge.swift`: puro. Os projetos de todas as janelas e da gaveta, um por pasta, e todo
  terminal que precisa de você sem cartão (`blocked`) em "Precisa de você" (plano 44 A).
- `WebPicture.swift`: a foto do projeto (PNG de 64 px) e o fundo borrado do Vidro (JPEG), como data
  URL, feitos uma vez por arquivo e mudança; nunca um caminho do disco.
- `WebTheme.swift`: puro. A mensagem `theme` (cores do Mac e o Vidro).
- `WebPublisher.swift`: manda a `home` a cada telefone que entra e, só com telefone conectado,
  confere a cada 1 s e manda quando mudou (a `theme` também). O `run` da página passa por `allowed`
  (project.new-terminal e project.new-claude); o resto é recusado. O `account` vai ao
  `accountAnswer` e dele ao `switchAccount` do app.
- `WebReading.swift`: a Leitura (plano 43 E): o telefone diz que terminal lê (`read`, `unread`); o
  app dá o caminho do log da conversa e um leitor (`Source`); vão as últimas 300 entradas, depois só
  as novas a cada 1 s, e tudo de novo quando a conversa muda (outro log). Lê também o registro de um
  subagente (`agentSource`, só por um id da lista) e manda a lista deles quando muda (`subagents`).
  `left`: o telefone que sai de um terminal (também no `WebMirror`) o marca como visto. Ler nunca muda o tamanho do
  terminal no Mac. A mensagem do campo (`prompt`) passa por `promptAnswer` em `WebRequests.swift`: só
  num terminal com Claude que a última `home` mostrou, até 64 KB; a resposta é `prompted`. O contrato
  das mensagens está em `../../../../docs/spec/web.md`, Mensagens.
- `WebScreen.swift`: puro. A tela de um terminal em linhas de trechos e a mensagem `screen`: inteira
  na primeira vez e quando o tamanho muda, depois só as linhas que mudaram.
- `WebMirror.swift`: o terminal que cada telefone olha. `view` dá ao terminal o tamanho do telefone (o
  menor, com dois), `leave` e a conexão que cai devolvem o dele; 10 vezes por segundo, só com
  telefone olhando, manda as linhas que mudaram, com os links delas (`links`, só das linhas
  mudadas); `text` (até 64 KB; além disso responde `dropped`), `key`, `ctrl` e `scroll` vão ao terminal; `history` responde só a quem
  pediu uma tela do histórico a partir de uma linha, sem mexer na vista do Mac (plano 43 F); `open` abre o link tocado e
  responde `opened` a esse telefone.
- `WebForward.swift`: um servidor deste Mac (`localhost:3000`) visto do telefone: o app escuta numa
  porta do endereço da tailnet (`ports`, 47110 a 47129, só para os aparelhos do dono) e cada conexão
  é ligada byte a byte ao servidor local (127.0.0.1, senão ::1). `localPort` diz se um endereço é
  deste Mac.
- `WebLoopback.swift`: o lado HTTPS (ADR 0044): uma porta só em 127.0.0.1 para o `tailscale serve`
  do dono, que repassa o HTTPS do telefone com o `Tailscale-User-Login`; o `WebServer` recusa (403)
  o que chega por ela sem o login do dono (`ownerLogin`, `allowed`).
- `WebPush.swift`: puro. O aviso cifrado só para aquele telefone (RFC 8291, aes128gcm, conferido
  byte a byte com o exemplo do RFC), o token VAPID (RFC 8292, ES256) e o POST para o endereço de
  push que o telefone deu. `WebPushStore.swift`: a chave do Mac e as inscrições no web-push.json
  (0600); `WebPushSender` manda a todos e esquece o endereço que o serviço diz 404 ou 410.
- `WebAddress.swift`: o endereço (`http://<nome>:47102/`), `phoneLink` (o link do telefone, sempre o
  mesmo para as mesmas configurações e o mesmo Mac: o https com HTTPS ligado e nome, mesmo antes de o
  Serve responder, porque a página da Tela de Início fica presa à origem; o dono, 2026-12-14) e o QR
  code: um bitmap feito uma vez pelo CoreImage em software, guardado o último de cada tamanho (como
  imagem do CoreImage era refeito a cada desenho, 6 ms e de 6 a 215 MB num teste).
- `WebCommands.swift`: web.toggle e web.show-address (só com o Cadex Web ligado); o app diz se está
  ligado e faz o trabalho.
- `page/`: o desenho aprovado é `../../../../docs/design/web-v2/index.html` (plano 44 C). `page/index.html`, `page/app.css` (a base, os nós
  `.k` e o cabeçalho), `page/app.js` (a conexão: "atualizando" enquanto conecta, "Sem o Mac há N s" só depois de uma
  falha de verdade, a tela nunca esmaecida; o que o dono manda sem ela é avisado, nunca guardado), `page/theme.js` (o tema
  do Mac: Cadex Night é o `page/tokens.css`; outro tema, todas as cores pelas receitas de `DesignTokens` a partir do
  fundo e do texto; o Vidro, o fundo já borrado numa camada fixa e as superfícies com os alfas do Mac, sem
  `backdrop-filter`), `page/glass.css` (as superfícies do Vidro), `page/home.js` (a tela Início: linhas no fio com
  o nó do estado, a coluna do projeto com a foto, o emoji ou as iniciais, Trabalhando, Terminou e os projetos,
  atualizados no lugar por `syncList`; nome sempre como texto, nunca HTML; "Conferindo os pedidos no Mac…" até a
  primeira `home`), `page/cards.js` (Precisa de você: cada pedido uma linha com o que o responde embaixo, e o terminal
  sem cartão com Abrir), `page/new.js` (o botão Novo e
  a folha de baixo: pedido, projeto e conta, Começar ou Só abrir um terminal), `page/swipe.js` (deslizar
  de lado para o terminal vizinho, na ordem do Início), `page/saved.js`
  (os nomes, estados e fotos da última tela de início e o último tema guardados no telefone, nada mais, e os
  arquivos guardados trocados quando o `hello` diz que mudaram), `page/home.css` (o Início, as folhas Novo e
  dos subagentes), `page/icons.js` (os ícones Phosphor da
  página, gerados por `../../../../tools/icons/build_web_icons.py`, não editar), `page/term.js` (a tela do terminal: mede quantas
  colunas e linhas cabem a 13 px e manda ao Mac; o teclado aberto cobre as
  linhas de cima sem mudar o tamanho, atrás do visualizador não mede, e a página no fundo manda
  `leave` em `page/app.js`: cada tamanho novo faz o Claude reimprimir a conversa, 2026-12-15), `page/read.js` (a aba Leitura: os turnos, cada um com a linha da hora e da duração, a resposta final em
  destaque e o ✻ "Trabalhou por …"; agente abre nela, shell no terminal, e a escolha do dono por terminal vale),
  `page/flow.js` e `page/flow.css` (as linhas da Leitura na coluna de bolinhas: o que o agente diz, cada ferramenta
  com o nó verde, vermelho ou o anel, grupo só do que veio na mesma resposta, cada comando abrindo a própria saída
  pelo `use`, e o cartão do subagente com o estado dentro), `page/markdown.js` (o Markdown do agente: títulos,
  listas, citações, código, links e tabelas que rolam de lado com a primeira coluna parada, só por textContent),
  `page/subagents.js` (a lista dos subagentes, "N subagentes rodando" que abre a folha, e a Leitura de um subagente:
  só seta, sem campo, o pedido do Claude numa caixa),
  `page/compose.js` (o campo de mensagem: cresce até 6 linhas, o retorno pula linha, o botão envia ou
  é Parar, a recusada volta ao campo, sem conexão a mensagem espera "Aguardando o Mac" e vai uma vez quando o Mac volta),
  `page/read.css` (Leitura | Terminal como o Trabalho | Arquivos do Mac, a rolagem e o campo), `page/past.js` (o histórico guardado no telefone, acima das linhas vivas: uma tela por pedido
  `history`, pelo número da primeira linha, perto do topo pede mais, o buraco que a saída empurra é
  preenchido, até 3000 linhas; a pílula das linhas novas), `page/touch.js` (o toque: rolar e selecionar
  são do iPhone; um toque curto abre o link ou o teclado), `page/keys.js` (digitar
  direto: um campo invisível guarda a palavra para o corretor e o ditado, e cada mudança vira
  apagar e digitar; o retorno do iPhone manda ^J, nova linha; a fileira única esc | ◀ ▲ ▼ ▶ | ⋯ ⏎,
  montada uma vez, setas que repetem segurando, ⏎ o único envio; onde o terminal fica com o teclado
  aberto ou fechado), `page/menu.js` (o menu do ⋯, cada item com o que faz, o ícone e a tecla em cinza: Parar o agente,
  Buscar no histórico, Limpar a tela, Sair, Ctrl + uma letra e Colar; o teclado abre com um toque na tela;
  o botão Modo, que manda Shift-Tab e lê o modo no rodapé do Claude), `page/account.js` e
  `page/account.css` (a conta do terminal no cabeçalho, com o uso, e o modal das contas: um cartão
  por conta com as barras da sessão e da semana, Mesma conversa | Com briefing no topo com
  Claude, o toque no cartão troca ali, "Terminal novo" no canto continua a conversa num terminal novo e entra nele; o aviso diz o que houve) e
  `page/viewer.js` (o que um toque num link abre: o arquivo pelo servidor de arquivos, com Abrir e
  Baixar; o servidor local pela porta do Mac; um endereço da internet no Safari, aberto no próprio
  toque), `page/push.js` (o botão Ativar avisos, só em HTTPS e aberto pela Tela de Início; a
  inscrição vai ao Mac a cada conexão; um aviso tocado abre sempre o terminal dele, pelo endereço, pela mensagem ou pelo que o service worker anotou), `page/sw.js` (o service
  worker: guarda os arquivos da página, a lista dele conferida nos testes, mostra o aviso e, no toque,
  anota o terminal e abre a página nele), `page/manifest.webmanifest` e os
  ícones (gerados por `../../../../tools/design/web_icons.swift`) e `page/tokens.css` (gerado por
  `../../../../tools/design/build_tokens.py`, não editar). Uma conexão que religa sozinha ao voltar do fundo
  e ao trocar de rede (ping, e sem pong em 3 s abre outra). No app empacotado os arquivos vão soltos
  em Contents/Resources/web-page (`../../packaging/build.sh`).
- O app (`../../app/WebWiring.swift`) liga o listener no 100.x deste Mac quando web.enabled e
  machines.tailscale estão ligados, tenta de novo a cada 30 s enquanto não acha a tailnet, e mostra
  o endereço com o QR code. `../../app/WebHomeWiring.swift` monta a `WebHome` do que a barra
  lateral mostra e roda os comandos pelo mesmo caminho do `cadex attach`;
  `../../app/WebTerminalWiring.swift` acha o terminal pela chave; `../../app/WebReadWiring.swift` lê o
  log da conversa do Claude do terminal e os dos subagentes e digita a mensagem da Leitura;
  `../../app/WebThemeWiring.swift` diz o tema e o fundo do Vidro; `../../app/WebStartWiring.swift`
  abre o agente com o pedido da folha Novo pelo caminho da tela de início do Mac; `../../app/WebAccountWiring.swift`
  troca a conta do terminal que o telefone olha pelo caminho do cartão de contas, sem trazê-lo para
  a frente no Mac, ou continua o Claude dele num terminal novo do projeto; `../../app/WebOpenWiring.swift`
  acha os links como o ⌘+clique, compartilha o arquivo tocado pelo `cadex share` e abre as portas
  dos servidores locais, até o Cadex Web desligar; `../../app/WebPushWiring.swift` manda os avisos
  (pede permissão, pergunta, terminou, falhou) com web.https ligado, dizendo se é pedido e quantos
  esperam (o número no ícone), e não avisa o terminal que um telefone já olha.
- Status: fases A a G (2026-12-09); trocar de conta e continuar noutra conta (2026-12-10); a caixa de
  entrada do plano 43, fases A a H (2026-12-15); a página do plano 44 C no desenho aprovado (2026-12-24);
  falta o dia de uso no iPhone.

## Como validar
- `make macos-test` (`tests/main.swift`): a chave do RFC, os tamanhos dos quadros, máscara,
  pedaço, grande demais, a Origin de outro site recusada, a página servida e nada mais do disco, o
  `hello` e o `pong` por um par de sockets, 1009 acima de 1 MB, o QR code, o comando que espera
  ligar, a mensagem `home`, as contas só com id, nome, uso e as duas janelas, a troca de conta só para terminal e
  conta mostrados (o terminal novo só com Claude) e nunca rodada como comando, só os comandos permitidos, mandar só quando mudou, a tela inteira e
  depois só as linhas mudadas, o tamanho do telefone (o menor de dois, o dele de volta), o que se
  digita chegando ao terminal, o endereço local reconhecido, os bytes até um servidor local e o 502
  sem ninguém, os links só das linhas mudadas, a resposta ao toque, o aviso cifrado igual ao exemplo
  do RFC 8291, o token VAPID verificável, o arquivo de push (0600), só o login do dono pelo Serve;
  o toque num aviso com a página fechada, congelada ou carregada de novo (`tests/Notices.swift`).
- No iPhone, com o Tailscale: o QR code abre a página e ela diz "Conectado ao <Mac>"; bloquear e
  desbloquear religa.
