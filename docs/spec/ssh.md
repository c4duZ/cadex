# ssh

## Para que serve
Ver os servidores do `~/.ssh/config` (as VPS de quem usa), saber se estão no ar e abrir um terminal
num deles com um clique.

## Comportamento
- remote.show, "Conectar a uma máquina…" no ⌘K (até 2026-12-23 também Máquinas, no pé da barra lateral):
  os hosts daqui e as máquinas da tailnet (`machines.md`) numa lista só (remote.show, também no ⌘K);
  escolher abre uma aba conectada.
- Os hosts vêm do `~/.ssh/config` (e dos arquivos que ele inclui com `Include`): cada bloco `Host`
  com nome fixo vira um item. `Host` com `*` ou `?` é regra, não servidor, e fica de fora. Um `Host`
  com vários nomes (`Host vps-fba bkdg-vps`) é uma máquina só: o primeiro nome é o dela e os outros
  aparecem como apelidos ("também bkdg-vps"); antes, cada nome virava um item, e o apelido parecia
  outra máquina (o dono, 2026-12-07).
- Com o cartão Máquinas da barra de status aberto (`status-bar.md`), e de novo a cada 10 minutos, o
  Cadex testa cada host com uma conexão TCP na porta dele (a 22, ou a do `Port`), com 3 s de limite;
  "fora do ar" só depois de uma segunda tentativa, 1 s mais tarde.
- No cartão, os servidores ficam no grupo SSH, cada um com o tempo da conexão ("133 ms") ou "fora do ar
  há 6 min". Clicar num host abre uma aba com `ssh <host>` (ssh.connect, também no
  ⌘K); "Testar de novo" mede na hora, sem fechar.
- **A leitura** (o dono, 2026-12-25; `../adr/0052-status-bar-answers.md`): ao abrir o cartão, no máximo
  uma vez por minuto, o Cadex pergunta a carga, os núcleos e o disco por `ssh -o BatchMode=yes`, com o
  ssh do dono. Não grava nada lá, não pede senha e não aceita chave de host nova. Quem recusa não é
  perguntado de novo naquela abertura do app, só no "Testar de novo". Livre é menos de 30% de carga por
  núcleo e disco abaixo de 85%; de 85% em diante, o disco fica âmbar.
- Mudar o `~/.ssh/config` atualiza a lista sem reabrir o app.
- Uma máquina que também está na tailnet aparece nos dois grupos (`machines.md`).

### Editar os hosts (o dono, 2026-12-07)
- No cartão Máquinas, cada host tem um lápis à direita, que abre o formulário dele (o clique no
  resto da linha continua conectando); sem máquina nenhuma, o pé tem "Novo host…". O formulário de um host tem "Remover este host…" e "Abrir o arquivo". No ⌘K:
  ssh.add-host, ssh.edit-host, ssh.remove-host (os dois escolhem o host numa lista) e
  ssh.open-config, que abre o `~/.ssh/config` no Cadex.
- O formulário tem Nome, Apelidos (separados por espaço), Endereço (`HostName`), Usuário (`User`),
  Porta (`Port`), Chave (`IdentityFile`, com "Escolher…") e Passar por (`ProxyJump`). Salvar pede
  um nome, sem espaço, `*` ou `?`, que nenhum outro host use, e porta de 1 a 65535; com um
  problema, o formulário volta com a frase dele.
- O Cadex reescreve só a linha `Host` e as linhas dessas chaves no bloco do host. Comentários,
  outras chaves (`ForwardAgent`, `LocalForward`…), a ordem e o recuo ficam como estavam; uma chave
  esvaziada no formulário sai do bloco, uma nova entra depois da última chave dele, com o recuo dele.
- Um host novo vai no fim do `~/.ssh/config`, depois de uma linha em branco. Sem o arquivo, o Cadex
  cria `~/.ssh` (0700) e o arquivo (0600).
- Remover pergunta antes e tira o bloco e os comentários colados logo acima dele (sem linha em
  branco no meio), que falam dele.
- Antes de cada escrita, o arquivo como estava vai para `~/.ssh/config.cadex-backup` (só a última
  versão); as permissões do arquivo ficam.
- Um host de um arquivo incluído (`Include`): Editar e Remover abrem esse arquivo no Cadex, sem o
  formulário, que só escreve no `~/.ssh/config`.

## Estados
- **Sem `~/.ssh/config` ou sem hosts**: sem o grupo SSH no cartão.
- **Testando**: a linha diz "medindo…" até a primeira resposta.
- **ssh.ping desligado**: a lista e o clique continuam; nenhum teste de rede, nenhuma leitura.

## Casos de borda
- Host que só resolve por `ProxyJump` ou `ProxyCommand`: não é testado direto (daria um falso
  "down"); aparece sem dizer se está no ar, e a carga não é lida.
- `HostName` com variável (`%h`): usa o nome do `Host`.
- Arquivo com erro de sintaxe: o que deu para ler vale; o resto é ignorado em silêncio.

## Critérios de aceite
- [ ] Editar o nome de um host troca só a linha `Host`; comentários e outras chaves ficam (testado).
- [ ] Adicionar, editar e remover pelo cartão e pelo ⌘K; a lista se atualiza sozinha.
- [ ] `Host a b` aparece como um item "a", com "b" como apelido.
- [ ] Os hosts do `~/.ssh/config` aparecem no cartão, sem os curingas.
- [ ] Desligar um servidor o mostra "fora do ar há…" no próximo teste, sem mudar a barra.
- [ ] Uma máquina que pede senha não recebe leitura, e não é perguntada de novo sem clique.
- [ ] Escolher um host abre uma aba nova rodando `ssh <host>`.
- [ ] Com ssh.ping desligado, nenhuma conexão sai do Cadex (conferido com `nettop`).
- [ ] Com o Tailscale rodando, os aparelhos ficam no grupo próprio; sem ele, só o grupo SSH.
