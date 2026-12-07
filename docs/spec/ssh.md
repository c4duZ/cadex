# ssh

## Para que serve
Ver os servidores do `~/.ssh/config` (as VPS de quem usa), saber se estão no ar e abrir um terminal
num deles com um clique.

## Comportamento
- Máquinas, no pé da barra lateral (`sidebar.md`, plano 38; só quando há algum host ou máquina da tailnet):
  os hosts daqui e as máquinas da tailnet (`machines.md`) numa lista só (remote.show, também no ⌘K);
  escolher abre uma aba conectada. O item SSH da barra de status vem desligado por padrão e quase
  ninguém o via (ADR 0038).
- Os hosts vêm do `~/.ssh/config` (e dos arquivos que ele inclui com `Include`): cada bloco `Host`
  com nome fixo vira um item. `Host` com `*` ou `?` é regra, não servidor, e fica de fora. Um `Host`
  com vários nomes (`Host vps-fba bkdg-vps`) é uma máquina só: o primeiro nome é o dela e os outros
  aparecem como apelidos ("também bkdg-vps"); antes, cada nome virava um item, e o apelido parecia
  outra máquina (o dono, 2026-12-07).
- Ao abrir o app, e de novo a cada 10 minutos enquanto o item SSH aparece na barra de status, o
  Cadex testa cada host com uma conexão TCP na porta dele (a 22, ou a do `Port`), com 3 s de limite.
  Não autentica, não manda comando e não lê chave.
- O item da barra de status mostra "SSH 3/3" (no ar/total) com uma bolinha: verde com todos abaixo
  de 100 ms, amarela com algum mais lento, vermelha com algum fora do ar, cinza antes do primeiro
  teste. Ela pulsa devagar quando amarela, vermelha ou testando; verde fica parada.
- Passar o ponteiro (ou clicar) abre um cartão com cada host: a bolinha dele, o nome, o endereço e a
  resposta ("up 20 ms", "down", "via bastion"). Subir o ponteiro para o cartão o mantém aberto; ele
  fecha quando o ponteiro sai dos dois. Clicar num host abre uma aba com `ssh <host>` (ssh.connect,
  também no ⌘K); "Test Again" testa na hora.
- Mudar o `~/.ssh/config` atualiza a lista sem reabrir o app.
- As máquinas da tailnet ficavam num grupo "Tailnet" abaixo dos hosts; desde 2026-11-18 são o item
  Tailscale, com o cartão dele (`docs/spec/machines.md`, `docs/spec/status-bar.md`). O cartão do SSH
  mostra só os hosts do `~/.ssh/config`.

### Editar os hosts (o dono, 2026-12-07)
- No cartão do SSH, cada host tem um lápis à direita, que abre o formulário dele (o clique no
  resto da linha continua conectando; menu no cartão não, o dono, 2026-10-21); o pé do cartão tem
  "Adicionar host…". O formulário de um host tem "Remover este host…" e "Abrir o arquivo". No ⌘K:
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
- **Sem `~/.ssh/config` ou sem hosts**: o item mostra "SSH" apagado; o cartão diz "No hosts in
  ~/.ssh/config".
- **Testando**: o ponto pisca devagar até o primeiro resultado.
- **ssh.ping desligado**: a lista e o "Connect" continuam; nenhum teste de rede.

## Casos de borda
- Host que só resolve por `ProxyJump` ou `ProxyCommand`: não é testado direto (daria um falso
  "down"); aparece como "via <proxy>" e conta como desconhecido.
- `HostName` com variável (`%h`): usa o nome do `Host`.
- Arquivo com erro de sintaxe: o que deu para ler vale; o resto é ignorado em silêncio.

## Critérios de aceite
- [ ] Editar o nome de um host troca só a linha `Host`; comentários e outras chaves ficam (testado).
- [ ] Adicionar, editar e remover pelo cartão e pelo ⌘K; a lista se atualiza sozinha.
- [ ] `Host a b` aparece como um item "a", com "b" como apelido.
- [ ] Os hosts do `~/.ssh/config` aparecem no menu, sem os curingas.
- [ ] Desligar a rede faz o item ficar âmbar no próximo teste; "Test Again" volta para verde.
- [ ] Escolher um host abre uma aba nova rodando `ssh <host>`.
- [ ] Com ssh.ping desligado, nenhuma conexão sai do Cadex (conferido com `nettop`).
- [ ] Com o Tailscale rodando, o grupo "Tailnet" aparece abaixo dos hosts; sem ele, o cartão fica
      como antes.
