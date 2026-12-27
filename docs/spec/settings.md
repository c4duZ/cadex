# settings

## Para que serve
Ajustar o Cadex num lugar só: a janela de configurações (⌘,) e o arquivo que guarda as escolhas.

## Comportamento
- ⌘, (ou o comando "Abrir configurações") abre a janela de configurações. Uma só, mesmo chamada
  de novo.
- As seções ficam numa coluna à esquerda, em grupos; a página da seção aberta, à direita. Cada opção
  é um nome, no máximo uma frase curta e o controle, num lugar só; as que pouca gente mexe ficam em
  "Mais opções", fechado (refeita em 2026-12-26, pelo mockup aprovado pelo dono):
  - **App:** Geral (idioma, segurar ⌘Q para sair, interface, manter acordado), Aparência (tema, janela, imagem de fundo; Todos
    os temas e os Itens da barra de status são páginas dentro dela), Atalhos (os mais usados e os
    mudados; Todos os comandos dentro).
  - **Trabalho:** Terminal, Arquivos, Preview web, Tarefas e Git.
  - **Agentes:** Contas (qual a próxima sessão usa, quais aparecem, adicionar), Permissões (agir sem
    perguntar, usar o Cadex, o navegador, outros apps), Vários agentes, Memória, Avisos (o som de cada
    aviso, ou não avisar).
  - **Aparelhos:** Celular (por SSH numa página dentro dela), Máquinas.
  - **Sobre**, sozinho embaixo: a versão, a atualização e os links, cada um um comando.
- Uma opção diferente do padrão tem um ponto ao lado do nome; com o ponteiro na linha aparece a seta
  que volta ao padrão.
- A busca, em cima da coluna, mostra a cada letra as opções que têm as palavras (no nome, na frase,
  na explicação ou no nome da seção, sem ligar para maiúsculas e acentos), sob o nome da seção.
- Só no arquivo: `appearance.vibrancy`, `appearance.uiFontSize`, `agents.attention`,
  `machines.acceptRemote`, `orchestration.keepAwakeDuringRuns`, `preview.phoneSize`, `web.port` e `web.httpsPort`.
- Toda mudança vale na hora, em todas as janelas, sem botão de salvar.
- As escolhas ficam num arquivo só, `settings.json` em Application Support/Cadex, que o usuário
  também pode editar à mão. Os atalhos personalizados moram nele, na seção `shortcuts`.
- Editar o arquivo com o Cadex aberto também vale na hora.
- Um agente configura o Cadex editando o arquivo: a referência de cada chave, com o tipo, o padrão e
  os limites, está em `../guides/settings.md` e chega à sessão por `cadex skills get settings` (o
  dono, 2026-11-22).

## Estados
- **Sem arquivo:** valem os padrões; o arquivo nasce na primeira mudança.
- **Arquivo com erro:** valem os padrões para o que estiver errado; o aviso vai para o log e o resto
  do arquivo continua valendo.

## Casos de borda
- Tamanho de fonte fora de 8 a 32 pt: ajustado para o limite mais próximo.
- Histórico acima de 100 mil linhas: limitado a 100 mil (memória).
- O cartão de um tema é a janela dele em miniatura, nas cores do próprio tema: o fundo da barra lateral e o
  do terminal, o texto, o texto apagado, o destaque e o cursor; o tema com as duas versões mostra a escura à
  esquerda e a clara à direita. Eram quatro barras do terminal, quase iguais em todos (o dono, 2026-12-26).
- Escolher uma imagem de fundo com a opacidade em 0% a volta para o padrão: a imagem não aparecia.
- O Cadex no celular e os Avisos no celular dizem na própria linha o que falta ligar antes.
- Fonte que não existe no sistema: volta para SF Mono, com aviso no log.

## Critérios de aceite
- [x] Preferências salvas e relidas dão os mesmos valores.
- [x] Mudar o tamanho da fonte redesenha os terminais abertos com as novas métricas.
- [x] Um `settings.json` editado à mão com o app aberto vale na hora.
- [x] Um `settings.json` quebrado não impede o app de abrir.
- [x] Sem `general.openFiles` no arquivo, arquivos abrem ao lado; "tab" abre em nova aba.
- [x] Uma letra na busca não segura o app: só as linhas à vista são montadas (353 ms antes, 2026-12-26).
