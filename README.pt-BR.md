<div align="center">
<img src="docs/assets/banner.svg" alt="capybara: a capivara em pixel art trabalha no notebook, coloca óculos escuros quando o uso chega em 85% e dorme depois que a conta é trocada" width="100%">
<h3>Quanto do Claude Code você já usou, com uma capivara de olho.</h3>
<p>Um widget para Windows que mostra os limites das suas contas, troca de conta sozinho antes de o limite acabar e atualiza os seus repositórios com um clique.</p>

<a href="https://opzywl.github.io/capybara/pt-BR/"><img src="https://img.shields.io/badge/site-online-d57658?style=flat-square&labelColor=0c0c0d" alt="Site online"></a>
<img src="https://img.shields.io/badge/Windows-10%20e%2011-d57658?style=flat-square&labelColor=0c0c0d" alt="Windows 10 e 11">
<img src="https://img.shields.io/badge/Electron-42-d57658?style=flat-square&labelColor=0c0c0d" alt="Electron 42">
<img src="https://img.shields.io/badge/Node.js-22.12%2B-d57658?style=flat-square&labelColor=0c0c0d" alt="Node.js 22.12 ou mais novo">
<img src="https://img.shields.io/badge/Python-3.12%2B-d57658?style=flat-square&labelColor=0c0c0d" alt="Python 3.12 ou mais novo">
<a href="LICENSE"><img src="https://img.shields.io/badge/licen%C3%A7a-MIT-d57658?style=flat-square&labelColor=0c0c0d" alt="Licença MIT"></a>

<a href="#instalar">Instalar</a> · <a href="#primeiros-passos">Primeiros passos</a> · <a href="#se-algo-não-funcionar">Ajuda</a><br>
Site: <a href="https://opzywl.github.io/capybara/pt-BR/">opzywl.github.io/capybara/pt-BR</a><br>
Read in <a href="README.md">English</a><br>
</div>

## Demonstração
<p align="center">
<img src="docs/assets/demo.pt-BR.webp" alt="O widget acompanha o uso do Claude Code, a capivara coloca os óculos em 85%, a conta troca de zywl para lucas, três repositórios atrasados são atualizados com um clique e a janela fica compacta" width="100%">
</p>

<p align="center"><sub>A tela é a do próprio widget. As contas, os projetos e os números são de exemplo.</sub></p>

## A ideia
O limite do Claude Code costuma aparecer na pior hora, no meio de uma tarefa. O capybara deixa essa informação à vista em uma janela pequena: quanto da sessão e da semana já foi, e a que horas volta. Com mais de uma conta, ele troca para outra antes de a atual acabar, e a próxima mensagem já sai pela conta nova.

E tem a capivara. Ela trabalha quando o Claude trabalha, coloca os óculos escuros quando está na hora de trocar, abre o guarda-chuva quando o limite acaba e dorme quando você para.

São três partes independentes. Use só as que quiser:

