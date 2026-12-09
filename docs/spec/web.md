# web

## Para que serve
O Cadex no navegador do telefone, pela tailnet do dono: ver os projetos, os terminais e as conversas
dos agentes, responder o que precisa de você, abrir sessões e baixar o que o agente gerou, sem
digitar nada num terminal (`docs/adr/0043-cadex-web-on-the-tailnet.md`, plano
`docs/plans/41-cadex-web.md`). Pedido do dono em 2026-12-09.

## Comportamento
### Ligar e abrir
- "Ligar ou desligar o Cadex Web" (web.toggle) liga e desliga; nas Configurações, Celular › Cadex
  Web (web.enabled, padrão desligado), acima do caminho por SSH. Ligado, vale de novo ao abrir o
  Cadex. Precisa de Máquinas da tailnet (machines.tailscale) ligado.
- "Mostrar o endereço do Cadex Web" (web.show-address) abre uma folha com o endereço
  (`http://<este-mac>:47102/`, ou o `https://<este-mac>.<tailnet>.ts.net/` com o HTTPS ligado),
  Copiar link e um QR code para a câmera do telefone. Sem a tailnet, a folha diz por quê, e o Cadex
  tenta de novo a cada 30 s.
- No telefone: o Tailscale na mesma conta, abrir o endereço, e no Safari "Adicionar à Tela de
  Início". Daí em diante, um ícone como de app, em tela cheia.
- "Usar HTTPS no Cadex Web" (web.https) roda `tailscale serve` para a porta, como o
  machines.share-port; desligar desfaz só o que o Cadex ligou.

### Início
- A fila **Precisa de você** em cima: cada sessão esperando permissão ou resposta, com o projeto, a
  aba e o pedido; tocar abre a aba.
- Embaixo, os projetos na ordem do Mac, cada um com as abas: nome, ícone do agente, estado
  (trabalhando, esperando, pronto, falhou) e há quanto tempo mudou. Atualiza ao vivo.
- Em cada projeto: **Novo terminal** (project.new-terminal) e **Novo Claude** (project.new-claude); a
  aba nasce no Mac e a página entra nela.

### Uma aba
- Duas visões, trocadas no topo: **Conversa** (só em aba com agente; a de abertura) e **Tela**.
- **Conversa:** as mensagens do dono, as respostas em Markdown formatado, cada ferramenta numa linha
  recolhida ("Edit · PreviewBar.swift"; tocar mostra o diff ou as primeiras linhas do resultado, em
  vermelho se falhou). Abre nas últimas 200 entradas; rolar para cima traz as anteriores. O
  raciocínio (thinking) não aparece.
- Em baixo da conversa, o estado ao vivo: "trabalhando · Bash", "esperando você", "pronto".
- **Pedido de permissão:** um cartão com o pedido e os botões Sim, Sim sempre e Não
  (agents.approve, agents.deny). **Pergunta com opções:** as opções viram botões (agents.answer).
- **Caixa de texto** em baixo: Enviar digita o texto na aba do Mac e dá Enter. O texto aparece no Mac.
- **Tela:** a tela do terminal como está no Mac, com as cores do tema, cabendo na largura do
  telefone (a fonte diminui; pinçar aumenta e rola de lado). Rolar para cima mostra o histórico.
  Uma barra de teclas sobre o teclado: Esc, Tab, Ctrl+C, setas, Enter.
- O telefone olhando não muda o tamanho da aba no Mac.

### Comandos
- Um botão abre a lista dos comandos que a página pode rodar, com busca, como o ⌘K. Cada um roda pelo
  id no registro do Mac. A lista começa com: novo terminal, novo Claude, nova tarefa, aprovar,
  negar, responder, hibernar, parar o agente, manter o Mac acordado (power.toggle).
- Comando fora da lista é recusado pelo app mesmo que a página peça.

### Arquivos
- Em cada projeto, **Arquivos**: a árvore da pasta (só leitura, respeitando o .gitignore) e, em cima,
  os arquivos que os agentes do projeto escreveram ou mudaram hoje.
- Abrir mostra o arquivo na página: HTML funcionando (com o CSS e as imagens da pasta), imagem, PDF,
  vídeo, áudio, Markdown formatado, código como texto; Word, Excel e PowerPoint pelo Quick Look do
  iPhone. Todo arquivo tem **Baixar**, que salva no telefone (Arquivos do iOS).

### Ficar ligada
- A página religa sozinha quando volta do fundo ou a rede troca, e retoma onde estava, sem
  recarregar. Enquanto religa, uma linha discreta "Reconectando…".

## Estados
- **Cadex Web desligado:** o endereço não responde (o Safari diz que não achou o servidor).
- **Sem Tailscale no Mac:** web.toggle diz "O Cadex Web precisa do Tailscale" e não liga.
- **Carregando:** o esqueleto da lista de projetos; nunca uma tela branca.
- **Vazio:** sem projeto aberto no Mac, "Nenhum projeto aberto no Cadex" e Abrir projeto recente.
- **Sem conexão:** a última tela fica, apagada, com "Sem conexão com o Mac" e o porquê, quando se sabe
  (Mac dormindo, Cadex fechado, Tailscale desligado no telefone).

## Casos de borda
- Aparelho de outra pessoa na tailnet (compartilhada) -> a conexão fecha sem resposta (WhoIs).
- Pelo IP da rede local ou por 127.0.0.1 -> ninguém responde.
- A aba fecha no Mac com a página nela -> volta ao início com "A aba foi fechada no Mac".
- `/clear` ou `--resume` na sessão -> a Conversa troca para o log novo sozinha.
- Log ilegível ou de versão nova do Claude Code -> as linhas que não se entende são puladas; se nada
  se lê, a aba abre na Tela com "Não consegui ler a conversa".
- Aba com o Codex -> abre na Tela (a Conversa do Codex vem depois).
- Terminal jorrando saída -> a Tela atualiza no máximo 10 vezes por segundo; o Mac não sente.
- Dois telefones (ou telefone e iPad) na mesma aba -> os dois veem e escrevem.
- Arquivo enorme -> Baixar manda em partes; a visualização de texto mostra o começo e diz o tamanho.

## Critérios de aceite
- [ ] Do iPhone, com só o Tailscale instalado, o QR code abre a página e "Adicionar à Tela de Início"
  dá um ícone que abre em tela cheia.
- [ ] O início mostra os projetos e as abas do Mac, e o estado de um agente muda na página em até 1 s.
- [ ] A Conversa de uma aba com o Claude mostra as mensagens, as respostas formatadas e as
  ferramentas; uma entrada nova aparece em até 1 s depois de gravada.
- [ ] Um pedido de permissão aparece como cartão, e Sim na página destrava o Claude no Mac.
- [ ] O texto mandado pela caixa aparece na aba do Mac e o Claude responde.
- [ ] A Tela mostra o mesmo que o Mac; a aba do Mac não muda de tamanho.
- [ ] Novo Claude num projeto abre a aba no Mac e a página entra nela.
- [ ] Um HTML, um PDF e uma imagem que o agente gerou abrem na página e Baixar salva no iPhone.
- [ ] Pela rede local e por 127.0.0.1 a porta não responde; de um aparelho de outro usuário, fecha.
- [ ] A página volta do fundo (bloquear e desbloquear o iPhone) e religa sozinha.
- [ ] `make perf`: página aberta num terminal jorrando dentro do orçamento; página fechada, custo zero.
