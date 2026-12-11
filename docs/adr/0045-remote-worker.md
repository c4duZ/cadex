# 0045 — A máquina forte: o `cadexd` numa entrada só da tailnet, arquivos pelo git, contas pelo id

Data: 2026-12-10 · Status: proposta (o plano foi pedido pelo dono em 2026-12-10; revista no mesmo
dia com o que o herdr provou, conferido no código dele, e com a página só do telefone) · Detalha o completo de
`docs/adr/0031-run-on-remote.md` · Apoia-se em `docs/adr/0022-terminal-daemon.md`,
`docs/adr/0030-installed-tailscale.md` e `docs/adr/0007-one-step-install.md` · Plano
`docs/plans/42-remote-worker.md`

## Contexto
O dono quer tirar o trabalho do Mac, que é fraco, e pôr no PC de casa (o Ubuntu do WSL) ou numa
VPS: abrir terminais e Claudes lá pela barra lateral do Mac e rodar várias tarefas de uma vez
(2026-12-10). A ADR 0031 já decidiu o mínimo (uma aba ssh) e, para depois, o `cadexd`: o núcleo Zig
sem janela num Linux. Faltava decidir como ele chega lá, como fala com o Mac, como os arquivos vão
e voltam e como as contas do Claude de lá se ligam às daqui.

Pesquisa de 2026-12-10 (subagentes):
- **Zed, VS Code e Warp:** o Zed remoto manda um servidor sem janela por ssh para
  `~/.zed_server`, e os terminais rodam lá; o VS Code Remote-SSH e o Warp fazem parecido.
- **Sincronizar arquivos:** o Mutagen tem builds oficiais com código SSPL e pede deixar o `.git` de
  fora; o Syncthing espera 10 s e cria arquivos de conflito; o iCloud corrompe `.git`.
- **O herdr** (herdrdev/herdr, conferido no código, commit fc0f99a) resolve o mesmo caso com
  terminais e agentes:
  - liga o cliente ao servidor por `ssh <host> herdr remote-client-bridge`, um stdio até um socket
    unix, sem porta TCP;
  - negocia uma geração de protocolo e capacidades, e app novo não reinicia o servidor que roda;
  - lê o estado do Claude pela tela e usa o hook só para o id da sessão, depois de desistir dos
    hooks de estado, que deixavam estado velho;
  - reabre o Claude com `claude --resume <id>` quando o servidor volta.
