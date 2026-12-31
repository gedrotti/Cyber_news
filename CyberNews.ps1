#Requires -Version 5.1
<#
.SYNOPSIS
    Automação de Notícias de Cibersegurança
    Busca notícias do dia anterior via RSS, traduz para PT-BR e gera relatório HTML.

.DESCRIPTION
    - Fontes: The Hacker News, Bleeping Computer, Dark Reading, Krebs on Security,
              SecurityWeek, CISA Alerts, Threatpost, CVE Details
    - Foco especial em vazamentos de dados de grandes empresas
    - Gera HTML e abre no navegador padrão
    - Inclui insight diário de segurança
    - Botão mailto para encaminhar via Outlook

.NOTES
    Agendamento: Seg-Sex às 09:00
    Arquivo: CyberNews.ps1
#>

[CmdletBinding()]
param(
    [switch]$ForceDia,          # Ignora filtro de dia útil (para testes)
    [int]$MaxNoticias = 20,      # Máximo de notícias por execução
    [switch]$SemAbrir            # Gera HTML mas não abre navegador
)

# StrictMode desativado para compatibilidade com nodes XML dinamicos
# Set-StrictMode -Version Latest
$ErrorActionPreference = 'Continue'
$ProgressPreference    = 'SilentlyContinue'

# ─────────────────────────────────────────────
# CONFIGURAÇÕES
# ─────────────────────────────────────────────
$BASE_DIR   = $PSScriptRoot
$OUTPUT_DIR = Join-Path $BASE_DIR "relatorios"
$LOG_DIR    = Join-Path $BASE_DIR "logs"

foreach ($dir in @($OUTPUT_DIR, $LOG_DIR)) {
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir | Out-Null }
}

$LOG_FILE = Join-Path $LOG_DIR "cyber_$(Get-Date -Format 'yyyy-MM-dd').log"

function Write-Log {
    param([string]$Msg, [string]$Level = "INFO")
    $entry = "[$(Get-Date -Format 'HH:mm:ss')] [$Level] $Msg"
    Add-Content -Path $LOG_FILE -Value $entry -Encoding UTF8
    if ($Level -eq "ERROR") { Write-Warning $Msg } else { Write-Verbose $Msg }
}

# ─────────────────────────────────────────────
# FONTES RSS DE CIBERSEGURANÇA
# ─────────────────────────────────────────────
$RSS_SOURCES = @(
    @{ Nome = "The Hacker News";    URL = "https://feeds.feedburner.com/TheHackersNews";            Prioridade = 1 }
    @{ Nome = "Bleeping Computer";  URL = "https://www.bleepingcomputer.com/feed/";                  Prioridade = 1 }
    @{ Nome = "Krebs on Security";  URL = "https://krebsonsecurity.com/feed/";                       Prioridade = 1 }
    @{ Nome = "SecurityWeek";       URL = "https://feeds.feedburner.com/securityweek";               Prioridade = 2 }
    @{ Nome = "Dark Reading";       URL = "https://www.darkreading.com/rss.xml";                     Prioridade = 2 }
    @{ Nome = "CISA Alerts";        URL = "https://www.cisa.gov/cybersecurity-advisories/all.xml";   Prioridade = 1 }
    @{ Nome = "Schneier on Security"; URL = "https://www.schneier.com/feed/atom/";                  Prioridade = 2 }
    @{ Nome = "Threatpost";         URL = "https://threatpost.com/feed/";                            Prioridade = 2 }
    @{ Nome = "SANS Internet Storm"; URL = "https://isc.sans.edu/rssfeed_full.xml";                  Prioridade = 2 }
    @{ Nome = "Graham Cluley";      URL = "https://grahamcluley.com/feed/";                          Prioridade = 3 }
)

# Palavras-chave que indicam vazamento de dados de big players
$BREACH_KEYWORDS = @(
    'data breach','leaked','data leak','exposed','ransomware','hack','hacked',
    'stolen data','credentials exposed','database exposed','millions of records',
    'customer data','personal data','breach notification','zero-day','critical vulnerability',
    'CVE-','supply chain attack','phishing campaign','malware','APT','cyberattack',
    'vazamento','violação','ataque','amazon','google','microsoft','apple','meta','facebook',
    'samsung','t-mobile','bank','hospital','government','healthcare'
)

$BIG_PLAYERS = @(
    'amazon','aws','google','microsoft','apple','meta','facebook','instagram','whatsapp',
    'twitter','x.com','linkedin','samsung','sony','nvidia','intel','cisco','oracle',
    'salesforce','adobe','dropbox','uber','lyft','airbnb','netflix','spotify','paypal',
    'stripe','visa','mastercard','jpmorgan','bank of america','wells fargo','citi',
    'boeing','lockheed','raytheon','t-mobile','at&t','verizon','comcast','walmart',
    'target','home depot','marriott','hilton','mgm','caesars','cloudflare','okta',
    'lastpass','solarwinds','log4j','github','gitlab','npm','docker','kubernetes'
)

