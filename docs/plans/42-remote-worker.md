# Plano 42 — A máquina forte: as tarefas rodam no PC ou numa VPS, o Mac só olha

O Mac do dono é fraco; o PC de casa (Windows, com o Ubuntu do WSL) é muito mais forte, e uma VPS
pode entrar depois. O dono, 2026-12-10: "eu consiga abrir sessões lá para não pesar o meu PC e
consiga fazer várias tasks ao mesmo tempo". O Mac vira a cabine: barra lateral, abas, revisão,
diff, preview. A outra máquina faz o trabalho: guarda os repositórios e as worktrees, roda os
terminais, os servidores de desenvolvimento e os Claudes. Apoia-se no "Rodar em" mínimo
(`docs/adr/0031-run-on-remote.md`, plano `docs/plans/23-machines.md`) e decide o completo em
`docs/adr/0045-remote-worker.md`.

Pesquisa feita em 2026-12-10, por subagentes:
- O modelo do Zed remoto (um servidor sem janela mandado por ssh) é a base. Sincronização contínua
  de arquivos (Mutagen, Syncthing, iCloud) foi recusada (ADR 0045).
- O herdr (herdrdev/herdr, Rust, Apache-2.0), que o dono achou, já resolve o mesmo caso. Foi lido
  para entender, não copiado (ADR 0004), e cada ideia trazida dele foi conferida no código dele
  (commit fc0f99a):
  - o protocolo versionado à parte do app;
  - nada instalado em segundo plano;
  - o estado do Claude pela tela;
  - o Claude reaberto sozinho na mesma conversa;
  - a reconexão;
  - só o que está à vista mandando tela.

  Ele não move arquivos, não cuida de login e não repassa porta; isso continua nosso. A ponte dele
  (o ssh pelo stdio até um socket unix) chegou a entrar e saiu no mesmo dia: o telefone precisa de
  uma entrada na tailnet de qualquer jeito, e o dono quer uma página só com todas as máquinas
  (decisões 6 e 7).
- Repassar a porta de um servidor de lá: o VS Code remoto faz isso lendo `/proc/net/tcp` (a fonte
  "process" dele). O `ssh -O forward` abre o túnel numa conexão já aberta (OpenSSH, man ssh).
- O WSL2 desliga a distro uns 15 s depois que nenhuma janela do WSL está aberta no Windows, mesmo
  com daemon e systemd rodando. A Microsoft diz que serviços do systemd não mantêm a instância
  viva (learn.microsoft.com/windows/wsl/systemd). A correção, de um mantenedor do WSL em
  microsoft/WSL#13291, é pôr `instanceIdleTimeout=-1` e `vmIdleTimeout=-1` no `.wslconfig`.

## O que eu quero
- Abrir terminal e Claude na outra máquina pela barra lateral do Mac, com a mesma cara de uma aba
  local: ver, digitar, trocar de conta, revisar.
- "Outras máquinas" abaixo de Projetos, cada máquina com os projetos que tem lá e as tarefas
  rodando.
- Um servidor que roda lá (`npm run dev`) abre no preview do Mac como se rodasse aqui, sozinho, e
  pode ser publicado para o telefone.
- No telefone, o Cadex Web continua uma página só, num atalho só: todas as máquinas juntas,
  separadas por dispositivo, e abrir terminal ou Claude em qualquer uma. Com o Mac fechado, a
  página abre do mesmo jeito e mostra o PC.
- Nada a instalar à mão do lado de lá: o Mac leva o que precisa por ssh
  (`docs/adr/0007-one-step-install.md`), sempre com a confirmação do dono.
- Um login por máquina para cada coisa (Tailscale, cada conta do Claude, GitHub), feito uma vez e
  guiado pelo Mac, e a conferência de que as contas de lá são as mesmas daqui.
- A conexão que cai (Mac dormindo, Wi-Fi trocando, Cadex atualizando) não mata o que roda lá.
- Queda de luz no PC: perder no máximo os últimos minutos de código e o Mac avisar. Quando a
  máquina volta, o Claude reabre sozinho na mesma conversa.
