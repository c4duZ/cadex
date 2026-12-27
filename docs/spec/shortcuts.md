# shortcuts

## Para que serve
Disparar comandos pelo teclado. Cada atalho é só uma combinação de teclas apontando para o id de um
comando; o usuário pode mudar qualquer um.

## Comportamento
- Os atalhos padrão vêm com o app. Os do terminal e das abas:
  - ⌘K paleta · ⌘L limpar · ⌘C copiar · ⌘V colar · ⌘A selecionar tudo · ⌘F buscar
  - ⌘T nova aba · ⌘W fechar painel · ⌘1 a ⌘9 ir para a aba (com o ⌘J aberto, ⌘1 a ⌘9 escolhem a
    linha dele: a paleta pega a tecla antes do atalho e do menu)
  - ⌘N nova tarefa · ⇧⌘N nova janela · ⌘J ir para uma tarefa · ⇧⌘A o agente de uma conta
  - Ctrl+Tab e Ctrl+⇧+Tab alternar abas pela ordem de uso
  - ⌘D dividir à direita · ⌘⇧D dividir para baixo · ⌘] e ⌘[ próximo e anterior painel
  - ⌘⌥ + setas mudar o foco para o painel naquela direção
  - ⌘↑ e ⌘↓ topo e fim do histórico
- O usuário muda atalhos na seção `shortcuts` do settings.json (spec de settings): um mapa de
  combinação de teclas para id de comando. A tela de configuração faz o mesmo pela janela.
- Um atalho personalizado substitui o padrão da mesma combinação. Apontar uma combinação para
  `null` desliga o padrão dela.
- Atalhos do app nunca usam Ctrl sozinho com letra (Ctrl+B, Ctrl+R, Ctrl+A...): essas teclas são
  dos programas no terminal. Ctrl+Tab é a exceção, porque os shells não usam.
- **Segurar para sair** (o dono, 2026-12-27: um ⌘Q sem querer fechava o Cadex com os agentes
  trabalhando): o atalho de Sair só fecha o app segurado por 1 segundo, como no Chrome. Ao apertar,
  "Segure ⌘Q para sair" aparece no meio da janela com uma linha enchendo; soltar qualquer tecla antes,
  ou ir para outro app, desiste. Sair pelo menu, pelo ⌘K ou por uma atualização continua direto.
  Vale para o atalho que o dono puser em Sair; `general.holdToQuit` (Configurações, Geral) desliga.
- O menu mostra o atalho em vigor de cada comando.
- No Windows, os mesmos atalhos por uma regra só, para o settings.json servir nas duas máquinas: ⌘
  é Ctrl+Shift (⌘T vira Ctrl+Shift+T, como no Windows Terminal); ⌘ com ⇧ ou ⌥ é Ctrl+Shift+Alt
  (⌘⇧D vira Ctrl+Shift+Alt+D), e o mesmo com ⌃. `ctrl`, `alt` e `shift` escritos sem `cmd` valem
  como estão. Onde a regra junta dois atalhos do Mac, o Windows tem o seu: Próximo projeto e
  Projeto anterior (⌃⌘→ e ⌃⌘←; space no Windows, que ainda tem spaces, que cairiam em Ctrl+Shift+Alt+→ e ←, os de ir para o painel ao lado) são
  Ctrl+Shift+Alt+PgDn e PgUp. A
  tecla de um símbolo segue o layout do teclado (ABNT2 incluído). Os menus e a paleta mostram
  "Ctrl+Shift+D".

## Estados
- **Sem atalhos no settings.json:** só os padrões.
- **Seção inválida:** os padrões valem e o problema vai para o log; o app abre normalmente.

## Casos de borda
- Combinação personalizada para um id que não existe: ignorada, com aviso no log.
- Duas combinações personalizadas para o mesmo comando: as duas funcionam.
- Combinação personalizada já usada por outro comando padrão: a personalizada vence; a detecção de
  conflito avisa qual padrão foi tirado.
- Combinação com Ctrl+letra: recusada, com aviso no log, para não roubar tecla do terminal.

## Critérios de aceite
- [x] Todo atalho padrão aponta para um comando registrado.
- [x] Não há dois atalhos padrão com a mesma combinação.
- [x] Um atalho `"cmd+shift+t": "tab.new"` nas preferências faz ⌘⇧T abrir aba nova.
- [x] Um toque no ⌘Q não fecha o app; segurado 1 segundo, fecha uma vez só.
- [x] Preferências quebradas não impedem o app de abrir.
