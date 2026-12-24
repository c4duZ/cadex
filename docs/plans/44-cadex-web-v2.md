# Plano 44: o Cadex Web na cara do Cadex novo, sem perder nada

O dono, 2026-12-24: o Cadex Web funciona, mas o Início perde agentes ("Precisa de você", "Trabalhando",
o que terminou e só aparece em Projetos), a Leitura junta demais o que o agente manda, não formata
tabela e não mostra subagentes, as fotos dos projetos não chegam, a página pisca "buscando no Mac", a
mensagem tem limite de tamanho e a que não chega fica presa na conversa. E o telefone deve ter a cara
da barra lateral e do quadro novos do Mac, seguindo o tema dele, com o vidro.

Desenho aprovado: `docs/design/web-v2/index.html` (o dono, 2026-12-24: "ficou perfeito").

## O que eu quero
- O Início que mostra todo agente que precisa do dono, trabalha ou terminou, de qualquer janela.
- A Leitura que se escaneia como o terminal do Claude, com tabelas e subagentes.
- O telefone com a cara e o tema do Mac, e o vidro quando o Mac usa.

## O que eu não quero
- Desfoque ao vivo (`backdrop-filter`) no telefone: pesa na rolagem do iPhone.
- Mensagem que some calada ou fica presa na conversa.
- Mudar a Leitura do desktop (a aba do subagente) junto: o que muda no Mac é só o que vai ao telefone.

## Como eu quero
### Decisões do dono (2026-12-24)
- **Visto:** o que terminou sai de "Terminou" quando o dono abre o terminal dele (no Mac ou no telefone)
  e sai sem mandar nada; um `done` com o dono longe do Mac (OwnerPresence.away) conta como não visto
  mesmo com o terminal em foco na tela do Mac, a mesma regra dos avisos.
- **Trabalhando:** agentes e também comandos longos de shell, como hoje.
- **Tema:** o telefone segue o tema do Mac (as receitas de `DesignTokens` a partir do fundo e do texto,
  como o Mac faz); "Vidro" leva o fundo do Mac já borrado, mandado uma vez, com as superfícies nos alfas
  do Mac, sem desfoque ao vivo.
- **Leitura:** a coluna de bolinhas do Claude (texto, verde, vermelho, anel, ✻ em cinza), turnos
  separados com hora, grupo só do que veio na mesma resposta, a resposta final em destaque, tabelas de
  verdade; subagentes num cartão com o estado dentro (azul rodando, verde terminou), a Leitura de cada
  um só para ler, e "N subagentes rodando" no topo.
- Do mockup, sem objeção: Início plano com fio e nós, o anel que respira em "Trabalhando", os links no
  azul do Cadex como no Mac.

### Fases
- **A. O Início não perde nada (dados, Mac):** todas as janelas (não só a primeira,
  `apps/macos/app/WebHomeWiring.swift`) e a gaveta; "Precisa de você" com todo pedido e todo terminal `needs` sem
  cartão; `failed` em "Terminou"; o "visto" das decisões (o telefone também marca ao abrir e sair sem
  mandar nada); a ordem pelo mais recente; o que o mockup mostra por linha (o que faz, pede, a última
  frase de quem terminou, o comando do shell e há quanto tempo); a foto do projeto (miniatura).
- **B. A Leitura com o que precisa (dados, Mac):** o id da resposta e a hora em cada entrada, o
  `tool_use_id` ligando o resultado à ferramenta, o tempo do turno, saídas e textos maiores no caminho
  da web; os subagentes do terminal (lista com o estado) e a Leitura de um subagente pelo log dele.
- **C. A página no desenho aprovado:** Início, Leitura, subagente e terminal como no mockup; o tema do
  Mac e o Vidro; Markdown com tabelas, títulos, listas numeradas (num arquivo próprio); sem a piscada de
  "Reconectando" (só depois de uma falha de verdade) e sem o falso "Nada esperando você".
- **D. A mensagem:** até 64 KB (era 8 KB na Leitura e 4 KB no terminal, recusada ou descartada calada);
  a que o Mac recusa volta ao campo para editar ou mandar de novo, em vez de ficar presa na conversa.

### Estado (2026-12-24)
- Fases A a D feitas e conferidas com o dono na instância de teste (temas Night, Catppuccin, Day e o
  Vidro, lado a lado com o mockup). Depois do desenho aprovado, o dono pediu: o cartão do subagente com
  o que faz em cima e o tipo com o estado embaixo; as sugestões acima do campo fora (nunca usou); todo
  o chrome em vidro no Vidro (folhas e menus foscos com o próprio fundo, chips nos véus, a tabela por
  igual); e um "visto" que exige o Cadex na frente.
- Pendentes: a ferramenta interna "SubagentHandback" aparece crua na Leitura do subagente, e a resposta
  final dele (que vai nela) não aparece; o ⏎ da fileira de teclas cobre o ⋯ numa tela de 390 px (já
  antes deste plano).

## Como validar
- [ ] Um agente que termina com o dono longe aparece em "Terminou", também com o terminal em foco no Mac.
- [ ] Terminais de outra janela e da gaveta aparecem no Início; um `needs` sem cartão aparece em "Precisa de você".
- [ ] A Leitura separa os turnos e agrupa só a mesma resposta; uma tabela do agente sai como tabela.
- [ ] Os subagentes aparecem com o estado e abrem a Leitura deles.
- [ ] A foto do projeto aparece; abrir a página não mostra "Reconectando" nem "Nada esperando você" sem falha.
- [ ] Uma mensagem de 20 KB chega; uma recusada volta ao campo.
- [ ] O telefone segue o tema do Mac e o Vidro, sem `backdrop-filter`.
- [ ] `make check` passa.
