# Plano 41 — O Cadex Web: os terminais do Cadex no navegador do telefone

Uma página que o app do Mac serve na tailnet do dono e que o telefone abre como um app: os projetos
com os terminais abertos, a tela de cada terminal ao vivo para ver e digitar, terminais novos, o que
o terminal mostra (HTML, imagem, PDF) aberto e baixado, e aviso no telefone quando um agente espera.
O dono, 2026-12-09: "o terminal não funcionou. Não posso ter que fazer nada via terminal. É ridículo
fazer via terminal pelo telefone. É muito difícil. Foi impossível de baixar"; o que não deu foi
montar o Termius, o SSH e o terminal: "não tem aplicativo bom para isso no iOS". E o escopo: "é só
essa gestão do terminal… não precisa gerenciar o projeto, gerenciar a memória"; a Conversa
redesenhada saiu ("prefiro manter a visualização de terminal, mas a gente tem que pensar bem como a
gente vai desenhar ela"). Decisão em `docs/adr/0043-cadex-web-on-the-tailnet.md`; comportamento em
`docs/spec/web.md`.

## O que eu quero
- No telefone, só o Tailscale e um ícone na tela de início. Nada de SSH, chave, app de terminal ou
  comando.
- Os projetos com os terminais abertos, o estado de cada um, e abrir terminal ou Claude novo.
- Fazer pelo telefone tudo o que se faz no terminal do Mac, com um desenho pensado para o telefone.
- Abrir o que o terminal mostra (HTML pelo preview, imagens, PDF) e baixar.
- Aviso no telefone quando um agente espera ou termina, com a página fechada.
- Cada fase conferida no iPhone de verdade pelo dono antes da próxima (o plano 39 fechou sem o
  telefone de verdade e não funcionou).

## O que eu não quero
- Nada escutando fora da tailnet, nem aparelho de outro usuário entrando.
- Framework, biblioteca ou emulador de terminal na página: HTML, CSS e JavaScript escritos do zero.
- Ação na página que não seja um comando registrado rodado pelo id.
- Gestão de projeto, de memória, uma lista de comandos ou uma árvore de arquivos na página.
- Custo no Mac com a página fechada.
- Mexer na interface do Mac além da folha do endereço e da opção nas Configurações.
- Arquivo acima de 500 linhas (a página vai em vários arquivos pequenos).

## Como eu quero
- [x] A. A feature `web` no app (a pasta apps/macos/features/web/, com `CLAUDE.md` e testes; a linha na
  tabela da raiz já entrou com a spec): o servidor HTTP com WebSocket na porta 47102, sobre o
  `TailnetListener` da feature machines (o mesmo da 47101, subido para `apps/macos/shared/` se as
  duas features o usarem), WhoIs para cada conexão, a página estática embutida. Os comandos
  web.toggle, web.show-address (o endereço e o QR code, pelo CoreImage) e a opção web.enabled.
  Testes: 127.0.0.1 e o IP do Wi-Fi não respondem; o aperto do WebSocket; mensagem grande cortada.
  Feito (2026-12-09): `apps/macos/features/web/` (o fio do WebSocket, o HTTP, a conexão, o servidor,
  o endereço e o QR code, os comandos, a página com a conexão que religa), `apps/macos/app/WebWiring.swift`,
  web.enabled na seção Celular das Configurações, e a Origin conferida (outra página aberta no
  telefone do dono passaria pelo WhoIs). O listener ficou na machines com o `init` público, sem subir
  para shared: só o app o usa fora dela. Conferido numa instância de teste com o Tailscale deste Mac:
  a página por `http://<100.x>:47102/` diz "Conectado ao <Mac>", o WebSocket dá o `hello` e o
  `pong`, outra Origin leva 403, e por 127.0.0.1 e pelo IP do Wi-Fi ninguém responde. Falta o dono
  abrir pelo QR code no iPhone (a folha não foi vista: a janela de teste abriu noutro Space; o QR
  code é lido de volta nos testes).
- [x] B. Os projetos: o app manda pelo WebSocket os projetos e os terminais abertos em cada um, com
  o estado e há quanto tempo mudou, e as mudanças assim que acontecem (a mesma fonte da barra lateral
  do Mac, `sidebarModel()` em `apps/macos/app/RailWiring.swift`, da janela principal; sem o filtro do
  keepSessions). A página: os que esperam você em cima, os projetos com os terminais, Novo terminal
  e Novo Claude (project.new-terminal e project.new-claude, os dois únicos comandos que a página roda
  nesta fase, recusados no app fora da lista). As cores e medidas do tema Cadex Night geradas do
  `docs/design/work-frame/tokens.json` (`tools/design/build_tokens.py` escreve o tokens.css da
  página) e os ícones Phosphor pela mesma fonte do app.
  Feito (2026-12-09): `WebHome`, `WebPublisher` (1 s, só com telefone conectado, manda só o que mudou),
  `apps/macos/app/WebHomeWiring.swift`, `apps/macos/features/web/page/home.js`, o tokens.css servido. Conferido numa instância de teste
  pela tailnet: os projetos na ordem do Mac, "+ Terminal" abre a aba e a lista se atualiza. Achado:
  Novo terminal num projeto vazio abria dois (abrir o projeto já cria o primeiro), também no menu do
  Mac; conserto em `newProjectTab`. Ficou para a fase D: há quanto tempo o estado mudou e os ícones
  Phosphor (a página ainda não tem ícone). Falta conferir no iPhone.
- [x] C. O desenho do terminal no telefone, antes do código: uma proposta com alternativas, em
  telas, para a largura (o terminal do Mac tem 120 colunas e o telefone cabe umas 45 legíveis), o
  teclado do iPhone (as teclas que ele não tem: Esc, Tab, Ctrl, setas, ⇧Tab), digitar uma linha com
  corretor e ditado ou tecla a tecla, rolar o histórico, voltar ao fim, copiar, e trocar entre os
  terminais. O dono escolhe; a escolha entra na spec, Um terminal.
  Feito (2026-12-09): as telas em https://claude.ai/artifact/Mx5xgMqJr8XrJ8KmRakvFU; o dono escolheu
  a largura do telefone (o terminal muda de tamanho enquanto a página o mostra) e digitar direto no
  terminal, sem campo à parte ("a gente não consegue desenhar o clique igual a gente faz por aqui?").
- [x] D. O terminal ao vivo, no desenho escolhido: o terminal olhado muda para o tamanho do
  telefone (`cadex_terminal_resize`, e no daemon o menor dos clientes) e volta ao sair; o app manda a tela (texto e cores, de
  `cadex_terminal_update_frame`) só do terminal olhado, só quando muda, no máximo 10 por segundo; o
  histórico sob pedido; o que se digita no telefone vai pela mesma entrada do teclado do Mac.
  Conferido com o Claude de verdade (o /model e os menus por setas) e com um shell.
  Feito (2026-12-09): `apps/macos/features/terminal/TerminalPhone.swift`, `WebScreen` e `WebMirror` na web,
  `apps/macos/app/WebTerminalWiring.swift`, `apps/macos/features/web/page/term.js` e
  `apps/macos/features/web/page/keys.js`. Conferido numa instância de teste pela tailnet: num shell, o
  que se digita roda e a saída chega; `stty size` diz o tamanho da página (46 × 195) e, ao voltar, o
  terminal volta ao dele (54 × 240); no Claude, o `/model` abre, a ↑ da fileira move o ❯ e o Esc sai
  ("Kept model"). Não conferido: o histórico rolado pelo dedo, o corretor e o ditado, e a largura
  de telefone (o preview do Cadex não deixa o agente pôr no tamanho de celular); tudo isso no iPhone.
- [x] E. Abrir o que o terminal mostra: caminhos e endereços tocáveis na tela; o arquivo numa tela
  da página pelo que o `FileSharePage` já faz (HTML com a pasta dele, imagem, PDF, vídeo, Markdown,
  Office pelo Quick Look) e Baixar (`Content-Disposition`, para os Arquivos do iOS); um endereço
  local pelo Mac, como o preview; um de fora no Safari.
  Feito (2026-12-09): `apps/macos/features/web/WebForward.swift`, `apps/macos/app/WebOpenWiring.swift`,
  `apps/macos/features/web/page/viewer.js`; os links vêm do mesmo `cadex_terminal_link_at` do
  ⌘+clique, só nas linhas que mudaram, e a página sabe no próprio toque se é link (o iPhone só abre
  o teclado dentro do toque). Novo terminal e Novo Claude agora entram na aba aberta. Conferido numa
  instância de teste: um HTML abre com o CSS da pasta, um texto pela página do servidor de arquivos,
  `localhost:3000` pela porta 47110 (que só responde na tailnet). Achado no caminho: um servidor de
  dev aberto num terminal sem o daemon herdava o socket do app, a porta 47102 e a conexão do
  telefone, e o Cadex reaberto não conseguia nenhum dos dois; o filho do forkpty agora fecha tudo
  acima do 2 (`core/features/terminal/pty_posix.zig`). Ficou: o texto e o Markdown mostram o
  cabeçalho da página do servidor de arquivos dentro da tela; Baixar, Abrir e o PDF no iPhone.
- [x] F. App e avisos: o manifesto e o ícone para a tela de início; web.https pelo `tailscale serve`
  (o certificado do nome .ts.net); os avisos de quando um agente espera ou termina por Web Push,
  cifrados (RFC 8291) e assinados com uma chave VAPID gerada no Mac, entregues pelos servidores de
  push da Apple, que não leem o texto. O primeiro serviço de fora que o Cadex usa: ADR antes do código.
  Decidido em `docs/adr/0044-cadex-web-https-and-push.md` (2026-12-09): o Serve repassa a uma porta
  só em 127.0.0.1 que exige o `Tailscale-User-Login` do dono; web.port e web.httpsPort mudam as
  portas. O dono ligou o Serve na tailnet em 2026-12-09.
  Feito (2026-12-09): `apps/macos/features/web/WebLoopback.swift`, `apps/macos/features/web/WebPush.swift`,
  `apps/macos/features/web/WebPushStore.swift`, `apps/macos/app/WebPushWiring.swift`, `apps/macos/features/web/page/push.js`,
  `apps/macos/features/web/page/sw.js`, o manifesto e os ícones; web.port, web.https e web.httpsPort,
  com a linha HTTPS e avisos em Configurações › Celular; o guia do telefone e o do agente já dizem
  como ligar o Serve e mudar as portas. Conferido numa instância de teste: o HTTPS em
  `https://<Mac>.ts.net:8443/` com o WebSocket passando pelo Serve; a porta local sem o login dá 403;
  o aviso cifrado sai igual ao exemplo do RFC 8291. Não conferido: o aviso chegando ao iPhone pelos
  servidores da Apple e a página na Tela de Início, que pedem o telefone.
- [ ] G. Fechar: o guia `docs/guides/phone.md` reescrito para a página (o SSH numa seção no fim),
  com o passo a passo do telefone: ligar o Serve na tailnet (o link que o Tailscale dá, uma vez, no
  painel dele), ligar o HTTPS, pôr na tela de início, aceitar os avisos, e mudar as portas
  (web.port, web.httpsPort; mudou, põe na tela de início de novo); o mesmo, em inglês e do jeito
  de quem edita o arquivo, no guia que o Claude da pessoa lê
  (`core/features/agent-tools/guides/settings.md`) (o dono, 2026-12-09: "lembra de documentar isso no
  tutorial ... e na documentação que o Claude da pessoa vai poder acessar"); a linha no README em
  "Outras máquinas"; `docs/CONTEXT.md` com o termo Cadex Web; um caso no `make
  perf` com a página aberta num terminal jorrando e outro com ela fechada; o dono usa pelo iPhone um
  dia e marca os critérios da spec.
  Feito (2026-12-09), menos o dia no iPhone: o guia do telefone começa pelo Cadex Web (o SSH numa
  seção no fim); a linha no README e o termo no CONTEXT; `tools/perf/plan41.py` no `make perf` (com o
  Cadex Web ligado e sem telefone, 72 a 75 MB e 0,1 a 0,2 % de CPU, como o parado; um telefone num
  terminal jorrando, 9,4 a 9,7 telas por segundo, 138 a 143 MB e 145 a 151 % de CPU contra 146 a 148 %
  do mesmo jorro sem telefone). Falta o dono usar pelo iPhone um dia e marcar os critérios da spec.

Ordem: A a G. Depois da D o dono já usa o principal (ver e digitar nos terminais).

Fica para depois: mandar imagem do telefone; uma conversa redesenhada, se fizer falta.

## Como validar
- `make check` ao fim de cada fase.
- A: `curl` pelo IP da tailnet responde, por 127.0.0.1 e pelo IP do Wi-Fi não.
- B, D, E, F: o servidor contra uma instância de teste do app, com um cliente WebSocket de teste;
  a página aberta no navegador do Cadex (browser_*) para os prints.
- B, D, E, F: o dono no iPhone, pela tailnet, antes de fechar a fase.
- D e G: `make perf`, porque mexe no terminal.
