# 0049 — O Cadex Web vira a caixa de entrada do trabalho dos agentes, com o terminal ao lado

Data: 2026-12-15 · Status: aceita (o dono, 2026-12-15) · Revê em parte
`docs/adr/0043-cadex-web-on-the-tailnet.md` ("só o terminal" e "digitar direto no terminal") ·
Spec `docs/spec/web.md` · Plano `docs/plans/43-cadex-web-inbox.md` · Desenho `docs/design/web/index.html`

## Contexto
O dono, 2026-12-15, depois de usar a página no iPhone: "ele está duro de usar, cheira a antigo";
"temos que seguir essa linha [a de apps web no geral], não de apps de terminais". Uma análise da
página achou o porquê: nada transita entre telas; rolar o terminal é mandar cada linha ao Mac e
esperar a tela voltar, em saltos e sem inércia; o cartão "Esperando você" não reage ao toque; a
lista mostra terminais, não o que os agentes fazem; a linguagem é de terminal ("46 col", "^D
Sair"); a queda de conexão apaga a tela de início e, no terminal, nem aparece, e o que se digita
some.

Um mockup clicável (`docs/design/web/index.html`) mostrou a direção nova. O dono: "o que você fez
foi incrível… nesse visual, que ficou do caralho" e "sim pra tudo".

## Decisão
- **A tela de início é a caixa de entrada do trabalho**: em cima, o que precisa do dono, e se
  resolve no próprio cartão; depois os agentes trabalhando e os que terminaram, cada um dizendo o que
  faz e há quanto tempo; os projetos com cor e emoji, como no Mac; um botão Novo.
- **Permitir e Negar pelo telefone**, inclusive comando destrutivo, sempre por botão e com o comando
  inteiro à vista (o dono, 2026-12-15). Vale o ADR 0023: é o clique do dono. Gesto nunca aprova.
- **Leitura ao lado do terminal** (revê o "só o terminal" do ADR 0043): tocar num agente abre o
  trabalho dele como texto, lido do registro da sessão do Claude Code, com comandos e edições
  recolhidos. O terminal continua inteiro na aba ao lado, com /model, /resume, /config e os menus, que
  foram o motivo de a conversa sair em 2026-12-09: lá ela substituía o terminal, aqui convive com ele.
  Um shell abre direto no terminal. Lendo, o terminal do Mac não muda de tamanho.
- **Campo de mensagem na Leitura** (revê o "sem campo à parte" do ADR 0043 só ali): escrever, ditar e
  corrigir antes de mandar. O texto entra na aba do Mac pelo mesmo caminho das palavras do dono (ADR
  0036). No terminal fica a fileira de 2026-12-10 como está: ⏎ é o único envio.
- **Começar trabalho pelo telefone**: Novo abre uma folha com o pedido, o projeto, a conta e o
  agente, pelo caminho do ADR 0033 (o Cadex abre o agente com o pedido do dono).
- **O telefone guarda só os arquivos da página e os nomes e estados da última tela**, para abrir na
  hora; nunca a conversa nem a tela do terminal. Revê o "nada é guardado" do service worker do plano 41.
- **O terminal fica mais de telefone sem mudar a fileira**: rolar com o dedo, com inércia, sem mover a
  aba do Mac; segurar seleciona e copia; o menu ⋯ diz o que cada item faz; a queda aparece e apaga as
  teclas (tecla solta não entra em fila).
- **Continua**: HTML, CSS e JavaScript escritos do zero, sem framework nem biblioteca; ícones Phosphor
  pela fonte do app; cores do Cadex Night; toda ação é um comando registrado da lista do telefone;
  "reduzir movimento" troca toda animação por um esmaecer.

## Consequências
- O Mac passa a ler o registro da sessão principal do Claude Code para a Leitura, como já lê o dos
  subagentes. O formato é do Claude Code e pode mudar: sem conseguir ler, o agente abre no terminal.
  Outros agentes ficam no terminal. Entra no `make perf`.
- A lista de comandos do telefone cresce: responder um pedido, mandar uma mensagem, parar e começar
  trabalho com pedido.
- Rolar sem mover o Mac pede ao núcleo ler linhas do histórico sem mexer na vista.
- A linha `web` da tabela do `CLAUDE.md` da raiz, que já falava em conversa, volta a estar certa.
