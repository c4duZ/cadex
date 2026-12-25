<p align="center">
  <img src="docs/images/icon.png" width="128" alt="Ícone do Cadex">
</p>

<h1 align="center">Cadex</h1>

<p align="center">
  Um workspace de desenvolvimento centrado no terminal, nativo e leve.<br>
  Terminal, código, git e previews numa janela só, feita para trabalhar com agentes de código.<br>
  <b>Sem telemetria, sem conta, sem IA embutida:</b> os seus agentes rodam numa aba de terminal.
</p>

<p align="center">
  <a href="https://github.com/c4duZ/cadex/releases/latest/download/Cadex.dmg"><img src="https://img.shields.io/badge/Baixar%20para%20Mac-macOS%2013%2B%20%C2%B7%20Intel%20e%20Apple%20Silicon-0E6FEB?style=for-the-badge&logo=apple&logoColor=F2F2F2&labelColor=1E1E1E" alt="Baixar o Cadex para Mac" height="44"></a>
</p>

<p align="center">
  <sub>Grátis e de código aberto (MIT) · 33 MB para baixar · em inglês ou português · <a href="#instalar-no-mac">instalar no Mac</a></sub>
</p>

---

O terminal fica no centro. Em volta dele, os arquivos, o código, o git e as páginas que o agente está
fazendo. Tudo o que o app faz está no **⌘K**.

## O que ele faz

- **Terminal rápido:** desenhado em Metal, com abas e painéis que voltam como estavam ao reabrir.
- **Agentes à vista:** cada terminal mostra se o Claude Code trabalha, espera você ou terminou, e o Mac avisa.
- **Uma tarefa, uma cópia do código:** `⌘N` cria a branch numa pasta separada e abre o agente nela.
- **Várias contas:** o uso de cada conta do Claude Code e do Codex, e trocar sem perder a conversa.
- **Código e git:** ler e editar arquivos, buscar, revisar o que o agente mudou, commit e push.
- **Preview:** a página que você está fazendo ao lado do terminal; o agente também a vê e a usa.
- **Memória do projeto:** o que uma sessão aprendeu passa para a próxima, sem chave nem custo extra.
- **No celular:** responda aos agentes e use os terminais do Mac pelo telefone ([guia](docs/guides/phone.md)).
- **Do seu jeito:** temas, vidro, atalhos e barra de status, tudo em arquivo de texto ([guia](docs/guides/settings.md)).

## Instalar no Mac

<table>
  <tr>
    <td align="center" width="33%"><h3>1</h3><b>Baixe</b></td>
    <td align="center" width="33%"><h3>2</h3><b>Arraste para Aplicativos</b></td>
    <td align="center" width="33%"><h3>3</h3><b>Abra</b></td>
  </tr>
  <tr>
    <td valign="top">Clique em <a href="https://github.com/c4duZ/cadex/releases/latest/download/Cadex.dmg"><b>Baixar para Mac</b></a>. Vem sempre a versão mais recente.</td>
    <td valign="top">Abra o <code>Cadex.dmg</code> e arraste o ícone do Cadex para a pasta <b>Aplicativos</b>.</td>
    <td valign="top">Na primeira vez, o macOS avisa que não pode verificar o app: vá em <b>Ajustes do Sistema → Privacidade e Segurança</b> e clique em <b>Abrir Mesmo Assim</b>. Depois disso ele abre direto.</td>
  </tr>
</table>

Requisitos: macOS 13 ou superior, Intel ou Apple Silicon. Tudo o que o Cadex usa vem dentro do app:
não precisa de Xcode nem Homebrew, e funciona offline.

**Pelo terminal**, um comando baixa a última versão, confere o checksum e põe o Cadex em Aplicativos,
sem senha e sem o aviso da primeira abertura (o script é curto: [`install.sh`](apps/macos/packaging/install.sh)):

```bash
curl -fsSL https://github.com/c4duZ/cadex/releases/latest/download/install.sh | sh
```

<details>
<summary><b>Problemas na instalação?</b></summary>

- **O macOS não deixa abrir na primeira vez:** o Cadex ainda não é notarizado pela Apple. Vá em Ajustes do Sistema → Privacidade e Segurança → **Abrir Mesmo Assim**, ou rode `xattr -dr com.apple.quarantine /Applications/Cadex.app`.
- **O comando instalou em `~/Applications`:** a pasta Aplicativos do sistema não aceitou a cópia sem senha; o Cadex funciona igual de lá.
- **Versões anteriores:** na [página de releases](https://github.com/c4duZ/cadex/releases).

</details>

## Atalhos

| Ação | Atalho |
|---|---|
| Achar e rodar qualquer coisa | `⌘K` |
| Nova tarefa / nova aba | `⌘N` / `⌘T` |
| Pular para uma tarefa ou terminal | `⌘J` |
| Dividir ao lado / para baixo | `⌘D` / `⇧⌘D` |
| Arquivo por nome / buscar no conteúdo | `⌘P` / `⇧⌘F` |
| Git | `⇧⌘G` |
| Configurações | `⌘,` |

Os outros estão na [lista de comandos](docs/guides/commands.md), e todos podem ser trocados.

## Para desenvolver

O núcleo é em Zig e o app em Swift, sem Electron. Como compilar, a arquitetura, as medidas de peso e
como publicar uma versão estão no [guia de desenvolvimento](docs/guides/development.md).

## Licença

[MIT](LICENSE), © 2026 Carlos Teixeira. Componentes de terceiros estão em [`NOTICE`](NOTICE).