# ─────────────────────────────────────────────
# INSIGHTS DIÁRIOS DE SEGURANÇA (banco local)
# ─────────────────────────────────────────────
$INSIGHTS = @(
    @{ Titulo = "Autenticação Multifator (MFA)"; Texto = "O MFA bloqueia mais de 99,9% dos ataques de comprometimento de conta automatizados. Se você ainda não ativou MFA em todos os seus sistemas críticos, este é o momento. Priorize aplicativos autenticadores em vez de SMS, que são vulneráveis a ataques de SIM Swap." }
    @{ Titulo = "Principio do Menor Privilegio"; Texto = "Conceda aos usuarios e sistemas apenas as permissoes estritamente necessarias para realizar suas funcoes. Revisoes periodicas de acessos revelam com frequencia contas com privilegios excessivos - uma das principais portas de entrada para ataques internos e movimentacao lateral." }
    @{ Titulo = "Gestão de Patches"; Texto = "Mais de 60% das violações de dados exploram vulnerabilidades para as quais já existia patch disponível. Um programa robusto de gestão de patches, com janelas definidas e priorização por CVSS, é uma das defesas mais efetivas e subestimadas." }
    @{ Titulo = "Backup 3-2-1"; Texto = "Mantenha 3 copias dos dados, em 2 midias diferentes, sendo 1 offsite (ou offline). Teste seus backups regularmente - um backup que nunca foi restaurado e um backup que pode nao funcionar quando voce mais precisar." }
    @{ Titulo = "Engenharia Social e Phishing"; Texto = "O fator humano continua sendo o vetor de ataque número 1. Treinamentos simulados de phishing reduzem em até 70% a taxa de cliques em e-mails maliciosos. Invista em cultura de segurança, não apenas em tecnologia." }
    @{ Titulo = "Segmentação de Rede"; Texto = "Dividir a rede em segmentos isolados (VLANs, microsegmentação) limita drasticamente o impacto de um comprometimento. Se um atacante entra, a segmentação impede a movimentação lateral e protege sistemas críticos." }
    @{ Titulo = "Zero Trust Architecture"; Texto = "'Nunca confie, sempre verifique.' O modelo Zero Trust assume que ameaças existem tanto fora quanto dentro da rede. Implemente verificação contínua de identidade, dispositivo e contexto para cada acesso, independentemente da localização." }
    @{ Titulo = "Gestão de Identidades (IAM)"; Texto = "Identidades comprometidas estão por trás de mais de 80% das violações. Implemente revisões regulares de contas, desative usuários inativos imediatamente após desligamento e use soluções PAM (Privileged Access Management) para contas administrativas." }
    @{ Titulo = "Criptografia em Trânsito e em Repouso"; Texto = "Dados sensíveis devem ser criptografados tanto durante a transmissão (TLS 1.2+) quanto em armazenamento. Lembre-se: criptografar dados torna vazamentos inúteis para atacantes sem a chave. Revise periodicamente algoritmos deprecados como MD5 e SHA-1." }
    @{ Titulo = "Plano de Resposta a Incidentes"; Texto = "Organizações com planos de IR testados reduzem o custo médio de violações em até 35%. Seu plano deve cobrir: detecção, contenção, erradicação, recuperação e lições aprendidas. Realize simulações (tabletop exercises) pelo menos duas vezes por ano." }
    @{ Titulo = "Segurança em APIs"; Texto = "APIs são a superfície de ataque de maior crescimento. Implemente autenticação forte (OAuth 2.0, API Keys), rate limiting, validação de entrada e monitoramento de comportamento anômalo. O OWASP API Security Top 10 é um excelente ponto de partida." }
    @{ Titulo = "Gestão de Vulnerabilidades"; Texto = "Um programa efetivo de vulnerability management combina scanning contínuo, priorização por risco de negócio (não apenas CVSS) e SLAs de remediação. Ferramentas como Tenable, Qualys ou o gratuito OpenVAS ajudam a manter visibilidade da superfície de ataque." }
    @{ Titulo = "Segurança na Nuvem (Cloud Security)"; Texto = "Configurações incorretas são a causa número 1 de incidentes em ambientes cloud. Use ferramentas CSPM (Cloud Security Posture Management) para detectar buckets S3 abertos, permissões IAM excessivas e instâncias expostas. Revise o modelo de responsabilidade compartilhada com seu provedor." }
    @{ Titulo = "Threat Intelligence"; Texto = "Integrar inteligência de ameaças ao SOC permite antecipar ataques em vez de apenas reagir. Feeds como MISP, AlienVault OTX e os ISACs setoriais fornecem IoCs (Indicadores de Comprometimento) em tempo real que podem ser usados para enriquecer alertas do SIEM." }
    @{ Titulo = "DevSecOps e Shift Left"; Texto = "Corrigir uma vulnerabilidade em produção custa até 30x mais do que corrigi-la durante o desenvolvimento. Integre análise de segurança (SAST, DAST, SCA) diretamente no pipeline de CI/CD e torne a segurança uma responsabilidade compartilhada entre Dev, Sec e Ops." }
    @{ Titulo = "Gestao de Ativos (CAASM)"; Texto = "Voce nao pode proteger o que nao conhece. Uma visibilidade completa dos ativos - incluindo shadow IT, dispositivos IoT e ambientes cloud - e o alicerce de qualquer programa de seguranca maduro. Ferramentas CAASM automatizam descoberta e inventario continuos." }
    @{ Titulo = "Logs e Monitoramento (SIEM)"; Texto = "Sem logs, nao ha investigacao forense. Centralize logs em um SIEM, defina baselines de comportamento normal e configure alertas para anomalias. O tempo medio de deteccao de um ataque ainda e superior a 200 dias - um bom SIEM pode reduzir isso drasticamente." }
    @{ Titulo = "Segurança de E-mail (DMARC/SPF/DKIM)"; Texto = "Configure DMARC, SPF e DKIM no seu domínio para prevenir spoofing e phishing que usam seu nome. Apenas 29% dos domínios corporativos têm DMARC configurado corretamente. Esta é uma das proteções mais simples e impactantes disponíveis." }
    @{ Titulo = "Gestao de Riscos de Terceiros"; Texto = "A cadeia de suprimentos digital e um vetor crescente de ataques (SolarWinds, Kaseya, MOVEit). Mapeie seus fornecedores criticos, exija questionarios de seguranca, realize due diligence e inclua clausulas contratuais de seguranca e notificacao de incidentes." }
    @{ Titulo = "Consciência Situacional e Threat Hunting"; Texto = "Threat hunting proativo assume que atacantes já estão dentro da rede e busca ativamente por sinais de comprometimento antes que alertas automáticos disparem. Equipes que praticam hunting regularmente detectam ameaças avançadas que passam por controles tradicionais." }
)