| Parte | O que faz | Para começar |
|---|---|---|
| [Widget](#instalar) | Uso, contas, repositórios e a capivara | `.\capybara.cmd` |
| [Skills e comandos de barra](#skills-e-comandos-de-barra) | Ensina o Claude Code a planejar, achar defeitos, testar e revisar | `.\bootstrap.cmd` |
| [Backup das memórias](#backup-das-memórias) | Guarda em um repositório privado seu o que o Claude aprendeu | [Ver os passos](#backup-das-memórias) |

Quer só as skills ou só o backup? Basta o Git: faça o `git clone` e o `cd capybara` de [Instalar](#instalar) e pule o `.\capybara.cmd`. Node.js e Python são para o widget e as contas.

**Neste guia:** [instalar](#instalar) · [primeiros passos](#primeiros-passos) · [a tela](#a-tela-parte-por-parte) · [a capivara](#a-capivara) · [contas](#contas) · [repositórios](#repositórios) · [comandos no painel](#comandos-no-painel) · [configurações](#configurações) · [skills](#skills-e-comandos-de-barra) · [memórias](#backup-das-memórias) · [todos os comandos](#todos-os-comandos) · [como funciona](#como-funciona) · [segurança](#segurança-e-privacidade) · [problemas](#se-algo-não-funcionar) · [atualizar e remover](#atualizar-e-remover)

## Instalar
Você precisa do Windows 10 ou 11, do [Claude Code](https://code.claude.com/docs) instalado e já usado neste PC, e de três programas:

| Programa | Para quê |
|---|---|
| [Git](https://git-scm.com/download/win) | Baixar o capybara e as atualizações dele |
| [Node.js 22.12](https://nodejs.org) ou mais novo | Abrir o widget |
| [Python 3.12](https://www.python.org/downloads/) ou mais novo | Contas, porcentagens e troca automática |

Para saber o que falta, abra o PowerShell e rode `git --version`, `node --version` e `python --version`. O que der erro, ou for mais antigo que o da tabela, o próprio Windows instala. Rode a linha de cada um que falta:

```powershell
winget install Git.Git
winget install OpenJS.NodeJS.LTS
winget install Python.Python.3.13
```

Depois feche o PowerShell e abra de novo, senão ele não acha o que acabou de instalar.

Agora entre na pasta onde ficam os seus projetos e rode as linhas abaixo. `C:\projetos` é um exemplo: use a sua. Se ainda não tem uma, crie com `mkdir C:\projetos`.

```powershell
cd C:\projetos
git clone https://github.com/opZywl/capybara.git
cd capybara
.\capybara.cmd
```

O `capybara.cmd` confere o ambiente, baixa as dependências, instala o gerenciador de contas e abre o widget no canto de baixo, à direita. A primeira vez leva alguns minutos. Se faltar o Git ou o Node.js, ele para e diz qual. Sem o Python, o widget abre só com os tokens.

Depois disso, o widget abre junto com o Windows e deixa o atalho **Capybara** na área de trabalho. Dá para desligar os dois nas [configurações](#configurações).

Todo comando deste guia que começa com `.\` roda dentro dessa pasta `capybara`. Abriu outro PowerShell? Volte para ela com `cd C:\projetos\capybara`.

| Comando | O que faz |
|---|---|
| `.\capybara.cmd` | Atualiza o capybara, instala o que faltar e abre o widget |
| `.\capybara.cmd --build` | Gera o programa em `widget\dist\win-unpacked\Capybara.exe` e abre por ele |
| `.\capybara.cmd --sem-cswap` | Pula o gerenciador de contas |
| `.\capybara.cmd --help` | Lista as opções |

## Primeiros passos
O widget já abre mostrando os tokens que você gastou, lidos dos registros do Claude Code. As porcentagens aparecem quando ele conhece uma conta.

1. **Guarde a conta que você já usa.** Com o Claude Code logado nela, clique em **Adicionar conta**, na tela inicial do widget. Escreva um apelido, sem espaço nem acento: é o nome que aparece na lista. Depois clique em **Adicionar a conta logada agora**, com o **slot** vazio. Em cerca de um minuto, as porcentagens aparecem.

2. **Tem outra conta?** No Claude Code, use `/login` e entre com ela. No widget, clique em **⇄**, em **adicionar conta** e em **Adicionar a conta logada agora**, com o **slot** vazio. Repita para cada uma. Não use `/logout` no meio: ele pode cancelar o login que você acabou de guardar.

   A conta nova não apareceu na lista? O navegador deve ter entrado de novo na de antes. Repita o `/login`, aperte `c` para copiar o link e abra em uma janela anônima.

3. **Escolha quando trocar.** Tem uma conta só? Pule este passo. A troca automática liga sozinha, e o **⇄** fica verde. Ela troca em 90%. Para mudar, abra **⇄** e **auto-switch**, escolha a porcentagem e clique em **Salvar**.

<table>
<tr>
<td width="50%"><img src="docs/assets/add-account.webp" alt="Painel adicionar conta, com apelido, slot, o botão Adicionar a conta logada agora e o cadastro por token"></td>
<td width="50%"><img src="docs/assets/auto-switch.webp" alt="Painel auto-switch, com a porcentagem de troca, a estratégia, a reserva semanal e os botões Checar agora e Simular"></td>
</tr>
</table>

Pronto. Continue usando o Claude Code normalmente.

## A tela, parte por parte
<table>
<tr>
<td width="48%" valign="top"><img src="docs/assets/screen.webp" alt="Tela inicial do widget com dezessete partes numeradas"></td>
<td valign="top">

**No alto**

1. **Comandos do capybara:** skills, backup, busca e diagnóstico.
2. **Repositórios.** Depois de **Verificar**, o ícone fica vermelho se algum estiver atrasado.
3. **Contas e troca automática.** Fica verde com a troca ligada.
4. **Configurações.**
5. Abre a página de uso no site do Claude.
6. Deixa o widget compacto. O mesmo botão desfaz e traz de volta o painel que estava aberto.
7. Esconde na bandeja, ao lado do relógio. Se o ícone não aparecer ali, clique na setinha **^**.
8. Fecha. Por padrão, ele só vai para a bandeja.

**No meio**

9. A conta em uso e o plano dela.
10. **A capivara.** Clique para fazer carinho; dois cliques deixam o widget compacto.
11. O que o Claude está fazendo e os tokens por minuto. Parado, mostra os tokens de hoje.
12. **A sessão de 5 horas:** quanto já foi, quanto falta para zerar e os tokens gastos.
13. **A semana,** somando todos os modelos.
14. **Suas contas.** A bolinha verde marca a que está em uso. Clique no nome para trocar; o botão direito mostra as opções. No canto, há quanto tempo o uso foi lido.

**Embaixo**

15. Tokens por modelo nos últimos 7 dias e, quando existe, quanto do limite daquele modelo já foi.
16. **Atividade:** as leituras e as trocas desde que o widget abriu. Clique para ver mais linhas.
17. Os últimos 30 dias, comparados com o dia de maior uso. Passe o mouse para ver os tokens de cada um.

</td>
</tr>
</table>

As porcentagens são da conta em uso. Os tokens somam todas as contas usadas neste PC. A partir de 80%, a barra da sessão ou da semana fica vermelha; nas listas, quem fica vermelho é o número.

O widget fica por cima das outras janelas. Arraste pela parte de cima para onde quiser, e ele lembra o lugar. `Esc` fecha o painel aberto; na tela inicial, alterna o modo compacto:

<p align="center">
<img src="docs/assets/compact.webp" alt="Quatro widgets compactos: a capivara no notebook, sentada diante do pôr do sol, na montanha à noite e debaixo do guarda-chuva" width="100%">
</p>

## A capivara
Cada cena é um estado de verdade. De relance, dá para saber se é hora de parar.

<p align="center">
<img src="docs/assets/moods.pt-BR.svg" alt="Doze humores da capivara: trabalhando, executando, ocioso, dormindo, em festa, boiando, na hora de trocar, pegando fogo, no limite, esperando resetar, acabou tudo e compacto" width="100%">
</p>

Ociosa, ela às vezes também usa óculos escuros, mas de frente. Na hora de trocar, ela está de lado, com fumaça, e o texto fica amarelo. Com uma conta só, chegar a 100% da sessão já mostra **acabou tudo**.

Os olhos seguem o mouse quando ele passa pelo widget. Quando o uso cai de uma vez, porque a sessão zerou ou a conta trocou, ela comemora com confete.

Por que uma capivara? Porque ela é calma, persistente e nunca esquece. Igual a este repositório: fica no canto dela e trabalha sem barulho.

## Contas
<table>
<tr>
<td width="50%"><img src="docs/assets/accounts.webp" alt="Painel todas as contas, com zywl no Enterprise, lucas no Max 20x, lima no Max 5x e dev no Pro, e os botões para trocar"></td>
<td width="50%"><img src="docs/assets/account-menu.webp" alt="Menu do botão direito em uma conta: usar agora, apelido, tirar da rotação, mover de slot, trocar de slot com, pasta fixa, exportar esta conta e remover"></td>
</tr>
</table>

Clique no nome de uma conta e o Claude Code passa a usar essa conta. Não precisa sair, entrar nem reiniciar: a próxima mensagem já vai pela conta nova. Suas conversas, projetos e configurações continuam iguais.

O painel da esquerda abre em **⇄** e **contas**. Os botões dele trocam sem você escolher: **Ir para a conta com mais folga**, **Rotacionar para a próxima** e **Próxima disponível**, que pula as que já acabaram.

O botão direito mostra o que dá para fazer com cada uma:

| Opção | O que faz |
|---|---|
| **usar agora** | Troca para ela |
| **apelido** | Muda o nome que aparece na lista |
| **tirar da rotação** | A conta fica guardada, mas a troca automática não a escolhe |
| **mover de slot**, **trocar de slot com** | Muda a ordem da lista |
| **pasta fixa** | Dentro da pasta escolhida, o comando `cswap run` abre com esta conta. O `claude` normal não muda |
| **exportar esta conta** | Salva em um arquivo o login, as configurações do Claude Code e os logins das ferramentas ligadas a ele (MCP). O arquivo [vale como senha](#levar-para-outro-pc) |
| **remover** | Apaga o login guardado. Pede confirmação |

O selo ao lado do nome diz se a conta está bem:

| Selo | O que quer dizer |
|---|---|
| **vivo** | O login funciona |
| **em espera** | A última leitura falhou, por falta de internet por exemplo, ou o servidor pediu uma pausa. Volta sozinho |
| **leitura antiga**, **sem leitura** | Faz tempo que o uso não é lido, ou ainda não foi |
| **erro** | A última leitura falhou. Ele tenta de novo sozinho |
| **token morto**, **sem credencial** | Entre com essa conta no Claude Code (`/login`) e clique em **Adicionar a conta logada agora** |

### Troca automática
A cada minuto, o capybara confere se está na hora de trocar. Quando a conta atual chega na porcentagem que você escolheu, ele passa para a que tem mais folga. Se todas acabarem, espera a primeira voltar.

Os ajustes ficam em **⇄**, em **auto-switch** e em **avançado**:

| Ajuste | Padrão | O que muda |
|---|---|---|
| **Trocar de conta ao chegar em (%)** | 90 | Vale para a sessão e para a semana, a que chegar primeiro. Use de 50 a 99 |
| **Estratégia** | a com mais folga | *A com mais folga* troca só ao chegar nessa porcentagem. *A que reseta antes* não espera: gasta primeiro a cota que vence mais cedo |
| **Reserva semanal** | ligada | Só para *a que reseta antes*. Uma conta quase gasta fica guardada até a atual chegar nessa porcentagem |
| **Checar agora**, **Simular** | | Confere na hora e troca se precisar. *Simular* só diz o que faria |
| **Intervalo entre checagens** | 60 s | De quanto em quanto tempo ele confere |
| **Espera mínima entre trocas** | 300 s | Evita ficar pulando de conta em conta |
| **Vantagem mínima do alvo (%)** | 10 | Quanta folga a mais a outra conta precisa ter. Use de 0 a 50 |
| **Falhas até marcar conta como doente** | 3 | Depois de tantas leituras com erro, ele sai da conta |
| **Também trocar por limite de modelo** | vazio | Escreva `Opus`, `Fable` ou `all` para contar também o limite semanal do modelo |
| **Permitir contas de API key** | desligado | Conta de API key é cobrada por uso. Com isso ligado, ela só entra em último caso |

A Anthropic limita quantas vezes o uso pode ser consultado. Por isso a conta atual é lida a cada 3 a 5 minutos, e a cada minuto quando está perto do limite. Entre uma leitura e outra, o número fica parado.

**Para desligar a troca,** desmarque **Ligar a troca automática junto** nas [configurações](#configurações) e clique em **Salvar**. Só depois, em **⇄**, clique em **Parar auto-switch**. Na ordem contrária, o widget liga de novo em um minuto. Fechar o widget não para a troca: ela roda à parte.

### Aquecer
A sessão de 5 horas só começa a contar na primeira mensagem. Ao abrir, o widget manda uma mensagem mínima, com o Haiku, para a sessão começar antes de você precisar. Só na conta em uso, e só se ela não tiver uma sessão contando. Para desligar, abra **⇄** e **aquecer contas**, desmarque **Aquecer sozinho ao abrir o widget** e clique em **Salvar**.

### Levar para outro PC
<table>
<tr>
<td width="50%"><img src="docs/assets/backup.webp" alt="Painel backup, com os botões Exportar todas as contas, Exportar a escolhida e Importar de um arquivo"></td>
<td valign="top">

1. Neste PC, abra **⇄** e **backup** e clique em **Exportar todas as contas**.
2. No outro, [instale o capybara](#instalar), abra o mesmo painel e clique em **Importar de um arquivo**.
3. Clique no nome da conta que vai usar. O Claude Code passa a usar ela.

**O arquivo vale como senha.** É texto puro, e quem pegar esse arquivo entra nas suas contas. Leve em um pendrive, importe logo e apague depois: o login que vai nele pode parar de valer em poucos dias.

Vai usar os dois PCs ao mesmo tempo? Prefira entrar com `/login` no segundo. O mesmo login em dois lugares pode derrubar um deles.

</td>
</tr>
</table>

### Pelo terminal
O gerenciador de contas também funciona sem o widget, com o comando `cswap`. Se o terminal não reconhecer, escreva `python -m claude_swap` no lugar. Ele responde em inglês, e só a letra `y` confirma o que ele pergunta. Onde ele pede uma conta, use o número, o e-mail ou o apelido.

<details>
<summary><b>Comandos do cswap</b></summary>
<br>

| Comando | O que faz |
|---|---|
| `cswap` | Abre um painel no terminal |
| `cswap list` | Mostra as contas, os planos, o uso e quando cada limite zera |
| `cswap status` | Mostra a conta em uso |
| `cswap add` | Guarda a conta que está logada agora |
| `cswap add-token` | Guarda uma conta por token. Pergunta sem mostrar na tela. O uso dela não aparece, e a troca automática não a escolhe |
| `cswap switch` | Passa para a próxima conta |
| `cswap switch lucas` | Vai direto para uma conta |
| `cswap switch --strategy best` | Vai para a que tem mais folga |
| `cswap alias 2 lucas` | Dá um apelido |
| `cswap disable dev`, `cswap enable dev` | Tira a conta da rotação e devolve |
| `cswap swap 1 2`, `cswap move dev 1` | Muda a ordem |
| `cswap threshold lima 80` | Um limite de troca só para esta conta |
| `cswap priority zywl 10` | A prioridade dela na estratégia `priority-consume-first`. O maior número vai primeiro |
| `cswap auto` | Troca automática neste terminal, até você apertar `Ctrl+C` |
| `cswap auto --once --dry-run` | Só diz o que faria agora |
| `cswap run lima` | Abre o Claude Code com outra conta só neste terminal. É experimental |
| `cswap map lima C:\projetos\loja` | Dentro dessa pasta, `cswap run` usa sempre esta conta |
| `cswap unmap C:\projetos\loja` | Desfaz a ligação |
| `cswap config` | Mostra todas as configurações |
| `cswap config set autoswitch.threshold 85` | Muda uma delas |
| `cswap export contas.capybara`, `cswap import contas.capybara` | Leva as contas para outro PC |
| `cswap remove dev` | Apaga o login guardado de uma conta |
| `cswap purge` | Apaga tudo o que ele guardou. Pede confirmação |

Pelo terminal há mais duas estratégias, `weekly-first` e `priority-consume-first`. O painel do widget não conhece essas duas, e o **Salvar** dele dá erro: se usar uma delas, mude os outros ajustes também pelo terminal.

A troca automática só lê os ajustes quando liga. Depois de um `cswap config set`, vá em **⇄** e clique em **Parar auto-switch** e em **Ativar auto-switch**. Os detalhes estão em [troca automática](claude-swap/docs/auto-switch.md), em inglês.

</details>

## Repositórios
<table>
<tr>
<td width="50%"><img src="docs/assets/repositories.webp" alt="Painel repositórios, com três projetos atrasados e os botões Verificar e Atualizar atrasados"></td>
<td valign="top">

O ícone do GitHub mostra todos os seus projetos com Git em um lugar só.

1. **Verificar** consulta os servidores e mostra quem está atrasado. Projeto cujo servidor não respondeu aparece em **sem resposta**.
2. **Atualizar atrasados** traz o que falta em todos eles.

**Um clique na linha** atualiza só aquele projeto.

Na lista, `↓` são commits para baixar, `↑` são os seus ainda não enviados e `●` são arquivos que você mudou.

</td>
</tr>
</table>

Atualizar não envia nada e não apaga o seu trabalho. Seus commits vão por cima dos que chegaram, e o que você mudou sem commitar é guardado e devolvido. Submódulos e Git LFS vêm junto. Se um arquivo que não está no Git, como um `.env`, tiver o mesmo nome de um que está chegando, ele vai para `.git/capybara-nao-rastreados/` e a tela avisa. Submódulo com commit que só existe aí fica como está.

Se os seus commits entrarem em conflito com os que chegaram, o painel avisa e o projeto fica parado no meio. Na pasta dele, `git rebase --abort` volta ao que era. Se preferir resolver, arrume os arquivos, marque com `git add` e rode `git rebase --continue`. Se o conflito for com algo que você não tinha commitado, a atualização entra mesmo assim: arrume as marcas dentro do arquivo. A sua versão continua guardada e aparece em `git stash list`.

O capybara procura os projetos que estão na mesma pasta que ele, ou uma pasta abaixo. Os seus ficam em outro lugar? Inclua a pasta:

```powershell
.\add-project.cmd C:\projetos --root --no-sync
```

Rode uma vez para cada pasta e clique em **Verificar**.

## Comandos no painel
<table>
<tr>
<td width="50%"><img src="docs/assets/commands.webp" alt="Painel capybara, com Sincronizar agora, projetos e drift, memória, skills, buscar, pastas do sync e diagnóstico e manutenção"></td>
<td valign="top">

O ícone da caixa roda os comandos do capybara sem abrir o terminal.

- **diagnóstico e manutenção:** confere a instalação, mostra os erros do widget e as permissões do Claude, e atualiza o capybara.
- **skills:** lista, confere e instala as skills no Claude Code.
- **buscar:** procura um termo em todas as memórias deste PC.
- **pastas do sync:** as pastas onde ficam os seus projetos.

Os outros são para quem ligou o [backup das memórias](#backup-das-memórias):

- **Sincronizar agora:** envia o que mudou.
- **projetos e drift:** o que mudou aqui e ainda não foi enviado.
- **memória:** confere e restaura a memória de um projeto.

</td>
</tr>
</table>

## Configurações
<table>
<tr>
<td width="50%" valign="top"><img src="docs/assets/settings.webp" alt="Painel Configurações, com as opções de início, bandeja, contas, alertas e a porcentagem em que a capivara pega fogo"></td>
<td valign="top">

- **Iniciar com o Windows** abre o widget quando você liga o PC.
- **Atalho na área de trabalho:** desmarcar apaga o atalho.
- **Fechar esconde na bandeja:** desmarcado, o × encerra o widget de vez.
- **Várias contas:** desmarcado, o widget para de ler as contas e, ao reabrir, mostra só os tokens. A troca automática continua até você [desligar](#troca-automática).
- **Ligar a troca automática junto:** se a troca parar, o widget liga de novo.
- **Buscar o uso mais recente** consulta o uso assim que a leitura guardada vence.
- **Alertas:** uma notificação do Windows quando a sessão ou a semana passa de 80% e outra ao passar de 95%. Dá para mudar os dois números. Sem conta guardada, o cálculo é uma estimativa e pode errar.
- **Pegar fogo em (%)** é quando a capivara começa a queimar.

Clique em **Salvar** para valer.

</td>
</tr>
</table>

Tudo fica em `.capybara\config.json`, na sua pasta de usuário, criado no primeiro **Salvar**. A porcentagem dos óculos escuros só muda nesse arquivo: é a `capyThreshold`, que começa em 85. Depois de mudar, clique em **Salvar** de novo para valer.

## Skills e comandos de barra
Skills são instruções que o Claude Code abre sozinho quando o assunto combina com elas. As daqui ensinam um jeito de trabalhar: combinar a ideia antes de escrever, planejar em passos pequenos, testar primeiro, achar a causa antes de corrigir e revisar antes de entregar. Os comandos de barra chamam isso na hora.

Escolha **uma** das duas formas de instalar. As duas juntas deixam tudo repetido.

**Como plugin.** Não mexe em mais nada no computador, e nem precisa baixar o capybara. No Claude Code, rode um de cada vez:

```text
/plugin marketplace add opZywl/capybara
```

```text
/plugin install capybara@opzywl
```

Assim os comandos ganham um prefixo: `/cap-start` vira `/capybara:cap-start`.

**Pelo instalador.** Copia skills, agentes e comandos para `~/.claude`, inclui um hook de início de sessão no seu `settings.json` e deixa os comandos do capybara funcionando em qualquer terminal:

```powershell
.\bootstrap.cmd
```

| No Claude Code | O que acontece |
|---|---|
| `/cap-start` | Começa algo do zero: conversa sobre a ideia, confere o `.gitignore`, cria uma branch separada e monta o plano |
| `/cap-fix` | Procura a causa de um defeito em quatro fases, e só depois corrige |
| `/cap-review` | Revisa o que mudou e espera a sua decisão antes de mexer |
| `/cap-finish` | Roda os testes e fecha a branch: fazer o merge, abrir PR, deixar como está ou descartar |
| `/cap-gitignore` | Confere se dependência, build ou segredo está para entrar no Git e completa o `.gitignore` |
| `/capybara-pull` | Atualiza o projeto da pasta atual, com submódulos e Git LFS |
| `/capybara-list`, `/capybara-switch`... | As [contas](#contas), sem sair da conversa |

<details>
<summary><b>As skills e quando cada uma entra</b></summary>
<br>

| Skill | Entra quando |
|---|---|
| `capybara-using-capybara` | A conversa começa: ensina a procurar as outras |
| `capybara-brainstorming` | Vai criar algo novo: faz perguntas e escreve o que foi combinado |
| `capybara-writing-plans` | A ideia foi aprovada: divide em tarefas pequenas |
| `capybara-using-git-worktrees` | O trabalho precisa de uma cópia separada do projeto |
| `capybara-executing-plans` | Vai seguir um plano pronto até o fim, parando só se algo travar |
| `capybara-subagent-driven-development` | Vai seguir o plano com um agente por tarefa e revisão a cada uma |
| `capybara-dispatching-parallel-agents` | Há tarefas que não dependem uma da outra |
| `capybara-test-driven-development` | Vai escrever código: o teste vem primeiro |
| `capybara-systematic-debugging` | Algo quebrou |
| `capybara-verification-before-completion` | Vai dizer que terminou: precisa provar antes |
| `capybara-requesting-code-review` | Terminou uma parte e quer revisão |
| `capybara-receiving-code-review` | Recebeu comentários de revisão |
| `capybara-finishing-a-development-branch` | Terminou tudo: testes, merge ou PR |
| `capybara-gitignore-hygiene` | Vai criar, instalar, gerar build ou commitar |
| `capybara-writing-skills` | Vai criar ou mudar uma skill |

</details>

Você manda mais que as skills: o que você pede na conversa e o que está no seu `CLAUDE.md` vêm primeiro. É lá que você diz o idioma das respostas, o formato dos commits e de qual branch partir, e os comandos `/cap-*` seguem.

Quer um agente que conheça o seu projeto? Copie o modelo de [agents/](agents/README.md), escreva as suas regras e rode `.\skills.cmd install`.

Há manifestos para Cursor, Codex, OpenCode e Gemini, cada um com o que a ferramenta aceita. O do OpenCode tem um [passo a passo](.opencode/INSTALL.md), em inglês.

## Backup das memórias
O Claude Code anota o que aprende sobre cada projeto, e essas anotações só existem no seu computador. O capybara guarda uma cópia em um repositório privado seu, com histórico, e devolve em outro PC.

Vão junto o seu `CLAUDE.md`, o `settings.json` e as suas skills, agentes e comandos. As conversas ficam de fora, a não ser que você escolha o projeto.

> [!WARNING]
> O `settings.json` vai inteiro, com qualquer chave de API que esteja nele. Para deixar esse arquivo de fora, ligue a opção **Add README** no passo 1 e, antes do passo 3, faça isto no repositório novo: clique em **Add file** e **Create new file**, dê o nome `.gitignore`, escreva a linha `/backups/global/settings.json` e salve em **Commit changes**. E confira se o repositório é mesmo privado: o capybara não confere por você.

> [!NOTE]
> Na primeira vez em cada PC, o `ligar` também instala as [skills](#skills-e-comandos-de-barra), como o `bootstrap.cmd`. Só quer o backup? Depois, rode `.\skills.cmd uninstall`. Se você usa o plugin, remova um dos dois.

1. No GitHub, crie um repositório **privado** chamado `capybara-memory`. Ele pode nascer vazio.

2. O Git é novo neste PC? Diga a ele quem você é, uma vez só. Sem isso, nada é enviado:

   ```powershell
   git config --global user.name "SEU-NOME"
   git config --global user.email SEU-EMAIL
   ```

3. Na pasta do capybara, ligue o backup com o endereço desse repositório:

   ```powershell
   .\memoria.cmd ligar https://github.com/SEU-USUARIO/capybara-memory.git
   ```

Pronto. Ele baixa o repositório para a pasta ao lado e faz o primeiro envio. Daí em diante, envia sozinho o que há de novo sempre que você fecha uma sessão do Claude Code. Para enviar na hora, clique em **Sincronizar agora** no widget ou rode `.\sync.cmd`. O painel mostra há quanto tempo foi o último envio.

**Usa em mais de um PC?** Cada envio leva só o que você mudou naquele PC. O que mudou no outro continua na cópia, e o `.\update.cmd` traz para cá. Se você mudar o mesmo arquivo nos dois, vale o do último que enviou. Skill, agente ou comando que você apaga em um PC sai da cópia no envio seguinte, e no outro continua até você apagar lá também. Uma memória apagada no PC continua na cópia. As versões anteriores ficam no histórico do Git.

| Quero | Comando |
|---|---|
| Ver se o envio está ligado | `.\memoria.cmd` |
| Ver o que falta enviar e o que chegou de outro PC | `.\status.cmd` |
| Trazer o que mudou em outro PC, ou a memória de um projeto que baixei depois | `.\update.cmd` |
| Achar onde anotei uma coisa | `.\search-memory.cmd "termo"` |
| Ver os projetos guardados | `.\restore.cmd --list` |
| Trazer de volta a memória de um projeto, por cima da que está no PC | `.\restore.cmd loja-virtual` |
| Comparar uma memória com a cópia guardada | `.\memory-diff.cmd loja-virtual MEMORY.md` |
| Achar memórias velhas ou repetidas | `.\health.cmd` |
| Parar de enviar deste PC | `.\memoria.cmd desligar` |

### Em outro PC, ou depois de formatar
1. Baixe primeiro os seus projetos, porque a memória só volta para o projeto que já está no PC. Diga onde eles ficam com `.\add-project.cmd C:\projetos --root --no-sync`.
2. Repita os passos 2 e 3. O `ligar` traz tudo de volta antes de enviar qualquer coisa.

Se nesse PC já houver uma memória diferente da guardada, ela fica como está, e depois é ela que vai para a cópia. O `CLAUDE.md`, as skills, os agentes e os comandos voltam por cima: a versão do PC que for diferente vai para `.claude\capybara-antes`, na sua pasta de usuário. O `settings.json` não volta sozinho.

Cada projeto é guardado com o nome da pasta dele. Dois projetos com pastas de mesmo nome ficam separados: o segundo ganha na frente o nome da pasta de cima, como `cliente-site`. Mudou um projeto de lugar ou de nome e quer continuar na cópia antiga? Veja o nome dela com `.\restore.cmd --list` e rode `.\add-project.cmd C:\novo\lugar --nome loja-virtual`.

<details>
<summary><b>O arquivo sources.json</b></summary>
<br>

Guarda as escolhas deste PC. Fica na pasta do capybara e não vai para o Git. O `bootstrap.cmd`, o `memoria.cmd` e o `add-project.cmd` criam e preenchem; `chat_projects` e `memory_repo` você escreve à mão.

```json
{
  "scan_roots": ["C:\\projetos"],
  "extra_projects": {},
  "chat_projects": ["loja-virtual"],
  "sync": true
}
```

| Chave | Para quê |
|---|---|
| `scan_roots` | As pastas onde ficam os seus projetos |
| `extra_projects` | Projetos fora dessas pastas, ou guardados com outro nome: `{ "loja-virtual": "D:\\loja" }` |
| `chat_projects` | Os projetos que terão as conversas copiadas. Começa vazia |
| `memory_repo` | A pasta do repositório de memórias, se não for a que está ao lado |
| `sync` | `false` desliga o envio. Prefira `.\memoria.cmd desligar`, que também trava o `git push` |

Nos caminhos, use duas barras invertidas, como no exemplo. A conversa vai como está, até com uma senha que você tenha colado nela: pense antes de incluir um projeto em `chat_projects`.

</details>

## Todos os comandos
Rode dentro da pasta do capybara, com `.\` na frente. Depois do `bootstrap.cmd`, abra um terminal novo e eles funcionam em qualquer pasta, sem o `.\`. Mantenha o `.cmd` no fim: sem ele, `help`, por exemplo, abre a ajuda do próprio terminal.

Confira a opção antes de apertar Enter: vários comandos ignoram uma opção que não conhecem e rodam assim mesmo.

<details>
<summary><b>Dia a dia</b></summary>
<br>

| Comando | O que faz |
|---|---|
| `capybara.cmd` | Atualiza e abre o widget |
| `status.cmd` | Mostra o que falta enviar, o Git, os hooks, as skills e os últimos envios |
| `doctor.cmd` | Procura problemas no repositório e na instalação. `--strict` trata aviso como erro |
| `update.cmd` | Baixa a versão nova, envia as memórias que mudaram aqui, traz as que mudaram em outro PC e instala as skills de novo. O que você mudou na pasta continua, e o que mexer nas mesmas linhas da versão nova vai para o `git stash`. `--so-baixar` só baixa, `--no-setup` não traz nem instala, `--force-clean` joga fora o que você mudou na pasta |
| `renew.cmd` | [Aquece](#aquecer) a conta em uso. `--dry-run` só mostra o que faria, `--force` aquece mesmo com a sessão já contando |
| `renew.cmd --diagnostico` | Mostra quais logins guardados estão desatualizados. Se algum aparecer, entre nele com `/login` e clique em **Adicionar a conta logada agora** |
| `help.cmd` | Lista os comandos no terminal |

</details>

<details>
<summary><b>Skills</b></summary>
<br>

| Comando | O que faz |
|---|---|
| `bootstrap.cmd` | Instala skills, agentes, comandos de barra e os comandos globais |
| `skills.cmd` | Mostra o que há no repositório e o que está instalado |
| `skills.cmd list` | Lista as skills e o que cada uma faz |
| `skills.cmd install` | Instala de novo, depois de você mudar algo em `skills/`, `commands/` ou `agents/` |
| `skills.cmd verify` | Confere se os arquivos estão certos |
| `skills.cmd snapshots` | Lista as cópias feitas antes de cada instalação |
| `skills.cmd rollback` | Volta as skills e o `settings.json` para a última cópia |
| `skills.cmd uninstall` | Remove o que foi instalado |
| `permissions.cmd` | Mostra o que o Claude pode fazer sem pedir |

O `permissions.cmd grant-all` desliga todos os pedidos de permissão do Claude Code e de outras IAs. Nada aqui precisa disso. Não use em um PC com algo importante.

</details>

<details>
<summary><b>Memórias e projetos</b></summary>
<br>

| Comando | O que faz |
|---|---|
| `memoria.cmd` | Mostra se o envio está ligado. `ligar` e `desligar` mudam isso |
| `sync.cmd` | Envia agora. `--dry-run` só mostra, `--no-chats` pula as conversas, `--no-pull` não baixa antes |
| `setup.cmd` | Traz da cópia o que falta ou é mais novo e instala as skills do capybara. O que você mudou aqui e ainda não enviou fica como está |
| `restore.cmd <projeto>` | Traz a memória de um projeto, por cima da que está no PC. `--list` mostra quais existem, `--all` traz todos |
| `search-memory.cmd "termo"` | Procura nas memórias. `--backup` procura na cópia, `--regex` aceita expressão regular |
| `memory-diff.cmd <projeto> <memória>` | Compara uma memória com a cópia. Só com o projeto, lista as que ele tem |
| `health.cmd` | Aponta memórias antigas, repetidas ou com o cabeçalho errado. `--days 30` muda o que é antigo |
| `chats.cmd` | Mostra as conversas daqui e as guardadas. `backup` guarda as dos projetos em `chat_projects`, `restore` traz as que faltam |
| `snapshot.cmd` | Marca a versão da semana no repositório de memórias, para poder voltar a ela |
| `add-project.cmd <pasta> --root` | Inclui uma pasta de projetos. Sem `--root`, inclui um projeto só, e `--nome <projeto>` diz qual cópia é a dele. `--no-sync` não envia as memórias em seguida |
| `discover.cmd` | Lista os projetos do PC e quais já têm memória. `--deep` procura em mais lugares |
| `install-hook.cmd`, `uninstall-hook.cmd` | Coloca e tira o envio do fim da sessão |

</details>

**Linux e macOS.** O widget é feito para o Windows. Fora dele, `bash capybara.sh` instala e abre, mas sem início automático, atalho nem o painel de comandos. Se a instalação do cswap falhar, instale o pipx (`sudo apt install pipx` ou `brew install pipx`) e rode de novo.

Quase todos os outros comandos têm versão `.sh`, com menos opções. No macOS eles pedem um bash mais novo que o do sistema: `brew install bash`. As skills funcionam por lá como [plugin](#skills-e-comandos-de-barra), porque o instalador precisa do PowerShell.

## Como funciona
```mermaid
flowchart LR
  A[Claude Code<br>registros no seu PC] -- leitura --> W[Widget<br>Electron]
  B[Anthropic<br>uso de cada conta] -- consulta --> C[Gerenciador de contas<br>Python]
  C -- porcentagens e horários --> W
  C -- troca o login --> A
  D[Seus repositórios<br>Git] <--> W
```

- **Tokens e atividade** saem dos registros que o próprio Claude Code grava em `.claude\projects`. O widget só lê.
- **Porcentagens e horários** vêm da Anthropic, consultados com o login de cada conta. Não são estimativa.
- **A troca** guarda o login atual e coloca o da outra conta no lugar. Se algo falha no meio, ela desfaz.
- **A troca automática** é um processo à parte. Ela continua mesmo com o widget fechado.
- **A capivara** é pixel art desenhada em SVG, com a cena escolhida pelo uso e pelo que o Claude está fazendo.

```
capybara.cmd        confere, instala e abre o widget
widget/             o aplicativo e a capivara
claude-swap/        o gerenciador de contas
skills/             as skills do Claude Code
commands/, agents/  os comandos de barra e os agentes
agent-hooks/        o que roda no começo e no fim de cada sessão
hooks/              conferência de segredos antes de cada commit
site/               o site
tests/              testes dos comandos
```

Vai mexer no código? Os testes e as convenções estão em [como contribuir](docs/pt-BR/CONTRIBUTING.md).

## Segurança e privacidade
- **O que sai do PC:** a consulta de uso e de plano, a renovação do login e a mensagem de [aquecer](#aquecer), direto para a Anthropic, e uma pergunta por dia ao PyPI sobre a versão do gerenciador de contas. Não há servidor do capybara no meio, nem coleta de dados.
- **O que mais usa a rede:** o Git, quando você verifica ou atualiza repositórios, e o backup das memórias, se você ligar.
- **Onde ficam os logins:** em `.claude-swap-backup`, na sua pasta de usuário (no Linux, em `~/.local/share/claude-swap`). No Windows eles não são criptografados: quem entra na sua conta do Windows consegue usar. Não coloque essa pasta em nuvem nem envie para ninguém.
- **Token é senha.** Para cadastrar um, use **adicionar conta** no widget ou `cswap add-token` no terminal: nenhum dos dois mostra o que você digita. Não cole em uma conversa com o Claude.
- **O widget não apaga nem envia nada dos seus projetos.** Ele só baixa o que falta, quando você clica.

Use só contas suas e veja o que os termos da Anthropic dizem para o seu plano.

## Se algo não funcionar
- **O PowerShell não reconhece `capybara.cmd`:** entre na pasta do capybara e escreva `.\` na frente.
- **A janela abre e fecha:** rode `.\capybara.cmd` pelo PowerShell, em vez de dar dois cliques nele. Assim a mensagem fica na tela.
- **O `npm install` falha:** confira a versão com `node --version`. Precisa ser 22.12 ou mais nova.
- **Aparece "Sem conta configurada":** ainda falta guardar a primeira conta. É o passo 1 dos [primeiros passos](#primeiros-passos).
- **Fica em "Esperando a primeira leitura":** o [selo](#contas) ao lado do nome da conta diz o que houve.
- **O widget diz "Gerenciador de contas não encontrado nesta máquina", o terminal diz "No module named claude_swap" ou o `capybara.cmd` diz "Nao achei o Python 3.12 ou mais novo" ou que a instalação do cswap falhou:** falta o Python, ele foi instalado depois do capybara ou é mais antigo que o 3.12. Confira com `python --version` e, se precisar, rode `winget install Python.Python.3.13`. Depois feche o widget pelo **Sair** da bandeja e rode `.\capybara.cmd` em um terminal novo.
- **A porcentagem está diferente da do Claude:** é a leitura anterior. Ela se atualiza em alguns minutos.
- **A conta aparece como token morto:** entre com ela no Claude Code (`/login`) e clique em **Adicionar a conta logada agora**. O apelido e o lugar na lista continuam.
- **A troca automática não troca:** a linha **atividade** diz o motivo. Em geral as outras contas também estão perto do limite, ou foram tiradas da rotação.
- **A troca automática volta sozinha:** desmarque **Ligar a troca automática junto** e clique em **Salvar** antes de clicar em **Parar auto-switch**.
- **O terminal não reconhece `cswap`:** use `python -m claude_swap`. Já o `renew.cmd` e os comandos `/capybara-*` das contas precisam do nome curto. Para ter esse nome, cole isto no PowerShell e depois abra de novo o terminal e o Claude Code:

  ```powershell
  $pasta = python -c "import sysconfig; print(sysconfig.get_path('scripts', 'nt_user'))"
  [Environment]::SetEnvironmentVariable('Path', [Environment]::GetEnvironmentVariable('Path', 'User') + ";$pasta", 'User')
  ```

- **O painel de repositórios está vazio:** inclua a sua pasta de projetos com `.\add-project.cmd C:\projetos --root --no-sync`.
- **O × não fecha:** ele esconde na bandeja. Para encerrar, clique com o botão direito no ícone perto do relógio e em **Sair**.
- **Os comandos `/` aparecem em dobro:** o plugin e o instalador estão juntos. Remova um deles.
- **O `memoria.cmd ligar` diz "Nao deu pra baixar":** o endereço está errado, o repositório ainda não existe ou o Git não entrou na sua conta do GitHub. Confira e rode de novo com o endereço, como no [passo 3](#backup-das-memórias).
- **O envio diz "Commit falhou":** o Git não sabe quem você é. Faça o [passo 2](#backup-das-memórias) e rode `.\sync.cmd` de novo. Ele retoma o que ficou parado.
- **O `doctor.cmd` reclama das memórias:** se você não quer o backup, rode `.\memoria.cmd desligar`. O `doctor.cmd` entende que foi escolha sua e para de avisar.
- **Mudei a pasta de lugar:** abra o widget com `.\capybara.cmd`, na pasta nova, e refaça os atalhos: nas configurações, desmarque **Iniciar com o Windows** e **Atalho na área de trabalho**, clique em **Salvar**, marque os dois e salve de novo. Se ligou o backup, leve a `capybara-memory` junto e rode `.\memoria.cmd ligar`. Se instalou as skills, rode `.\skills.cmd install`.

Não achou? O ícone da caixa tem **diagnóstico e manutenção**, com **Erros do widget** e **Diagnóstico**. Abra uma [issue](https://github.com/opZywl/capybara/issues) com o que aparecer ali, sem tokens nem e-mails.

## Atualizar e remover
**O widget:** feche pelo **Sair** da bandeja e rode `.\capybara.cmd`. Ele baixa a versão nova antes de abrir. O atalho da área de trabalho só abre, não atualiza. Se você instalou com `--build`, use `.\capybara.cmd --build`: sem isso, o atalho e o início do Windows continuam abrindo o programa antigo. Se o widget não abrir depois disso, apague a pasta `widget\node_modules` e rode de novo.

**As skills:** o `.\capybara.cmd` já baixa a versão nova. Depois dele, abra **skills** no ícone da caixa e clique em **Instalar skills**, ou rode `.\skills.cmd install`. Se você não usa o widget, o `.\update.cmd` baixa a versão nova e instala as skills de novo. O que você mudou em `commands/` e `agents/` continua lá. Com o plugin, rode `/plugin marketplace update opzywl` e abra outra sessão do Claude Code.

**O gerenciador de contas:** na pasta do capybara, com a [troca automática desligada](#troca-automática):

```powershell
python -m pip install --user --upgrade .\claude-swap
```

O terminal pode avisar que existe uma versão nova do claude-swap e sugerir `cswap upgrade`. Ignore: não é a versão que o widget usa, e com ela o **Salvar** do auto-switch passa a dar erro. Para o aviso sumir, rode `python -m claude_swap config set updates.check false`.

**Remover tudo,** nesta ordem:

1. Nas configurações, desmarque **Iniciar com o Windows**, **Atalho na área de trabalho** e **Ligar a troca automática junto**. Clique em **Salvar**.
2. Em **⇄**, clique em **Parar auto-switch**. Depois, no ícone da bandeja, em **Sair**.
3. Se ligou as memórias, rode `.\memoria.cmd desligar`.
4. Se rodou o `bootstrap.cmd` ou o `memoria.cmd ligar`, rode `.\skills.cmd uninstall`: os dois instalam as skills. Se usou o plugin, remova pelo `/plugin`.
5. Apague os logins guardados e o gerenciador, um comando de cada vez. Os dois pedem confirmação em inglês. Responda `y`: com `sim` ou `yes`, o primeiro cancela. O Claude Code continua logado na conta atual:

   ```powershell
   python -m claude_swap purge
   python -m pip uninstall claude-swap
   ```

6. Apague a pasta do capybara, a `.capybara`, na sua pasta de usuário, e a `%APPDATA%\Capybara`. Se rodou um dos dois comandos do passo 4, tire também a pasta do capybara do `Path`, em **Variáveis de ambiente**.
7. Na `.claude`, na sua pasta de usuário, sobram cópias de segurança das suas configurações: `capybara-skill-snapshots`, `capybara-antes` e `settings.json.bak-...`. Se ligou o backup, sobram também a pasta `capybara-memory` e o repositório no GitHub. Apague o que não quiser guardar.

## Mais guias
- [Troca automática](claude-swap/docs/auto-switch.md): as estratégias e os ajustes em detalhes, em inglês
- [O que mudou no widget](widget/CHANGELOG.md) em cada versão
- [OpenCode](.opencode/INSTALL.md): como usar as skills nele, em inglês

## Contribuindo
Defeitos, ideias e pull requests são bem-vindos. Veja [como contribuir](docs/pt-BR/CONTRIBUTING.md), o [código de conduta](docs/pt-BR/CODE_OF_CONDUCT.md) e a [política de segurança](docs/pt-BR/SECURITY.md).

## Licença
O capybara é código aberto, com a [licença MIT](LICENSE). Use em casa ou no trabalho, mude, distribua e até venda. Só mantenha o aviso da licença junto. Ele vem sem garantia.

O widget, o gerenciador de contas e as skills partiram de projetos de código aberto e mantêm o aviso original, também MIT, nas próprias pastas: [widget](widget/LICENSE), [gerenciador de contas](claude-swap/LICENSE) e [skills](vendor/superpowers/LICENSE). A fonte dos títulos do site é a [Jersey 10](https://fonts.google.com/specimen/Jersey+10), sob a [SIL Open Font License](site/jersey-OFL.txt).

O capybara não é um produto da Anthropic. Claude e Claude Code são marcas dela.

<p align="center">
<img src="docs/assets/icon.svg" alt="Rosto da capivara, de óculos escuros" width="120"><br>
<sub>Feito por <a href="https://lucas-lima.xyz">Lucas Lima (Zywl)</a> · <a href="https://github.com/opZywl">@opZywl</a> · <a href="https://www.linkedin.com/in/lucsp-lima/">LinkedIn</a></sub>
</p>
