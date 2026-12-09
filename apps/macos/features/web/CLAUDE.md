# web (app macOS)

## O que eu quero
- O Cadex Web: uma página que o app serve na tailnet e o telefone abre como um app, para ver os
  projetos, as abas e as conversas dos agentes, responder e abrir sessões sem terminal no telefone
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
  (/, /app.css e /app.js) ou abre o WebSocket, manda `hello` (o nome do Mac e a `version`) e
  responde o `ping`; o resto vai a `onMessage`. `broadcast` e `closeAll`.
- `WebAddress.swift`: o endereço (`http://<nome>:47102/`) e o QR code pelo CoreImage.
- `WebCommands.swift`: web.toggle e web.show-address (só com o Cadex Web ligado); o app diz se está
  ligado e faz o trabalho.
- `page/`: `page/index.html`, `page/app.css` e `page/app.js`. Uma conexão que religa sozinha ao voltar do fundo
  e ao trocar de rede (ping, e sem pong em 3 s abre outra). No app empacotado os arquivos vão soltos
  em Contents/Resources/web-page (`../../packaging/build.sh`).
- O app (`../../app/WebWiring.swift`) liga o listener no 100.x deste Mac quando web.enabled e
  machines.tailscale estão ligados, tenta de novo a cada 30 s enquanto não acha a tailnet, e mostra
  o endereço com o QR code.
- Status: fase A (2026-12-09).

## Como validar
- `make macos-test` (`tests/main.swift`): a chave do RFC, os tamanhos dos quadros, máscara,
  pedaço, grande demais, a Origin de outro site recusada, a página servida e nada mais do disco, o
  `hello` e o `pong` por um par de sockets, 1009 acima de 1 MB, o QR code, o comando que espera
  ligar.
- No iPhone, com o Tailscale: o QR code abre a página e ela diz "Conectado ao <Mac>"; bloquear e
  desbloquear religa.
