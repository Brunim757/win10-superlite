# Win10 Superlite

ISO Windows 10 enxuta, construída no GitHub Actions.

- **Base:** **Windows 10 22H2 Pro pt-BR** (ISO oficial da Microsoft baixada pelo Fido)
- **Saída:** ISO com `install.wim` (ou `install.esd` com compressão `recovery` se o WIM passar de 4 GiB)
- **Objetivo:** o menor consumo de RAM possível mantendo Explorer, áudio, vídeo, USB, rede, impressão e instaladores; sem Store/Appx, Edge, OneDrive, Cortana, busca, Defender e Windows Update
- **Usuário:** **sem conta padrão** e sem autologon; você cria sua conta local no OOBE (a primeira conta vira admin)
- **Navegador:** **Firefox ESR** offline incluído no ISO e instalado no primeiro logon, com update/telemetria desligados

## Como usar

1. Crie um repositório **público** no GitHub e envie esta pasta:

   ```bash
   git init -b main
   git add .
   git commit -m "Win10 Superlite"
   gh repo create win10-superlite --public --source=. --push
   ```

2. Aba **Actions** → **Win10 Superlite** → **Run workflow**.
3. Baixe pela aba **Releases** (recomendado, download direto e retomável) ou pelo artifact `Win10_Superlite_x64` (2 dias de retenção).
   - Releases têm limite de **2 GiB por arquivo**, então o ISO (~4,3 GB) é publicado em 3 partes `Win10_Superlite_x64.iso.part00..02` + `SHA256SUMS.txt`.
   - Windows: `copy /b Win10_Superlite_x64.iso.part* Win10_Superlite_x64.iso`
   - Linux/Termux: `cat Win10_Superlite_x64.iso.part* > Win10_Superlite_x64.iso`
   - Confira o SHA-256 antes de gravar (veja `COMO_JUNTAR.txt` na release).
4. Grave com **Rufus** (modo ISO, GPT/UEFI), **balenaEtcher** ou **EtchDroid**.
5. Remova o pendrive no primeiro reinício. No OOBE, crie sua conta local (primeira conta = admin). O `PostOOBE` limpa o sistema e instala o Firefox no primeiro logon.

## Inputs do workflow

| Input | Padrão | Efeito |
|---|---|---|
| `keep_printing` | `true` | mantém spooler/impressão |
| `keep_defender` | `false` | mantém Windows Defender |

## O que é removido

- Todos os apps Appx provisioned, exceto o shell mínimo (StartMenu, ShellExperienceHost, VCLibs, UI.Xaml)
- Edge, OneDrive, Cortana, busca, Store, Xbox, Skype/Teams, Mixed Reality, 3D, Maps, Fax, SMB1, IE, Media Center, WMP, XPS, .NET 3.5, Hello/biometria, telemetria
- Defender e Windows Update (pacotes + serviços + políticas)
- Apps e capacidades opcionais (OCR, handwriting, fala, MathRecognizer), mantendo todos os idiomas básicos
- WinRE (`Winre.wim`), WinSxS backup/manifests + `ResetBase`
- Serviços e tarefas de telemetria/manutenção desativados no primeiro boot

> **Correção importante:** `Sysprep`, `WinSAT`, `migwiz`, `WinREAgent`, `InputMethod` e os arquivos de fala do `System32` **não** são mais apagados. A remoção deles quebrava o primeiro boot com *"A instalação do Windows não pode configurar o Windows para ser executado no hardware do computador"*. O ganho de espaço era pequeno; a estabilidade vale mais.

## Estrutura

```
.github/workflows/build.yml   # pipeline (job Windows: WIM / job Ubuntu: ISO + release)
.github/workflows/release.yml # publica um artifact existente como release (partes <2 GiB)
scripts/00-get-iso.ps1        # resolve e baixa a ISO base
scripts/01-clean-wim.ps1      # cirurgia DISM no install.wim
scripts/02-tweaks.ps1         # registry offline (SOFTWARE/SYSTEM)
scripts/unattend.xml          # OOBE sem conta padrao (usuario criado por voce)
scripts/SetupComplete.cmd     # hook de fim de setup (mínimo)
scripts/SetupComplete.ps1     # perfil padrão + agenda o PostOOBE
scripts/PostOOBE.ps1          # limpeza agressiva no primeiro logon
scripts/03-rebuild-iso.sh     # remonta a ISO com xorriso
scripts/COMO_JUNTAR.txt       # instruções de junção das partes na release
```

## Avisos

- Uso próprio. **Não redistribua** a ISO.
- Sem updates nem antivírus: não exponha essa máquina.
- O Firefox ESR é baixado da Mozilla durante o build e incluído no ISO; update/telemetria do Firefox ficam desligados por política.
- Teste em VM antes de gravar no pendrive. A primeira build pode falhar no setup — os scripts são iteráveis.
- Ativação: sua licença/chave normal do Windows 10 Pro.