# ─────────────────────────────────────────────
# ANÁLISE DE IMPACTO ORGANIZACIONAL
# Personalize abaixo os sistemas e tecnologias da sua organização
# para que o relatório destaque impactos relevantes ao seu ambiente.
# ─────────────────────────────────────────────
function Get-OrganizationImpact {
    param([string]$Titulo, [string]$Descricao, [string]$TituloTraduzido, [string]$DescTraduzida)

    $texto     = "$Titulo $Descricao".ToLower()
    $textoTrad = "$TituloTraduzido $DescTraduzida".ToLower()
    $combined  = "$texto $textoTrad"

    $impactos = @()

    # --- SISTEMAS OPERACIONAIS E ENDPOINTS ---
    if ($combined -match 'windows|microsoft|ntlm|active directory|ldap|smb|kerberos|rdp|remote desktop|bitlocker|defender|intune|azure ad|entra') {
        $impactos += "Ambiente Microsoft: Endpoints Windows e Microsoft 365/Azure AD podem ser afetados. Verificar se patches de seguranca foram aplicados nos endpoints e servidores Windows da organizacao."
    }
    if ($combined -match 'linux|ubuntu|debian|red hat|rhel|centos|kernel|sudo|bash|ssh|openssl') {
        $impactos += "Servidores Linux: Servidores Linux em ambientes de producao e cloud podem estar expostos. Avaliar aplicacao de patches nos servidores de aplicacao e infraestrutura."
    }

    # --- APLICAÇÕES CORPORATIVAS ---
    if ($combined -match 'sap|erp|hana|s\/4') {
        $impactos += "SAP/ERP: Vulnerabilidades em SAP podem impactar diretamente operacoes financeiras, de producao e supply chain. Acionar equipe SAP BASIS para avaliacao."
    }
    if ($combined -match 'office 365|microsoft 365|teams|sharepoint|onedrive|exchange|outlook|m365') {
        $impactos += "Microsoft 365: Plataforma de colaboracao corporativa amplamente utilizada. Verificar configuracoes de seguranca no tenant M365 e alertar usuarios sobre possivel vetor de phishing."
    }

    # --- VULNERABILIDADES E EXPLOITS ---
    if ($combined -match 'zero.?day|0.?day|cve-|remote code execution|rce|privilege escalation|path traversal|sql injection|buffer overflow') {
        $impactos += "Vulnerabilidade critica: CVEs com exploracao ativa exigem avaliacao imediata do inventario de ativos da organizacao. Priorizar scanning com Tenable/Qualys e acionar gestao de patches."
    }
    if ($combined -match 'ransomware|lockbit|cl0p|blackcat|alphv|akira|play ransomware|royal ransomware') {
        $impactos += "Ransomware ativo: Verificar segmentacao de rede, backups offsite e politicas de bloqueio lateral (EDR/XDR). Reforcar controles de acesso privilegiado."
    }

    # --- SUPPLY CHAIN E TERCEIROS ---
    if ($combined -match 'supply chain|third.?party|vendor|firmware|ota update|software update|backdoor|dependency') {
        $impactos += "Risco de supply chain: Revisar a seguranca de softwares e bibliotecas de terceiros utilizados em desenvolvimento e operacoes. Mapear fornecedores criticos e exigir conformidade."
    }

    # --- OT / ICS / SCADA (AMBIENTES INDUSTRIAIS) ---
    if ($combined -match 'ot security|ics|scada|industrial control|plc|hmi|modbus|dnp3|siemens|rockwell|schneider|honeywell|abb|fieldbus|industrial network') {
        $impactos += "OT/ICS/SCADA: Ambientes com tecnologia operacional podem ser alvos. Ataques a sistemas OT podem causar parada de producao. Revisar segmentacao IT/OT e controles de acesso em ambientes industriais."
    }

    # --- MANUFATURA E INDUSTRIA ---
    if ($combined -match 'automotive|manufactur|industry 4|smart factory|connected vehicle|iiot|industrial iot') {
        $impactos += "Industria/Manufatura: Monitorar impacto em clientes, parceiros e fornecedores do setor industrial e automotivo."
    }

    # --- VPN / ACESSO REMOTO ---
    if ($combined -match 'vpn|fortinet|fortigate|pulse|ivanti|cisco anyconnect|globalprotect|palo alto|remote access|ssl vpn') {
        $impactos += "VPN/Acesso remoto: Solucoes de VPN sao porta de entrada critica para redes corporativas. Verificar versao e patches dos gateways VPN utilizados e revogar sessoes suspeitas."
    }

    # --- CLOUD ---
    if ($combined -match 'aws|azure|google cloud|gcp|s3 bucket|cloud storage|misconfigur|cloud exposure|iam|identity') {
        $impactos += "Ambientes cloud: Verificar configuracoes de IAM, buckets e servicos cloud utilizados pela organizacao. Garantir que nenhum recurso esta exposto publicamente de forma inadvertida."
    }

    # --- PHISHING / ENGENHARIA SOCIAL ---
    if ($combined -match 'phishing|spear.?phishing|business email|bec|social engineering|credential|senha|password spray|mfa bypass') {
        $impactos += "Phishing/Engenharia social: Risco direto a colaboradores. Recomendar alerta de conscientizacao aos usuarios e revisao de regras anti-phishing no Exchange/Defender for Office 365."
    }

    # --- DADOS E PRIVACIDADE ---
    if ($combined -match 'lgpd|gdpr|data breach|personal data|pii|customer data|data leak|exposed database') {
        $impactos += "Protecao de dados (LGPD/GDPR): Verificar se as praticas de gestao de dados estao conformes e avaliar possiveis impactos regulatorios perante a ANPD ou demais autoridades."
    }

    if ($impactos.Count -eq 0) {
        return $null
    }
    return $impactos
}

# ─────────────────────────────────────────────
# TRADUÇÃO (com cache em disco + fallback entre provedores)
# ─────────────────────────────────────────────
$TRANSLATE_CACHE_FILE = Join-Path $BASE_DIR ".cache\traducoes.json"
$script:TRANSLATE_CACHE = $null
$script:MEMORY_QUOTA_EXCEDIDA = $false
$script:GOOGLE_BLOQUEADO = $false

function Get-TranslateCache {
    if ($null -ne $script:TRANSLATE_CACHE) { return $script:TRANSLATE_CACHE }
    $script:TRANSLATE_CACHE = @{}
    if (Test-Path $TRANSLATE_CACHE_FILE) {
        try {
            $json = Get-Content $TRANSLATE_CACHE_FILE -Raw -Encoding UTF8 | ConvertFrom-Json
            if ($json) {
                foreach ($p in $json.PSObject.Properties) {
                    $script:TRANSLATE_CACHE[$p.Name] = [string]$p.Value
                }
            }
        } catch { Write-Log "Cache de traducao invalido, recriando." "WARN" }
    }
    return $script:TRANSLATE_CACHE
}

