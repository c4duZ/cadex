# bots

## Para que serve
Ver no Cadex as sessões que o robô da esteira roda na máquina do Grok Bot e o que ele entregou a cada
bot, para achar onde um relatório atrasou (`../adr/0051-robot-sessions-audit.md`; o desenho aprovado em
`../design/bots/index.html`). Só leitura.

## Comportamento
- **Na barra lateral:** embaixo dos terminais do projeto, no mesmo fio, o nome do bot com "2 de 4"
  (quantas sessões rodam e o limite que o robô informou) e uma linha por sessão.
  - O nome: "APP-18 · loop-akt"; num PR, "APP-18 · PR #35 · qa-pr". Linhas da mesma tarefa ficam juntas.
  - A segunda linha: o último passo; no fim, "Terminou há 2m", "Falhou há 1m" ou a frase do que precisa
    do dono. O nome e a segunda linha são uma linha cada (`sidebar.md`).
  - O nó: rodando, precisa de você, terminou ou falhou. "Precisa de você" não entra na pílula da barra
    de cima, na faixa nem nos avisos, que levam a um terminal onde se responde.
  - A linha some 5 minutos depois do fim; sem nenhuma, o nome do bot some também.
  - Um projeto que o dono nunca dobrou nem abriu fica aberto enquanto tem sessão do robô; o que ele
    dobrou fica dobrado, com um nó por sessão.
- **Qual projeto:** o que tem no git o mesmo repositório do evento. Sem projeto com ele, o bot aparece
  no fim da lista, com o nome do repositório.
- **O clique numa sessão** abre a conversa dela numa aba, ao vivo, no desenho da conversa de um
  subagente (`agents.md`). No alto: o estado, o bot, a conta do Claude, quando começou, a duração, o
  custo no fim, a espera até enviar e a rede. Cada ferramenta vem com o
  resultado, cortado em 4 kB pelo robô (20 linhas na tela e quantas faltam). Antes da conversa, o que o bot pediu ao robô (num
  pedido do chat, só o que lançou esta sessão), por que o robô começou e o comando da sessão; depois, o resultado e o que foi entregue ao bot.
- **O clique no nome do bot** abre a linha do tempo, a rodada mais nova primeiro: as vagas lado a lado,
  com uma barra por sessão, e a tabela de eventos com hora, espera até enviar e rede. O alto de cada
  rodada diz quanto passou do aviso até a primeira sessão e do último fim até o relatório,
  separando o tempo em que o robô esperou o Grok voltar do tempo do próprio robô (a CI, por exemplo). Se os eventos não contam esse tempo, só o total: a página
  não culpa ninguém no palpite. Um Grok que nunca voltou conta até a rotina seguinte.
  - A rodada começa quando a rotina do bot chama o robô, ou com a primeira coisa depois da anterior, e
    acaba na entrega ou no FIM de quem espera, com nada rodando. O FIM de uma rotina que só avisou e
    saiu não acaba nada. Uma pergunta (`explicar`) ou um pedido recusado não começa a rodada seguinte.
  - A volta do Grok (`--seguir`) diz quanto ele levou, quando passou de um minuto.
  - Mostra as 30 mais novas e diz quando há mais.
- **A entrega** é o comando do bot que terminou em MANDE: "Entregue ao Alfa para mandar", com a
  hora e o texto inteiro, e, na sessão, "O aviso da entrega ao Alfa não chegou aqui" até lá: o que se sabe é o que chegou. Os outros comandos do bot aparecem com o que ele pediu e o que recebeu.
- **O atraso:** a espera é do acontecido até o robô conseguir enviar; a rede, do envio à chegada. Uma
  espera que caiu com o Mac dormindo diz isso.
- **Guarda:** 7 dias.
- **Comandos** (ADR 0005): abrir a sessão de um bot e abrir a linha do tempo de um bot, com a lista no
  ⌘K, também com nada rodando.

## Estados
- **Nada rodando:** a barra fica como sem robô.
- **Sem passo novo há 10 minutos:** o anel para, e a segunda linha diz há quanto tempo foi o último passo.
- **Sem o arquivo do receptor:** nada na barra, sem erro; a linha do tempo diz que nenhum evento chegou.

## Casos de borda
- Evento repetido (o robô reenvia quando o Mac demora) -> aparece uma vez.
- Eventos atrasados que chegam juntos -> entram na ordem em que aconteceram; um fim com mais de 5
  minutos não aparece na barra.
- Sessão retomada com o mesmo id -> volta a rodar na mesma linha da barra; a conversa que o robô manda
  de novo não se repete; na linha do tempo são duas barras, e o resultado de cada vez fica na página dela.
- Rotina que o Grok cortou -> o relatório da seguinte, se nomeia as sessões, fecha a mesma rodada.
- Número ou data absurdos num evento -> a página tem o tamanho de sempre (no máximo 16 vagas).
- Fim que nunca chegou -> a linha some 3 horas depois do começo, o teto do robô.
- Linha nula (acima de 60 kB) -> a conversa mostra o resumo do passo.
- Linha quebrada ou evento desconhecido -> pulado.
- O relógio do Grok adiantado -> a rede nunca aparece negativa.
- Texto com quebra de linha ou muito longo -> uma linha na barra, inteiro na conversa.

## Critérios de aceite
- [x] Uma sessão que começa aparece no projeto do repositório dela, e a APP-18 fica no Portfolio.
- [x] "N de M" conta só as que rodam; a linha some 5 minutos depois do fim.
- [x] A conversa cresce ao vivo e mostra a conta, o pedido do bot e a entrega.
- [x] A linha do tempo mostra a entrega com o texto inteiro e sessões que rodaram juntas em vagas diferentes.
- [x] Um evento repetido aparece uma vez; eventos atrasados entram na ordem.
- [x] A espera com o Mac dormindo é dita como do Mac.
- [x] O receptor recusa um aparelho que não é o do Grok e apaga o que tem mais de 7 dias.
- [x] Nada é lido com a barra fechada ou a janela minimizada ou coberta, e nenhuma aba de bot aberta.
- [x] Um passo novo não redesenha rodada nenhuma: 2,5 ms com 7 dias de eventos (290 MB; 2026-12-24).
- [ ] Um evento real do robô aparece na barra.
