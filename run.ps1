
# ==========================================
# VERIFICAR ADMINISTRADOR
# ==========================================

$isAdmin = ([Security.Principal.WindowsPrincipal] `
    [Security.Principal.WindowsIdentity]::GetCurrent()
).IsInRole(
    [Security.Principal.WindowsBuiltInRole]::Administrator
)

if (-not $isAdmin) {
    if ($PSCommandPath) {
        Start-Process powershell.exe -Verb RunAs -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`""
    }
    else {
        $url = "https://psfix.oryanps.com.br/"
        Start-Process powershell.exe -Verb RunAs -ArgumentList "-NoProfile -ExecutionPolicy Bypass -Command `"irm '$url' | iex`""
    }
    exit
}
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

# ==========================================
# VARIÁVEIS GLOBAIS
# ==========================================

$botoes = @()

$SafeDebloatServices = @(
    "DiagTrack",          # Serviço de Telemetria do Windows
    "dmwappushservice",   # Serviço de Push de Aplicativos do Windows
    "MapsBroker",         # Serviço de Mapas do Windows
    "fxssvc",             # Serviço de Fax do Windows
    "WpcMonSvc",          # Serviço de Monitoramento de Controle dos Pais
    "XblAuthManager",     # Serviço de Autenticação do Xbox Live
    "XblGameSave",        # Serviço de Salvamento de Jogos do Xbox Live
    "XboxNetApiSvc",      # Serviço de API de Rede do Xbox
    "XboxGipSvc",         # Serviço de Plataforma de Jogos do Xbox
    "wisvc",              # Serviço de Experiências do Windows
    "SysMain",            # Serviço de Superfetch do Windows
    "RetailDemo",         # Serviço de Demonstração do Windows
    "icssvc",             # Serviço de Configuração de Conexão Inteligente do Windows
    "SmsRouter"           # Serviço de Roteamento do Windows
)

$SafeDebloatApps = [ordered]@{
    "Notícias (Bing News)"                  = "Microsoft.BingNews"
    "Clima (Bing Weather)"                  = "Microsoft.BingWeather"
    "App Xbox / Gaming"                     = "Microsoft.GamingApp"
    "Obter Ajuda (Get Help)"                = "Microsoft.GetHelp"
    "Dicas / Primeiros Passos"              = "Microsoft.Getstarted"
    "Hub do Microsoft 365 (Office)"         = "Microsoft.MicrosoftOfficeHub"
    "Coleção Paciência (Solitaire)"         = "Microsoft.MicrosoftSolitaireCollection"
    "Pessoas (People)"                      = "Microsoft.People"
    "Power Automate Desktop"                = "Microsoft.PowerAutomateDesktop"
    "Microsoft To Do"                       = "Microsoft.Todos"
    "Hub de Comentários (Feedback)"         = "Microsoft.WindowsFeedbackHub"
    "Mapas (Windows Maps)"                  = "Microsoft.WindowsMaps"
    "Xbox TCUI"                             = "Microsoft.Xbox.TCUI"
    "Xbox Console Companion"                = "Microsoft.XboxApp"
    "Xbox Game Bar / Overlay"               = "*Xbox*Overlay*"
    "Xbox Identity Provider"                = "Microsoft.XboxIdentityProvider"
    "Vincular ao Celular (Your Phone)"      = "Microsoft.YourPhone"
    "Groove Música / Media Player"          = "Microsoft.ZuneMusic"
    "Filmes e TV"                           = "Microsoft.ZuneVideo"
    "Assistência Rápida (Quick Assist)"     = "MicrosoftCorporationII.QuickAssist"
    "Clipchamp (Editor de Vídeo)"           = "Clipchamp.Clipchamp"
    "Jogos King (Candy Crush / Bubble)"     = "*CandyCrush*|*BubbleWitch*|*FarmVille*"
    "Spotify"                               = "*Spotify*"
    "Netflix / Disney+ / Prime Video"       = "*Netflix*|*Disney*|*PrimeVideo*"
    "Redes Sociais (FB/IG/TikTok/X/LI)"    = "*Facebook*|*Instagram*|*TikTok*|*Twitter*|*LinkedIn*"
    "Amazon"                                = "*Amazon*"
    "Adobe Photoshop Express"               = "*AdobePhotoshopExpress*"
    "Antivírus Pré-instalados (McAfee/Norton)" = "*McAfee*|*Norton*"
}

$script:RunspaceAtual = $null
$script:PowerShellAtual = $null
$script:AsyncAtual = $null
$script:TimerExecucao = $null

# Fila de mensagens compartilhada
$script:FilaLog = [System.Collections.Concurrent.ConcurrentQueue[string]]::new()

# ==========================================
# SISTEMA DE LOG
# ==========================================

function Escrever-Log {

    param (
        [string]$Mensagem
    )

    $hora = Get-Date -Format "HH:mm:ss"

    $logBox.AppendText("[$hora] $Mensagem`r`n")
    $logBox.SelectionStart = $logBox.Text.Length
    $logBox.ScrollToCaret()
}

# ==========================================
# FUNÇÃO DE LOG PARA RUNSPACE
# ==========================================

function Criar-FuncaoLog {

    return {
        param([string]$Mensagem)

        $mensagem = $_.ToString()

		if ($mensagem -match '^PROGRESSO:(\d+)$') {

			$fila.Enqueue("PROGRESSO:$($matches[1])")

		}
		else {

			$fila.Enqueue($mensagem)

		}
    }.ToString()
}

# ==========================================
# FUNÇÕES DE MANUTENÇÃO
# ==========================================

function Limpar-Temporarios {

    Write-Output "Iniciando limpeza de arquivos temporários..."

    $pastas = @(
        $env:TEMP,
        "C:\Windows\Temp"
    )

    foreach ($tempPath in $pastas) {

        if (Test-Path $tempPath) {

            Write-Output "Analisando: $tempPath"

            $arquivos = Get-ChildItem -Path $tempPath -Force -ErrorAction SilentlyContinue

            Write-Output "Encontrados $($arquivos.Count) itens."

            Remove-Item -Path "$tempPath\*" -Recurse -Force -ErrorAction SilentlyContinue

            Write-Output "Limpeza realizada em: $tempPath"
        }
    }

    Write-Output "Limpeza de temporários concluída!"
}

function Verificar-Sistema {

    Write-Output "Coletando informações do sistema..."

    $os = (Get-CimInstance Win32_OperatingSystem).Caption

    $ram = [math]::Round(
        (Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory / 1GB, 2
    )

    Write-Output "Sistema: $os"
    Write-Output "RAM Total: $ram GB"
    Write-Output "Computador: $env:COMPUTERNAME"
    Write-Output "Usuário Atual: $env:USERNAME"
}

function Executar-Comando {

    param (
        [string]$Arquivo,
        [string]$Argumentos
    )

    Write-Output "Executando: $Arquivo $Argumentos"

    $info = New-Object System.Diagnostics.ProcessStartInfo

    $info.FileName = $Arquivo
    $info.Arguments = $Argumentos
    $info.UseShellExecute = $false
    $info.RedirectStandardOutput = $true
    $info.RedirectStandardError = $true
    $info.CreateNoWindow = $true

    $processo = New-Object System.Diagnostics.Process
    $processo.StartInfo = $info

    try {

        [void]$processo.Start()

        # Leitura simultânea das duas saídas
        $stdout = $processo.StandardOutput.ReadToEndAsync()
        $stderr = $processo.StandardError.ReadToEndAsync()

        $processo.WaitForExit()

        $saida = $stdout.GetAwaiter().GetResult()
        $erro = $stderr.GetAwaiter().GetResult()

        if ($saida) {
            Write-Output $saida
        }

        if ($erro) {
            Write-Output "Saída de erro: $erro"
        }

        # No final do bloco try de Executar-Comando:
        Write-Output "Código de saída: $($processo.ExitCode)"
        return [int]$processo.ExitCode

    }
    finally {

        $processo.Dispose()

    }
}

function Verificar-SFC {

    Write-Output "Iniciando verificação SFC..."

    try {

        # Executa o SFC em um processo separado
        # sem redirecionar os fluxos de saída.

        $processo = Start-Process `
            -FilePath "$env:windir\System32\sfc.exe" `
            -ArgumentList "/scannow" `
            -Wait `
            -PassThru

        Write-Output "SFC finalizado."
        Write-Output "Código de saída: $($processo.ExitCode)"

        if ($processo.ExitCode -eq 0) {
            Write-Output "Verificação concluída sem erro de execução."
        }
        else {
            Write-Output "O SFC terminou com código diferente de zero."
        }

    }
    catch {

        Write-Output "Erro ao executar SFC: $($_.Exception.Message)"

    }
}

function Reparar-DISM {

    Write-Output "Iniciando reparação DISM em modo silencioso (aguarde, pode levar alguns minutos)..."

    $saidaCompleta = Executar-Comando 
        -Arquivo "DISM.exe" 
        -Argumentos "/Online /Cleanup-Image /RestoreHealth /Quiet"
    $exitCode = $saidaCompleta | Select-Object -Last 1

    switch ($exitCode) {
        0 {
            Write-Output "SUCESSO: A imagem do Windows foi verificada e reparada com êxito (Código: 0)."
        }
        3010 {
            Write-Output "SUCESSO (REINÍCIO NECESSÁRIO): Reparo concluído, mas é necessário reiniciar o computador para aplicar as alterações (Código: 3010)."
        }
        87 {
            Write-Output "ERRO DE PARÂMETRO: O comando DISM recebeu um argumento inválido (Código: 87)."
        }
        740 {
            Write-Output "ERRO DE PERMISSÃO: O DISM exige privilégios elevados de Administrador (Código: 740)."
        }
        { $_ -in 0x800f081f, -2146498529 } {
            Write-Output "FALHA DE ORIGEM: Os arquivos de origem do reparo não foram encontrados ou não foi possível baixar do Windows Update (Código: 0x800f081f)."
        }
        { $_ -in 0x800f0906, -2146498298 } {
            Write-Output "FALHA DE REDE: Não foi possível baixar os arquivos de reparo da internet. Verifique a conexão ou proxy (Código: 0x800f0906)."
        }
        default {
            Write-Output "ATENÇÃO: O DISM finalizou com um código inesperado ($exitCode). Consulte o log em C:\Windows\Logs\DISM\dism.log."
        }
    }
}

function Desativar-Servicos {

    Write-Output "Desativando serviços desnecessários..."

    foreach ($servico in $SafeDebloatServices) {

        try {

            $s = Get-Service -Name $servico -ErrorAction Stop

            if ($s.Status -ne 'Stopped') {
                Stop-Service -Name $servico -Force
                Write-Output "Serviço '$servico' parado."
            }

            Set-Service -Name $servico -StartupType Disabled
            Write-Output "Serviço '$servico' desativado."

        }
        catch {
            Write-Output "Serviço '$servico' não encontrado ou erro ao desativar: $($_.Exception.Message)"
        }
    }

    Write-Output "Desativação de serviços concluída."
}

function Ativar-Servicos {

    Write-Output "Ativando serviços desativados..."

    foreach ($servico in $SafeDebloatServices) {

        try {

            $s = Get-Service -Name $servico -ErrorAction Stop

            Set-Service -Name $servico -StartupType Manual
            Write-Output "Serviço '$servico' ativado."

        }
        catch {
            Write-Output "Serviço '$servico' não encontrado ou erro ao ativar: $($_.Exception.Message)"
        }
    }

    Write-Output "Ativação de serviços concluída."
}

function Abrir-SelecaoBloatwares {

    $modal = New-Object System.Windows.Forms.Form
    $modal.Text = "Selecionar Bloatwares para Remover"
    $modal.Size = New-Object System.Drawing.Size(420, 440)
    $modal.StartPosition = "CenterParent"
    $modal.FormBorderStyle = "FixedDialog"
    $modal.MaximizeBox = $false
    $modal.MinimizeBox = $false
    $modal.BackColor = [System.Drawing.Color]::FromArgb(30, 30, 30)
    $modal.ForeColor = [System.Drawing.Color]::White

    $lblInfo = New-Object System.Windows.Forms.Label
    $lblInfo.Text = "Marque os aplicativos que deseja desinstalar:"
    $lblInfo.Location = New-Object System.Drawing.Point(20, 15)
    $lblInfo.Size = New-Object System.Drawing.Size(365, 20)
    $modal.Controls.Add($lblInfo)

    $chkLista = New-Object System.Windows.Forms.CheckedListBox
    $chkLista.Location = New-Object System.Drawing.Point(20, 40)
    $chkLista.Size = New-Object System.Drawing.Size(365, 290)
    $chkLista.CheckOnClick = $true
    $chkLista.BackColor = [System.Drawing.Color]::FromArgb(20, 20, 20)
    $chkLista.ForeColor = [System.Drawing.Color]::White
    $chkLista.BorderStyle = "FixedSingle"

    foreach ($nomeAmigavel in $SafeDebloatApps.Keys) {
        [void]$chkLista.Items.Add($nomeAmigavel, $true) # Já inicia marcado
    }
    $modal.Controls.Add($chkLista)

    $btnAlternar = New-Object System.Windows.Forms.Button
    $btnAlternar.Text = "Desmarcar Todos"
    $btnAlternar.Size = New-Object System.Drawing.Size(125, 35)
    $btnAlternar.Location = New-Object System.Drawing.Point(20, 345)
    $btnAlternar.BackColor = [System.Drawing.Color]::FromArgb(60, 60, 60)
    $btnAlternar.FlatStyle = "Flat"
    $btnAlternar.Add_Click({
        $marcar = ($btnAlternar.Text -eq "Marcar Todos")
        for ($i = 0; $i -lt $chkLista.Items.Count; $i++) {
            $chkLista.SetItemChecked($i, $marcar)
        }
        $btnAlternar.Text = if ($marcar) { "Desmarcar Todos" } else { "Marcar Todos" }
    })
    $modal.Controls.Add($btnAlternar)

    $btnConfirmar = New-Object System.Windows.Forms.Button
    $btnConfirmar.Text = "Remover Selecionados"
    $btnConfirmar.Size = New-Object System.Drawing.Size(150, 35)
    $btnConfirmar.Location = New-Object System.Drawing.Point(235, 345)
    $btnConfirmar.BackColor = [System.Drawing.Color]::FromArgb(200, 50, 50)
    $btnConfirmar.FlatStyle = "Flat"
    $btnConfirmar.DialogResult = [System.Windows.Forms.DialogResult]::OK
    $modal.Controls.Add($btnConfirmar)

    $modal.AcceptButton = $btnConfirmar

    if ($modal.ShowDialog($form) -eq [System.Windows.Forms.DialogResult]::OK) {

        $selecionados = @()
        foreach ($item in $chkLista.CheckedItems) {
            $padroes = $SafeDebloatApps[$item] -split '\|'
            $selecionados += $padroes
        }

        $modal.Dispose()
        return $selecionados
    }

    $modal.Dispose()
    return $null
}

function Remover-Bloatwares {

    param (
        [string[]]$AppsParaRemover
    )

    if (-not $AppsParaRemover -or $AppsParaRemover.Count -eq 0) {
        Write-Output "Nenhum aplicativo selecionado para remoção."
        return
    }

    Write-Output "Iniciando remoção de $($AppsParaRemover.Count) padrão(ões) selecionado(s)..."

    foreach ($app in $AppsParaRemover) {

        $pacotes = Get-AppxPackage -Name $app -AllUsers -ErrorAction SilentlyContinue

        foreach ($pacote in $pacotes) {
            try {
                Remove-AppxPackage -Package $pacote.PackageFullName -AllUsers -ErrorAction Stop
                Write-Output "Removido (Usuário): $($pacote.Name)"
            }
            catch {
                Write-Output "Aviso ao remover $($pacote.Name): $($_.Exception.Message)"
            }
        }

        $provisionados = Get-AppxProvisionedPackage -Online -ErrorAction SilentlyContinue |
            Where-Object { $_.DisplayName -like $app }

        foreach ($prov in $provisionados) {
            try {
                Remove-AppxProvisionedPackage -Online -PackageName $prov.PackageName -ErrorAction Stop | Out-Null
                Write-Output "Removido (Provisionado): $($prov.DisplayName)"
            }
            catch {
                Write-Output "Aviso no provisionamento de $($prov.DisplayName): $($_.Exception.Message)"
            }
        }
    }

    Write-Output "Remoção de bloatwares concluída!"
}

# ==========================================
# GERENCIADOR DE EXECUÇÃO
# ==========================================

function Executar-Tarefa {

    param (
        [scriptblock]$Tarefa,
        [string]$Nome,
        $Argumentos = $null
    )

    if ($script:AsyncAtual -and -not $script:AsyncAtual.IsCompleted) {

        Escrever-Log "Já existe uma tarefa em execução."
        return

    }

    Escrever-Log "================================"
    Escrever-Log "Iniciando: $Nome"
	if ($Nome -eq "Verificação SFC") {

        $progressBar.Style = "Marquee"
        $progressBar.MarqueeAnimationSpeed = 25

        $lblProgress.Text = "SFC em execução..."

	}
	else {

		$progressBar.Style = "Continuous"
		$progressBar.Value = 0

		$lblProgress.Text = "Executando: $Nome"

	}

    foreach ($botao in $botoes) {
        $botao.Enabled = $false
    }

    try {

        # Cria Runspace
        $script:RunspaceAtual = [runspacefactory]::CreateRunspace()

        $script:RunspaceAtual.ApartmentState = "MTA"
        $script:RunspaceAtual.ThreadOptions = "ReuseThread"
        $script:RunspaceAtual.Open()

        # Disponibiliza a fila de log no Runspace
        $script:RunspaceAtual.SessionStateProxy.SetVariable(
            "fila",
            $script:FilaLog
        )

        $script:RunspaceAtual.SessionStateProxy.setVariable(
            "SafeDebloatServices",
            $SafeDebloatServices
        )

        # Cria PowerShell independente
        $script:PowerShellAtual = [powershell]::Create()

        $script:PowerShellAtual.Runspace = $script:RunspaceAtual

        # Importa as funções para o Runspace
        $nomesFuncoes = @(
            "Limpar-Temporarios",
            "Verificar-Sistema",
            "Executar-Comando",
            "Verificar-SFC",
            "Desativar-Servicos",
            "Ativar-Servicos",
            "Reparar-DISM",
            "Remover-Bloatwares"
        )

        foreach ($nomeFuncao in $nomesFuncoes) {

            $codigo = (Get-Item "Function:\$nomeFuncao").ScriptBlock.ToString()

            $script:PowerShellAtual.AddScript(
                "function $nomeFuncao { $codigo }"
            ) | Out-Null

        }

        # Redireciona Write-Output para a fila de log
        $script:PowerShellAtual.AddScript({

            param($Codigo, $ArgsTarefa)

            try {

                & ([scriptblock]::Create($Codigo)) $ArgsTarefa 2>&1 |
                    ForEach-Object {
                        $fila.Enqueue($_.ToString())
                    }

            }
            catch {

                $fila.Enqueue("ERRO: $($_.Exception.ToString())")

            }

        }).AddArgument($Tarefa.ToString()).AddArgument($Argumentos) | Out-Null

        # Inicia execução
        $script:AsyncAtual = $script:PowerShellAtual.BeginInvoke()

        # Timer de monitoramento
        $script:TimerExecucao = New-Object System.Windows.Forms.Timer

        $script:TimerExecucao.Interval = 200

        $script:TimerExecucao.Add_Tick({

            # Atualiza o log com as mensagens recebidas
            $mensagem = $null

			while ($script:FilaLog.TryDequeue([ref]$mensagem)) {

				if ($mensagem -match '^PROGRESSO:(\d+)$') {

					$percentual = [int]$matches[1]

					$progressBar.Value = [Math]::Min(
						100,
						[Math]::Max(0, $percentual)
					)

					$lblProgress.Text = "Verificando Windows: $percentual%"

				}
				elseif ($mensagem -match '^LOG:(.*)$') {

					Escrever-Log $matches[1]

				}
				else {

					Escrever-Log $mensagem

				}
			}

            # Verifica conclusão
            if ($script:AsyncAtual -and $script:AsyncAtual.IsCompleted) {

                $script:TimerExecucao.Stop()

                try {

                    $resultado = $script:PowerShellAtual.EndInvoke($script:AsyncAtual)

                    foreach ($item in $resultado) {
                        if ($null -ne $item) {
                            Escrever-Log "$item"
                        }
                    }

                    foreach ($erro in $script:PowerShellAtual.Streams.Error) {
                        Escrever-Log "ERRO: $($erro.ToString())"
                    }

                }
                catch {

                    Escrever-Log "Falha: $($_.Exception.ToString())"

                }
                finally {

                    # Consome mensagens restantes
                    $mensagem = $null

                    while ($script:FilaLog.TryDequeue([ref]$mensagem)) {
                        Escrever-Log $mensagem
                    }

                    $script:PowerShellAtual.Dispose()
                    $script:RunspaceAtual.Dispose()

                    $script:PowerShellAtual = $null
                    $script:RunspaceAtual = $null
                    $script:AsyncAtual = $null

                    $script:TimerExecucao.Dispose()
                    $script:TimerExecucao = $null

                    foreach ($botao in $botoes) {
                        $botao.Enabled = $true
                    }

                    Escrever-Log "================================"
                    Escrever-Log "Tarefa finalizada."
					$progressBar.Style = "Continuous"
					$progressBar.MarqueeAnimationSpeed = 0
					$progressBar.Value = 100

					$lblProgress.Text = "Operação concluída!"

                }
            }

        })

        $script:TimerExecucao.Start()

    }
    catch {

        Escrever-Log "ERRO AO INICIAR:"
        Escrever-Log $_.Exception.ToString()

        if ($script:PowerShellAtual) {
            $script:PowerShellAtual.Dispose()
            $script:PowerShellAtual = $null
        }

        if ($script:RunspaceAtual) {
            $script:RunspaceAtual.Dispose()
            $script:RunspaceAtual = $null
        }

        $script:AsyncAtual = $null

        foreach ($botao in $botoes) {
            $botao.Enabled = $true
        }

    }
}

# ==========================================
# CONSTRUÇÃO DA INTERFACE
# ==========================================

function Atualizar-Progresso {

    param (
        [int]$Percentual,
        [string]$Mensagem
    )

    if ($Percentual -lt 0) { $Percentual = 0 }
    if ($Percentual -gt 100) { $Percentual = 100 }

    $progressBar.Value = $Percentual
    $lblProgress.Text = "$Mensagem - $Percentual%"
}

# ==========================================
# CONSTRUÇÃO DA INTERFACE
# ==========================================

# Paleta de Cores
$CorFundoJanela   = [System.Drawing.Color]::FromArgb(24, 24, 27)    # #18181B
$CorFundoCard     = [System.Drawing.Color]::FromArgb(39, 39, 42)    # #27272A
$CorFundoConsole  = [System.Drawing.Color]::FromArgb(15, 15, 18)    # #0F0F12
$CorTextoPrincipal = [System.Drawing.Color]::FromArgb(244, 244, 245) # #F4F4F5
$CorTextoSecundario = [System.Drawing.Color]::FromArgb(161, 161, 170) # #A1A1AA

$form = New-Object System.Windows.Forms.Form
$form.Text = "PS-WinFix | Painel de Manutenção"
$form.Size = New-Object System.Drawing.Size(500, 620)
$form.StartPosition = "CenterScreen"
$form.FormBorderStyle = "FixedDialog"
$form.MaximizeBox = $false
$form.BackColor = $CorFundoJanela
$form.ForeColor = $CorTextoPrincipal
$form.Font = New-Object System.Drawing.Font("Segoe UI", 9.5)

# Cabeçalho da Janela
$lblTitulo = New-Object System.Windows.Forms.Label
$lblTitulo.Text = "Painel de Utilitários & Manutenção"
$lblTitulo.Font = New-Object System.Drawing.Font("Segoe UI", 13, [System.Drawing.FontStyle]::Bold)
$lblTitulo.ForeColor = $CorTextoPrincipal
$lblTitulo.AutoSize = $true
$lblTitulo.Location = New-Object System.Drawing.Point(25, 16)
$form.Controls.Add($lblTitulo)

$lblSubtitulo = New-Object System.Windows.Forms.Label
$lblSubtitulo.Text = "Selecione uma operação para executar em segundo plano"
$lblSubtitulo.Font = New-Object System.Drawing.Font("Segoe UI", 8.5)
$lblSubtitulo.ForeColor = $CorTextoSecundario
$lblSubtitulo.AutoSize = $true
$lblSubtitulo.Location = New-Object System.Drawing.Point(27, 42)
$form.Controls.Add($lblSubtitulo)

# Linha divisória
$separador = New-Object System.Windows.Forms.Panel
$separador.Size = New-Object System.Drawing.Size(435, 1)
$separador.Location = New-Object System.Drawing.Point(25, 66)
$separador.BackColor = [System.Drawing.Color]::FromArgb(63, 63, 70)
$form.Controls.Add($separador)

# ==========================================
# FÁBRICA DE BOTÕES
# ==========================================

function Criar-Botao {

    param (
        [string]$Texto,
        [int]$Coluna,       # 0 = Esquerda, 1 = Direita
        [int]$Linha,        # 0, 1, 2, 3...
        [System.Drawing.Color]$CorDestaque,
        [scriptblock]$Acao,
        [switch]$LarguraTotal
    )

    # Cálculo automático da grade
    $margemX = 25
    $inicioY = 80
    $largura = if ($LarguraTotal) { 435 } else { 210 }
    $altura  = 40
    $espacoX = 15
    $espacoY = 10

    $posX = $margemX + ($Coluna * ($largura + $espacoX))
    $posY = $inicioY + ($Linha * ($altura + $espacoY))

    $botao = New-Object System.Windows.Forms.Button
    $botao.Text = $Texto
    $botao.Size = New-Object System.Drawing.Size($largura, $altura)
    $botao.Location = New-Object System.Drawing.Point($posX, $posY)
    $botao.Font = New-Object System.Drawing.Font("Segoe UI Semibold", 9.5)
    $botao.ForeColor = $CorTextoPrincipal
    $botao.BackColor = $CorDestaque
    $botao.FlatStyle = "Flat"
    $botao.Cursor = [System.Windows.Forms.Cursors]::Hand

    # Borda
    $botao.FlatAppearance.BorderSize = 1
    $botao.FlatAppearance.BorderColor = [System.Drawing.Color]::FromArgb(
        [Math]::Min(255, $CorDestaque.R + 35),
        [Math]::Min(255, $CorDestaque.G + 35),
        [Math]::Min(255, $CorDestaque.B + 35)
    )
    $botao.FlatAppearance.MouseOverBackColor = [System.Drawing.Color]::FromArgb(
        [Math]::Min(255, $CorDestaque.R + 22),
        [Math]::Min(255, $CorDestaque.G + 22),
        [Math]::Min(255, $CorDestaque.B + 22)
    )
    $botao.FlatAppearance.MouseDownBackColor = [System.Drawing.Color]::FromArgb(
        [Math]::Max(0, $CorDestaque.R - 15),
        [Math]::Max(0, $CorDestaque.G - 15),
        [Math]::Max(0, $CorDestaque.B - 15)
    )

    $botao.Add_Click($Acao)
    $form.Controls.Add($botao)
    $script:botoes += $botao
}

# ==========================================
# GRADE DE BOTÕES
# ==========================================

#Limpeza e Diagnóstico
Criar-Botao `
    -Texto "Limpar Temporários" `
    -Coluna 0 -Linha 0 `
    -CorDestaque ([System.Drawing.Color]::FromArgb(37, 99, 235)) `
    -Acao {
        Executar-Tarefa -Nome "Limpeza TEMP" -Tarefa { Limpar-Temporarios }
    }

Criar-Botao `
    -Texto "Info do Sistema" `
    -Coluna 1 -Linha 0 `
    -CorDestaque ([System.Drawing.Color]::FromArgb(5, 150, 105)) `
    -Acao {
        Executar-Tarefa -Nome "Informações do Sistema" -Tarefa { Verificar-Sistema }
    }

# Reparo do Windows
Criar-Botao `
    -Texto "SFC / Scannow" `
    -Coluna 0 -Linha 1 `
    -CorDestaque ([System.Drawing.Color]::FromArgb(180, 83, 9)) `
    -Acao {
        Executar-Tarefa -Nome "Verificação SFC" -Tarefa { Verificar-SFC }
    }

Criar-Botao `
    -Texto "Reparar DISM" `
    -Coluna 1 -Linha 1 `
    -CorDestaque ([System.Drawing.Color]::FromArgb(79, 70, 229)) `
    -Acao {
        Executar-Tarefa -Nome "Reparação DISM" -Tarefa { Reparar-DISM }
    }

# Serviços
Criar-Botao `
    -Texto "Desativar Serviços" `
    -Coluna 0 -Linha 2 `
    -CorDestaque ([System.Drawing.Color]::FromArgb(63, 63, 70)) `
    -Acao {
        Executar-Tarefa -Nome "Desativação de Serviços" -Tarefa { Desativar-Servicos }
    }

Criar-Botao `
    -Texto "Reativar Serviços" `
    -Coluna 1 -Linha 2 `
    -CorDestaque ([System.Drawing.Color]::FromArgb(63, 63, 70)) `
    -Acao {
        Executar-Tarefa -Nome "Ativação de Serviços" -Tarefa { Ativar-Servicos }
    }

# Debloat
Criar-Botao `
    -Texto "Remover Bloatwares (Selecionar Apps)" `
    -Coluna 0 -Linha 3 `
    -LarguraTotal `
    -CorDestaque ([System.Drawing.Color]::FromArgb(185, 28, 28)) `
    -Acao {
        $escolhidos = Abrir-SelecaoBloatwares

        if ($escolhidos -and $escolhidos.Count -gt 0) {
            Executar-Tarefa `
                -Nome "Remoção de Bloatwares" `
                -Argumentos $escolhidos `
                -Tarefa {
                    param($Lista)
                    Remover-Bloatwares -AppsParaRemover $Lista
                }
        }
        else {
            Escrever-Log "Remoção de bloatwares cancelada ou nenhum item marcado."
        }
    }

# ==========================================
# SEÇÃO DE LOGS E PROGRESSO
# ==========================================

$lblLogTitulo = New-Object System.Windows.Forms.Label
$lblLogTitulo.Text = "CONSOLE DE EXECUÇÃO"
$lblLogTitulo.Font = New-Object System.Drawing.Font("Segoe UI", 8, [System.Drawing.FontStyle]::Bold)
$lblLogTitulo.ForeColor = $CorTextoSecundario
$lblLogTitulo.AutoSize = $true
$lblLogTitulo.Location = New-Object System.Drawing.Point(25, 288)
$form.Controls.Add($lblLogTitulo)

$logBox = New-Object System.Windows.Forms.TextBox
$logBox.Multiline = $true
$logBox.ScrollBars = "Vertical"
$logBox.ReadOnly = $true
$logBox.WordWrap = $true
$logBox.BorderStyle = "FixedSingle"
$logBox.Font = New-Object System.Drawing.Font("Cascadia Code", 9) # Fallback automático para Consolas se ausente
$logBox.BackColor = $CorFundoConsole
$logBox.ForeColor = [System.Drawing.Color]::FromArgb(74, 222, 128) # Verde terminal suave (#4ADE80)
$logBox.Size = New-Object System.Drawing.Size(435, 215)
$logBox.Location = New-Object System.Drawing.Point(25, 306)
$form.Controls.Add($logBox)

# Barra de Progresso
$progressBar = New-Object System.Windows.Forms.ProgressBar
$progressBar.Size = New-Object System.Drawing.Size(435, 16)
$progressBar.Location = New-Object System.Drawing.Point(25, 532)
$progressBar.Minimum = 0
$progressBar.Maximum = 100
$progressBar.Value = 0
$progressBar.Style = "Continuous"
$form.Controls.Add($progressBar)

# Status do Progresso
$lblProgress = New-Object System.Windows.Forms.Label
$lblProgress.Text = "Pronto para iniciar."
$lblProgress.Font = New-Object System.Drawing.Font("Segoe UI", 8.5)
$lblProgress.Size = New-Object System.Drawing.Size(435, 20)
$lblProgress.Location = New-Object System.Drawing.Point(25, 552)
$lblProgress.ForeColor = $CorTextoSecundario
$form.Controls.Add($lblProgress)


# ==========================================
# ENCERRAMENTO SEGURO
# ==========================================

$form.Add_FormClosing({

    if ($script:AsyncAtual -and -not $script:AsyncAtual.IsCompleted) {

        $resposta = [System.Windows.Forms.MessageBox]::Show(
            "Existe uma tarefa em execução. Deseja realmente fechar o painel?",
            "Confirmação",
            [System.Windows.Forms.MessageBoxButtons]::YesNo,
            [System.Windows.Forms.MessageBoxIcon]::Warning
        )

        if ($resposta -eq [System.Windows.Forms.DialogResult]::No) {

            $_.Cancel = $true

        }
    }

})

# ==========================================
# INICIAR
# ==========================================

Escrever-Log "Painel de Utilitários iniciado."
Escrever-Log "Aguardando operação..."

[void]$form.ShowDialog()