function Save-TranslateCache {
    try {
        $dir = Split-Path $TRANSLATE_CACHE_FILE -Parent
        if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir | Out-Null }
        ($script:TRANSLATE_CACHE | ConvertTo-Json -Depth 3) | Set-Content -Path $TRANSLATE_CACHE_FILE -Encoding UTF8
    } catch { Write-Log "Falha ao salvar cache: $_" "WARN" }
}

function Invoke-MyMemory {
    param([string]$TextoLimiTado, [string]$De, [string]$Para)
    $encoded = [System.Uri]::EscapeDataString($TextoLimiTado)
    $langpair = "$De|pt-BR"
    $uri = "https://api.mymemory.translated.net/get?q=$encoded&langpair=$langpair"
    $resp = Invoke-RestMethod -Uri $uri -TimeoutSec 12 -ErrorAction Stop
    if ($resp.responseStatus -eq 200 -and $resp.responseData.translatedText) {
        $txt = [string]$resp.responseData.translatedText
        if ($txt -match 'MYMEMORY WARNING|QUOTA|USED ALL AVAILABLE') { return $null }
        return $txt
    }
    return $null
}

function Invoke-GoogleTranslateUnofficial {
    param([string]$TextoLimiTado, [string]$De, [string]$Para)
    $sl = if ($De -ieq 'en') { 'en' } else { $De }
    $tl = 'pt'
    $enc = [System.Uri]::EscapeDataString($TextoLimiTado)
    $uri = "https://translate.googleapis.com/translate_a/single?client=gtx&sl=$sl&tl=$tl&dt=t&q=$enc"
    $resp = Invoke-RestMethod -Uri $uri -TimeoutSec 12 -ErrorAction Stop
    if ($resp -and $resp[0]) {
        $sb = New-Object System.Text.StringBuilder
        foreach ($seg in $resp[0]) {
            if ($seg -and $seg[0]) { [void]$sb.Append([string]$seg[0]) }
        }
        $out = $sb.ToString().Trim()
        if ($out) { return $out }
    }
    return $null
}

function Invoke-Translate {
    param([string]$Texto, [string]$De = "en", [string]$Para = "pt-BR")

    if ([string]::IsNullOrWhiteSpace($Texto)) { return $Texto }

    # Limita o texto para evitar erros de API (máx 480 chars por chamada)
    $textoLimitado = if ($Texto.Length -gt 480) { $Texto.Substring(0, 480) } else { $Texto }
    $textoLimitado = $textoLimitado.Trim()
    if ([string]::IsNullOrWhiteSpace($textoLimitado)) { return $Texto }

    $cache = Get-TranslateCache
    $chave = "$De>$Para|$textoLimitado"
    if ($cache.ContainsKey($chave)) { return [string]$cache[$chave] }

    $traduzido = $null

    # Provedor 1: MyMemory (se a cota ainda nao estourou)
    if (-not $script:MEMORY_QUOTA_EXCEDIDA) {
        try {
            $traduzido = Invoke-MyMemory -TextoLimiTado $textoLimitado -De $De -Para $Para
        } catch {
            $script:MEMORY_QUOTA_EXCEDIDA = $true
            Write-Log "MyMemory indisponivel (cota/timeout)." "WARN"
        }
        if (-not $traduzido) {
            $script:MEMORY_QUOTA_EXCEDIDA = $true
            Write-Log "MyMemory cota esgotada - traducoes seguem do cache/local." "WARN"
        }
    }

    # Provedor 2: Google Translate (endpoint publico nao-oficial) - opcional
    if (-not $traduzido -and -not $script:GOOGLE_BLOQUEADO) {
        try {
            $traduzido = Invoke-GoogleTranslateUnofficial -TextoLimiTado $textoLimitado -De $De -Para $Para
        } catch {
            $script:GOOGLE_BLOQUEADO = $true
            Write-Log "Google Translate fallback bloqueado - desativando." "WARN"
        }
    }

    if ($traduzido) {
        $cache[$chave] = [string]$traduzido
        Save-TranslateCache
        return [string]$traduzido
    }

    # Ultimo recurso: retorna o original
    return $Texto
}

# ─────────────────────────────────────────────
# DETECÇÃO DE VAZAMENTO / BIG PLAYER
# ─────────────────────────────────────────────
function Test-BreachRelated {
    param([string]$Titulo, [string]$Descricao)
    $texto = "$Titulo $Descricao".ToLower()
    foreach ($kw in $BREACH_KEYWORDS) {
        if ($texto -contains $kw.ToLower() -or $texto -like "*$($kw.ToLower())*") {
            return $true
        }
    }
    return $false
}

function Test-BigPlayer {
    param([string]$Titulo, [string]$Descricao)
    $texto = "$Titulo $Descricao".ToLower()
    foreach ($bp in $BIG_PLAYERS) {
        if ($texto -like "*$($bp.ToLower())*") {
            return $true
        }
    }
    return $false
}

