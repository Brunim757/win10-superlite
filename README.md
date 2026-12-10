# Win10 Superlite

ISO Windows 10 enxuta, construída no GitHub Actions.

- **Base:** tenta LTSC 2021 (Evaluation Center) → hoje cai automaticamente para **Windows 10 22H2 Pro pt-BR**, pois a página de avaliação do Win10 foi aposentada
- **Saída:** ISO com `install.wim` ou `install.esd` (ESD quando o WIM passa de 4 GiB — o setup aceita os dois)
- **Objetivo:** ~400–800 MB de RAM em idle, sem Store/Appx, Edge, OneDrive, Cortana, busca, Defender e Windows Update
- **Usuário:** `Superlite` (admin) / senha `superlite`, autologon no primeiro boot

## Como usar

1. Crie um repositório **público** no GitHub e envie esta pasta:

   ```bash
   git init -b main
   git add .
   git commit -m "Win10 Superlite"
   gh repo create win10-superlite --public --source=. --push
   ```

2. Aba **Actions** → **Win10 Superlite** → **Run workflow**.
3. Baixe o artifact `Win10_Superlite_x64` (2 dias de retenção) e extraia a ISO.
4. Grave com **Rufus** (modo ISO, GPT/UEFI) ou **Ventoy**.

## Inputs do workflow

| Input | Padrão | Efeito |
|---|---|---|
| `base` | `auto` | `auto` tenta LTSC 2021 e cai para 22H2; `ltsc`/`consumer` forçam |
| `keep_printing` | `true` | mantém spooler/impressão |
| `keep_defender` | `false` | mantém Windows Defender |

## O que é removido

- Todos os apps Appx provisioned, exceto o shell mínimo (StartMenu, ShellExperienceHost, VCLibs, UI.Xaml)
- Edge, OneDrive, Cortana, busca, Store, Xbox, Skype/Teams, Mixed Reality, 3D, Maps, Fax, SMB1, IE, Media Center, WMP, XPS, .NET 3.5, Hello/biometria, telemetria
- Defender e Windows Update (pacotes + serviços + políticas)
- WinRE (`Winre.wim`), WinSxS backup/manifests + `ResetBase`
- Serviços e tarefas de telemetria/manutenção desativados no primeiro boot

## Estrutura

```
.github/workflows/build.yml   # pipeline (job Windows: WIM / job Ubuntu: ISO)
scripts/00-get-iso.ps1        # resolve e baixa a ISO base
scripts/01-clean-wim.ps1      # cirurgia DISM no install.wim
scripts/02-tweaks.ps1         # registry offline (SOFTWARE/SYSTEM/DEFAULT)
scripts/unattend.xml          # OOBE, conta local, autologon
scripts/SetupComplete.cmd     # hook de primeiro boot
scripts/SetupComplete.ps1     # limpeza agressiva pós-instalação
scripts/03-rebuild-iso.sh     # remonta a ISO com xorriso
```

## Avisos

- Uso próprio. **Não redistribua** a ISO.
- Sem updates nem antivírus: não exponha essa máquina.
- Teste em VM antes de gravar no pendrive. A primeira build pode falhar no setup — os scripts são iteráveis.
- Ativação: sua licença/chave normal (LTSC usa ativação própria).
