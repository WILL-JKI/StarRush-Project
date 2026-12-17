# Contribuindo e gerando builds

## Ambiente

- Godot **4.8 stable**, edição padrão (sem .NET; o projeto usa GDScript).
- Renderer `Mobile`, física `Jolt Physics` e D3D12 no Windows.
- Abra `project.godot` no editor e rode a cena principal, `res://arenas/debug_hub.tscn`.

Não mova nem edite `addons/` sem necessidade absoluta. As convenções de arquitetura, contratos de boss/run/save e regras de balanceamento estão em `AGENTS.md`.

## Validação local

O script de validação usa somente a biblioteca padrão do Python 3. Ele confere metadados/versão, presets, workflows e arquivos obrigatórios; se encontrar um binário do Godot, também importa o projeto e abre as cenas principais em modo headless.

Windows (PowerShell):

```powershell
$env:GODOT_BIN = "C:\caminho\para\Godot_v4.8-stable_win64.exe"
python tools/validate_project.py
```

Linux:

```bash
GODOT_BIN=/caminho/para/Godot_v4.8-stable_linux.x86_64 \
  python3 tools/validate_project.py
```

Para validar só a estrutura, sem executar o Godot:

```bash
python3 tools/validate_project.py --skip-godot
```

## Exportação

Exportar exige os **export templates da mesma versão do editor** (4.8 stable). No editor, use **Editor > Manage Export Templates** e instale os templates de Windows/Linux, ou instale o pacote `.tpz` oficial correspondente.

Presets versionados:

| Preset | Plataforma | Saída padrão |
| --- | --- | --- |
| `Windows Desktop` | Windows x86_64 | `build/windows/StarRush.exe` |
| `Linux` | Linux x86_64 | `build/linux/StarRush.x86_64` |

Ambos embutem o PCK no executável e excluem `.github/`, `tools/`, `addons/` do editor, documentação Markdown, testes/smokes, backups/logs e o modelo-fonte não usado da Tsuba. O hook de exportação do plugin MCP remove o autoload `_mcp_game_helper` do pack exportado; o workflow manual ainda executa o binário Linux em headless como smoke. A pasta `build/` é ignorada pelo Git.

Pelo editor: **Project > Export**, selecione o preset e clique em **Export Project**.

Pela linha de comando, crie antes a pasta de destino. Windows:

```powershell
New-Item -ItemType Directory -Force build\windows | Out-Null
& $env:GODOT_BIN --headless --path . --export-release "Windows Desktop" build/windows/StarRush.exe
```

Linux:

```bash
mkdir -p build/linux
"$GODOT_BIN" --headless --path . --export-release "Linux" build/linux/StarRush.x86_64
chmod +x build/linux/StarRush.x86_64
```

O executável do Windows ainda não é assinado digitalmente; o SmartScreen pode exibir aviso em máquinas de terceiros. Não coloque certificados, senhas ou chaves em `export_presets.cfg`: segredos de exportação pertencem a `.godot/export_credentials.cfg`, que já está fora do versionamento pela regra `.godot/`.

## CI e release manual

- `.github/workflows/validate.yml` roda em push/pull request: baixa o Godot 4.8 fixado, usa cache e executa `tools/validate_project.py`.
- `.github/workflows/export.yml` é manual (`workflow_dispatch`): baixa editor + templates 4.8 fixados, exporta Windows e Linux e publica os executáveis como artefatos do workflow. Ele não cria release nem faz deploy.
- Antes de uma release, atualize em conjunto `application/config/version` no `project.godot`, as versões numéricas em `export_presets.cfg` e a seção correspondente do `CHANGELOG.md`.
- Teste o executável exportado fora do editor, incluindo save/configurações em `user://`, gamepad, áudio e troca de resolução/tela cheia.

## Convenções de mudança

- Mantenha organização por entidade/funcionalidade e contratos genéricos de boss/run.
- Não registre ações de input em runtime; use o InputMap do `project.godot`.
- Runs de debug não podem creditar moedas, conclusão, recordes, estatísticas ou conquistas.
- Ao alterar balanceamento, documente os valores e o motivo no `README.md`/`AGENTS.md` quando forem regras visíveis ao jogador.
- Rode a validação local antes de abrir PR e descreva o playtest humano ainda necessário.
