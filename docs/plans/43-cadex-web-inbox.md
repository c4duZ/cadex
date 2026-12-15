# Plano 43 — O Cadex Web como a caixa de entrada do trabalho dos agentes

A página do telefone deixa de ser "os terminais no telefone" e vira o lugar onde o dono decide, lê e
manda, com o terminal inteiro ao lado. O dono, 2026-12-15: "ele está duro de usar, cheira a antigo";
"temos que seguir essa linha [a de apps web no geral], não de apps de terminais"; diante do mockup:
"se conseguirmos fazer isso vai ser absurdo"; "sim pra tudo". Decisão em
`docs/adr/0049-cadex-web-inbox.md`; desenho aprovado em `docs/design/web/index.html` (abrir pelo
preview, servindo a raiz do repositório); comportamento em `docs/spec/web.md`. Continua o plano 41
(`docs/plans/41-cadex-web.md`).

## O que eu quero
- Abrir e sentir um app de hoje: transições, listas vivas, toque que responde, visual do mockup.
- Resolver um pedido de agente na tela de início, sem abrir nada.
- Ler o que o agente fez como texto e mandar mensagem com ditado e corretor.
- O terminal inteiro a um toque, rolando como o iPhone, com copiar.
- Nunca perder o que escrevi nem a tela por uma queda de conexão.
- Cada fase conferida no iPhone do dono antes da próxima.

## O que eu não quero
- Framework, biblioteca de animação ou emulador de terminal na página.
- Mudar a fileira de teclas de 2026-12-10 ou o ⏎ como único envio no terminal.
- Aprovar por gesto: Permitir é sempre um botão com o comando inteiro à vista.
- Guardar no telefone a conversa ou a tela do terminal.
- Custo no Mac com a página fechada; arquivo acima de 500 linhas.

## Como eu quero
- [x] A. Consertos contra a spec de hoje, sem desenho novo: o cartão "Esperando você" abre o terminal
  ao toque; a queda não apaga a tela de início (fica a última, esmaecida, com "Reconectando…"); no
  terminal a queda aparece e o que se digita não some calado; o horário de um pedido sem hook não se
  renova a cada leitura (fazia o Mac reenviar a tela de início a cada segundo,
  `apps/macos/features/agents/AgentAttention.swift`); os terminais da pasta pessoal ("Sem projeto")
  aparecem; a página vai com gzip.
  Feito (2026-12-15): `apps/macos/features/agents/AgentAttention.swift` (`blockedSince`),
  `apps/macos/features/web/WebGzip.swift`, `looseTerminalRows` em `apps/macos/app/RailWiring.swift`, e
  na página `setOffline` e o cartão tocável. Conferido com a página contra um Mac falso no preview, em
  390x844: o cartão abre o terminal; a queda deixa a tela esmaecida com a linha; a tecla sem conexão
  avisa; a conexão de volta limpa tudo. Falta o iPhone.
- [x] B. A tela de início nova: o visual do mockup (título grande, texto de 17 px, alvos de 44 px,
  sem maiúsculas espaçadas, a fonte Phosphor servida pela página); os cartões que se respondem
  (Permitir, Negar, as opções de uma pergunta; "Abrir" quando não dá dali), com os comandos novos na
  lista do telefone conferidos contra o pedido da última tela; as linhas de agente com o que faz e há
  quanto tempo, na ordem precisa de você, trabalhando, terminou sem ver; os projetos com cor e emoji;
  a lista atualizada sem ser refeita; as transições de tela (View Transitions) e "reduzir movimento".
  Feito (2026-12-15): `apps/macos/features/web/WebRequests.swift`, os campos novos de `WebHome`,
  `agentStateSince` no terminal, `webRespond` em `apps/macos/app/WebHomeWiring.swift`; na página
  `apps/macos/features/web/page/home.js`, `apps/macos/features/web/page/cards.js`,
  `apps/macos/features/web/page/home.css` e `apps/macos/features/web/page/icons.js` (`tools/icons/build_web_icons.py`). Conferido contra um
  Mac falso no preview em 390x844: Permitir manda o pedido, confirma e o cartão sai no lugar; a opção
  responde; o projeto abre; a linha entra no terminal e voltar volta. As animações não foram vistas
  em movimento (o preview em segundo plano as segura). Falta o iPhone.
- [x] C. O terminal novo, a fileira intacta: o cabeçalho sem "46 col"; o menu ⋯ com o que cada item
  faz e o atalho em cinza; segurar seleciona e copia; links sublinhados; a queda apaga as teclas;
  a primeira inércia barata ao soltar o dedo.
  Feito (2026-12-15): `apps/macos/features/web/page/touch.js` (arrastar, deslizar, segurar e copiar),
  o menu e as teclas com Phosphor, a pílula Voltar ao fim. Achado no caminho: com a transição da fase
  B, entrar num terminal não mandava o tamanho ao Mac (a tela ainda escondida não mede); `show` agora
  espera a tela estar no lugar. E a spec perdeu, no commit da B, as seções Um terminal, Abrir e
  Avisos; voltaram aqui. Conferido contra um Mac falso no preview: o menu, a seleção, o tamanho
  mandado e o deslizar (com o quadro de animação simulado: o preview em segundo plano não anima).
  Falta o iPhone.
- [x] D. Abrir na hora: o service worker guarda os arquivos da página pela versão do `hello` e a
  última tela de início (nomes e estados); a mensagem mandada sem conexão fica "Aguardando o Mac".
  Feito (2026-12-15): `apps/macos/features/web/page/saved.js` e o `fetch` do `apps/macos/features/web/page/sw.js`;
  no Início, o estado da conexão vai ao lado do nome do Mac. Conferido contra um Mac falso: a tela
  guardada (sem pedidos nem o que os agentes dizem) aparece esmaecida com o Mac fora. O service
  worker só roda no HTTPS: não conferido aqui, falta o iPhone. "Aguardando o Mac" é do campo de
  mensagem, que vem na E.
