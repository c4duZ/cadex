# updates

## Para que serve
Atualizar o Cadex com um clique, sem rodar o `install.sh` nem baixar o DMG de novo. Pedido do dono
em 2026-10-20. Decisão em
`docs/adr/0016-in-app-updates.md`.

## Comportamento
- O Cadex procura versão nova sozinho, em segundo plano: alguns segundos depois de abrir (abrir
  não fica mais lento por isso, o dono, 2026-10-20) e a cada 6 horas enquanto estiver aberto. Sem
  versão nova ou sem internet, não mostra nada.
- Achou versão nova: a janela de atualização abre sozinha, uma vez por abertura do Cadex, com as
  notas e três botões: **Instalar e reabrir**, **Depois** e **Não lembrar de novo** (o dono,
  2026-10-20).
  - **Depois** fecha a janela; ela volta na próxima vez que o Cadex abrir.
  - **Não lembrar de novo**: a janela não abre mais sozinha para essa versão, e o item sai
    da barra de status (2026-12-25; antes ficava). Uma versão mais nova volta com os dois.
- Com versão nova não pulada, aparece o item Atualização na barra de status, à direita
  (`status-bar.md`): uma seta para cima num círculo, azul, e "Atualizar para 1.3.0". O cartão dele diz a
  versão e as primeiras novidades. "Atualizar o Cadex" baixa e instala ali mesmo e vira "Reabrir agora":
  reabrir é sempre outro clique.
- Rodar "Procurar atualizações" no ⌘K (também no menu Cadex), abre uma janela
  pequena que procura na hora e mostra:
  - procurando: "Procurando atualizações…";
  - em dia: "O Cadex está em dia" com a versão instalada, e o botão Fechar;
  - versão nova: "Cadex 1.3.0 disponível", "Você está na 1.2.0", as notas da release e os três
    botões;
  - falha: o que deu errado, numa frase, e os botões Fechar e Tentar de novo.
- "Instalar e reabrir" (também "Instalar atualização" no ⌘K) baixa a versão nova com uma barra de
  progresso (porcentagem e MB), confere, troca o app em Aplicativos e reabre o Cadex. Antes de
  sair, pergunta pelos programas rodando como ao fechar o app; as abas e os projetos voltam.
- Cancelada a saída, a atualização já está instalada: o botão da barra fica, dizendo "Reabrir para
  terminar a atualização", e clicar reabre.
- A versão nova abre sem o aviso "Abrir mesmo assim" e mantém as permissões já dadas ao Cadex.

### Os agentes (o dono, 2026-12-25)
- O cartão também mostra o Claude Code e o Codex com versão nova, "2.4.1 → 2.4.3", cada um com o seu
  botão: "atualizando…", depois "em dia, 2.4.3", ou por que não deu. O item aparece mesmo sem Cadex novo
  ("Atualizações").
- A versão daqui vem de `<programa> --version`, e a nova da página pública do pacote no npm, conferidas
  junto com a do Cadex; nada do Mac é mandado. O Claude Code no canal estável é comparado com ele.
- Atualizar roda `claude update` ou `codex update`, só no clique. Se o programa diz que já está em dia
  noutra versão, aquela não é oferecida de novo.

## Estados
- **Em dia:** nada na barra de status.
- **Disponível:** o item na barra de status; a janela mostra as notas e "Instalar e reabrir".
- **Baixando:** a janela mostra o progresso; o botão da barra diz a porcentagem.
- **Instalada, falta reabrir:** o botão da barra reabre.
- **Falha:** a janela diz o motivo; nada no app instalado mudou.

## Casos de borda
- Sem internet ou GitHub fora do ar na procura automática -> nada aparece; tenta de novo na próxima.
- O arquivo baixado não confere (SHA-256 ou assinatura) -> "A atualização baixada não confere e não
  foi instalada"; o app instalado fica como estava.
- O app foi aberto direto do DMG ou de Downloads (translocado pelo macOS), ou está numa pasta sem
  permissão de escrita -> a janela explica e pede para mover o Cadex para Aplicativos; não baixa
  nada.
- Rodando fora do pacote .app (`make run`) -> os comandos aparecem indisponíveis ("Só no Cadex
  instalado") e não procura nada.
- A versão publicada é igual ou mais velha que a instalada -> em dia.
- Duas janelas abertas -> um só estado para o app inteiro; o botão aparece em todas.

## Critérios de aceite
- [ ] Com uma release mais nova publicada, a janela de atualização abre sozinha e o botão aparece
  na barra em até alguns segundos depois de abrir.
- [ ] "Não lembrar de novo" faz a janela não abrir mais sozinha para essa versão, nem depois de
  reabrir o Cadex, e tira o item da barra; uma versão mais nova traz os dois de volta.
- [ ] "Instalar e reabrir" troca o app em /Applications e o Cadex reabre na versão nova, com as
  mesmas abas, sem "Abrir mesmo assim".
- [ ] Um `latest.json` com assinatura errada é recusado e o app instalado não muda.
- [ ] "Procurar atualizações" com o app em dia diz "O Cadex está em dia".
- [ ] Aberto do DMG montado, explica que precisa estar em Aplicativos.
