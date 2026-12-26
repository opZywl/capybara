# test-instalador.ps1 - capybara.cmd com Node, npm, Python e Electron de mentira: o que ele confere, instala e diz
# Roda via tests\run-all.cmd

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'sync-sandbox.ps1')

$fonte = @'
using System; using System.IO; using System.Reflection; using System.Text.RegularExpressions; using System.Threading;
class Falso {
    static int Main(string[] a) {
        string nome = Path.GetFileNameWithoutExtension(Assembly.GetExecutingAssembly().Location), linha = string.Join(" ", a);
        string pasta = Environment.GetEnvironmentVariable("SBX_BIN");
        File.AppendAllText(Path.Combine(pasta, "chamadas.txt"), nome + " " + linha + "\n");
        string cfg = Path.Combine(pasta, nome + ".txt");
        if (!File.Exists(cfg)) return 0;
        foreach (string l in File.ReadAllLines(cfg)) {
            string[] p = l.Split('~');
            if (!Regex.IsMatch(linha, p[0])) continue;
            if (p[2] != "") Console.WriteLine(p[2]);
            if (p.Length > 3) Thread.Sleep(int.Parse(p[3]));
            return int.Parse(p[1]);
        }
        return 0;
    }
}
'@

$base = Join-Path ([IO.Path]::GetTempPath()) ('capybara-inst-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$bin = Join-Path $base 'bin'
$raiz = Join-Path $base 'Oba! pasta do capybara'
$origem = Join-Path $base 'origem'
$electron = Join-Path $raiz 'widget\node_modules\electron'
$gitDir = Split-Path $script:gitReal -Parent
while ($gitDir -and -not (Test-Path "$gitDir\cmd\git.exe")) { $gitDir = Split-Path $gitDir -Parent }
$gitDir = if ($gitDir) { "$gitDir\cmd" } else { Split-Path $script:gitReal -Parent }

function Set-Falso([string]$nome, [string[]]$regras) {
    if (-not (Test-Path "$bin\$nome.exe")) { Copy-Item "$bin\falso.exe" "$bin\$nome.exe" }
    [IO.File]::WriteAllLines("$bin\$nome.txt", $regras)
}

function Remove-Falso([string]$nome) { Remove-Item "$bin\$nome.exe" -Force -ErrorAction SilentlyContinue }

function Set-Npm([int]$ec, [bool]$instala) {
    $linhas = @('@echo off', '>>"%SBX_BIN%\chamadas.txt" echo npm %*')
    if ($instala) {
        $linhas += 'if not exist node_modules\electron\dist mkdir node_modules\electron\dist'
        $linhas += 'echo {}>node_modules\electron\package.json'
        $linhas += 'copy /y "%SBX_BIN%\falso.exe" node_modules\electron\dist\electron.exe >nul'
    }
    [IO.File]::WriteAllText("$bin\npm.cmd", (($linhas + "exit /b $ec") -join "`r`n") + "`r`n")
}

function Close-Falso {
    $abertos = @(Get-Process electron -ErrorAction SilentlyContinue | Where-Object { $_.Path -and $_.Path.StartsWith($base, 'OrdinalIgnoreCase') })
    if ($abertos) { $abertos | Stop-Process -Force; $abertos | ForEach-Object { $null = $_.WaitForExit(3000) } }
}

function Invoke-Instalador([string[]]$argumentos = @(), [switch]$ComAberto) {
    if (-not $ComAberto) { Close-Falso }
    Remove-Item "$bin\chamadas.txt" -Force -ErrorAction SilentlyContinue
    $antes = @{ PATH = $env:PATH; USERPROFILE = $env:USERPROFILE; SBX_BIN = $env:SBX_BIN; SBX_SAIDA = $env:SBX_SAIDA; GIT_CONFIG_GLOBAL = $env:GIT_CONFIG_GLOBAL; PSModuleAnalysisCachePath = $env:PSModuleAnalysisCachePath }
    $env:PATH = "$bin;$gitDir;$env:SystemRoot\System32;$env:SystemRoot;$env:SystemRoot\System32\WindowsPowerShell\v1.0"
    $env:USERPROFILE = Join-Path $base 'casa'
    $env:SBX_BIN = $bin
    $env:SBX_SAIDA = Join-Path $base "saida-$([guid]::NewGuid().ToString('N')).txt"
    $env:GIT_CONFIG_GLOBAL = Join-Path $base 'gitconfig'
    $env:PSModuleAnalysisCachePath = Join-Path $base 'cache-powershell'
    try {
        $info = [Diagnostics.ProcessStartInfo]::new("$base\roda.cmd", $argumentos -join ' ')
        $info.UseShellExecute = $true
        $info.WindowStyle = 'Hidden'
        $processo = [Diagnostics.Process]::Start($info)
        $processo.WaitForExit()
        $ec = $processo.ExitCode
        $leitor = [IO.StreamReader]::new([IO.File]::Open($env:SBX_SAIDA, 'Open', 'Read', 'ReadWrite'))
        try { $saida = $leitor.ReadToEnd() } finally { $leitor.Dispose() }
    } finally {
        foreach ($k in $antes.Keys) { Set-Item "env:$k" $antes[$k] }
    }
    $chamadas = if (Test-Path "$bin\chamadas.txt") { [IO.File]::ReadAllText("$bin\chamadas.txt") } else { '' }
    return @{ Ec = $ec; Saida = $saida.Replace("`r`n", "`n"); Chamadas = $chamadas }
}

function Publish-Origem([string]$titulo) {
    Invoke-GitSbx $origem add -- . | Out-Null
    Invoke-GitSbx $origem -c user.name=Teste -c user.email=teste@example.invalid commit -q -m $titulo | Out-Null
}

try {
    New-Item -ItemType Directory -Force -Path $bin, "$origem\widget", "$origem\claude-swap", (Join-Path $base 'casa\.claude\projects') | Out-Null
    [IO.File]::WriteAllText((Join-Path $base 'gitconfig'), "[user]`n`tname = Teste`n`temail = teste@example.invalid`n")
    [IO.File]::WriteAllText("$base\roda.cmd", "@call `"$raiz\capybara.cmd`" %* >`"%SBX_SAIDA%`" 2>&1 <NUL`r`n")
    Add-Type -TypeDefinition $fonte -OutputAssembly "$bin\falso.exe" -OutputType ConsoleApplication
    foreach ($f in 'capybara.cmd', 'update.cmd', 'update.ps1', 'lib-paths.ps1', '.gitattributes') { Copy-Item (Join-Path $script:repoReal $f) $origem }
    [IO.File]::WriteAllText("$origem\.gitignore", "node_modules/`n")
    [IO.File]::WriteAllText("$origem\widget\package-lock.json", "{ `"versao`": 1 }`n")
    [IO.File]::WriteAllText("$origem\claude-swap\pyproject.toml", "x`n")
    Invoke-GitSbx $origem init -q -b main | Out-Null
    Publish-Origem 'primeira'
    Invoke-GitSbx $base clone -q $origem $raiz | Out-Null

    Set-Falso 'py' '.~1~'
    $r = Invoke-Instalador
    Check "sem Node.js: diz qual falta e para (ec $($r.Ec))" ($r.Ec -eq 1 -and $r.Saida -match '\[X\] Falta o Node\.js' -and $r.Saida -match 'Parei aqui')

    Set-Falso 'node' '^-v~0~v18.20.0', '^-e~1~'
    $r = Invoke-Instalador
    Check "Node.js antigo: diz a versao que precisa e para (ec $($r.Ec): $($r.Saida))" ($r.Ec -eq 1 -and $r.Saida -match 'v18\.20\.0 e antigo demais.*22\.12')

    Set-Falso 'node' '^-v~0~v22.12.0', '^-e~0~'
    Set-Npm 1 $false
    $r = Invoke-Instalador
    Check "npm install falhou na primeira vez: para (ec $($r.Ec))" ($r.Ec -eq 1 -and $r.Saida -match '\[X\] O npm install falhou')

    Set-Npm 0 $true
    Set-Falso 'electron' '.~0~~120000'
    $r = Invoke-Instalador
    Check "primeira vez, sem Python: instala as dependencias e abre (ec $($r.Ec): $($r.Saida))" ($r.Ec -eq 0 -and $r.Chamadas -match 'npm install --no-save' -and $r.Chamadas -match '(?m)^electron widget')
    Check 'sem Python: avisa, e o aviso aparece inteiro' ($r.Saida -match '\[AVISO\] Nao achei o Python 3\.12')
    Check 'nenhuma marca comida pelo cmd' ($r.Saida -notmatch '(?m)^\s*\[\]')

    Set-Falso 'python' 'version_info~1~', '^-m~0~cswap 9.9.9'
    $r = Invoke-Instalador
    Check "Python antigo: nao tenta instalar (ec $($r.Ec): $($r.Chamadas))" ($r.Saida -match '\[AVISO\] Nao achei o Python 3\.12' -and $r.Chamadas -notmatch 'pip install')
    Check 'dependencias em dia: nao roda npm de novo' ($r.Ec -eq 0 -and $r.Chamadas -notmatch '(?m)^npm')

    Set-Falso 'python' 'version_info~0~', 'claude_swap --version~1~', 'pip install~0~', 'sysconfig~0~        C:\pasta\Scripts'
    $r = Invoke-Instalador
    Check "Python certo: instala o cswap e mostra a pasta do Path (ec $($r.Ec): $($r.Saida))" ($r.Ec -eq 0 -and $r.Chamadas -match 'python -m pip install --user \.\\claude-swap' -and $r.Saida -match 'C:\\pasta\\Scripts')
    Set-Falso 'python' 'version_info~0~', 'claude_swap --version~0~cswap 1.0.0', 'pip install~0~'
    $r = Invoke-Instalador @('--sem-cswap')
    Check "--sem-cswap sobrevive a atualizacao (ec $($r.Ec))" ($r.Ec -eq 0 -and $r.Saida -match 'Pulado por --sem-cswap')

    $novo = [IO.File]::ReadAllText("$origem\capybara.cmd").Replace("`r`n", "`n")
    $enchimento = (1..60 | ForEach-Object { "rem linha nova $_" }) -join "`n"
    $novo = $novo.Replace("@echo off`n", "@echo off`n$enchimento`n").Replace("`n:dependencias`n", "`n:dependencias`necho VERSAO NOVA`n")
    [IO.File]::WriteAllText("$origem\capybara.cmd", $novo)
    [IO.File]::WriteAllText("$origem\widget\package-lock.json", "{ `"versao`": 2 }`n")
    Publish-Origem 'feat: (widget) novidade de teste'
    $r = Invoke-Instalador
    Check "versao nova do proprio instalador: segue por ela, sem comando estranho (ec $($r.Ec): $($r.Saida))" ($r.Ec -eq 0 -and $r.Saida -match 'novidade de teste' -and @($r.Saida -split "`n" -cmatch 'VERSAO NOVA').Count -eq 1 -and $r.Saida -notmatch 'reconhecid|recognized')
    Check 'dependencias mudaram na versao nova: roda npm' ($r.Chamadas -match 'npm install --no-save')
    Check 'cswap ja instalado: nao reinstala' ($r.Saida -match 'cswap 1\.0\.0 ja instalado' -and $r.Chamadas -notmatch 'pip install')

    [IO.File]::WriteAllText("$raiz\widget\node_modules\.capybara-lock.json", 'outra')
    Set-Npm 1 $false
    Remove-Item "$raiz\.git" -Recurse -Force
    $r = Invoke-Instalador
    Check "pasta sem git e npm sem rede, com o widget ja instalado: avisa e abre (ec $($r.Ec): $($r.Saida))" ($r.Ec -eq 0 -and $r.Saida -match 'nao veio de um git clone' -and $r.Saida -match '\[AVISO\] O npm install falhou')

    $r = Invoke-Instalador -ComAberto
    Check "dependencias mudaram com o widget aberto: pede para fechar (ec $($r.Ec): $($r.Saida))" ($r.Ec -eq 1 -and $r.Saida -match 'capybara esta aberto' -and $r.Chamadas -notmatch '(?m)^npm')
} catch {
    Check "excecao: $_ $($_.ScriptStackTrace)" $false
} finally {
    Close-Falso
    if (Test-Path $base) { cmd /c rmdir /s /q "$base" 2>$null }
}

Exit-Suite 'test-instalador'
