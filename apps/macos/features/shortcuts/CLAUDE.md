# shortcuts (app macOS)

## O que eu quero
- Atalhos padrão e personalizáveis, cada um ligado ao id de um comando registrado.
- Detecção de conflito ao personalizar.
- ⌘K sempre abre a paleta; limpar o terminal fica em ⌘L.

## O que eu não quero
- Atalho que executa código próprio em vez de disparar um comando.
- Atalho que rouba tecla de que o programa no terminal precisa (ex.: Ctrl+B).

## Como eu quero
- Um atalho é só (teclas -> id de comando). Ver `../../../../docs/adr/0005-every-action-is-a-command.md`.
- O atalho padrão mora no próprio comando (`defaultShortcut`); `Keymap.swift` junta os padrões e a
  seção shortcuts do settings.json (feature settings), anotando os problemas para o log. O app
  refaz keymap, menu e despacho quando ela muda.
- Um atalho pode ter uma sequência de comandos: o que declara `sharesShortcut` (pane.focus-* no ⌘ +
  seta) fica na frente e o dono anterior em `fallbacks` (terminal.scroll-top no ⌘↑); o despacho roda
  o primeiro disponível (`Keymap.commands(for:)`), e sem nenhum a tecla segue para a view
  (`../../../../docs/adr/0042-panes-mosaic.md`).
- `KeyCombo.swift`: "cmd+shift+t" ↔ evento ↔ "⇧⌘T" ↔ menu. A tecla é o caractere do layout sem
  modificadores, como nos menus do macOS.
- `ShortcutDispatcher.swift`: monitor local de teclado, antes de qualquer view. Comando
  indisponível deixa a tecla seguir para a view. `registry` é o da janela com foco: cada janela tem
  os próprios comandos, e o app troca ao mudar de janela. Tecla marcada para uma janela que não
  aceita o teclado não é atalho: é o eco que o WebKit devolve de uma tecla do agente do preview que
  a página não usou (o dono, 2026-12-14: o Esc dele tirava a janela da tela cheia).
- `HoldToQuit.swift`: o atalho de app.quit só roda segurado por 1 s (HoldToQuit.isOn, que o app liga a
  general.holdToQuit); o despacho pega a tecla, então o ⌘Q do menu não a vê. Escuta o soltar só
  enquanto está apertado. `HoldToQuitPanel.swift`: o aviso com a linha enchendo.
- Spec em `../../../../docs/spec/shortcuts.md`. Status: modelo, preferências e despacho prontos;
  tela de configuração no plano 3.

- `takenFirst` (plano 29): uma tecla que outra parte pega antes (o ⌘1…⌘9 da lista do ⌘J, que o app
  liga à paleta): pega, ela termina ali, sem o comando e sem o menu.

## Como validar
- `make macos-test` passa.
- Teste: todo atalho padrão aponta para um comando registrado e não há dois atalhos padrão iguais.
