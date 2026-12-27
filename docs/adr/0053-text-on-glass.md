# 0053 — O terminal sem caixa escura, o texto direto no vidro

Data: 2026-12-26 · Status: aceita (o dono, 2026-12-26) · Specs `docs/spec/terminal.md`, `docs/spec/themes.md`, `docs/spec/tabs.md`

## Contexto
Com a janela translúcida, cada painel pintava 45% da cor do tema atrás do texto: uma caixa preta sobre
o fundo de tela. O dono viu que a conversa de um bot se lia bem sem ela e escolheu, entre três
desenhos, o que tira a caixa e deixa o texto se ajustar.

## Decisão
- **O painel não pinta fundo.** O vidro da janela é o único, a 57% nos 10% do slider (era 62%): o fundo
  do mockup escolhido, medido nos mesmos pontos. Quem define a opacidade continua sendo a pessoa.
- **O texto se ajusta, não o fundo.** Cada letra sem fundo próprio clareia (ou escurece, num tema claro)
  até 4,5 de contraste contra o pior ponto do fundo de tela sob o vidro. O texto apagado fica de fora dos
  4,5: é 55% da cor já corrigida. Levado aos 4,5 como o resto, a sugestão do Claude parecia texto
  digitado (o dono, 2026-12-27).
- **O fundo só fecha quando o texto não basta**, a janela inteira por igual, nunca uma caixa: até 25%
  sobre um fundo de tela claro, até 35% com a janela de outro app atrás. Dela o macOS diz o lugar sem
  pedir permissão, mas não a cor, então conta como a pior.
- **O que era sólido vira véu:** a mensagem do dono, a caixa de entrada, o diff, as linhas da moldura e
  os botões e abas da barra de título, na cor do texto ou do próprio verde e vermelho.
- **A mensagem do trecho fica presa no alto** ao rolar um painel do Claude. Igual às outras, uma linha só,
  sem atalho e sem aparecer no fim da conversa (o dono recusou os três).

## Descartado
- Só baixar a opacidade da caixa: continuava uma caixa.
- Marcas com prévia na barra de rolagem e a mensagem no cabeçalho do painel: a primeira só responde com o
  mouse, a segunda chama pouca atenção e esconde a branch.
- Ler a cor da janela de trás: pede a permissão de gravação de tela.

## Consequências
- Com uma janela escura atrás, o vidro fecha igual a com uma branca.
- Com imagem de fundo do dono no terminal, o painel continua com os 45%.