- O Mac leve: ele só desenha o que está à vista e lê diffs; quem compila, testa e roda o agente é a
  outra máquina.

## O que eu não quero
- Levar senha, token, chave ssh ou login do Claude daqui para lá (ADR 0031).
- Espelhar o repositório entre as máquinas o tempo todo: os arquivos vão e voltam pelo git.
- O Cadex criando ou apagando login sozinho: ele mostra a diferença e o dono confirma.
- O Cadex instalando, atualizando ou reiniciando algo lá em segundo plano. Reiniciar o `cadexd`
  mata os terminais, então só com o dono confirmando.
- Nada do Cadex no Windows: o PC entra pelo Ubuntu do WSL, como um Linux da tailnet. Do lado do
  Windows, só as duas linhas do `.wslconfig` e a tarefa que liga o WSL, com confirmação (fase A).
- Porta fora da tailnet, ou aparelho de outro usuário entrando. O `cadexd` escuta só no
  `localhost` de lá; o `tailscale serve` o põe na tailnet e diz quem chama, como no Cadex Web do
  Mac. O túnel de um servidor abre só no `localhost` do Mac.
- Duas entradas para os terminais: o Mac e o telefone falam com o `cadexd` pela mesma.
- Linux como app com janela: só como servidor (ADR 0031; a ADR 0001 vale para a interface).
- Mais agentes do que o teto da máquina (`docs/adr/0033-cadex-launches-agents.md`).
- Arquivo acima de 500 linhas.

## Decisões do dono (2026-12-10)
1. PC e VPS, os dois: "a config não muda". Qualquer Linux da tailnet é uma máquina: o Ubuntu do
   WSL no PC ou uma VPS com o Tailscale instalado; o mesmo Preparar máquina serve aos dois.
2. A memória do projeto mora no Mac; o Claude de lá a usa pelo `cadexd` (fase F).
   - O briefing vem quando a sessão nasce, sempre aberta pelo Mac.
   - Com o Mac fechado no meio da tarefa, o que o Claude de lá registra fica numa fila do `cadexd`
     e chega quando o Mac volta. Uma busca na memória responde "indisponível agora".
   - O dono perguntou "então o claude de lá perde a memória?". Não, só espera o Mac.
   - Recusado: a memória no worker, que deixaria o Claude do Mac sem memória com o PC desligado.
3. O trabalho não commitado do Mac vai para a tarefa remota como ref de rascunho.
4. Lá ficam as mesmas contas do Mac, cada uma logada lá quando o dono quiser.
5. As mudanças trazidas do herdr entram depois de conferidas no código dele e nas docs oficiais (o
   dono: "se for certo e se funciona, pode alterar o plano").
