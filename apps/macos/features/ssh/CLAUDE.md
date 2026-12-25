# ssh (app macOS)

## O que eu quero
- Os servidores do `~/.ssh/config` à vista: se respondem, e um clique para abrir `ssh <host>` numa
  aba (plano 17, fase E; `../../../../docs/spec/ssh.md`).

## O que eu não quero
- Pedir senha, aceitar chave de host nova, ler chave ou gravar algo no servidor: o teste é uma conexão
  TCP, e a leitura é uma linha só de leitura (`../../../../docs/adr/0052-status-bar-answers.md`).
- Testar ou vigiar com ninguém olhando, ou com ssh.ping desligado (a lista continua).
- Dizer "fora do ar" de um host que só se alcança por proxy: esse não é testado.

## Como eu quero
- `SSHConfig.swift`: os hosts, puros e testados: `Host` com nome fixo (curingas, `!` e `Match`
  são regras), `HostName` (com `%h`), `Port`, `ProxyJump`/`ProxyCommand`, `Include` (relativo a
  ~/.ssh, com `*`, sem repetir arquivo, até 8 níveis), `Chave valor` e `Chave=valor`.
- `SSHController.swift`: a porta de entrada, uma para o app (`shared`). `watch`/`stop`; com alguém
  olhando, lê o arquivo, vigia mudanças (escrita, troca atômica do editor, remoção) e testa cada
  host direto (`Network`, 3 s) ao começar e a cada 10 min; `counts` dá o "3/3".
- `SSHCommands.swift`: ssh.connect (a lista de hosts no ⌘K, sem testar nada), ssh.test-again e a
  edição: ssh.add-host, ssh.edit-host, ssh.remove-host e ssh.open-config.
- Editar os hosts (o dono, 2026-12-07): `SSHConfigEdit.swift`, puro e testado, mexe num bloco
  `Host` por vez, só na linha `Host` e nas chaves do formulário (`HostName`, `User`, `Port`,
  `IdentityFile`, `ProxyJump`); comentários, outras chaves, ordem e recuo ficam. Remover leva os
  comentários colados acima do bloco. `SSHConfigFile.swift` grava com a cópia anterior em
  `config.cadex-backup`, as permissões mantidas e o link seguido (dotfiles). `SSHHostForm.swift` é o
  formulário; o app o mostra na folha da moldura (`../../app/SSHEditWiring.swift`). Host de arquivo
  incluído: abre o arquivo, sem formulário.
- Um bloco `Host a b` é um host só (SSHHost.otherNames e file): cada nome virava um item, e o
  apelido parecia outra máquina (2026-12-07).
- `SSHLoads.swift`: a carga, os núcleos e o disco de cada máquina, pelo ssh do dono com BatchMode, com o
  cartão Máquinas aberto e no máximo uma vez por minuto; quem recusa só é perguntado de novo no
  "Testar de novo". O `lastUp` do SSHController diz quando cada host respondeu pela última vez.
- O app faz o item Máquinas (`../../app/StatusBarMachinesItem.swift`) e o ssh.connect
  (`../../app/SSHWiring.swift`: aba nova com `ssh '<host>'`).
- Status: fase E no código.

## Como validar
- `make macos-test` passa: hosts, Include, proxy, curingas, nada rodando sem ninguém olhando,
  ssh.ping desligado sem rede, o arquivo relido ao mudar, uma conexão recusada de verdade.
