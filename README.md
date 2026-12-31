# Cyber News Daily

Automação de monitoramento de cibersegurança em **PowerShell puro**. Coleta notícias do dia anterior via RSS em fontes internacionais, traduz para PT-BR, analisa o impacto no ambiente da organização e gera um relatório HTML estilizado com dark theme.

---

## Funcionalidades

- Coleta automática de **10 feeds RSS/Atom** de cibersegurança (The Hacker News, Bleeping Computer, Krebs on Security, CISA Alerts, SecurityWeek, Dark Reading, SANS ISC, Schneier on Security, Threatpost e Graham Cluley)
- **Tradução automática** EN → PT-BR via MyMemory API com fallback para Google Translate e cache persistente em JSON
- **Priorização inteligente** de notícias: incidentes envolvendo grandes empresas aparecem primeiro, destacados visualmente
- **Análise de impacto organizacional** customizável: cada notícia é avaliada contra o perfil de tecnologias da sua organização (Windows/AD, Linux, SAP, M365, VPN, Cloud, OT/SCADA, etc.)
- **Insight diário de segurança** rotacionado (banco com 20 temas: MFA, Zero Trust, Gestão de Patches, Backup 3-2-1, etc.)
- Relatório **HTML standalone** — dark theme, sem dependências externas, pode ser arquivado ou enviado por e-mail como anexo
- **Botão mailto** para encaminhar o resumo via Outlook com um clique
- Logs diários em `logs/cyber_YYYY-MM-DD.log`
- Agendamento automático **Seg–Sex às 09:00** via Windows Task Scheduler

---

## Pré-requisitos

| Requisito | Versão |
|---|---|
| Windows | 10 / 11 / Server 2016+ |
| PowerShell | 5.1 (nativo no Windows) |
| Acesso à internet | Para buscar feeds RSS e APIs de tradução |

Nenhuma dependência externa — sem pip, npm ou Docker.

---

## Instalação

### 1. Clone ou baixe o repositório

```powershell
git clone https://github.com/seu-usuario/cyber-news-daily.git
cd cyber-news-daily
```

### 2. Personalize a análise de impacto (opcional)

Edite a função `Get-OrganizationImpact` em `CyberNews.ps1` para refletir as tecnologias do seu ambiente (ERP, VPN, cloud provider, OT/SCADA, etc.). O bloco de impacto aparece nos cards com o texto **"Possível Impacto à Sua Organização"**.

### 3. Instale o agendamento (Seg–Sex 09:00)

Execute como **Administrador**:

```powershell
.\Instalar-Agendamento.ps1
```

A tarefa `CyberNewsDaily` será registrada no Windows Task Scheduler.

---

## Uso

### Execução manual (teste imediato)

```powershell
# Modo padrão (respeita filtro de dia útil)
.\CyberNews.ps1

# Forçar execução em qualquer dia (útil para testes)
.\CyberNews.ps1 -ForceDia

# Gerar HTML sem abrir no navegador
.\CyberNews.ps1 -ForceDia -SemAbrir

# Script de atalho para teste rápido
.\Testar-Agora.ps1
```

### Parâmetros disponíveis

| Parâmetro | Tipo | Padrão | Descrição |
|---|---|---|---|
| `-ForceDia` | Switch | — | Ignora o filtro de dia útil (Seg–Sex) |
| `-MaxNoticias` | Int | `20` | Máximo de notícias exibidas no relatório |
| `-SemAbrir` | Switch | — | Gera o HTML mas não abre o navegador |

---

## Estrutura do projeto

```
cyber-news-daily/
├── CyberNews.ps1              # Script principal
├── Instalar-Agendamento.ps1   # Registra a tarefa no Task Scheduler
├── Testar-Agora.ps1           # Atalho para teste com -ForceDia -Verbose
├── .gitignore
├── README.md
│
├── .cache/
│   └── traducoes.json         # Cache persistente de traduções (gerado automaticamente)
│
├── logs/
│   └── cyber_YYYY-MM-DD.log   # Logs diários (gerados automaticamente)
│
└── relatorios/
    └── CyberNews_YYYY-MM-DD_HHmm.html  # Relatórios gerados
```

---

## Fontes RSS monitoradas

| Fonte | Prioridade |
|---|---|
| The Hacker News | Alta |
| Bleeping Computer | Alta |
| Krebs on Security | Alta |
| CISA Alerts | Alta |
| SecurityWeek | Média |
| Dark Reading | Média |
| Schneier on Security | Média |
| Threatpost | Média |
| SANS Internet Storm Center | Média |
| Graham Cluley | Baixa |

---

## Personalização

### Adicionar novas fontes RSS

Edite o array `$RSS_SOURCES` em `CyberNews.ps1`:

```powershell
$RSS_SOURCES = @(
    # ...fontes existentes...
    @{ Nome = "Nova Fonte"; URL = "https://exemplo.com/feed.xml"; Prioridade = 2 }
)
```

### Ajustar palavras-chave de incidentes

Edite `$BREACH_KEYWORDS` para incluir termos relevantes ao seu setor, e `$BIG_PLAYERS` para adicionar empresas de interesse.

### Personalizar análise de impacto

Edite a função `Get-OrganizationImpact` para adicionar ou remover categorias de análise conforme o perfil tecnológico da sua organização.

### Alterar horário do agendamento

Re-execute `Instalar-Agendamento.ps1` após editar o parâmetro `-At "09:00"` no script de instalação.

---

## Tradução e cache

As traduções são armazenadas em `.cache/traducoes.json` para evitar chamadas repetidas às APIs. O cache persiste entre execuções. Os provedores são acionados na seguinte ordem:

1. **Cache local** (sem custo)
2. **MyMemory API** (gratuito até ~1.000 palavras/dia)
3. **Google Translate** (endpoint público não-oficial, fallback)
4. **Texto original** (último recurso, sem tradução)

---

## Relatórios gerados

Os relatórios HTML ficam em `relatorios/` com o nome `CyberNews_YYYY-MM-DD_HHmm.html`. São arquivos standalone — todo CSS está inline — e podem ser:

- Abertos offline sem perder o visual
- Enviados como anexo de e-mail
- Arquivados para histórico de incidentes

---

## Licença

MIT License — livre para uso, modificação e distribuição.
