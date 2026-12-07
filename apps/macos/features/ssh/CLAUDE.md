# ssh (app macOS)

## O que eu quero
- Os servidores do `~/.ssh/config` à vista: se respondem, e um clique para abrir `ssh <host>` numa
  aba (plano 17, fase E; `../../../../docs/spec/ssh.md`).

## O que eu não quero
- Autenticar, mandar comando ou ler chave: o teste é só uma conexão TCP na porta.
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
- `SSHStrip.swift`: o item SSH da barra de status: bolinha verde (todos abaixo de 100 ms), amarela
  (algum mais lento), vermelha (algum fora do ar), cinza antes do teste; pulsa só quando não está
  verde ou testando. Passar o ponteiro (ou clicar) abre o cartão (`HoverCard` de
  `../../shared/menus`) com cada host, a cor, o endereço e a resposta; clicar num host conecta,
  "Test Again" testa. Sem menu: o cartão é o caminho (o dono, 2026-10-21); o lápis de cada linha e
  "Adicionar host…" no pé abrem o formulário (`onEdit`). O app pode pôr mais
  conteúdo embaixo (`extraContent`; as máquinas da tailnet do plano 23 ficaram ali até 2026-11-18 e
  hoje são o item Tailscale, então o app não usa) e saber quando o cartão abre
  e fecha (`onCardOpen`) e quando "Test Again" é clicado (`onTestAgain`), sem o ssh saber o que é; `closeCard` fecha depois do clique numa linha dele.
- O app (`../../app/SSHWiring.swift`) põe o item na barra e faz o ssh.connect (aba nova com `ssh
  '<host>'`).
- Status: fase E no código.

## Como validar
- `make macos-test` passa: hosts, Include, proxy, curingas, nada rodando sem ninguém olhando,
  ssh.ping desligado sem rede, o arquivo relido ao mudar, uma conexão recusada de verdade.
