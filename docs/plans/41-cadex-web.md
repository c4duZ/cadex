# Plano 41 — O Cadex Web: o Cadex no navegador do telefone

Uma página que o app do Mac serve na tailnet do dono e que o telefone abre como um app: os projetos,
os terminais, as conversas dos agentes, responder, abrir sessões e baixar o que o agente gerou. O
dono, 2026-12-09: "o terminal não funcionou. Não posso ter que fazer nada via terminal. É ridículo
fazer via terminal pelo telefone. É muito difícil. Foi impossível de baixar"; o que não deu foi montar o Termius, o SSH e o
terminal: "não tem aplicativo bom para isso no iOS". Decisão em
`docs/adr/0043-cadex-web-on-the-tailnet.md`; comportamento em `docs/spec/web.md`.

## O que eu quero
- No telefone, só o Tailscale e um ícone na tela de início. Nada de SSH, chave, app de terminal ou
  comando.
- Ver o que os agentes mandam como conversa, responder com um toque e escrever numa caixa de texto.
- A tela do terminal quando precisar, sem mudar a aba no Mac.
- Abrir e baixar o que o agente gerou.
- Cada fase conferida no iPhone de verdade pelo dono antes da próxima (o plano 39 fechou sem o
  telefone de verdade e não funcionou).

## O que eu não quero
- Nada escutando fora da tailnet, nem aparelho de outro usuário entrando.
- Framework, biblioteca ou emulador de terminal na página: HTML, CSS e JavaScript escritos do zero.
- Ação na página que não seja um comando registrado rodado pelo id.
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
- [ ] B. O início: o app manda pelo WebSocket os projetos, as abas e o estado de cada agente, e as
  mudanças assim que acontecem (as mesmas fontes do `remoteTerminals()` em
  `apps/macos/app/RemoteTerminalsWiring.swift` e da fila "Precisa de você", sem o filtro do
  keepSessions). A página: a fila em cima, os projetos e as abas, Novo terminal e Novo Claude. O
  visual do tema Cadex Night e os ícones Phosphor pela mesma fonte do app.
- [ ] C. A Conversa: o caminho do log de cada aba vem dos hooks; o app lê com o leitor incremental
  da feature agents (`AgentTranscript`), manda as últimas 200 entradas ao abrir, as anteriores sob
  pedido e as novas ao serem gravadas. As respostas em Markdown viram HTML no app (a feature
  markdown). O estado ao vivo pelo OSC 7501. Testes com logs gravados de versões do Claude Code.
- [ ] D. Responder e escrever: o cartão de permissão e as opções de pergunta rodam agents.approve,
  agents.deny e agents.answer com a sessão como alvo (sem o seletor que o ⌘K abre); a caixa de texto
  digita na aba pelo caminho das palavras do dono (ADR 0036). Conferido com o Claude de verdade num
  projeto de teste.
- [ ] E. A Tela: o app manda as linhas da tela (texto e cores, de `cadex_terminal_update_frame`)
  só da aba olhada, só quando muda, no máximo 10 por segundo; o histórico sob pedido. A barra de
  teclas (Esc, Tab, Ctrl+C, setas, Enter) manda pela mesma entrada do teclado do Mac.
- [ ] F. Os comandos e os arquivos: a lista dos comandos seguros para o telefone (marcados no
  registro, recusados no app se fora dela), com busca; Arquivos com a árvore, os arquivos que os
  agentes mexeram hoje, a visualização pelo que o `FileSharePage` já faz e o Baixar (`Content-Disposition`, para salvar nos Arquivos do iOS).
- [ ] G. Ficar ligada: religar sozinha ao voltar do fundo e ao trocar de rede, retomando a aba e a
  posição; o manifesto e o ícone para a tela de início; web.https pelo `tailscale serve`. O guia
  `docs/guides/phone.md` reescrito para a página (o SSH vai para uma seção no fim); a linha no README
  em "Outras máquinas"; `docs/CONTEXT.md` com o termo Cadex Web.
- [ ] H. O peso: um caso no `make perf` com a página aberta num terminal jorrando e outro com ela
  fechada; o dono usa pelo iPhone um dia e marca os critérios da spec.

Ordem: A a H. Depois da D o dono já usa o principal (ver e responder os agentes); a E e a F
podem trocar de ordem.

Fica para depois: a Conversa do Codex; notificação no telefone quando um agente para (web push com
a página instalada, pelos servidores da Apple; pede ADR); mandar imagem do telefone.

## Como validar
- `make check` ao fim de cada fase.
- A: `curl` pelo IP da tailnet responde, por 127.0.0.1 e pelo IP do Wi-Fi não.
- B a F: o servidor contra uma instância de teste do app, com um cliente WebSocket de teste; a
  página aberta no navegador do Cadex (browser_*) para os prints.
- D, E, F, G: o dono no iPhone, pela tailnet, antes de fechar a fase.
- E e H: `make perf`, porque mexe no terminal.
