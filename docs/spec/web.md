# web

## Para que serve
Os terminais do Cadex no navegador do telefone, pela tailnet do dono: os projetos com os terminais
abertos, ver o que roda em cada um, digitar neles como no Mac, abrir terminais novos e abrir o que o
terminal mostra (HTML, imagem, PDF), com aviso no telefone quando um agente espera você
(`docs/adr/0043-cadex-web-on-the-tailnet.md`, plano `docs/plans/41-cadex-web.md`). Pedido do dono
em 2026-12-09. Só o terminal: nem gestão de projeto, nem de memória, nem uma conversa redesenhada
(o dono, 2026-12-09: a Conversa perde o /model, o /resume e o /config; "prefiro manter a
visualização de terminal"). A exceção é a conta do terminal: trocar e continuar noutra conta
entraram em 2026-12-10 (o dono: "o que senti falta no celular é o botão de trocar a conta; é muito
importante", e "o de continuar em outra conta também").

## Comportamento
### Ligar e abrir
- "Ligar ou desligar o Cadex Web" (web.toggle) liga e desliga; nas Configurações, Celular › Cadex
  Web (web.enabled, padrão desligado), acima do caminho por SSH. Ligado, vale de novo ao abrir o
  Cadex. Precisa de Máquinas da tailnet (machines.tailscale) ligado.
- "Mostrar o endereço do Cadex Web" (web.show-address) abre uma folha com o endereço
  (`http://<este-mac>:47102/`, ou o `https://<este-mac>.<tailnet>.ts.net/` com o HTTPS ligado),
  Copiar link e um QR code para a câmera do telefone, o link embaixo do código. Desligado, oferece
  ligar; sem a tailnet, a folha diz por quê, e o Cadex tenta de novo a cada 30 s.
- O item Celular da barra de baixo (`status-bar.md`; refeito em 2026-12-25) abre o cartão que diz se um
  telefone usa o Cadex: "Seu iPhone está ligado ao Cadex. Usado há 4 min." (o aparelho vem do navegador
  dele, e só o último é guardado). Dali se liga e desliga o Cadex Web, e "Ligar outro aparelho…" abre a
  folha acima, a única com o código.
- O link é sempre o mesmo para as mesmas configurações e o mesmo Mac: a página na Tela de Início fica
  presa ao endereço exato (protocolo, nome, porta), e os avisos também. Com o HTTPS ligado e o Mac com
  nome na tailnet, é o https mesmo antes de o Serve responder (se o Serve não subir, o cartão e a
  folha avisam, mas o link não muda); sem HTTPS, o http pelo nome; numa tailnet sem nomes, pelo 100.x.
- No telefone: o Tailscale na mesma conta, abrir o endereço, e no Safari "Adicionar à Tela de
  Início". Daí em diante, um ícone como de app, em tela cheia, sem a barra do Safari.

### Início
A caixa de entrada do trabalho dos agentes (`docs/adr/0049-cadex-web-inbox.md`; desenho aprovado em
`docs/design/web-v2/index.html`, plano 44 C), com o título grande "Início" e, na mesma linha à direita, o nome do Mac com a bolinha da conexão (o dono, 2026-12-15).
- **A linha da barra lateral do Mac** (o dono, 2026-12-24): o Início é plano, sem superfície por seção;
  cada linha tem o nó do estado num fio à esquerda (âmbar com halo esperando você, anel azul que
  respira trabalhando, verde terminou, vermelho falhou), o nome, o projeto numa coluna própria de
  largura fixa (a foto, senão o emoji ou as duas iniciais na cor dele) e, embaixo, o que o agente faz,
  pede ou disse por último. O nó não visto deixa o nome mais forte.
- **A conexão**, à direita do título: o nome do Mac; "atualizando" com o anel enquanto conecta; "Sem o
  Mac há N s", em âmbar, só depois de uma falha de verdade (a conexão que caiu ou não abriu) há mais de
  1 s. A tela não esmaece; os botões que dependem do Mac ficam apagados até ele voltar. Antes da
  primeira tela de início do Mac, "Precisa de você" diz "Conferindo os pedidos no Mac…", nunca "Nada
  esperando você" (o dono, 2026-12-24).
- O Início tem os terminais de **todas as janelas** do Mac e os da **gaveta** (em "Sem projeto"), um
  projeto por pasta (plano 44 A, 2026-12-24: só iam os da primeira janela).
- **Precisa de você**, em cima: cada pedido de agente é uma linha no fio com o que o responde embaixo,
  e todo terminal esperando você sem cartão também aparece, com **Abrir** na segunda linha, que vai ao
  terminal dele. Permissão com
  o hook esperando: a ferramenta, o comando ou arquivo inteiro, sem cortar, e **Negar** | **Permitir**
  (agents.deny e agents.approve, pelo id do pedido), com o título "Rodar no terminal" e, quando o
  comando apaga, sai do Mac ou força, um selo que diz ("Apaga", "Sai do Mac", "Forçado"); pergunta: as
  opções numa lista só (agents.answer) e, embaixo, o link "Abrir a conversa", que nunca parece uma
  resposta; o que não se responde daqui (sem hook, sem opções) tem "Abrir o terminal". Sem pedido, a
  seção diz "Nada esperando você"; o número de pedidos vai num selo âmbar ao lado do título.
  Permitir é o botão cheio da tela, como Novo e Começar. Permitir é sempre botão, nunca gesto. Respondido, o cartão diz "Permitido", "Negado" ou
  "Respondido: …" no lugar, encolhe e sai, e os de baixo sobem. O Mac só responde um pedido que a
  última tela mostrou, no estado em que mostrou; senão, um aviso diz por quê ("Já respondido no Mac").
- **Trabalhando** (os agentes e os comandos longos de shell, o comando em mono) e **Terminou** (o que
  terminou ou falhou e você não abriu, o mais recente primeiro, com a última frase do agente; o que
  falhou diz "Falhou há …" em vermelho), cada título com quantos: uma linha por terminal, com o nome, o
  projeto e, embaixo, o que ele diz que faz e há quanto tempo ("Rodando os testes · 3 min"). Tocar abre
  o terminal.
- **Visto** (o dono, 2026-12-24): o que terminou sai de Terminou quando você abre o terminal dele, no
  Mac ou no telefone, e sai sem mandar nada. No Mac, um terminal já com o foco conta ao ganhar o foco
  ou ao você sair dele; um agente que termina com você longe (tela apagada ou bloqueada, ou nada tocado
  há 2 min, a mesma regra dos avisos) fica não visto mesmo com o terminal em foco na tela.
- Cada projeto leva a foto dele, quando tem, como miniatura dentro da mensagem (nunca um caminho).
- **Projetos**, na ordem do Mac: a foto do projeto (ou o emoji, ou as iniciais na cor dele), o nome e,
  dobrado, um nó por terminal, como no Mac. Tocar abre o projeto, com os terminais no fio (os do
  projeto e os das tarefas, o nome como na barra lateral do Mac) e **Novo terminal**
  (project.new-terminal) e **Novo Claude** (project.new-claude); um projeto sem terminal mostra os
  dois botões direto; a aba nasce no Mac e a página entra nela. Os terminais da pasta pessoal ficam em "Sem projeto", no fim.
- **Novo**, embaixo, ao alcance do polegar (plano 43 G): uma folha de baixo para começar trabalho do
  telefone. Escrever ou ditar o pedido, escolher o projeto e a conta ("A do projeto" ou uma das contas
  do Claude do Mac) e **Começar**: o Mac abre o agente num terminal novo do projeto com essas palavras
  como pedido, pelo caminho da tela de início do Mac (ADR 0033 e 0036), e a página entra nele, na
  Leitura. Só o botão começa. **Só abrir um terminal** abre um shell no projeto. Arrastar a alça para
  baixo fecha; o que foi escrito fica.
- Atualiza ao vivo sem refazer a tela: as linhas ficam e mudam no lugar, e um toque no meio de uma
  atualização não se perde.
- Entrar num terminal desliza a tela da direita; voltar, ao contrário (o gesto da borda do iPhone não
  anima duas vezes). Com "reduzir movimento", só troca.

### Leitura
Ao lado do terminal de um agente, a aba **Leitura | Terminal** (`docs/adr/0049-cadex-web-inbox.md`,
plano 43 E). Um agente abre na Leitura; um shell, no terminal; a escolha do dono vale para aquele
terminal enquanto a página está aberta.
- O trabalho do agente como texto, lido do registro da sessão do Claude Code, na **coluna de
  bolinhas** do terminal do Claude (o dono, 2026-12-24): bolinha na cor do texto = o que o agente diz;
  verde = ferramenta que deu certo; vermelha = falhou; anel girando = ainda roda; ✻ em cinza =
  "Trabalhou por 6 min 12 s" (o tempo que o Claude Code grava ao fim do turno, ou contado pelas horas
  das entradas num turno interrompido). Cada **turno**, da mensagem do dono ao fim do trabalho, abre
  com uma linha fina com a hora e quanto durou ("agora" enquanto roda); o balão é só do dono. A
  narração do meio vai menor e mais apagada; a **resposta final** do turno, em texto cheio. O Markdown
  do agente sai formatado: títulos, listas (numeradas também), citações, código, links e **tabelas de
  verdade**, que rolam de lado com a primeira coluna parada. Cada ferramenta é uma linha com ícone
  ("Leu docs/spec/web.md", o comando do Bash, o arquivo editado com +N −M) que abre no diff ou na
  saída; a que falhou diz "falhou", e um comando que testa ou confere (test, check, lint, build) diz
  "passou" sem abrir. Um comando diz o que faz pela descrição que o Claude Code dá a ele, e o comando
  inteiro aparece ao abrir. **Só o que veio na mesma resposta** vira uma linha ("Leu 3 arquivos",
  "Rodou 2 comandos", "1 falhou"), e cada comando nela abre a própria saída. No fim, o que o agente
  faz agora, com o anel girando, enquanto trabalha.
- **Leitura | Terminal** é o controle Trabalho | Arquivos da barra do Mac: o trilho do texto a 0,07, o
  escolhido a 0,14, sem linha nem sombra.
- **Subagentes**: cada um é um cartão no fluxo com o estado dentro (anel azul rodando, verde terminou,
  vermelho falhou, do tamanho das bolinhas, na primeira linha), o que faz na primeira linha e, embaixo, o tipo com "rodando · 32 s · 5 ferramentas" ou "terminou · 48 s · 9
  ferramentas". Enquanto algum roda, "N subagentes rodando · M terminou" fica embaixo do controle e
  abre a lista numa folha. Tocar num abre a Leitura dele, só para ler: só a seta de voltar, o título
  cortado com "…", o pedido do Claude numa caixa que não é balão e, no lugar do campo, "Um subagente
  responde ao Claude, não a você"; voltar devolve a Leitura da conversa no mesmo lugar.
  Rolagem e seleção do iPhone. Vão as últimas 300 entradas e depois só as novas, a cada segundo. No
  telefone uma resposta vai até 20 mil caracteres e a saída de uma ferramenta até 20 linhas (a aba do
  Mac continua curta). Cada entrada diz de que resposta e de que chamada é e a hora, e os subagentes da
  conversa vão junto, cada um com a Leitura dele pelo registro dele (plano 44 B).
- Lendo, o terminal do Mac não muda de tamanho: só a aba Terminal o põe na largura do telefone.
- **O campo de mensagem**: escrever, ditar e corrigir; cresce até 6 linhas; o retorno do iPhone pula
  linha e o botão redondo envia. A mensagem entra na aba do Mac como as palavras do dono (ADR 0036),
  colada de uma vez e com Enter, até 64 KB (também o que se cola no terminal; além disso o telefone
  diz que não foi enviado). Com o agente trabalhando e nada escrito, o botão é **Parar** (Esc).
  As sugestões acima dele (Continuar, Mostra o diff, Roda os testes) saíram: o dono nunca as usou
  (2026-12-24). O campo flutua sobre o fim do
  texto, que esmaece embaixo dele. Com o teclado aberto, o campo segue o teclado medido a cada quadro, e
  arrastar onde nada rola (o cabeçalho, o campo) não move a tela inteira (o dono, no iPhone, 2026-12-15). Sem conexão, a mensagem fica "Aguardando o Mac" e vai, uma vez, quando ele volta; recusada, um aviso
  diz por quê e o texto volta ao campo, para consertar ou mandar de novo (o dono, 2026-12-24: o balão
  ficava preso na conversa). Esperando você, o campo dá lugar a "O Claude espera você" com
  **Abrir o terminal** (o cartão do Início também responde).
- Sem registro para ler (outro agente, um Claude sem sessão gravada), a Leitura diz que o terminal
  mostra tudo.

### O tema
- O telefone segue o tema do Mac (o dono, 2026-12-24): o Mac manda o fundo e o texto do tema e a página
  deriva as outras cores com as mesmas receitas do Mac; as cores de estado são as do Cadex em todo
  tema. Com o **Vidro** do Mac, o fundo já borrado vai uma vez, numa camada fixa atrás da página, e as
  superfícies levam os alfas do Mac. Todo o chrome é vidro, como no Mac (o dono, 2026-12-24: a conta,
  o Novo, as teclas, os chips, o código e a primeira coluna das tabelas tinham ficado sólidos): a tinta
  da janela no piso (0,62) no Início e na Leitura, sem chão a mais; cada pedido a 0,7 com a linha do
  cartão; as superfícies da Leitura a 0,5 sem contorno; a tabela um cartão a 0,7 por igual, a coluna
  parada da mesma cor; chips, campos, avatares, teclas e código nos véus do Mac (a cor do texto a 6 a
  14%); as folhas e os menus (conta, Novo, subagentes, ⋯, o visualizador) com o próprio fundo borrado
  dentro, alinhado com a camada de trás, sob uma tinta mais densa (0,78), vidro fosco sem desfoque; o
  campo mais denso com a conversa esmaecendo embaixo. Só os botões principais (enviar, Novo, Começar)
  ficam sólidos, como no Mac. Sem desfoque ao vivo (`backdrop-filter`), que pesa na rolagem do iPhone.

### Um terminal
- A tela do terminal como no Mac, ao vivo, com as cores do tema; digitar nela chega no terminal do
  Mac, e o que se digita no Mac aparece no telefone. Vale para o Claude (com o /model, o /resume, o
  /config e os menus por setas) e para um shell qualquer.
- O desenho (o dono, 2026-12-09, sobre as telas em https://claude.ai/artifact/Mx5xgMqJr8XrJ8KmRakvFU):
  - **Na largura do telefone:** enquanto a página mostra um terminal, ele passa a ter as colunas e
    as linhas que cabem no telefone (umas 44 colunas com a letra de 13 pt), e o programa (o Claude, um
    shell) se redesenha nesse tamanho. A aba no Mac fica do mesmo tamanho nesse tempo, e volta ao
    dela quando a página sai do terminal, vai para o fundo ou fecha. O cabeçalho diz o projeto e o
    estado; as colunas saíram dele (2026-12-15: diziam nada ao dono).
    O teclado aberto não muda o tamanho: cobre as linhas de cima e a página mostra as últimas (ou a
    do cursor). Avisado a cada abrir e fechar, o Claude reimprimia a conversa no histórico a cada
    toque (o dono, 2026-12-15).
  - **Digitar como no Mac:** tocar na tela do terminal abre o teclado do iPhone e o que se digita
    entra direto no terminal, com o cursor no prompt; não há campo de texto à parte. O corretor e o
    ditado valem: uma palavra corrigida pelo iPhone vira apagar e digitar a certa.
  - **Uma fileira de teclas, sempre a mesma** (o dono, 2026-12-10, depois de usar no iPhone: a
    fileira que mudava com o teclado e com o agente fazia errar o toque): `esc` | ◀ ▲ ▼ ▶ | ⋯ ⏎, em
    três grupos, cada tecla com 44 pt ou mais, cabendo num iPhone de 375 pt. Nenhuma tecla muda de
    tamanho, lugar ou conjunto, com o teclado aberto ou fechado e o que quer que o agente faça; a
    fileira fica colada em cima do teclado aberto e embaixo (área segura) com ele fechado.
  - **As setas** são as teclas principais: as quatro sempre, do mesmo tamanho, e segurar repete
    (depois de 400 ms, a cada 80 ms).
  - **⏎ é o único jeito de enviar** (o Return), na cor de destaque. O retorno do teclado do iPhone
    pula linha: manda ^J (LF), que no prompt do Claude Code é nova linha (conferido em 2026-12-10 no
    Claude Code 2.1: duas linhas no prompt, nada enviado, e o ⏎ envia as duas) e num shell roda o
    comando como o Enter.
  - **⋯** abre um menu em cima da fileira, que cresce do botão e fecha na escolha, num toque fora ou
    no Esc. Cada item diz o que faz, com o ícone e a tecla em cinza à direita (plano 43 C): Parar o
    agente, em vermelho e primeiro (dois ^C a 150 ms, o que o Claude pede para parar ou sair),
    Buscar no histórico (^R), Limpar a tela (^L), Sair (^D),
    Ctrl + uma letra… (a próxima letra digitada vai com Ctrl; "Ctrl + _" na tela até a letra ou um
    toque que cancela), Colar (a área de transferência do iPhone, que só se abre no endereço
    HTTPS; recusada, uma linha diz). Não há Tab nem ^C na fileira; o teclado abre com um toque na
    tela e fecha com outro, com um toque no cabeçalho ou pelo ✓ do iPhone; na Leitura, um toque no
    texto fecha o do campo de mensagem (o dono, 2026-12-15: tocar fora não fechava).
  - **Modo:** com um agente no terminal (o estado dele na lista, ou o modo no rodapé do Claude), um
    botão ao lado do nome manda o Shift-Tab, que troca o modo do Claude Code; ele mostra o modo lido
    nas últimas linhas da tela (Manual, Editar, Plano, Auto) ou só "Modo".
  - **A conta** (o dono, 2026-12-10): ao lado do Modo, a conta do terminal (a do Claude que roda
    nele, senão a em que um `claude` digitado ali abre, como a barra de cima do Mac diz do terminal
    com foco) com o uso dela (âmbar de 70 %, vermelho de 90 %), quando o Mac já o leu. O toque abre
    um modal no meio da tela com um cartão por conta do Claude do Mac: o nome, "Neste terminal" na
    de agora, e duas barras, a da sessão de 5 horas e a da semana, cada uma com o uso e quando
    reinicia ("reinicia em 2 h 10 min", "reinicia ter., 11:27"), verde, âmbar de 70 % e vermelha de
    90 %. Um toque fora dele fecha; o toque em qualquer ponto do cartão escolhe a conta (o dono,
    2026-12-10: "qualquer clique no card já tem que fazer essa parada"). Escolher uma faz o
    mesmo que o clique no cartão de contas do Mac (`docs/spec/agents.md`, Trocar de conta), só que
    neste terminal, e sem trazê-lo para a frente no Mac: com o Claude, ele encerra e a mesma
    conversa continua na outra conta no mesmo terminal ("Continuando em <conta>"); sem ele, a conta
    vira a do próximo `claude` ("O próximo claude vai em <conta>"). Com o Claude, cada conta tem
    também **Terminal novo**, no canto do cartão: a conversa continua naquela conta num terminal novo do projeto (o
    mesmo comando da troca: a conversa copiada com `--fork-session`, senão o "Continue in…" da
    memória), este fica como está, e a página entra no novo. O modal fecha e um aviso diz o que
    houve; um erro fica numa linha dentro dele. Com o Claude, o topo do modal escolhe como ele
    continua (o dono, 2026-12-10): **Mesma conversa** (o padrão, o caminho acima) ou **Com
    briefing**, uma conversa nova na outra conta que começa do briefing da memória, como a linha
    "nova, com o briefing" da troca de conta no ⌘K do Mac; vale para o toque no cartão e para
    Terminal novo. Com o Claude, o título do modal é "Continuar em outra conta"; sem ele, "Contas". Uma conta que precisa de login de novo é recusada
    ("abra pelo Mac"). O Mac manda só nome, id, uso e reinício das duas janelas de cada conta, nunca login, token ou e-mail, e
    a página só pode nomear um terminal e uma conta que ele mostrou.
  - O histórico fica no telefone e a tela rola como qualquer página do iPhone, com inércia e o
    elástico, sem mexer na vista do Mac (plano 43 F): o Mac manda uma tela de linhas por vez, pelo
    número da primeira, perto do topo vem mais, e o que a saída empurra para cima entra sozinho. Longe
    do fim, a pílula diz **N linhas novas** (ou **Voltar ao fim**) e um toque desce. Segurar uma linha
    a seleciona com as alças e o Copiar do próprio iPhone, com o teclado fechado; com ele aberto, o iOS
    dá o toque longo ao campo com foco e nada se seleciona, o que o dono aceitou (2026-12-15). Caminhos e endereços são sublinhados e
    tocáveis. As teclas são os ícones Phosphor.
    Deslizar de lado num agente troca Leitura e Terminal, como o controle em cima os mostra (para a
    esquerda, o Terminal; o dono, 2026-12-15); num shell, sem as duas, vai ao terminal vizinho, na
    ordem do Início (quem espera você, quem trabalha, quem terminou, os outros), com a tela deslizando junto; as bordas de 24 px ficam com o iPhone e
    código ou diff que rolam de lado ficam com o gesto (plano 43 G).

### Abrir o que o terminal mostra
- Um caminho de arquivo ou um endereço na tela do terminal é tocável, como o ⌘+clique no Mac.
- Arquivo abre numa tela da página: HTML funcionando (com o CSS e as imagens da pasta dele), imagem,
  PDF, vídeo, áudio, Markdown formatado, código como texto; Word, Excel e PowerPoint pelo Quick Look
  do iPhone. Todo arquivo tem **Baixar**, que salva no telefone (Arquivos do iOS).
- Um endereço local (`localhost:3000`, `127.0.0.1:5173`) abre passando pelo Mac, como no preview do
  Cadex; um endereço de fora abre no Safari.

### Avisos no telefone
- Com a página na tela de início do iPhone e o HTTPS ligado, o telefone avisa quando um agente espera
  você (permissão ou pergunta) e quando termina, mesmo com a página fechada; tocar no aviso abre o
  terminal dele. O aviso vai cifrado pelos servidores de push da Apple, que não leem o texto (ADR
  própria na fase F).
- A primeira vez, a página pede a permissão de avisos do iOS com um botão (o iOS só pergunta a partir
  de um toque).
- Tocar num aviso leva sempre ao terminal dele, também o de um pedido (o dono, 2026-12-24; antes o
  pedido abria o cartão no Início). O iOS congela a página no fundo e às vezes a carrega de novo, e o
  toque se perdia: ele fica anotado no telefone e a página o lê ao voltar à vista. Um aviso de antes
  de o Cadex reabrir acha o mesmo terminal; se ele já fechou, a página diz. O ícone mostra quantos esperam
  você. Um terminal que o telefone já está olhando não avisa (plano 43 G).
- Quando o telefone avisa (o dono, 2026-12-15: avisava de tudo na hora, com ele no Mac): na hora,
  se você está longe do Mac (a tela dormindo ou bloqueada, ou nada tocado há 2 min); senão, um pedido
  que segue sem resposta depois de 30 s e uma parada ("terminou", "falhou") que segue sem você ver
  depois de 2 min, para o agente que acabou logo depois de você sair não se perder. O que vai é o de
  sempre: pedidos, "terminou" e "falhou". O texto é o do Mac (AgentNotifyText): o que houve e a conversa no título
  ("Claude terminou · Handoff sobre os testes"), o que ele disse e o projeto no corpo (a primeira
  linha da última resposta; "1 shell still running" não dizia nada, o dono em 2026-12-15).

### Ficar ligada
- Pelo HTTPS, o ícone abre na hora, mesmo com o Mac longe: o service worker guarda os arquivos da
  página e a página guarda os nomes, estados e fotos da última tela de início e o último tema (nunca
  pedido, conversa, o que o agente diz nem a tela de um terminal), que aparece com "atualizando" até o
  Mac responder, sem dizer que nada espera você. Quando o Mac
  tem arquivos novos da página, os guardados saem e ela recarrega (plano 43 D).
- A página religa sozinha quando volta do fundo ou a rede troca, e retoma onde estava, sem
  recarregar. Uma queda de menos de 1 s não mostra nada; depois, "Sem o Mac há N s" (no Início ao lado
  do título, num terminal numa linha âmbar pequena), sem esmaecer a tela e sem o porquê provável (o
  dono, 2026-12-15 e 2026-12-24). O que se
  toca ou digita sem conexão não vai para fila: um aviso diz que não foi enviado (2026-12-15). A
  exceção é a mensagem do campo da Leitura, que fica "Aguardando o Mac" e vai quando ele volta.

## Mensagens (o que a página desenha)
JSON pelo WebSocket. Um campo com `?` só vem quando há o que dizer; a página ignora tipo e campo que
não conhece. Tempos em segundos desde 1970.

### Mac → telefone
- `home`: `{type, projects: [Projeto], waiting: [Pedido], accounts: [Conta]}`.
  - Projeto: `{id (a pasta), name, terminals: [Terminal], tint? ("#RRGGBB"), emoji?, picture?
    (data:image/png;base64, 64 × 64)}`.
  - Terminal: `{id, name, state? ("working" | "needs" | "done" | "failed" | "idle"; sem ele é shell),
    since? (desde quando está no estado; num shell, quando o comando começou), account?, claude? (true),
    doing? (o que o agente diz que faz; no que falhou, por quê), unseen? (true: terminou ou falhou e
    não foi aberto), ask? (a frase do pedido, quando precisa de você), last? (a primeira linha da última
    resposta de quem terminou; pode faltar), command? (o comando que o shell roda, nome curto)}`.
  - Pedido: `{id, who, project, ask, since, kind ("permission" | "question" | "blocked"), title,
    terminal?, detail?, canAnswer? (true), options? ([texto])}`. `blocked`: o terminal precisa de você
    e não há cartão (`id` "blocked:<terminal>", `title` ""); só se abre o terminal.
- `theme`: ao entrar e a cada mudança: `{type, dark, standard (true: Cadex Night, os valores dos
  mockups como são), chrome, text, accent ("#RRGGBB"), glass?}`. `glass` só com a janela translúcida:
  `{wallpaper (data:image/jpeg;base64, 390 px de largura, já borrado), opacity (o controle do Mac,
  0.1 a 1), tint (alfa do fundo da janela sobre a imagem), card (alfa das superfícies das páginas, 0.5),
  page (alfa do chão do quadro, 0.55), boardCard (alfa do cartão do quadro, 0.7)}`.
- `transcript`: `{type, terminal, agent? (a Leitura de um subagente), full (true: troca tudo),
  entries: [Entrada], none? (true: não há registro)}`.
  - Toda entrada: `{k, t?}`. `me`: `{text}`. `say`: `{text, msg?}`. `tool`: `{name, subject, note,
    diff: [[0 ou 1, linha]], added, removed, msg?, use?}`. `result`: `{lines, more, failed, use?}`.
    `turn`: `{seconds}` (a duração que o Claude Code grava ao fim do turno; um turno interrompido não
    tem, e a página conta pelos `t`).
  - `msg` é a resposta do modelo (message.id): só o que tem o mesmo é da mesma resposta. `use` é a
    chamada (tool_use_id): liga o resultado à ferramenta, e o subagente ao cartão dele.
- `subagents`: `{type, terminal, agents: [{id, toolUseId, type, description, running, tools,
  started?, duration? (só parado)}]}`, o mais novo primeiro, no máximo 20; junto de toda `transcript`
  inteira e depois quando muda. Um `<task-notification>` da conversa marca o subagente como parado.
- `prompted`: `{type, id, ok, error?}`. `dropped`: `{type, terminal, error}` (texto do terminal além do
  limite).

### Telefone → Mac
- `{type: "read", terminal, agent?}`: a Leitura da conversa, ou a do subagente `agent` (um `id` da
  lista). `{type: "unread"}` para de ler; como `leave`, conta o terminal como visto.

## Estados
- **Cadex Web desligado:** o endereço não responde (o Safari diz que não achou o servidor).
- **Sem Tailscale no Mac:** web.toggle diz "O Cadex Web precisa do Tailscale" e não liga.
- **Carregando:** o Início na hora, com "atualizando" e "Conferindo os pedidos no Mac…"; nunca uma
  tela branca nem a tela "Conectando ao Mac…".
- **Vazio:** sem projeto aberto no Mac, "Nenhum projeto aberto no Cadex".
- **Sem conexão:** a última tela fica como estava; o Início diz "Sem o Mac há N s" ao lado do título e,
  num terminal, uma linha âmbar pequena diz o mesmo. Abrindo, só "atualizando".

## Casos de borda
- Aparelho de outra pessoa na tailnet (compartilhada) -> a conexão fecha sem resposta (WhoIs).
- Uma página de outro site aberta no telefone do dono -> o WebSocket recusa (a Origin não é a dele).
- Pelo IP da rede local ou por 127.0.0.1 -> ninguém responde.
- A aba fecha no Mac com a página nela -> volta aos projetos com "O terminal foi fechado no Mac".
- Terminal jorrando saída -> a tela atualiza no máximo 10 vezes por segundo; o Mac não sente.
- Dois telefones (ou telefone e iPad) no mesmo terminal -> os dois veem e escrevem.
- Arquivo enorme -> Baixar manda em partes; a visualização de texto mostra o começo e diz o tamanho.
- Avisos negados no iOS -> a página segue sem eles e diz como ligar nos Ajustes.
- Trocar a conta de um Claude que não encerra -> o Mac desiste em 10 s com um bipe, como no Mac; o
  telefone já disse "Continuando em <conta>" e a tela mostra o Claude de antes.

## Critérios de aceite
- [ ] Do iPhone, com só o Tailscale instalado, o QR code abre a página e "Adicionar à Tela de Início"
  dá um ícone que abre em tela cheia.
- [ ] Os projetos mostram os terminais abertos no Mac, e o estado de um agente muda na página em até 1 s.
- [ ] Novo terminal e Novo Claude num projeto abrem a aba no Mac e a página entra nela.
- [ ] Num terminal, o que se digita no telefone roda no Mac e o que muda no Mac aparece no telefone.
- [ ] Aberto no telefone, o Claude se redesenha na largura dele; a aba do Mac volta ao tamanho ao sair.
- [ ] O /model do Claude abre e se escolhe pelo telefone.
- [ ] Um HTML, um PDF e uma imagem tocados na tela do terminal abrem na página e Baixar salva no iPhone.
- [ ] Um `localhost:3000` tocado abre a página do servidor do Mac.
- [ ] Com a página fechada, o iPhone avisa quando o Claude pede permissão, e o toque abre o terminal.
- [ ] Pela rede local e por 127.0.0.1 a porta não responde; de um aparelho de outro usuário, fecha.
- [ ] Num terminal com Claude, escolher outra conta pelo modal continua a mesma conversa nela no
  mesmo terminal, sem mudar o foco do Mac; Terminal novo abre a conversa noutro terminal e a página
  entra nele; sem Claude, a conta escolhida é a do próximo `claude`.
- [ ] A página volta do fundo (bloquear e desbloquear o iPhone) e religa sozinha.
- [ ] `make perf`: página aberta num terminal jorrando dentro do orçamento; página fechada, custo zero.
- [ ] No Início, Permitir e Negar respondem o pedido de um agente sem abrir o terminal, e o cartão sai
  no lugar; um pedido já respondido no Mac diz "Já respondido no Mac" (plano 43 B).
- [ ] Um agente abre na Leitura: as palavras do dono, as do agente e cada ferramenta que abre no diff;
  a mensagem do campo entra na aba do Mac com Enter, e o terminal do Mac não muda de tamanho lendo
  (plano 43 E).
- [ ] Sem conexão, a mensagem fica "Aguardando o Mac" e vai uma vez quando ele volta (plano 43 E).
- [ ] O terminal rola o histórico com a inércia do iPhone sem mexer na vista do Mac, e a pílula conta
  as linhas novas (plano 43 F).
- [ ] Pelo ícone em HTTPS, a página abre na hora com o Mac longe, esmaecida (plano 43 D).
- [ ] Novo começa um agente com o pedido num projeto e conta escolhidos, e a página entra nele;
  deslizar de lado vai ao terminal vizinho (plano 43 G).
- [ ] No iPhone, tocar num aviso, de pedido ou não, leva ao terminal dele com a página fechada, no
  fundo e aberta noutro terminal; o ícone mostra quantos esperam (o dono, 2026-12-24).
