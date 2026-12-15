# PWDD — Verificador de Drivers

Ferramenta portátil de diagnóstico pós-formatação para Windows 10 e 11. Executa consultas locais de dispositivos e drivers, sem instalar, remover ou atualizar drivers e sem exigir internet.

## Como usar

1. Baixe o repositório ou o ZIP da release e extraia os arquivos para uma pasta (por exemplo, em um pendrive).
2. Execute `Executar_Diagnostico.bat` no computador a verificar.
3. Se a consulta falhar por permissão, tente executar como administrador, respeitando as políticas da organização.
4. Consulte o resumo no terminal e os relatórios em `Relatorios/` (ou na pasta TEMP se a gravação local falhar).

## Funcionalidades

- Identifica fabricante, modelo, processador, RAM e versão do Windows.
- Consulta dispositivos presentes via Plug and Play (PnP) e informações de drivers via CIM.
- Classifica dispositivos em OK, SEM DRIVER, ERRO PNP, DESABILITADO, GENERICO (vídeo básico) e VERIFICAR.
- Registra fornecedor, versão, INF e identificadores de hardware, quando disponíveis.
- Gera `Diagnostico.txt` e `Inventario.csv`.

## Requisitos e segurança

Windows 10 ou 11 com Windows PowerShell e os cmdlets nativos de diagnóstico. O arquivo BAT usa `ExecutionPolicy Bypass` apenas no processo que executa o script, sem alterar a política permanente; não contorna restrições corporativas. Revise o código antes de executá-lo.

OK significa que o Windows não reportou erro PnP, não que o driver seja o mais recente ou que o hardware tenha passado em um teste físico. Dispositivos não enumerados não são detectados. Drivers nativos da Microsoft podem estar corretos. A detecção de drivers genéricos é limitada ao vídeo básico.

**Privacidade:** os relatórios podem conter nomes de computadores e identificadores de hardware. Não publique relatórios reais sem revisão e anonimização. A pasta de relatórios é ignorada pelo Git.

## Versionamento

Versão inicial proposta: `v1.0.0`. Consulte [CHANGELOG.md](CHANGELOG.md) para acompanhar as alterações. A versão inicial foi executada em um Samsung 550XDA após a formatação; isso não constitui validação em todos os modelos ou versões do Windows.

## Possíveis melhorias

- Comparar versões com fontes oficiais de fabricantes, quando viável.
- Adicionar exportação de relatório anonimizado.
- Melhorar cobertura e testes em diferentes modelos de computadores.
