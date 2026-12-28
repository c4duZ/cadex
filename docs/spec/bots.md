# bots

## Para que serve
Ver no Cadex as sessões que o robô da esteira roda na máquina do Grok Bot e o que ele entregou a cada
bot, para achar onde um relatório atrasou (`../adr/0051-robot-sessions-audit.md`; o desenho aprovado em
`../design/bots/linha-do-tempo.html`). Só leitura.

## Comportamento
- **Na barra lateral:** o bot fica sempre embaixo dos terminais do projeto, no mesmo fio, também com
  nada rodando, enquanto o arquivo guarda algo dele: o nome, a última entrega na segunda linha
  ("Entregou 10:51 · explicar", "· rodada") e, com sessões rodando, "3 de 4" à direita (quantas rodam e
  o limite que o robô informou). Embaixo dele, uma linha por sessão que roda.
  - O nome: "APP-18 · loop-akt"; num PR, "APP-18 · PR #35 · qa-pr"; na limpeza diária, "Faxina ·
    clean-board". Linhas da mesma tarefa ficam juntas.
  - A segunda linha: o último passo; no fim, "Terminou há 2 min", "Falhou há 1 min" ou a frase do que
    precisa do dono. O nome e a segunda linha são uma linha cada (`sidebar.md`).
  - O nó: rodando, precisa de você, terminou ou falhou. "Precisa de você" não entra na pílula da barra
    de cima, na faixa nem nos avisos, que levam a um terminal onde se responde.
  - A linha da sessão some 5 minutos depois do fim; a do bot fica.
  - O dono tira antes a linha de uma sessão que acabou (terminou, falhou ou precisa dele): o ✕ sob o
    ponteiro, ou a linha puxada para a esquerda (`sidebar.md`). "Limpar", sob o ponteiro na linha do bot,
    tira todas as que acabaram. A que roda não sai. Nada é apagado: a página do bot e o ⌘K continuam com
    ela. Se ela volta a rodar, ou acaba de novo, a linha volta. São os comandos bots.clear-session e
    bots.clear-finished (o dono, 2026-12-28: "às vezes eu já olhei e não precisa").
  - Um projeto que o dono nunca dobrou nem abriu fica aberto enquanto tem sessão do robô; o que ele
    dobrou fica dobrado, com um nó por sessão.
- **Qual projeto:** o que tem no git o mesmo repositório do evento. Sem projeto com ele, o bot aparece
  no fim da lista, com o nome do repositório.
- **O clique no bot** abre a página dele, uma coisa por vez, com o botão "Lista | Linha do tempo" no
  alto. Abre na linha do tempo; a escolha do dono vale para as próximas.