# ─────────────────────────────────────────────
# BUSCA RSS
# ─────────────────────────────────────────────
function Get-RSSNews {
    param(
        [hashtable]$Source,
        [datetime]$DataInicio,
        [datetime]$DataFim
    )

    $noticias = @()
    Write-Log "Buscando: $($Source.Nome) [$($Source.URL)]"

    try {
        [xml]$rss = Invoke-WebRequest -Uri $Source.URL -TimeoutSec 15 -UseBasicParsing -ErrorAction Stop |
                    Select-Object -ExpandProperty Content

        # Suporte a RSS e Atom
        $items = if ($rss.rss) {
            $rss.rss.channel.item
        } elseif ($rss.feed) {
            $rss.feed.entry
        } else { @() }

        foreach ($item in $items) {
            # Extrai campos comuns RSS/Atom
            $tituloRaw = $item.title
            $titulo = if ($tituloRaw -is [string]) {
                $tituloRaw
            } elseif ($tituloRaw -and $tituloRaw.'#text') {
                $tituloRaw.'#text'
            } elseif ($tituloRaw -and $tituloRaw.InnerText) {
                $tituloRaw.InnerText
            } else {
                [string]$tituloRaw
            }

            $linkRaw = $item.link
            $link = if ($linkRaw -is [string]) {
                $linkRaw
            } elseif ($linkRaw -and $linkRaw.href) {
                $linkRaw.href
            } elseif ($linkRaw -and ($linkRaw | Measure-Object).Count -gt 0) {
                ($linkRaw | Select-Object -First 1).href
            } else {
                [string]$linkRaw
            }
            $descRaw = if ($item.description) { $item.description } elseif ($item.summary) { $item.summary } else { "" }
            $desc    = if ($descRaw -is [string]) {
                $descRaw
            } elseif ($descRaw -and $descRaw.'#text') {
                [string]$descRaw.'#text'
            } elseif ($descRaw -and $descRaw.InnerText) {
                [string]$descRaw.InnerText
            } else {
                [string]$descRaw
            }
            $pubDate = if ($item.pubDate) { $item.pubDate } elseif ($item.published) { $item.published } elseif ($item.updated) { $item.updated } else { "" }

            # Remove HTML tags da descrição
            $desc = [string]$desc -replace '<[^>]+>', '' -replace '&amp;', '&' -replace '&lt;', '<' -replace '&gt;', '>' -replace '&nbsp;', ' ' -replace '&#\d+;', ''
            $desc = $desc.Trim()
            if ($desc.Length -gt 400) { $desc = $desc.Substring(0, 400) + "..." }

            # Parse da data
            $dataPublicacao = $null
            if ($pubDate) {
                try { $dataPublicacao = [datetime]::Parse($pubDate) }
                catch {
                    try { $dataPublicacao = [datetime]::ParseExact($pubDate, "ddd, dd MMM yyyy HH:mm:ss zzz", [System.Globalization.CultureInfo]::InvariantCulture) }
                    catch { $dataPublicacao = $null }
                }
            }

            # Filtra por período
            if ($dataPublicacao -and ($dataPublicacao -ge $DataInicio) -and ($dataPublicacao -le $DataFim)) {
                $isBreach    = Test-BreachRelated -Titulo $titulo -Descricao $desc
                $isBigPlayer = Test-BigPlayer    -Titulo $titulo -Descricao $desc

                $noticias += [PSCustomObject]@{
                    Fonte        = $Source.Nome
                    Titulo       = [string]$titulo
                    Link         = [string]$link
                    Descricao    = [string]$desc
                    Data         = $dataPublicacao
                    IsBreach     = $isBreach
                    IsBigPlayer  = $isBigPlayer
                    Prioridade   = $Source.Prioridade
                }
            }
        }
        Write-Log "  -> $($noticias.Count) notícias encontradas no período"
    }
    catch {
        Write-Log "Erro ao buscar $($Source.Nome): $_" "ERROR"
    }

    return $noticias
}

