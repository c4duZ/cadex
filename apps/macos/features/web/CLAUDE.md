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
- Ação da página que não seja um comando registrado, rodado pelo id.

## Como eu quero
- `WebSocketWire.swift`: puro. A chave do aperto (`acceptKey`), os quadros do servidor (sem
  máscara) e os do telefone (sempre com máscara; sem ela, recusado), até 1 MB.
- `WebHTTP.swift`: a cabeça do pedido, o upgrade em /ws, a resposta inteira. `sameOrigin`: o socket
  só abre para a própria página (a Origin igual ao Host), porque outra página aberta no telefone do
  dono também passaria pelo WhoIs.
- `WebConnection.swift`: um telefone conectado. Lê numa thread própria; qualquer thread manda
  (`send`, JSON). Um minuto calado (a página pinga a cada 20 s) e a conexão fecha.
- `WebServer.swift`: a porta de entrada (`shared`, porta 47102). `accept(fd)` serve a página
  (a lista fixa `files`) ou abre o WebSocket, manda `hello` (o nome do Mac e a `version`) e
  responde o `ping`; o resto vai a `onMessage`. `broadcast` e `closeAll`.
- `WebHome.swift`: puro. A tela Projetos (projetos, terminais com o estado, quem espera você) e a
  mensagem `home` que a página desenha.
- `WebPublisher.swift`: manda a `home` a cada telefone que entra e, só com telefone conectado,
  confere a cada 1 s e manda quando mudou. O `run` da página passa por `allowed`
  (project.new-terminal e project.new-claude); o resto é recusado.
- `WebScreen.swift`: puro. A tela de um terminal em linhas de trechos e a mensagem `screen`: inteira
  na primeira vez e quando o tamanho muda, depois só as linhas que mudaram.
- `WebMirror.swift`: o terminal que cada telefone olha. `view` dá ao terminal o tamanho do telefone (o
  menor, com dois), `leave` e a conexão que cai devolvem o dele; 10 vezes por segundo, só com
  telefone olhando, manda as linhas que mudaram, com os links delas (`links`, só das linhas
  mudadas); `text` (até 4 KB), `key`, `ctrl` e `scroll` vão ao terminal; `open` abre o link tocado e
  responde `opened` a esse telefone.
- `WebForward.swift`: um servidor deste Mac (`localhost:3000`) visto do telefone: o app escuta numa
  porta do endereço da tailnet (`ports`, 47110 a 47129, só para os aparelhos do dono) e cada conexão
  é ligada byte a byte ao servidor local (127.0.0.1, senão ::1). `localPort` diz se um endereço é
  deste Mac.
- `WebAddress.swift`: o endereço (`http://<nome>:47102/`) e o QR code pelo CoreImage.
- `WebCommands.swift`: web.toggle e web.show-address (só com o Cadex Web ligado); o app diz se está
  ligado e faz o trabalho.
- `page/`: `page/index.html`, `page/app.css`, `page/app.js` (a conexão), `page/home.js` (a tela
  Projetos; nome sempre como texto, nunca HTML), `page/term.js` (a tela do terminal: mede quantas
  colunas e linhas cabem a 13 px e manda ao Mac, arrastar rola o histórico) e `page/keys.js` (digitar
  direto: um campo invisível guarda a palavra para o corretor e o ditado, e cada mudança vira
  apagar e digitar; a fileira de teclas, que vira 1 2 3 ↑ ↓ Enter quando o agente espera) e
  `page/viewer.js` (o que um toque num link abre: o arquivo pelo servidor de arquivos, com Abrir e
  Baixar; o servidor local pela porta do Mac; um endereço da internet no Safari, aberto no próprio
  toque) e `page/tokens.css` (gerado por
  `../../../../tools/design/build_tokens.py`, não editar). Uma conexão que religa sozinha ao voltar do fundo
  e ao trocar de rede (ping, e sem pong em 3 s abre outra). No app empacotado os arquivos vão soltos
  em Contents/Resources/web-page (`../../packaging/build.sh`).
- O app (`../../app/WebWiring.swift`) liga o listener no 100.x deste Mac quando web.enabled e
  machines.tailscale estão ligados, tenta de novo a cada 30 s enquanto não acha a tailnet, e mostra
  o endereço com o QR code. `../../app/WebHomeWiring.swift` monta a `WebHome` do que a barra
  lateral mostra e roda os comandos pelo mesmo caminho do `cadex attach`;
  `../../app/WebTerminalWiring.swift` acha o terminal pela chave; `../../app/WebOpenWiring.swift`
  acha os links como o ⌘+clique, compartilha o arquivo tocado pelo `cadex share` e abre as portas
  dos servidores locais, até o Cadex Web desligar.
- Status: fases A a E (2026-12-09).

## Como validar
- `make macos-test` (`tests/main.swift`): a chave do RFC, os tamanhos dos quadros, máscara,
  pedaço, grande demais, a Origin de outro site recusada, a página servida e nada mais do disco, o
  `hello` e o `pong` por um par de sockets, 1009 acima de 1 MB, o QR code, o comando que espera
  ligar, a mensagem `home`, só os comandos permitidos, mandar só quando mudou, a tela inteira e
  depois só as linhas mudadas, o tamanho do telefone (o menor de dois, o dele de volta), o que se
  digita chegando ao terminal, o endereço local reconhecido, os bytes até um servidor local e o 502
  sem ninguém, os links só das linhas mudadas, a resposta ao toque.
- No iPhone, com o Tailscale: o QR code abre a página e ela diz "Conectado ao <Mac>"; bloquear e
  desbloquear religa.
