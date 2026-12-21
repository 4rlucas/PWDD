# PWDD — Verificador de Drivers

Ferramenta portátil para preparação e recuperação pré e pós-formatação no Windows 10 e 11. O diagnóstico é somente leitura; backup e restauração são operações independentes.

> Versão 1.1.0 em desenvolvimento. Não é necessário ter internet para diagnosticar, exportar ou restaurar pacotes locais.

## Como usar

1. Baixe e extraia o repositório ou ZIP em uma pasta local.
2. Execute `Executar_PWDD.bat`. Para backup ou restauração, clique com o botão direito e execute como administrador.
3. Selecione uma opção e consulte o resultado. O menu não restaura drivers automaticamente.

| Opção | Função |
|---|---|
| 1 | Diagnóstico PnP (preserva o verificador original) e novo inventário de hardware |
| 2 | Exportação de pacotes de terceiros, inventário CSV, hardware JSON e manifesto SHA-256 |
| 3 | Validação da estrutura e integridade de um backup extraído |
| 4 | Comparação de inventários pré e pós-formatação |
| 5 | Restauração seletiva de INF ou pasta de pacotes, com confirmação explícita |
| 0 | Sair |

O atalho original `Executar_Diagnostico.bat` continua disponível.

## Fluxo recomendado

- **Antes:** diagnóstico, backup em mídia externa e validação de uma segunda cópia antes da formatação. O backup dos drivers não substitui o backup de documentos pessoais.
- **Depois:** diagnóstico, checagem da rede e Windows Update; comparar com o inventário anterior, quando disponível.
- **Se necessário:** restaurar somente os pacotes necessários; reiniciar se solicitado e repetir o diagnóstico. Priorize drivers oficiais atualizados.

O backup gerado inclui `Drivers/`, `Inventario.csv`, `Hardware.json` e `Manifesto_SHA256.csv`. O formato manual anterior (CSV com DeviceID e pasta Drivers) continua compatível com a comparação e a validação estrutural. Sem manifesto original, a integridade criptográfica não é comprovada.

O inventário de hardware inclui placa-mãe, CPU, GPU, RAM, Windows, BIOS, discos, rede, áudio, TPM, Secure Boot e status de licenciamento, quando consultáveis. Não exporta chaves de produto. Os relatórios ficam em `Relatorios/` ou em TEMP se a pasta local não for gravável.

## Uso direto no PowerShell

```powershell
.\PWDD.ps1 -Modo Diagnostico
.\PWDD.ps1 -Modo Backup -Caminho 'E:\'
.\PWDD.ps1 -Modo Validar -Caminho 'D:\PWDD-Backup'
.\PWDD.ps1 -Modo Comparar -Caminho 'D:\PWDD-Backup\Inventario.csv'
.\PWDD.ps1 -Modo Restaurar -Caminho 'D:\PWDD-Backup\Drivers\pacote-especifico'
```

Os caminhos são exemplos, não pressupostos sobre sua máquina. A restauração exige privilégios administrativos e confirmação digitada; o PnPUtil pode instalar apenas os pacotes adequados aos dispositivos e não força uma versão de menor prioridade. Não restaure indiscriminadamente todos os drivers.

## Requisitos e limites

Windows 10/11, Windows PowerShell 5.1 e ferramentas nativas. O BAT usa ExecutionPolicy Bypass apenas no processo atual, sem alterar a política permanente. Respeite as políticas da sua organização.

- OK significa ausência de erro PnP detectado, não teste físico completo nem garantia de driver atualizado.
- A comparação usa Instance ID exato: IDs podem mudar. Não localizado não confirma falta de driver; versão diferente não é necessariamente um problema.
- O backup exporta pacotes de terceiros presentes no Driver Store, não instaladores OEM completos, aplicativos, licenças ou arquivos pessoais.
- SHA-256 verifica a cópia contra o manifesto, não a origem/autenticidade de um pacote.
- O driver de vídeo básico é identificado pelo verificador original; dispositivos não enumerados pelo Windows não são detectados.

**Privacidade:** relatórios e inventários podem conter nomes de computadores e identificadores de hardware. Não publique dados reais nem binários de drivers no GitHub. Guarde o backup localmente ou em armazenamento privado.

## Testes

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tests\Test-PWDD.ps1
```

Os testes verificam sintaxe, comparação e importação de CSV com dados sintéticos. Não executam backup ou restauração reais. Confira [CHANGELOG.md](CHANGELOG.md).