# ─────────────────────────────────────────────
# GERAÇÃO DO HTML
# ─────────────────────────────────────────────
function New-HtmlReport {
    param(
        [array]$Noticias,
        [hashtable]$Insight,
        [datetime]$DataInicio,
        [datetime]$DataFim
    )

    $dataHoje    = Get-Date -Format "dd/MM/yyyy"
    $periodoTexto = "$($DataInicio.ToString('dd/MM/yyyy')) até $($DataFim.ToString('dd/MM/yyyy HH:mm'))"
    $totalNoticias  = @($Noticias).Count
    $totalBreaches  = @($Noticias | Where-Object { $_.IsBreach }).Count
    $totalBigPlayer = @($Noticias | Where-Object { $_.IsBigPlayer }).Count

    # Monta corpo de email para mailto
    $emailSubject = [System.Uri]::EscapeDataString("Noticias Cibersegurança - $dataHoje")
    $emailBody    = [System.Uri]::EscapeDataString("Olá,`n`nSegue o relatório de notícias de cibersegurança do dia $dataHoje.`n`nAcesse o relatório completo localmente ou consulte as fontes listadas.`n`nInsight do dia: $($Insight.Titulo)`n$($Insight.Texto)`n`nAtenciosamente.")
    $mailtoLink   = "mailto:?subject=$emailSubject&body=$emailBody"

    # Cards de notícias
    $cardsHtml = ""

    if (@($Noticias).Count -eq 0) {
        $cardsHtml = @"
        <div class="no-news">
            <div class="no-news-icon">🔒</div>
            <h2>Nenhuma notícia encontrada no período</h2>
            <p>Não foram encontradas notícias de cibersegurança no período de <strong>$periodoTexto</strong>.</p>
            <p>Isso pode indicar que as fontes estão fora do ar ou não publicaram conteúdo novo no período.</p>
        </div>
"@
    } else {
        # Separar notícias: vazamentos big players primeiro, depois breach geral, depois resto
        $grupoA = $Noticias | Where-Object { $_.IsBigPlayer -and $_.IsBreach } | Sort-Object Data -Descending
        $grupoB = $Noticias | Where-Object { $_.IsBreach -and -not $_.IsBigPlayer } | Sort-Object Data -Descending
        $grupoC = $Noticias | Where-Object { -not $_.IsBreach } | Sort-Object Data -Descending

        $todasOrdenadas = @($grupoA) + @($grupoB) + @($grupoC)

        foreach ($n in $todasOrdenadas) {
            $badgeHtml = ""
            $cardClass = "card"

            if ($n.IsBigPlayer -and $n.IsBreach) {
                $cardClass = "card card-critical"
                $badgeHtml = '<span class="badge badge-critical">🚨 VAZAMENTO - BIG PLAYER</span>'
            } elseif ($n.IsBreach) {
                $cardClass = "card card-breach"
                $badgeHtml = '<span class="badge badge-breach">⚠️ VIOLAÇÃO / ATAQUE</span>'
            }

            $dataFormatada = if ($n.Data) { $n.Data.ToString("dd/MM/yyyy HH:mm") } else { "Data desconhecida" }

            # Tradução
            $tituloTraduzido = [string](Invoke-Translate -Texto $n.Titulo)
            $desc_temp = if ($n.Descricao) { Invoke-Translate -Texto $n.Descricao } else { "(Sem descricao disponivel)" }
            $descTraduzida = [string]$desc_temp

            # Resumo ampliado (tradução da descrição completa, sem corte)
            $resumoTexto = "$descTraduzida"
            if ($n.Descricao -and $n.Descricao.Length -gt 480) {
                $resumoLongo = [string](Invoke-Translate -Texto ($n.Descricao.Substring(0, 480)))
                $resumoTexto = "$resumoLongo"
            }

            # Análise de impacto organizacional
            $impactos = Get-OrganizationImpact `
                -Titulo $n.Titulo `
                -Descricao $n.Descricao `
                -TituloTraduzido $tituloTraduzido `
                -DescTraduzida $descTraduzida

            # Monta bloco de impacto HTML
            $impactoHtml = ""
            if ($impactos -and $impactos.Count -gt 0) {
                $itensHtml = ""
                foreach ($imp in $impactos) {
                    $itensHtml += "<div class=`"card-impact-item`">$imp</div>`n"
                }
                $impactoHtml = @"
                <div class="card-impact">
                    <div class="card-impact-header">
                        <span>⚠ Possível Impacto à Sua Organização</span>
                    </div>
                    <div class="card-impact-body">
                        $itensHtml
                    </div>
                </div>
"@
            }

            $cardsHtml += @"
            <div class="$cardClass">
                <div class="card-header">
                    <div class="card-meta">
                        <span class="fonte-badge">$($n.Fonte)</span>
                        <span class="card-date">📅 $dataFormatada</span>
                    </div>
                    $badgeHtml
                </div>
                <h3 class="card-title">
                    <a href="$($n.Link)" target="_blank" rel="noopener noreferrer">$tituloTraduzido</a>
                </h3>
                <div class="card-summary">
                    <span class="card-summary-label">Resumo</span>
                    $resumoTexto
                </div>
                $impactoHtml
                <div class="card-footer">
                    <a href="$($n.Link)" target="_blank" rel="noopener noreferrer" class="btn-source">
                        🔗 Ver noticia original ($($n.Fonte))
                    </a>
                </div>
            </div>
"@
        }
    }

    # HTML completo
    $html = @"
<!DOCTYPE html>
<html lang="pt-BR">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>Cyber News Daily — $dataHoje</title>
    <style>
        :root {
            --bg-dark:     #0a0e1a;
            --bg-card:     #111827;
            --bg-card2:    #1a2234;
            --accent:      #00d4ff;
            --accent2:     #7c3aed;
            --danger:      #ef4444;
            --warning:     #f59e0b;
            --success:     #10b981;
            --text-main:   #e2e8f0;
            --text-muted:  #94a3b8;
            --border:      #1e293b;
            --glow:        0 0 20px rgba(0, 212, 255, 0.15);
        }

        * { box-sizing: border-box; margin: 0; padding: 0; }

        body {
            font-family: 'Segoe UI', system-ui, -apple-system, sans-serif;
            background: var(--bg-dark);
            color: var(--text-main);
            line-height: 1.6;
            min-height: 100vh;
        }

        /* ── HEADER ── */
        .header {
            background: linear-gradient(135deg, #0a0e1a 0%, #111827 50%, #0d1b2a 100%);
            border-bottom: 1px solid var(--border);
            padding: 2rem 0 1.5rem;
            position: sticky;
            top: 0;
            z-index: 100;
            backdrop-filter: blur(10px);
        }

        .header-inner {
            max-width: 1100px;
            margin: 0 auto;
            padding: 0 1.5rem;
        }

        .header-top {
            display: flex;
            align-items: center;
            justify-content: space-between;
            flex-wrap: wrap;
            gap: 1rem;
        }

        .logo {
            display: flex;
            align-items: center;
            gap: 0.75rem;
        }

        .logo-icon {
            width: 44px;
            height: 44px;
            background: linear-gradient(135deg, var(--accent), var(--accent2));
            border-radius: 10px;
            display: flex;
            align-items: center;
            justify-content: center;
            font-size: 1.4rem;
            box-shadow: var(--glow);
        }

        .logo-text h1 {
            font-size: 1.4rem;
            font-weight: 700;
            background: linear-gradient(90deg, var(--accent), #a78bfa);
            -webkit-background-clip: text;
            -webkit-text-fill-color: transparent;
            background-clip: text;
            letter-spacing: -0.02em;
        }

        .logo-text p {
            font-size: 0.75rem;
            color: var(--text-muted);
            margin-top: 1px;
        }

        .header-actions {
            display: flex;
            align-items: center;
            gap: 0.75rem;
        }

        .btn-email {
            display: inline-flex;
            align-items: center;
            gap: 0.5rem;
            background: linear-gradient(135deg, #1a237e, #283593);
            color: #fff;
            border: 1px solid #3949ab;
            border-radius: 8px;
            padding: 0.55rem 1.1rem;
            font-size: 0.85rem;
            font-weight: 600;
            text-decoration: none;
            transition: all 0.2s ease;
            cursor: pointer;
        }

        .btn-email:hover {
            background: linear-gradient(135deg, #283593, #3949ab);
            box-shadow: 0 0 15px rgba(57, 73, 171, 0.5);
            transform: translateY(-1px);
        }

        .header-stats {
            display: flex;
            gap: 1rem;
            margin-top: 1.2rem;
            flex-wrap: wrap;
        }

        .stat-chip {
            display: inline-flex;
            align-items: center;
            gap: 0.4rem;
            background: var(--bg-card2);
            border: 1px solid var(--border);
            border-radius: 20px;
            padding: 0.3rem 0.9rem;
            font-size: 0.8rem;
            color: var(--text-muted);
        }

        .stat-chip strong { color: var(--text-main); }

        .stat-chip.critical { border-color: var(--danger); color: #fca5a5; }
        .stat-chip.warning  { border-color: var(--warning); color: #fcd34d; }

        .period-label {
            font-size: 0.75rem;
            color: var(--text-muted);
            margin-top: 0.6rem;
        }

        /* ── MAIN ── */
        .main {
            max-width: 1100px;
            margin: 0 auto;
            padding: 2rem 1.5rem;
        }

        /* ── INSIGHT BOX ── */
        .insight-box {
            background: linear-gradient(135deg, #0f172a, #1e1b4b);
            border: 1px solid #3730a3;
            border-left: 4px solid var(--accent2);
            border-radius: 12px;
            padding: 1.5rem;
            margin-bottom: 2rem;
            box-shadow: 0 0 30px rgba(124, 58, 237, 0.1);
        }

        .insight-label {
            display: flex;
            align-items: center;
            gap: 0.5rem;
            font-size: 0.72rem;
            font-weight: 700;
            text-transform: uppercase;
            letter-spacing: 0.1em;
            color: #a78bfa;
            margin-bottom: 0.6rem;
        }

        .insight-box h2 {
            font-size: 1.1rem;
            font-weight: 700;
            color: #c4b5fd;
            margin-bottom: 0.5rem;
        }

        .insight-box p {
            color: var(--text-muted);
            font-size: 0.9rem;
            line-height: 1.7;
        }

        /* ── SECTION TITLE ── */
        .section-title {
            font-size: 1rem;
            font-weight: 700;
            color: var(--text-muted);
            text-transform: uppercase;
            letter-spacing: 0.08em;
            margin-bottom: 1.2rem;
            display: flex;
            align-items: center;
            gap: 0.5rem;
        }

        .section-title::after {
            content: '';
            flex: 1;
            height: 1px;
            background: var(--border);
            margin-left: 0.5rem;
        }

        /* ── CARDS ── */
        .cards-grid {
            display: flex;
            flex-direction: column;
            gap: 1rem;
        }

        .card {
            background: var(--bg-card);
            border: 1px solid var(--border);
            border-radius: 12px;
            padding: 1.4rem;
            transition: all 0.2s ease;
            position: relative;
            overflow: hidden;
        }

        .card::before {
            content: '';
            position: absolute;
            left: 0; top: 0; bottom: 0;
            width: 3px;
            background: var(--accent);
            border-radius: 3px 0 0 3px;
        }

        .card-critical::before { background: linear-gradient(180deg, var(--danger), #dc2626); }
        .card-breach::before   { background: linear-gradient(180deg, var(--warning), #d97706); }

        .card-critical {
            border-color: rgba(239, 68, 68, 0.3);
            background: linear-gradient(135deg, #1a0a0a, #1f1315);
        }

        .card-breach {
            border-color: rgba(245, 158, 11, 0.25);
            background: linear-gradient(135deg, #1a150a, #1f1a0f);
        }

        .card:hover {
            transform: translateY(-2px);
            box-shadow: 0 8px 25px rgba(0,0,0,0.3);
        }

        .card-header {
            display: flex;
            align-items: flex-start;
            justify-content: space-between;
            gap: 0.75rem;
            margin-bottom: 0.75rem;
            flex-wrap: wrap;
        }

        .card-meta {
            display: flex;
            align-items: center;
            gap: 0.6rem;
            flex-wrap: wrap;
        }

        .fonte-badge {
            font-size: 0.7rem;
            font-weight: 700;
            text-transform: uppercase;
            letter-spacing: 0.05em;
            background: rgba(0, 212, 255, 0.1);
            color: var(--accent);
            border: 1px solid rgba(0, 212, 255, 0.2);
            border-radius: 4px;
            padding: 0.2rem 0.6rem;
        }

        .card-date {
            font-size: 0.75rem;
            color: var(--text-muted);
        }

        .badge {
            font-size: 0.7rem;
            font-weight: 700;
            border-radius: 4px;
            padding: 0.2rem 0.6rem;
            white-space: nowrap;
        }

        .badge-critical {
            background: rgba(239, 68, 68, 0.15);
            color: #fca5a5;
            border: 1px solid rgba(239, 68, 68, 0.3);
        }

        .badge-breach {
            background: rgba(245, 158, 11, 0.15);
            color: #fcd34d;
            border: 1px solid rgba(245, 158, 11, 0.3);
        }

        .card-title {
            font-size: 1rem;
            font-weight: 600;
            line-height: 1.4;
            margin-bottom: 0.6rem;
        }

        .card-title a {
            color: var(--text-main);
            text-decoration: none;
            transition: color 0.15s;
        }

        .card-title a:hover { color: var(--accent); }

        .card-desc {
            font-size: 0.875rem;
            color: var(--text-muted);
            line-height: 1.65;
            margin-bottom: 1rem;
        }

        .card-footer {
            display: flex;
            align-items: center;
            gap: 0.75rem;
        }

        .btn-source {
            display: inline-flex;
            align-items: center;
            gap: 0.4rem;
            font-size: 0.78rem;
            color: var(--accent);
            text-decoration: none;
            border: 1px solid rgba(0, 212, 255, 0.25);
            border-radius: 6px;
            padding: 0.3rem 0.8rem;
            transition: all 0.15s;
        }

        .btn-source:hover {
            background: rgba(0, 212, 255, 0.08);
            border-color: var(--accent);
        }

        /* ── NO NEWS ── */
        .no-news {
            text-align: center;
            padding: 4rem 2rem;
            background: var(--bg-card);
            border: 1px solid var(--border);
            border-radius: 16px;
        }

        .no-news-icon { font-size: 3rem; margin-bottom: 1rem; }
        .no-news h2  { font-size: 1.3rem; color: var(--text-main); margin-bottom: 0.75rem; }
        .no-news p   { color: var(--text-muted); max-width: 480px; margin: 0 auto 0.5rem; }

        /* ── FOOTER ── */
        .footer {
            text-align: center;
            padding: 2rem;
            color: var(--text-muted);
            font-size: 0.78rem;
            border-top: 1px solid var(--border);
            margin-top: 3rem;
        }

        .footer a { color: var(--accent); text-decoration: none; }

        /* ── RESUMO DA NOTÍCIA ── */
        .card-summary {
            font-size: 0.85rem;
            color: var(--text-muted);
            line-height: 1.65;
            margin-bottom: 0.9rem;
            padding: 0.75rem 1rem;
            background: rgba(255,255,255,0.03);
            border-left: 3px solid rgba(0, 212, 255, 0.3);
            border-radius: 0 6px 6px 0;
        }

        .card-summary-label {
            display: block;
            font-size: 0.65rem;
            font-weight: 700;
            text-transform: uppercase;
            letter-spacing: 0.08em;
            color: var(--accent);
            margin-bottom: 0.3rem;
        }

        /* ── IMPACTO ORGANIZACIONAL ── */
        .card-impact {
            margin-top: 0.75rem;
            margin-bottom: 0.9rem;
            border-radius: 8px;
            overflow: hidden;
            border: 1px solid rgba(251, 191, 36, 0.25);
        }

        .card-impact-header {
            display: flex;
            align-items: center;
            gap: 0.5rem;
            padding: 0.5rem 0.9rem;
            background: rgba(251, 191, 36, 0.08);
            border-bottom: 1px solid rgba(251, 191, 36, 0.15);
        }

        .card-impact-header span {
            font-size: 0.68rem;
            font-weight: 700;
            text-transform: uppercase;
            letter-spacing: 0.08em;
            color: #fbbf24;
        }

        .card-impact-body {
            padding: 0.65rem 0.9rem;
            background: rgba(251, 191, 36, 0.04);
        }

        .card-impact-item {
            display: flex;
            gap: 0.5rem;
            font-size: 0.82rem;
            color: #fde68a;
            line-height: 1.6;
            padding: 0.3rem 0;
        }

        .card-impact-item + .card-impact-item {
            border-top: 1px solid rgba(251, 191, 36, 0.1);
        }

        .card-impact-item::before {
            content: '▸';
            color: #f59e0b;
            flex-shrink: 0;
            margin-top: 0.05rem;
        }

        /* ── SCROLLBAR ── */
        ::-webkit-scrollbar { width: 6px; }
        ::-webkit-scrollbar-track { background: var(--bg-dark); }
        ::-webkit-scrollbar-thumb { background: var(--border); border-radius: 3px; }
    </style>
</head>
<body>

<!-- HEADER -->
<header class="header">
    <div class="header-inner">
        <div class="header-top">
            <div class="logo">
                <div class="logo-icon">🛡️</div>
                <div class="logo-text">
                    <h1>Cyber News Daily</h1>
                    <p>Monitoramento de Cibersegurança — Gerado em $dataHoje às $(Get-Date -Format 'HH:mm')</p>
                </div>
            </div>
            <div class="header-actions">
                <a href="$mailtoLink" class="btn-email">
                    ✉️ Encaminhar por E-mail (Outlook)
                </a>
            </div>
        </div>
        <div class="header-stats">
            <span class="stat-chip">📰 <strong>$totalNoticias</strong> notícias encontradas</span>
            $(if ($totalBreaches -gt 0) { "<span class='stat-chip warning'>⚠️ <strong>$totalBreaches</strong> incidentes/violações</span>" })
            $(if ($totalBigPlayer -gt 0) { "<span class='stat-chip critical'>🚨 <strong>$totalBigPlayer</strong> envolvendo grandes empresas</span>" })
        </div>
        <p class="period-label">📅 Período monitorado: $periodoTexto</p>
    </div>
</header>

<!-- MAIN -->
<main class="main">

    <!-- INSIGHT DO DIA -->
    <div class="insight-box">
        <div class="insight-label">
            <span>💡</span> Insight de Segurança do Dia
        </div>
        <h2>$($Insight.Titulo)</h2>
        <p>$($Insight.Texto)</p>
    </div>

    <!-- NOTÍCIAS -->
    <div class="section-title">🔍 Últimas Notícias de Cibersegurança</div>
    <div class="cards-grid">
        $cardsHtml
    </div>

</main>

<!-- FOOTER -->
<footer class="footer">
    <p>Cyber News Daily &bull; Automação de Monitoramento de Cibersegurança</p>
    <p style="margin-top:0.3rem">
        Fontes: The Hacker News &bull; Bleeping Computer &bull; Krebs on Security &bull;
        SecurityWeek &bull; Dark Reading &bull; CISA &bull; SANS ISC &bull; Schneier on Security
    </p>
    <p style="margin-top:0.3rem; color:#475569">
        As notícias foram traduzidas automaticamente para o português. Acesse os links originais para a versão completa.
    </p>
</footer>

</body>
</html>
"@

    return $html
}

# ─────────────────────────────────────────────
# MAIN
# ─────────────────────────────────────────────
Write-Log "=== Iniciando Cyber News Daily ==="

# Verifica dia útil (Seg-Sex), exceto se -ForceDia
if (-not $ForceDia) {
    $diaSemana = (Get-Date).DayOfWeek
    if ($diaSemana -eq 'Saturday' -or $diaSemana -eq 'Sunday') {
        Write-Log "Hoje é fim de semana ($diaSemana). Execução ignorada. Use -ForceDia para forçar."
        exit 0
    }
}

# Período: D-1 00:00 até agora
$dataFim    = Get-Date
$dataInicio = (Get-Date).Date.AddDays(-1)
Write-Log "Período: $($dataInicio.ToString('dd/MM/yyyy HH:mm')) → $($dataFim.ToString('dd/MM/yyyy HH:mm'))"

# Insight do dia (rotaciona pelo número do dia do ano)
$insightIndex = (Get-Date).DayOfYear % $INSIGHTS.Count
$insightHoje  = $INSIGHTS[$insightIndex]
Write-Log "Insight selecionado: $($insightHoje.Titulo)"

# Busca notícias em todas as fontes
$todasNoticias = @()
foreach ($source in $RSS_SOURCES) {
    $novas = Get-RSSNews -Source $source -DataInicio $dataInicio -DataFim $dataFim
    $todasNoticias += $novas
}

# Remove duplicatas por título similar e garante array
$noticiasUnicas = @($todasNoticias | Sort-Object { $_.Titulo } -Unique | Select-Object -First $MaxNoticias)
Write-Log "Total apos deduplicacao: $($noticiasUnicas.Count) noticias"

# Gera HTML
Write-Log "Gerando relatório HTML com tradução..."
$html = New-HtmlReport -Noticias $noticiasUnicas -Insight $insightHoje -DataInicio $dataInicio -DataFim $dataFim

# Salva arquivo
$nomeArquivo = "CyberNews_$(Get-Date -Format 'yyyy-MM-dd_HHmm').html"
$caminhoHtml = Join-Path $OUTPUT_DIR $nomeArquivo
[System.IO.File]::WriteAllText($caminhoHtml, $html, [System.Text.Encoding]::UTF8)
Write-Log "Relatório salvo em: $caminhoHtml"

# Abre no navegador padrão
if (-not $SemAbrir) {
    Start-Process $caminhoHtml
    Write-Log "Relatório aberto no navegador."
}

Write-Log "=== Cyber News Daily concluído ==="
Write-Host "`n[OK] Relatório gerado: $caminhoHtml" -ForegroundColor Cyan
