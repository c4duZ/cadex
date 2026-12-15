# Os terminais do Cadex pelo telefone

O jeito principal é o **Cadex Web**: uma página que o Cadex serve na sua tailnet e o iPhone abre
como um app, sem SSH nem app de terminal (`docs/spec/web.md`, `docs/adr/0043-cadex-web-on-the-tailnet.md`,
`docs/adr/0044-cadex-web-https-and-push.md`). O SSH, mais abaixo, segue funcionando.

## O Cadex Web

### Uma vez
1. **No Mac:** o Tailscale ligado e com login. No Cadex, Configurações › Celular › **Cadex Web**:
   ligado.
2. **No iPhone:** o app do Tailscale, com a mesma conta, ligado.
3. **Para os avisos (HTTPS):**
   - Ligue o **Serve** na sua tailnet, uma vez: no painel do Tailscale, ou pelo link que o Tailscale
     mostra quando o Serve está desligado ("Serve is not enabled on your tailnet. To enable,
     visit: …"). Sem isso o HTTPS não sobe e o Cadex diz por quê.
   - No Cadex, Configurações › Celular › **HTTPS e avisos**: ligado. O Cadex liga o `tailscale serve`
     dele em `https://<este Mac>.<sua tailnet>.ts.net:8443/` e só mexe nessa porta.
4. **Abra no iPhone:** ⌘K › Mostrar o endereço do Cadex Web, e aponte a câmera para o QR code (com o
   HTTPS ligado, o código já é o endereço HTTPS).
5. **No Safari do iPhone:** Compartilhar › **Adicionar à Tela de Início**. Abra o Cadex pelo ícone e
   toque em **Ativar avisos** (o iPhone só pergunta a partir de um toque).

### No dia a dia
O Cadex Web é a caixa de entrada do trabalho dos agentes (`docs/adr/0049-cadex-web-inbox.md`).

**Início**
- **Precisa de você**, em cima: cada pedido de agente é um cartão. Uma permissão mostra o comando ou o
  arquivo inteiro e se responde ali, com **Negar** ou **Permitir** (sempre botão, nunca gesto); uma
  pergunta mostra as opções como botões. O que não dá para responder dali tem **Abrir o terminal**.
- **Trabalhando** e **Terminou**: cada agente com o que diz que faz e há quanto tempo. Tocar abre.
- **Projetos**, com a cor e o emoji de cada um; tocar mostra os terminais, **Novo terminal** e
  **Novo Claude**. Os terminais da pasta pessoal ficam em "Sem projeto".
- **+ Novo**, embaixo: escreva ou dite o pedido, escolha o projeto e a conta e toque em **Começar**.
  O Mac abre o agente num terminal novo, como a tela de início dele, e o telefone já entra nele.
  **Só abrir um terminal** abre um shell no projeto. Arrastar a alça para baixo fecha sem perder o
  texto.

**Um agente: Leitura | Terminal**
- Um agente abre na **Leitura**: o que você pediu, o que ele respondeu e cada ferramenta numa linha
  ("Leu…", o comando, o arquivo com +N −M), que abre no diff ou na saída. Lendo, a aba do Mac não muda
  de tamanho.
- Embaixo, o **campo de mensagem**: escreva, dite e corrija; o botão redondo envia, e a mensagem entra
  na aba do Mac com Enter. Com o agente trabalhando e nada escrito, o botão é **Parar**. Sem conexão,
  a mensagem fica "Aguardando o Mac" e vai sozinha quando ele volta.
- **Deslize de lado** para ir ao agente vizinho, na ordem do Início. As bordas da tela continuam do
  iPhone, para voltar.

**O terminal**
- Na aba **Terminal** (um shell abre direto nela), a tela fica na largura do telefone enquanto você
  olha e volta ao tamanho no Mac quando você sai. Tocar na tela abre o teclado; tocar de novo, no cabeçalho ou no ✓ do iPhone fecha.
- Role como qualquer página: o histórico vem do Mac sem mexer na vista dele. Longe do fim, a pílula
  diz quantas linhas novas chegaram; um toque desce. Segure uma linha para selecionar e copiar.
- A fileira de baixo é sempre a mesma: **esc**, as quatro setas (segure para repetir), **⋯** e
  **⏎**. O ⏎ azul é o único que envia; o retorno do teclado do iPhone só pula linha (no Claude, a
  mensagem fica com várias linhas; num shell, roda o comando).
- No **⋯**, cada item diz o que faz, com a tecla em cinza: Parar o agente (dois ^C), Buscar no
  histórico (^R), Limpar a tela (^L), Sair (^D), Ctrl + uma letra… e Colar (só pelo endereço HTTPS).
- Com o Claude no terminal, o botão ao lado do nome mostra o modo (Manual, Editar, Plano, Auto) e
  troca para o próximo a cada toque (o Shift-Tab).
- Mais à direita, a conta do terminal com o uso dela. Toque para ver as contas do Mac, cada uma com
  a barra da sessão de 5 horas e a da semana e quando reiniciam, e toque no cartão de outra: com o
  Claude rodando, ele continua na mesma conversa na conta escolhida, ali mesmo; sem Claude, o próximo
  `claude` que você digitar ali abre nela. Com o Claude, **Terminal novo** no canto de cada cartão
  continua a conversa nela num terminal novo do projeto e deixa este como está; a página já entra no
  novo. No topo, escolha **Mesma conversa** ou **Com briefing** (uma conversa nova que começa do
  resumo da memória).
- Caminhos e endereços sublinhados abrem num toque: arquivo numa tela com Abrir e Baixar,
  `localhost:3000` passando pelo Mac, endereço da internet no Safari.

**Avisos e conexão**
- O iPhone avisa quando um agente pede permissão, pergunta algo, termina ou falha. O aviso de um
  pedido abre o Início com o cartão aceso, pronto para responder; os outros abrem o terminal. O ícone
  mostra quantos agentes esperam você. O terminal que você já está olhando não avisa.
- Pelo ícone em HTTPS, a página abre na hora mesmo com o Mac longe: a última tela aparece esmaecida
  até ele responder. Ao lado do nome do Mac fica o estado da conexão.

### Mudar as portas
No `settings.json` do Cadex (ou pedindo ao agente, que edita o arquivo):
- `web.port` (47102): a porta da página na tailnet. O Cadex usa também a seguinte (o lado HTTPS, só
  no 127.0.0.1) e as 20 a partir de `web.port + 8` (os servidores locais abertos do telefone).
- `web.httpsPort` (8443): a porta HTTPS no nome .ts.net. Se outro `tailscale serve` já usa essa porta,
  o Cadex não toma: avisa e pede outra.
- **Mudou alguma porta, o endereço mudou:** apague o ícone antigo, adicione de novo à Tela de Início e
  ative os avisos de novo.

### Quando algo não vai
- **A página não abre:** o Tailscale ligado nos dois aparelhos, com a mesma conta; o Cadex aberto no
  Mac; o Mac acordado (Configurações › Energia mantém acordado).
- **HTTPS não sobe:** o Serve desligado na tailnet (passo 3), ou a porta HTTPS ocupada (mude
  `web.httpsPort`).
- **Sem o botão de avisos:** a página aberta pelo Safari e não pelo ícone da Tela de Início, ou pelo
  endereço HTTP; os avisos só existem no ícone, em HTTPS.
- **Avisos negados:** Ajustes › Notificações › Cadex no iPhone.
- **A Leitura diz que o terminal mostra tudo:** o agente não grava um registro que o Cadex leia
  (outro agente, ou um Claude sem sessão gravada); use a aba Terminal.
- **A página parece antiga depois de atualizar o Cadex:** feche e abra pelo ícone; ela troca os
  arquivos guardados quando o Mac diz que mudaram.

## Pelo SSH

Do iPhone, por SSH no Mac pela sua tailnet: entrar nas abas abertas no Cadex, abrir abas novas
que aparecem no Mac e ver no Safari o que o agente gerou. Plano 39
(`docs/plans/39-terminals-from-the-phone.md`).

### Uma vez, no Mac

1. **No Cadex**, em Configurações:
   - Terminal → **Manter os terminais quando o Cadex fecha**: ligado. Sem isso as abas não moram no
     daemon e o telefone não as vê. Vale para as abas abertas depois de ligar.
   - Tailnet → **Máquinas da tailnet**: ligado (para o `cadex share`).
2. **Login Remoto**: Ajustes do Sistema → Geral → Compartilhamento → Login Remoto ligado, com
   acesso só para o seu usuário.
3. **O `cadex` no PATH do SSH** (o `~/.local/bin` já está no seu PATH):

   ```sh
   ln -sf /Applications/Cadex.app/Contents/Helpers/cadex ~/.local/bin/cadex
   ```

4. **mosh** (opcional, recomendado: a conexão aguenta o 4G caindo e o telefone bloqueado):

   ```sh
   brew install mosh
   ```

5. **Tailscale** já roda no Mac. Anote o nome dele na tailnet (`tailscale status`, a primeira linha)
   ou o endereço 100.x (`tailscale ip -4`).

### Uma vez, no iPhone

1. **Tailscale** da App Store, entrando com a mesma conta do Mac.
2. Um app de terminal: **Termius** (grátis, tecla Ctrl na barra) ou **Blink Shell** (mosh nativo).
3. Um host novo: endereço = o nome do Mac na tailnet (ou o 100.x), usuário = o seu do Mac.
   Para não digitar senha: gere uma chave no app e cole a pública no Mac, numa linha de
   `~/.ssh/authorized_keys`. Com mosh instalado, marque Mosh no host.

### No dia a dia

Conecte no Mac e digite `cadex`:

```
cadex
   1  zsh
   2  claude  · working
bkdg-center
   3  claude  · waiting

number enters · n terminal · c Claude · Enter leaves
```

- **Um número** entra na aba: a mesma tela do Mac, ao vivo; o que você digita aparece lá também.
  A aba no Mac mostra o ícone do telefone enquanto você está nela.
- **n** abre um terminal novo num projeto, **c** abre o Claude (com a conta e a memória do
  projeto); a aba nasce no Mac e você já está nela.
- **Ctrl+\\ e depois d** volta para o menu do telefone sem fechar nada. Fechar o app do
  terminal também não fecha nada.

Os comandos diretos, para atalhos do app:

| Comando | O que faz |
|---|---|
| `cadex attach 2` | entra na aba 2 do menu |
| `cadex new cadex` | abre um terminal no projeto cadex (o começo do nome basta) |
| `cadex new cadex claude` | abre o Claude no projeto cadex |
| `cadex share arquivo.html` | o link do arquivo no Safari, por uma hora |
| `cadex share` | os links que ainda valem |

**Arquivos no Safari:** peça ao Claude o resultado num arquivo (HTML, PDF, imagem, Word, Markdown) e
que ele rode `cadex share <arquivo>`; toque no link. A página mostra o arquivo e tem Baixar; Word,
Excel e PowerPoint abrem pelo Abrir. Só os seus aparelhos da tailnet abrem o link.

### Enquanto o telefone está numa aba

- A tela fica do tamanho do telefone também no Mac (o menor dos dois), e volta quando você sai.
- O Cadex fechado: `cadex new` o abre; `cadex attach` só vê as abas que ficaram rodando.

### Quando algo não vai

| O `cadex` diz | O que fazer |
|---|---|
| `command not found: cadex` | o passo 3 do Mac |
| `Cadex keeps no terminals here` | o Cadex fechado, ou "Manter os terminais" desligado |
| `the terminal daemon is from an older version` | as abas abertas antes de atualizar o Cadex: feche e abra o Cadex com elas fechadas |
| `no terminal open in Cadex` | as abas são de antes de ligar "Manter os terminais": abra novas (`n`) |
| `this Mac is not on a tailnet` | o Tailscale do Mac desligado ou sem login |
| `Machines (Tailscale) is off` | Tailnet → Máquinas da tailnet, nas Configurações |
| lixo como `^[[?1;2c` no prompt | uma resposta do terminal do telefone que escapou: apague a linha (Ctrl+U) |
