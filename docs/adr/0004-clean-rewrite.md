# 0004 — Reescrita do zero, a partir do comportamento

Data: 2026-10-19 · Status: aceita, com uma exceção em `docs/adr/0028-project-memory.md` (o fork do
ai-memory como engine da memória); revista em 2026-11-30 (ler código de outro app pode, copiar não)

## Contexto
O Cadex é MIT, com código próprio. Código traduzido ou portado de outro app seria obra derivada e
continuaria sob a licença dele.

## Decisão
- Nenhum código de outro app é copiado ou traduzido. Isso vale para pessoas e para agentes.
- Ler o código de outro app para entender como ele resolve um problema pode (o dono, 2026-11-30: a
  barra de cima na tela cheia, aprendida no Chromium). Do que se leu fica a ideia e o nome das APIs
  do sistema; o código do Cadex é escrito do zero, sem trechos, estrutura ou comentários de lá.
- A referência é o comportamento: o que o usuário vê e faz no app, descrito em `docs/spec/`.
  Ideias e funcionalidades não têm direito autoral; a expressão do código tem.
- A spec descreve o que acontece, nunca como outro app implementa (sem nomes de funções, arquivos
  ou estruturas internas dele).

## Consequências
- Antes de implementar uma feature, a spec dela existe em `docs/spec/<feature>.md`.
- Bibliotecas de terceiros com licença compatível (MIT, BSD, Apache-2.0, zlib) podem ser usadas,
  com crédito no `NOTICE`.
- Não propor "acelerar portando o código de outro app": quebra a licença do projeto.
