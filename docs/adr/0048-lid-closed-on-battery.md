# 0048 — A tampa fechada na bateria continua rodando, se o dono quiser

Data: 2026-12-14 · Status: aceita (pedido do dono, 2026-12-14: "às vezes eu quero manter o Claude
rodando, que está rodando uma tarefa, quando eu estou em deslocamento… mesmo estando na mochila, é o
risco que eu corro") · Muda a regra do `CLAUDE.md` da feature power que recusava `pmset
disablesleep` · Spec `docs/spec/power.md`

## Contexto
Na tomada, o pedido de energia do Cadex (IOKit, PreventSystemSleep) mantém o Mac rodando com a tampa
fechada. Na bateria, o macOS dorme ao fechar a tampa, não importa o pedido de um app. Só
`pmset disablesleep 1` impede, e ele precisa de root e vale para o sistema todo. Por isso o Cadex o
recusava. O Amphetamine faz isso com o "Amphetamine Enhancer", que instala uma permissão de
administrador uma vez.

## Decisão
- Uma opção, power.lidOnBattery, desligada por padrão: com ela, enquanto o manter acordado segura o
  computador, o Cadex roda `pmset -a disablesleep 1`; quando solta, `0`.
- A senha uma vez: o Cadex instala `/etc/sudoers.d/cadex-lid`, conferido pelo `visudo` antes, que
  deixa o usuário rodar só `/usr/bin/pmset -a disablesleep 0` e `1`, sem senha. O comando
  power.remove-lid-permission tira a regra.
- Proteções: abaixo da bateria mínima (power.minBattery, 10%) o Cadex devolve o sono; ao sair,
  desfaz; um arquivo marcador diz que foi o Cadex quem ligou, e a abertura seguinte desfaz depois de
  uma queda.
- O clique direito no café ganha o menu com os modos (valem na hora), a tela acesa e a tampa na
  bateria (mudam as configurações), como o dono pediu.

## Por que assim
- A senha a cada vez tornaria o recurso chato de usar; a regra só permite os dois comandos.
- O pedido do IOKit some sozinho se o Cadex cair; o `disablesleep` não. O marcador e a bateria
  mínima cobrem o que sobra.

## Consequências
- O Mac com a tampa fechada na mochila pode esquentar; o dono aceitou o risco.
- A regra do sudoers fica até o dono tirar; ela não deixa rodar mais nada.
- Se o Cadex cair e não for aberto de novo, o `disablesleep` fica ligado até o próximo Cadex ou um
  `sudo pmset -a disablesleep 0`.
