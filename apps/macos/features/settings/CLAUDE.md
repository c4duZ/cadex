# settings (app macOS)

## O que eu quero
- Janela de configurações e as preferências salvas, valendo para todas as janelas na hora.

## O que eu não quero
- Preferência guardada em mais de um lugar: tudo no settings.json, inclusive os atalhos.
- Esta feature aplicando preferências nas outras: ela guarda e avisa; o app liga cada uma.

## Como eu quero
- `Settings.swift`: o modelo (geral com general.openFiles, terminal, aparência, explorer, markdown, power, atalhos) e os limites da spec.
  `SettingsFile.swift`: lê o JSON campo a campo (campo errado volta ao padrão e vira aviso, o resto
  vale) e escreve, com a versão do arquivo (Settings.version); `migrate` leva um arquivo antigo aos
  padrões novos uma vez (versão 2: do Caffeine ao Cadex Night, ADR 0035; versão 10: a
  barra de status refeita, que só guarda o café de quem o tinha). `SettingsStore.swift`: memória e disco (Application Support/Cadex), salva a cada
  mudança e relê edição à mão observando a pasta (salvar atômico) e o arquivo (edição no lugar). CADEX_SETTINGS_FILE
  aponta para outro arquivo (os cenários do `make perf`).
- A janela (⌘,, comando settings.open; `SettingsWindowController.swift`), refeita em 2026-12-26 (o
  dono: "um monte de coisa perdida", "mais moderno, com a identidade do app"): a coluna à esquerda
  (`SettingsNavigation.swift`) com a busca e as seções em grupos (App, Trabalho, Agentes, Aparelhos;
  Sobre embaixo; `SettingsSections.swift`), a página à direita (`SettingsPage.swift`: grupos numa caixa
  só, "Mais opções" fechado, os controles). `parent` numa seção: uma página dentro de outra (Temas,
  Barra de status, Todos os comandos, Por SSH), com voltar. As medidas em components.settingsWindow.
- Cada opção é texto (`SettingsItem.swift`): nome, no máximo uma frase curta (o teste cobra 60
  letras), palavras que a busca acha nas duas línguas, a explicação longa na dica (`help`), e como
  fazer o controle. A maioria nasce de uma chave do arquivo (`.toggle`, `.choice`, `.number`,
  `.count`, `.slider`, `.text`): dela vêm a marca de "mudado por você" e o voltar ao padrão.
  `SettingsRowView.swift` é a linha na tela; o controle só existe nela. Uma opção mora num lugar só.
- As opções: `SettingsCatalog.swift` e, por grupo da coluna, `SettingsCatalog+App.swift`,
  `SettingsCatalog+Work.swift`, `SettingsCatalog+Agents.swift` e `SettingsCatalog+Devices.swift`;
  `NoticeSound.swift` (aviso e som num popup só), `ThemesPage.swift` com `ThemeGrid.swift` e
  `ThemeActions.swift`, `ShortcutsPage.swift` (grava a próxima combinação com os atalhos do app
  suspensos; Delete tira, Esc cancela), `AboutLinks.swift` (cada link um comando). As contas
  (`SettingsAccount`), a atualização e a barra de status vêm do app.
- Peso: a busca montava as linhas de todas as seções a cada letra (160 a 350 ms do app parado,
  2026-12-26). Agora procura nos textos (1 ms), monta só as linhas à vista (`LazyRows.swift`) e guarda as
  montadas para a letra seguinte (`KeptRows`); lista longa (as fontes) só nasce ao abrir o popup
  (`longPopup`). Medir: CADEX_PERF_SETTINGS=<pasta> fotografa e cronometra cada seção.
- Uma mudança de fora (⌘K, o arquivo) refaz só o controle da linha; a do próprio controle não (o
  slider trocado debaixo do ponteiro pulava, 2026-11-27). A janela segue o tema e o vidro
  (`SettingsColors.swift`, DesignTokens.repaint); os sliders salvam ao soltar ou um instante depois.
  Fechada, solta a página (os Atalhos seguravam 270 MB). Auxiliar de tela cheia: abre por cima do app.
- Só no arquivo, sem linha na janela (o dono, 2026-12-26): appearance.vibrancy,
  appearance.uiFontSize, agents.attention, machines.acceptRemote, orchestration.keepAwakeDuringRuns.
  Textos em par inglês/português (`T`, `../../shared/strings`); idioma, tamanho e fonte da interface
  perguntam "Reabrir agora" (`relaunch`, do app).
- O app (`../../app/SettingsBridge.swift`) passa as preferências ao `TerminalPreferences` do
  terminal, ao tema e aos atalhos, e salva o que um alerta desliga ("não perguntar de novo").
- Configurar por agentes (o dono, 2026-11-22): toda chave que SettingsFile.write grava tem a
  linha dela em `../../../../core/features/agent-tools/guides/settings.md` (o teste quebra sem ela);
  ao criar uma chave, escreva a linha lá. O guia em português é `../../../../docs/guides/settings.md`.
- Spec em `../../../../docs/spec/settings.md`. Status: arquivo, store, aplicação ao vivo e janela
  prontos, com imagem de fundo (copiada para Application Support/Cadex/backgrounds) e vibrância.

## Como validar
- `make macos-test` passa: ler, escrever, arquivo quebrado, campo errado, limites, edição à mão, a
  página de temas com cartões só na tela. Com CADEX_SNAPSHOT_DIR, o teste salva um PNG da página
  (para ver sem captura de tela).