- [x] E. Leitura e campo de mensagem: o Mac lê o registro da sessão do Claude Code (o mesmo formato
  que `AgentTranscript` já lê para os subagentes) e manda as últimas entradas e depois as novas; a
  página mostra texto, comandos e edições recolhidos com o diff; o controle Leitura | Terminal; o campo
  que cresce, com Parar enquanto o agente trabalha, colando o texto na aba do Mac e dando Enter.
  `make perf`.
  Feito (2026-12-15): `apps/macos/features/web/WebReading.swift`, `promptAnswer`,
  `apps/macos/app/WebReadWiring.swift`, `phonePrompt` no terminal; na página
  `apps/macos/features/web/page/read.js`, `apps/macos/features/web/page/compose.js` e
  `apps/macos/features/web/page/read.css`. Conferido contra um Mac falso no preview: abre na Leitura sem
  mandar tamanho ao Mac; a ferramenta abre no diff; a mensagem vai, aparece no registro e a cópia
  sai; Terminal manda o tamanho, Leitura o devolve; sem conexão fica "Aguardando o Mac" e vai uma vez
  na volta. Não rodado: `make perf` (abre o app de release; fica para antes da versão) e nada num Claude
  de verdade nem no iPhone.
- [x] F. O terminal que rola como o iPhone: o núcleo lê linhas do histórico sem mexer na vista; o
  telefone guarda um bloco acima da tela e rola nativo; a pílula "↓ N linhas novas"; o Mac não rola
  junto. `make perf`.
  Feito (2026-12-15): `core/features/terminal/session_history.zig` e `cadex_terminal_history_frame`,
  `phoneHistory` no terminal, o `history` do `WebMirror`; na página
  `apps/macos/features/web/page/past.js` e a rolagem nativa (a inércia e a barra de seleção da C
  saíram: agora são as do iPhone). Conferido: o teste do núcleo (uma tela de qualquer linha, a vista
  no lugar, o quadro do Mac certo depois) e contra um Mac falso no preview (três telas pedidas de
  saída, o topo carrega até a linha 0 sem pular, 5 linhas de saída entram e a pílula diz "5 linhas
  novas", nenhum `scroll` ao Mac). Não rodado: `make perf` (antes da versão) e o iPhone.
- [x] G. Começar trabalho e trocar de agente: a folha Novo (pedido, projeto, conta, agente) pelo
  caminho do ADR 0033; deslizar de lado para o agente vizinho; o aviso do telefone abre o cartão do
  pedido e o ícone mostra quantos esperam.
  Feito (2026-12-15): `startAnswer` e `apps/macos/app/WebStartWiring.swift`; na página
  `apps/macos/features/web/page/new.js` e `apps/macos/features/web/page/swipe.js`; o aviso com `request` e
  `waiting`, e `isWatched` no `WebMirror`. Ficou de fora o seletor de agente da folha (só o Claude; a conta
  já escolhe). Conferido contra um Mac falso no preview: a folha abre com os projetos e as contas,
  Começar manda o pedido e entra no terminal novo na Leitura; deslizar vai ao vizinho e volta; o aviso
  de pedido acende o cartão. Os avisos de verdade e o número no ícone pedem o iPhone.
- [ ] H. Fechar: `docs/guides/phone.md` e o guia do agente; a linha do README; os termos no
  `docs/CONTEXT.md`; `make perf`; o dono usa um dia pelo iPhone e marca os critérios da spec.
  Feito (2026-12-15): o guia do celular reescrito no dia a dia (Início, Leitura, terminal, avisos), o
  web.enabled do guia do agente, a linha do README, os termos Início, Leitura, campo de mensagem,
  Novo e Histórico do telefone, e os critérios do plano 43 na spec. `make perf`: o Cadex Web dentro
  do orçamento (10 telas/s, 121 MB e 108 % de CPU no jorro; 68 MB sem telefone). Achado no caminho:
  o telefone de teste usava a porta 47102, que é a do Cadex do dono quando o Cadex Web dele está
  ligado; falava com o app do dono, punha um terminal dele em 44 colunas durante o teste e media 0
  telas/s, que passava calado. Agora usa a 47302, recusa um app com mais de um terminal e falha
  abaixo de 5 telas/s (`tools/perf/plan41.py`). Fora do plano: `memory_tool_hook_ms` passa do
  limite (2,35 a 2,6 ms contra 2,0; o engine da memória, que o plano 43 não toca).
  Rodada no iPhone com o dono (2026-12-15): o Início e o cabeçalho no nível do desenho (listas
  agrupadas, superfícies um degrau mais claras, Permitir cheio, selo de risco), a Leitura de uma
  sessão longa (comandos pela descrição, leituras e comandos seguidos numa linha, passou/falhou,
  sugestões), o teclado medido a cada quadro e aberto por um campo no topo, deslizar troca Leitura e
  Terminal. Com o teclado aberto não se seleciona texto (o iOS dá o toque longo ao campo); o dono
  aceitou. Falta marcar os critérios da spec.

Ordem: A a H. Depois da B o dono já sente a página nova; a E é a virada.

## Como validar
- `make check` ao fim de cada fase.
- A página contra um Mac falso (um WebSocket de teste) no preview do Cadex (`browser_*`), em 390x844,
  com prints; o lado do Mac pelos testes da feature `web`.
- O dono no iPhone, pela tailnet, antes de fechar cada fase.
- E e F: `make perf`, porque mexem no terminal e em leitura de disco.