- **WSL:** o WSL2 desliga a distro uns 15 s depois que a última janela do WSL fecha, mesmo com
  systemd. Só `instanceIdleTimeout=-1` e `vmIdleTimeout=-1` no `.wslconfig` evitam isso (docs da
  Microsoft e microsoft/WSL#13291).

## Decisão
- **Uma entrada só na tailnet, para o Mac e para o telefone.**
  - O `cadexd` escuta só no `localhost` do remoto. O `tailscale serve` dele o põe na tailnet, em
    HTTPS com WebSocket, e diz quem chama (`Tailscale-User-Login`). O `cadexd` só aceita o usuário
    do dono, como o Cadex Web do Mac.
  - O Mac e a página do telefone falam com ele pela mesma entrada, com as mesmas mensagens. O dono
    quer uma página só com todas as máquinas, e o telefone precisa dessa entrada de qualquer jeito.
  - Por isso o Tailscale do PC fica dentro do WSL.
- **O ssh fica nos bastidores.**
  - Leva o binário estático para `~/.cadex/bin` do remoto, com a confirmação do dono, e o sobe se
    não estiver no ar.
  - Faz o `git fetch` do trabalho e o túnel do servidor de desenvolvimento.
  - É um ssh gerenciado: o config do dono primeiro, keepalive de 15 s e um ControlMaster próprio.
    Com o Tailscale SSH, sem chave para gerir.
  - Nada a instalar à mão (ADR 0007). Claude Code, git e gh são do remoto: o Cadex confere e oferece
    instalar pelos instaladores oficiais, com confirmação.
- **O telefone vê todas as máquinas numa página só.** A página, servida pelo Mac e guardada no
  telefone, conecta direto em cada máquina e agrupa projetos e terminais por dispositivo. Com o Mac
  fechado, ela abre do mesmo jeito e mostra o PC.
- **Protocolo versionado à parte do app.** A geração e as capacidades só crescem.
  - App novo instala o binário novo, mas só reinicia o `cadexd` rodando quando o protocolo não é
    mais compatível, e com a confirmação do dono, porque reiniciar mata os terminais.
  - Reconexão em segundo plano nunca instala, atualiza nem reinicia.
- **Terminais transmitidos, não sincronizados.** O PTY e o processo ficam lá; o `cadexd` manda o
  replay e o fluxo cru de saída (a segunda tela do daemon), e o Mac faz o parse e desenha.
  - Só a aba remota à vista recebe o fluxo; as outras, o estado e o replay ao aparecer.
  - Até o `cadexd` existir, o tmux do remoto faz a sessão sobreviver à conexão que cai.
- **Servidores de lá chegam por túnel.** Uma porta nova em LISTEN de um processo da tarefa (lida em
  `/proc`) vira um túnel do ssh no `localhost` do Mac (`ssh -O forward`), aberto no preview. O
  telefone a vê pelo "Share on Tailnet".
- **O Claude volta sozinho na mesma conversa.** O id da sessão vem do hook `SessionStart`. Quando a
  máquina volta, o Cadex roda `claude --resume <id>` com o `CLAUDE_CONFIG_DIR` da conta, na pasta
  da tarefa. O estado (trabalhando, parado, precisa de você) vem de hooks com sequência, corrigido
  pela tela.
- **Arquivos pelo git.**
  - A ida é o clone do `origin` e o não commitado do Mac como ref de rascunho.
  - A volta é o `git fetch` da branch da tarefa, com o remoto como um remote ssh do repositório do
    Mac.
  - Uma ref de rascunho a cada poucos minutos e a cada parada do Claude faz a queda de luz perder
    só os últimos minutos.
  - Diff e editor ao vivo vêm depois, pelo `cadexd`.
- **Contas: a lista é a do Mac, ligada pelo id.** Cada máquina tem o login dela por conta (nenhuma
  credencial atravessa, ADR 0031). Uma conta de lá é a mesma daqui quando o id da conta e o da
  organização que o Claude grava no login batem; o nome não conta. Diferença (conta nova, só lá,
  errada, removida) aparece para o dono confirmar; o Cadex não cria nem apaga login sozinho.
- **Qualquer Linux da tailnet é uma máquina:** o PC pelo Ubuntu do WSL ou uma VPS com o Tailscale,
  pelo mesmo fluxo (o dono, 2026-12-10).
  - No WSL, o Preparar máquina põe as duas linhas do `.wslconfig` e a tarefa do Agendador que liga
    a distro ao logar, com confirmação; é o único toque no Windows.
- **A memória mora no Mac.** O Claude de lá a usa pelo `cadexd`; com o Mac fechado, o que ele
  registra espera numa fila do `cadexd`, e uma busca responde "indisponível agora".

## Alternativas recusadas
- **A ponte do herdr, o ssh pelo stdio até um socket unix** (a segunda versão desta ADR, no mesmo
  dia): funciona e não abre porta, mas o telefone não fala ssh. Teríamos duas entradas para os
  terminais, uma para o Mac e outra para o telefone, com dois caminhos a manter. Uma só, pelo
  `tailscale serve`, serve aos dois.
- **Um atalho por máquina no telefone:** o dono quer ver tudo junto, separado por dispositivo.
- **O Mac repassando sempre o PC ao telefone:** com o Mac fechado, o telefone não veria o PC. Fica
  só como o primeiro passo, até a conexão direta existir.
- **Escutar no IP 100.x com WhoIs próprio** (a primeira versão desta ADR): o `tailscale serve` já
  dá HTTPS e quem chama, como no Cadex Web do Mac.
- **Trocar o `cadexd` a cada versão do app** (a primeira versão desta ADR): mata os terminais e os
  Claudes de lá a cada atualização.
- **O estado do Claude só por hooks:** o herdr usou e desistiu; deixa estado velho (subagente,
  permissão vencida, cancelamento).
- **Confiar no systemd para manter o WSL de pé:** a Microsoft diz que serviços do systemd não mantêm
  a instância viva.
- **Abrir o servidor de lá direto na tailnet (`http://pc:3000`):** o Vite e o Next escutam só em
  `localhost` por padrão; login com retorno a `localhost` e cookies esperam `localhost`; e fica
  porta aberta.
- **Sincronização contínua (Mutagen, Syncthing, Unison, iCloud, Dropbox):** licença ou peso, atraso,
  arquivos de conflito, `.git` estragado; e o ponto é o trabalho rodar lá, não os arquivos estarem
  aqui.
- **Montar a pasta remota (sshfs, SMB):** já recusado na ADR 0031.
- **O dono instalar o `cadexd` (pacote, script):** passo manual e versões desencontradas.
- **Encaminhar a chave ssh do Mac (`ssh -A`) para o git de lá:** só funciona com o Mac conectado;
  o push de uma tarefa que termina de madrugada falharia. O remoto tem o login dele no GitHub.
- **Ligar as contas pelo nome ou pelo e-mail digitado:** engana com nomes iguais; o id do login não.
- **A memória no worker, ou uma cópia em cada máquina:** no worker, o Claude do Mac fica sem
  memória com o PC desligado; duas cópias com dois engines escrevendo brigam no merge.
- **O app do Windows como worker:** o WSL já é um Linux na tailnet, e o app Windows é interface.

## Consequências
- Um alvo de build novo (`zig build` para Linux) e um protocolo que precisa ficar compatível entre
  versões; mudança que quebra pede geração nova.
- O daemon atende pela tailnet, só o usuário do dono, pelo `tailscale serve` do remoto. No PC, o
  Tailscale fica dentro do WSL e sai do Windows.
- Com o Mac fechado, o aviso no telefone depende de decidir quem manda o push (plano 42, fase H):
  a chave de push mora no Mac.
- O limite de uso das contas, não a CPU, tende a ser o teto real de tarefas em paralelo; o Cadex
  soma o uso de cada conta nas máquinas todas.
- O PC só serve com usuário logado no Windows (login automático) e as duas linhas do `.wslconfig`;
  sem usuário logado não é confirmado (microsoft/WSL#8835).
- O retomar automático depende do Claude 2.1.223 ou mais novo, e a sessão volta no modo de
  permissão padrão.
- Agentes com permissão numa VPS: os segredos do projeto só vão marcados na receita de ambiente
  (`docs/adr/0032-workspace-recipes.md`) e com a confirmação do dono por máquina.