- **A linha do tempo:** os últimos 7 dias, para ver o que rodou junto, passando para os lados (roda,
  dois dedos ou arrastando).
  - O tempo parado não ocupa lugar: o que tem menos de 20 minutos entre um e outro é um bloco ("qua 23 ·
    5:33 às 6:04"), com as horas de verdade dentro, e entre dois blocos fica só "3 h parado".
  - Uma barra por sessão, com o nome e a duração embaixo, nunca cortados: azul rodando, cinza
    terminada, âmbar precisa de você, vermelha falhou. Atrás, uma faixa clara onde duas ou mais rodaram
    juntas. Do fim da última sessão até o relatório, uma barra listrada em âmbar. Uma pergunta respondida
    (`explicar`) é uma marca. O clique abre o que a barra é.
  - Os sete dias em cima dizem quantas sessões cada um teve, com a bolinha do que roda, falhou ou precisa
    do dono; o que está à vista fica aceso, e o clique vai até ele.
  - Abre no mais novo. Voltar de uma conversa volta ao mesmo ponto; uma barra que cresce não mexe nele.
- **A lista:** "Rodando agora" em cima; depois cada rodada, a mais nova primeiro, com o relatório e as
  sessões: o estado, o nome, a hora e a duração, e na segunda linha o último passo, o que precisa do dono
  ou a primeira frase do resultado. O relatório diz quanto demorou depois da última sessão, de um minuto
  para cima, e se o tempo foi do Grok ou do robô, quando os eventos contam.
- **O que não aparece:** o protocolo do robô com o Grok (FIM, DE NOVO, a rotina que sai porque outra
  espera). A rodada continua sendo separada por ele: começa quando a rotina do bot chama o robô, ou com a
  primeira coisa depois da anterior, e acaba na entrega ou no FIM de quem espera, com nada rodando.
- **O clique numa sessão** abre a conversa dela numa aba, ao vivo, no desenho da conversa de um subagente
  (`agents.md`): o comando da sessão (e, num pedido do chat, o que o dono pediu), cada fala, cada
  ferramenta com 3 linhas do resultado e quantas faltam, e o resultado, uma vez só. No alto, "Alfa ›" volta
  para a página do bot, e os fatos: o estado, quando começou, a duração, o custo, a conta do Claude, a
  hora em que o relatório que a cita foi entregue. O atraso para chegar só aparece quando passou de um
  minuto, e diz se foi este Mac dormindo.
- **A entrega** (o relatório ou uma resposta) abre do mesmo jeito: o que foi pedido e o texto inteiro. É o
  comando do bot que terminou em MANDE. Diz "entregue", nunca "enviado": o que se sabe é o que chegou.
  Uma rodada sem relatório 30 minutos depois do fim, ou com uma mais nova já entregue, diz "Sem relatório".
- **A língua:** as páginas e as linhas do bot são sempre em português, em qualquer idioma do Cadex, porque
  tudo que o robô manda é (o dono, 2026-12-25). Os títulos dos comandos seguem o idioma do app.
- **Guarda:** 7 dias.
- **Comandos** (ADR 0005): abrir uma sessão, uma entrega ou a página de um bot, com a lista no ⌘K, também
  com nada rodando, e alternar a página entre lista e linha do tempo. No ⌘K, o nome do bot (da terceira
  letra em diante) acha a página dele direto.

## Estados
- **Nada rodando:** o bot fica na barra, com a última entrega; a página diz "nada rodando agora".
- **Sem passo novo há 10 minutos:** o anel para, e a segunda linha diz há quanto tempo foi o último passo.
- **Sem o arquivo do receptor:** nada na barra, sem erro; a página diz que nada do robô chegou ainda.

## Casos de borda
- Evento repetido (o robô reenvia quando o Mac demora) -> aparece uma vez.
- Eventos atrasados que chegam juntos -> entram na ordem em que aconteceram; um fim com mais de 5
  minutos não aparece na barra.
- Sessão retomada com o mesmo id -> volta a rodar na mesma linha da barra; a conversa que o robô manda
  de novo não se repete; na linha do tempo são duas barras, e o resultado de cada vez fica na página dela.
- Rotina que o Grok cortou -> o relatório da seguinte, se nomeia as sessões, fecha a mesma rodada.
- Número ou data absurdos num evento -> a página tem o tamanho de sempre: o que cai fora dos dias guardados não é desenhado.
- Fim que nunca chegou -> a linha some 3 horas depois do começo, o teto do robô.
- Linha nula (acima de 60 kB) -> a conversa mostra o resumo do passo.
- Linha quebrada ou evento desconhecido -> pulado.
- O relógio do Grok adiantado -> a rede nunca aparece negativa.
- Texto com quebra de linha ou muito longo -> uma linha na barra, inteiro na conversa.

## Critérios de aceite
- [x] Uma sessão que começa aparece no projeto do repositório dela, e a APP-18 fica no Portfolio.
- [x] "N de M" conta só as que rodam; a linha some 5 minutos depois do fim.
- [x] O ✕, o arrasto e "Limpar" tiram só a linha de quem acabou; retomada, a sessão volta à barra.
- [x] A conversa cresce ao vivo e mostra a conta e o pedido, e o resultado uma vez só.
- [x] Sessões que rodaram juntas ficam em linhas diferentes, com a faixa atrás, e o nome nunca é cortado.
- [x] O bot fica na barra com nada rodando, e o nome dele no ⌘K acha a página.
- [x] Um evento repetido aparece uma vez; eventos atrasados entram na ordem.
- [x] A espera com o Mac dormindo é dita como do Mac.
- [x] O receptor recusa um aparelho que não é o do Grok e apaga o que tem mais de 7 dias.
- [x] Nada é lido com a barra fechada ou a janela minimizada ou coberta, e nenhuma aba de bot aberta.
- [x] Um passo novo não muda nada na linha do tempo.
- [x] Um evento real do robô aparece na barra (2026-12-24).