6. Uma página só no telefone, com todas as máquinas juntas e separadas por dispositivo (o dono: "eu
   tenho que ver tudo junto", "por quantas máquinas sejam, mas eu vou ver todas elas juntas,
   separando por dispositivo"). Nada de um atalho por máquina.
7. Os terminais e os Claudes de todas as máquinas vão por uma entrada só na tailnet, a mesma para o
   Mac e para o telefone. O ssh fica nos bastidores: instalar e atualizar o `cadexd`, o
   `git fetch` do trabalho e o túnel do servidor de desenvolvimento (o dono: "pode atualizar o
   plano assim").

## Como eu quero
As fases 1 (A a C) dão valor em dias: usam o "Rodar em" que existe, sem programa do Cadex lá, só
ssh, tmux e shell. As fases 2 (D a I) trazem o `cadexd`, o telefone falando com cada máquina e a configuração.

- [ ] A0. No PC do dono, antes de qualquer código: o Tailscale dentro do WSL.
  - É obrigatório: a entrada do `cadexd` na tailnet é o `tailscale serve` do WSL, e o Tailscale SSH
    só existe com ele lá.
  - Desinstalar o Tailscale do Windows, se houver: os dois lados ao mesmo tempo não funcionam
    (tailscale.com/kb/1295). A Tailscale recomenda o Windows para o caso geral; aqui o WSL é a
    máquina.

  Testar com um Claude rodando lá, o Mac entrando por ssh e um `tailscale serve` de teste aberto no
  telefone; o resultado vira a receita do PC.
- [ ] A. Preparar máquina: um comando (machines.prepare, na paleta e no menu da máquina na barra
  lateral). Abre uma lista do que a máquina tem e do que falta, conferido por ssh:
  - O ssh respondendo, recomendado pelo Tailscale SSH, sem chave ssh para gerir.
  - `claude`, `git` e `gh` instalados. O que faltar, o Cadex oferece instalar pelo instalador
    oficial, com confirmação.
  - O nome e o e-mail do git copiados do Mac (não são credencial).
  - O `gh auth login` guiado: o código aparece no Mac, e o dono confirma em
    github.com/login/device.
  - Cada conta do Claude: "Entrar em <conta> no PC" abre uma aba remota com o login, numa pasta por
    conta (`CLAUDE_CONFIG_DIR`, como no Mac). Para máquina que fica ligada sozinha,
    `claude setup-token`.
  - Depois de cada login, o Cadex lê o id da conta e o da organização que o Claude grava lá
    (`oauthAccount`, os mesmos que `apps/macos/features/agents/AgentUsage.swift` já lê aqui) e
    compara. Batem: a conta fica ligada ("Pessoal ✓ no Mac e no PC"). Não batem: o aviso diz que
    entrou noutra conta e oferece de novo.
  - A lista de contas é a do Mac:
    - conta nova aqui pergunta "Entrar também no PC?";
    - login feito lá numa conta que o Mac não conhece aparece como "Conta só no PC", com "Adicionar
      ao Mac" e "Sair no PC";
    - conta removida aqui pergunta se sai das outras.

    A conferência se repete a cada conexão.
  - No WSL, conferido por `wslinfo` ou `/proc/version`:
    - `systemd=true` no wsl.conf do Ubuntu e `loginctl enable-linger`;
    - `instanceIdleTimeout=-1` e `vmIdleTimeout=-1` no `.wslconfig` do usuário do Windows (pelo
      `/mnt/c`, com confirmação);
    - uma tarefa do Agendador do Windows, ao logar, que liga a distro
      (`wsl.exe -d <distro> --exec true`), criada pelo schtasks do Windows de dentro do WSL, com
      confirmação.

    Sem as duas linhas do `.wslconfig`, a lista mostra em vermelho "o WSL desliga 15 s depois que
    você fecha a janela, e os Claudes morrem com ele".

  Cada conexão usa um ssh gerenciado:
  - um config gerado que inclui primeiro o `~/.ssh/config` do dono e o do sistema, e depois
    `ServerAliveInterval 15` e `ServerAliveCountMax 4`;
  - na linha de comando, `-C` e um ControlMaster próprio (`-S <socket do Cadex>`, `ControlPersist
    600`), que nunca mexe no master do dono.

  O `docs/guides/` ganha a receita do PC que volta sozinho:
  - ligar ao voltar a energia, na BIOS;
  - login automático do Windows (a tarefa do WSL roda ao logar; sem usuário logado não é
    confirmado, microsoft/WSL#8835);
  - o `.wslconfig` e a tarefa acima;
  - nobreak recomendado.
- [ ] B. "Outras máquinas" na barra lateral, abaixo de Projetos: cada máquina online da tailnet já
  preparada.
  - **Projetos e estado:** cada máquina mostra os projetos que tem (os repositórios que o Cadex
    clonou lá, numa lista em `~/.cadex/projects` do remoto) e as tarefas rodando. O estado vem do
    `claude agents --json` por ssh, como hoje, a cada 30 s e só com a barra mostrando.
  - **Abrir:** terminal ou Claude num projeto de lá, e Nova tarefa com "Rodar em" escolhendo a
    máquina.
  - **tmux:** cada sessão remota roda dentro do tmux de lá, e a conexão que cai não mata o Claude.
    Fechar a aba de propósito encerra a sessão, como hoje.
  - **Reconexão, como a do herdr:**
    - a aba congela a última tela com a faixa "reconectando";
    - o que se digita nesse tempo é descartado, não guardado para depois;
    - a espera começa em 0,5 s e dobra até 2 min;
    - a contagem só zera depois de 1 min estável;
    - ao acordar o Mac, a espera fica em no máximo 2 s por 30 s;
    - cada máquina religa por conta própria.
  - **Id da conversa:** a sessão remota guarda o id da conversa do Claude desde já. Um hook
    `SessionStart` (matcher `startup|resume|clear|compact|fork`) no settings de cada conta de lá
    grava o JSON que o Claude manda (`session_id`, `transcript_path`, `cwd`) em
    `~/.cadex/sessions/<terminal>.json`. O hook é só um `cat` para o arquivo, sem python; o Mac lê
    o JSON por ssh. Fork e `/branch` geram id novo, e o arquivo acompanha.
  - **Servidor de desenvolvimento:**
    - Pela conexão ssh já aberta, um laço de shell lê, a cada 2 s e só com uma tarefa da máquina à
      vista, as portas em LISTEN de `/proc/net/tcp` e `tcp6` (estado `0A`). Cruza com os sockets
      de `/proc/<pid>/fd` dos processos do tmux da tarefa, sem root.
    - Porta nova: o Mac abre o túnel no mesmo ControlMaster
      (`ssh -O forward -L <porta>:localhost:<porta>`), na mesma porta se estiver livre aqui, senão
      noutra, e oferece abrir no preview. O "escolher elemento para o agente" funciona, porque o
      preview roda no Mac.
    - A porta some lá: `-O cancel`. Não se confia no código de saída dele, que até a correção de
      jul/2025 do OpenSSH não indicava falha; o Cadex confere se o túnel fechou.
    - "Share on Tailnet" publica o túnel para o telefone, como já faz com uma porta local.
    - Processo em Docker não aparece nesse laço, e o Docker continua pelo caminho do plano 23.
  - **Imagem colada:** numa aba remota, o Mac grava a imagem num arquivo temporário de lá e cola o
    caminho.
  - **No telefone, já junto:** o Cadex Web do Mac mostra os terminais remotos na mesma página,
    agrupados por máquina como na fase H, e o Mac repassa o que se vê e o que se digita pelo ssh.
    Funciona só com o Mac ligado; a fase H tira essa dependência.
  - **Teto por máquina:** machines.maxAgents, contado junto do orchestration.maxAgents.
- [ ] C. O trabalho volta e fica seguro.
  - **A volta pelo git:** a tarefa remota é um remote git do repositório do Mac, por ssh. O Cadex
    faz `git fetch` da branch dela, e o diff, a revisão e o commit do Cadex funcionam sem mudar
    nada.
  - **Rascunho:** a cada poucos minutos e quando o Claude para, a worktree de lá vira uma ref de
    rascunho (`refs/cadex/wip/<tarefa>`) buscada pelo Mac. Queda de luz, `wsl --shutdown` ou disco
    do WSL corrompido perdem só os últimos minutos; no WSL não há aviso de desligamento confiável.
  - **Ida:** o trabalho não commitado do Mac vai para a tarefa nova como ref de rascunho.
  - **Máquina que sai da tailnet:** a aba diz "PC desligou às 14:32", as tarefas dela ficam
    "interrompidas", e chega aviso no Mac e no telefone (Cadex Web).
  - **Retomar:** quando a máquina volta, cada tarefa interrompida reabre o Claude sozinha, na pasta
    da tarefa e na mesma conversa. O comando é
    `CLAUDE_CONFIG_DIR=<conta> claude --resume <id gravado na fase B>`; o `CLAUDE_CONFIG_DIR` é o
    que o herdr não põe e que, com várias contas, faz o Claude achar a sessão.
    - Pede Claude 2.1.223 ou mais novo, que retoma de qualquer pasta; o Preparar máquina confere.
    - Desliga em machines.resumeAgents, que vem ligado, como o `resume_agents_on_restore` do herdr.
    - Ao retomar, o modo de permissão volta ao padrão, e a aba avisa quando a sessão estava com
      permissões puladas.
- [ ] D. O `cadexd`: o núcleo Zig sem janela compilado para Linux (x86_64 e arm64, estático), com o
  daemon do terminal (`docs/adr/0022-terminal-daemon.md`) guardando os PTYs lá. Substitui o tmux da
  fase B.
  - **Uma entrada só (decisão 7):** o `cadexd` escuta só no `localhost` de lá, e o
    `tailscale serve` do WSL ou da VPS o põe na tailnet, em HTTPS com WebSocket. O Preparar
    máquina liga isso e só desliga a entrada que o Cadex ligou.
    - Cada pedido chega com quem chama (`Tailscale-User-Login`), e o `cadexd` só aceita o
      usuário do dono. É o esquema do Cadex Web do Mac (`apps/macos/features/web/WebServer.swift`).
    - O Mac e o telefone entram pela mesma porta, com as mesmas mensagens. O Mac recebe o replay e
      o fluxo cru de saída e manda o que se digita e o tamanho; a base é a segunda tela de
      `core/features/terminal/daemon_guests.zig`.
    - O Mac faz o parse com a libghostty, e a aba remota é uma aba como as outras.
    - O ssh fica nos bastidores: instala e atualiza o `cadexd`, sobe-o se não estiver no ar, faz o
      `git fetch` da fase C e o túnel do servidor de desenvolvimento.
  - **Só o que está à vista manda tela:** a aba remota visível recebe o fluxo; as outras recebem só
    o estado e o replay ao aparecer. O herdr faz isso por máquina; aqui é por aba, medido na fase G.
  - **Versão:** o protocolo tem uma geração e uma lista de capacidades, e só se acrescenta, nunca
    se muda. App novo e `cadexd` antigo compatível seguem juntos.
    - O app instala o binário novo em `~/.cadex/bin`, mas só reinicia o `cadexd` rodando quando a
      geração muda ou falta uma capacidade exigida, e com a confirmação do dono, porque reiniciar
      mata os PTYs.
    - Reconexão em segundo plano nunca instala, atualiza nem reinicia.
    - Passar os PTYs do daemon velho ao novo fica para depois.
  - **Boot:** na VPS, um serviço do systemd de usuário sobe o daemon (systemd=true e linger
    conferidos na fase A). No WSL, a tarefa do Agendador da fase A liga a distro, e o mesmo serviço
    sobe o daemon. Sem serviço, o ssh do Mac o sobe ao conectar.
    - Também na VPS, o daemon segura o desligamento pelo logind (`PrepareForShutdown`) para salvar
      o estado antes. No WSL esse aviso não é confirmado, e quem segura a queda é a ref de rascunho
      da fase C.
  - **Portas:** a detecção de portas da fase B passa para o `cadexd`, com a mesma leitura de
    `/proc`.
- [ ] E. Kit e hooks lá: o programa `cadex` para Linux nas sessões remotas (status line, hooks).
  - O hook `SessionStart` da fase B passa a chamar o `cadex`, que lê o JSON e o manda ao `cadexd`,
    e o `cadexd` repassa ao app do Mac.
  - Estado na hora; sai o `claude agents --json`.
  - O herdr desistiu dos hooks de estado porque deixavam estado velho: subagente reacendendo aba
    parada, permissão vencida deixando "bloqueado", cancelamento deixando "trabalhando" preso. Por
    isso:
    - cada hook leva um número de sequência, e o que chega fora de ordem é descartado;
    - o estado é corrigido pela tela (o título OSC e o rodapé do Claude, que o Cadex já lê para o
      chip de Modo).
  - O "Precisa de você" e as notificações são decididos lá e entregues no Mac e, pela fase H, no
    telefone.
  - Os arquivos de uso de cada conta são somados com os do Mac nas barras de uso: o limite é por
    conta, não por máquina.
- [ ] F. Diff, editor e arquivos ao vivo pelo `cadexd`, sem esperar o fetch.
  - A memória do projeto vai pelo socket dela, repassado ao Mac, com a fila do que chega com o Mac
    fechado (decisão 2).
  - Levar uma conversa do Claude de uma máquina para outra: copiar o `.jsonl` e rodar
    `claude --resume <caminho> --fork-session`, o caminho que a troca de conta já usa.
  - Uma cópia de cada conversa remota vem para o Mac, para continuar aqui se o PC não voltar.
- [ ] G. `make perf` com terminais remotos, README (Outras máquinas), `docs/CONTEXT.md` (worker,
  `cadexd`) e specs. O perf mede:
  - um terminal remoto jorrando à vista gasta o mesmo que um local, ou menos;
  - vários terminais remotos jorrando, com um só à vista, gastam quase o mesmo que um só.
- [ ] H. O telefone fala com cada máquina (decisão 6). O Cadex Web continua uma página só, num
  atalho só, servida pelo Mac.
  - **Conexões:** ao abrir, a página conecta direto em cada máquina preparada, na entrada da fase
    D, sem passar pelo Mac. A lista de máquinas vem do Mac e fica guardada no telefone. Cada
    terminal vai direto do telefone à máquina onde roda.
    - O `cadexd` aceita a página do Mac pela origem (o endereço .ts.net do Mac do dono) e só o
      usuário do dono.
  - **Mac fechado:** a página fica guardada no telefone pelo service worker que já existe
    (`apps/macos/features/web/page/sw.js`, hoje só para os avisos). Abre sem o Mac, conecta no PC
    e mostra o Mac como desligado. Conferir no iPhone, no app da tela de início.
  - **A separação por dispositivo:**
    - **Lista de projetos:** um grupo por máquina ("Mac", "PC", "VPS"), cada um com uma bolinha de
      online e os projetos dela embaixo. Máquina desligada aparece apagada, com "desligou às
      14:32".
    - **Terminal aberto:** o nome da máquina vem no título, ao lado da conta ("PC · Pessoal").
    - **Novo terminal ou Claude:** abre na máquina do projeto em que se está. Um repositório que
      existe em mais de uma máquina aparece uma vez, com "onde?" e a última escolha marcada.
    - **Avisos:** "Precisa de você" e as notificações vêm de todas as máquinas, cada uma com o nome
      de onde veio.
  - **Mensagens:** as mesmas do Cadex Web do Mac (`docs/spec/web.md`), cada uma com a máquina; o
    Mac deixa de repassar o PC (fase B) quando a conexão direta responde.
  - **Aviso no telefone com o Mac fechado:** hoje quem manda o push é o Mac, com a chave dele.
    Decidir na fase se o PC guarda os pedidos até o Mac voltar ou se ganha a assinatura do
    telefone, que levaria a chave de push para lá e pede a confirmação do dono.
  - **Memória:** continua no Mac (decisão 2).
  - **Erros:** a página diz o motivo quando não alcança uma máquina ("PC fora da rede", "PC sem o
    Tailscale"), e não um erro genérico de conexão.
- [ ] I. Configurar: a janela de configurações e os arquivos que o Claude edita (o dono,
  2026-12-10: "atualizar a documentação pro claude configurar, página de configurações, que deve
  precisar de uma nova ou substituir a do telefone").
  - **Uma página "Máquinas" no lugar de duas:** junta as páginas "Máquinas e SSH" e "Celular" de
    `apps/macos/features/settings/SettingsSections.swift`. Os acessos ao Cadex passam a ser um
    assunto só: o Mac, as outras máquinas e o telefone.
    - **Este Mac:** o Cadex Web ligado ou não, o endereço da página e o QR para o telefone (o que
      `apps/macos/features/settings/SettingsCatalog+Devices.swift` mostra hoje).
    - **Outras máquinas:** uma linha por máquina preparada, com online, caminho e versão do
      `cadexd`.
      - Botões: Preparar máquina (a lista da fase A) e Atualizar o `cadexd`, com a confirmação de
        que reiniciar fecha os terminais de lá.
      - As contas ligadas ("Pessoal ✓ no Mac e no PC") e o teto de agentes da máquina.
      - "Abrir no telefone" ligado ou não: é a entrada do `tailscale serve` da fase D.
    - **Comportamento:** retomar os Claudes quando a máquina volta (machines.resumeAgents), abrir
      sozinho no preview o servidor que aparece lá, e quanto tempo entre rascunhos.
    - **Telefone:** a página única, os avisos e "Instalar na tela de início".
    - **Hosts SSH:** o que a página de Máquinas e SSH já tem. O uso pelo app de terminal (Termius,
      Blink), que a página Celular explica hoje, vira uma seção recolhida "Pelo SSH". Sai quando o
      dono disser que não usa mais.
  - **Arquivo de texto:** cada opção nova é uma chave do settings.json (ADR 0005, `docs/guides/settings.md`),
    lida e gravada pela página.
    - As máquinas preparadas ficam em machines.workers: nome na tailnet, o que foi preparado, as
      contas ligadas, o teto e se abre no telefone.
    - Nada de credencial no arquivo: as contas são pelos ids, como na fase A.
  - **Para o Claude configurar:**
    - A referência que os agentes leem (`core/features/agent-tools/guides/settings.md`, pelo
      `cadex skills get settings`) ganha cada chave nova, com tipo, padrão e o que faz.
    - Ganha também o que um agente não liga sem o dono pedir com todas as letras: preparar uma
      máquina, ligar a entrada na tailnet, mexer no `.wslconfig` ou no Agendador do Windows,
      reiniciar o `cadexd`.
    - A descrição da skill `cadex-settings`
      (`apps/macos/features/agent-tools/plugin/skills/cadex-settings/SKILL.md`) passa a citar
      máquinas e o telefone, para o Claude achá-la quando o dono pede "põe o PC no Cadex".
    - Cada ação nova é um comando registrado (machines.prepare, machines.update-daemon,
      machines.toggle-phone), achado pelo ⌘K e por `cadex` numa sessão.
  - **Guias:**
    - `docs/guides/phone.md` reescrito para a página única com várias máquinas.
    - Um guia novo com a receita do PC, a mesma da fase A: Tailscale dentro do WSL, `.wslconfig`,
      tarefa do Agendador, login automático, BIOS, nobreak.
    - O `docs/guides/commands.md` gerado de novo, e os `CLAUDE.md` de settings, machines, web e
      agent-tools atualizados.

Specs, cada uma atualizada na fase que a toca, antes do código:
- `docs/spec/machines.md`: Outras máquinas, Preparar máquina, o `cadexd`, o túnel do servidor.
- `docs/spec/worktrees.md`: Rodar em, a volta pelo git, Retomar.
- `docs/spec/agents.md`: contas ligadas entre máquinas.
- `docs/spec/web.md`: as máquinas na página, a conexão direta e a separação por dispositivo.

## Como validar
- Fim de cada fase: `make check` passando, commit, os `CLAUDE.md` das features tocadas.
- Com o PC do dono de verdade, pela tailnet, a cada fase:
  - A0: com o Tailscale dentro do WSL, o Mac entra por ssh, o telefone abre um `tailscale serve`
    de teste, e um Claude roda lá com todas as janelas do WSL fechadas por 10 min.
  - A: a lista de Preparar máquina mostra o que falta; um login numa conta errada é pego; sem o
    `.wslconfig`, o aviso vermelho aparece.
  - B: tirar o Mac da rede com um Claude trabalhando lá; ao voltar, a aba religa e o Claude
    continuou. Um `npm run dev` lá abre no preview do Mac sem o dono fazer nada.
  - C: desligar o WSL à força (`wsl --shutdown`) no meio de uma tarefa. O Mac avisa, o rascunho tem
    o código até poucos minutos antes, e ao religar o Claude volta sozinho na mesma conversa e na
    mesma conta.
  - D/E: uma aba remota igual a uma local, e o estado na barra lateral na hora. Atualizar o app não
    derruba o Claude de lá.
  - H: com o Mac fechado, o telefone abre o atalho de sempre e vê e digita nos terminais do PC; com
    o Mac aberto, vê os dois juntos, separados por máquina.
  - I: numa sessão nova, pedir ao Claude "põe o PC no Cadex e liga o telefone nele". Ele acha a
    skill, mostra o que vai mudar e pede confirmação antes do que abre a rede. A página Máquinas
    mostra o mesmo que o arquivo.
- O plano fecha quando o dono usa o PC como máquina das tarefas por uma semana.
