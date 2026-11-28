# SETUP.md — Configurando o ambiente (Rojo + arquitetura própria + Claude Code)

Passo a passo para sair do zero até ter o projeto sincronizando com o Roblox Studio e pronto para o Claude Code.
Pacotes de terceiros (frameworks e bibliotecas) são gerenciados pelo **pesde** (instalado pelo Rokit): depois de `rokit install`, rode `pesde install` para baixar o que está no `pesde.toml`. O ProfileStore também vem pelo pesde (pacote só de servidor). Formatação, lint e tipos: StyLua, selene e luau-lsp, todos instalados pelo Rokit.
Versão de referência (doc oficial do Roblox): Rojo 7.6.1.

---

## 1. Instale os programas base

1. **Roblox Studio** — https://create.roblox.com
2. **Visual Studio Code** — https://code.visualstudio.com
3. **Git** — https://git-scm.com
4. **Claude Code** — siga a documentação oficial da Anthropic (https://docs.claude.com).

### Extensões do VS Code
- **Rojo** (evaera) — controla o Rojo pelo VS Code.
- **Luau Language Server** (JohnnyMorganz) — autocomplete e checagem de tipos.
- **StyLua** (opcional) — formatação automática.

---

## 2. Instale o Rokit (gerenciador das ferramentas)

- **Windows (PowerShell):**
  ```powershell
  Invoke-RestMethod https://raw.githubusercontent.com/rojo-rbx/rokit/main/scripts/install.ps1 | Invoke-Expression
  ```
- **macOS / Linux:**
  ```bash
  curl -sSf https://raw.githubusercontent.com/rojo-rbx/rokit/main/scripts/install.sh | bash
  ```

Feche e abra o terminal e confira com `rokit --version`.
Se algum comando falhar, siga o README em https://github.com/rojo-rbx/rokit.

---

## 3. Crie o projeto

```bash
mkdir anime-arpg
cd anime-arpg
git init
rokit init
rokit add rojo-rbx/rojo@7.6.1
rokit install
```

O `rokit.toml` do projeto já traz todas as ferramentas (Rojo, pesde, StyLua, selene, luau-lsp); num clone, basta `rokit install`. Ferramenta nova precisa de `rokit trust <autor/ferramenta>` antes do `rokit add`.

---

## 4. Crie a estrutura de pastas

Estrutura base (o Claude Code cria o resto conforme o CLAUDE.md):

```
src/
  shared/
    Core/
      Net/
      Strings/
    Domains/
  server/
    Core/
    Domains/
  client/
    Core/
    Domains/
tests/
```

No terminal (macOS/Linux ou Git Bash no Windows):

```bash
mkdir -p src/shared/Core/Net src/shared/Core/Strings src/shared/Domains \
         src/server/Core src/server/Domains/Hello \
         src/client/Core src/client/Domains tests
```

---

## 5. Configure o Rojo

Crie (ou substitua) o `default.project.json` na raiz:

```json
{
  "name": "anime-arpg",
  "tree": {
    "$className": "DataModel",
    "ReplicatedStorage": {
      "Shared": { "$path": "src/shared" }
    },
    "ServerScriptService": {
      "Server": { "$path": "src/server" }
    },
    "StarterPlayer": {
      "StarterPlayerScripts": {
        "Client": { "$path": "src/client" }
      }
    }
  }
}
```

---

## 6. Pacotes (pesde) e checagens

1. `pesde install` baixa os pacotes do `pesde.toml`:
   - `trove` → `ReplicatedStorage.Packages.trove` (limpeza de conexões);
   - `profilestore` → `ServerScriptService.ServerPackages.profilestore` (persistência, só servidor).
2. O `default.project.json` mapeia `roblox_packages/` e `roblox_server_packages/` (opcionais: o Rojo funciona antes do `pesde install`). Depois de mudar o project file, reinicie o `rojo serve`.
3. Antes de dar uma mudança por pronta, rode `bash scripts/check.sh` (StyLua, selene e luau-lsp; na primeira vez ele baixa as definições de tipo do Roblox para `.luau-lsp/`). O GitHub Actions roda o mesmo script em cada push para `main` e em PRs.
4. Não edite os pacotes; para atualizar, mude a versão no `pesde.toml` e rode `pesde install`.

---

## 7. Crie o bootstrap (ciclo de vida próprio)

`src/shared/Core/Lifecycle.luau` — carrega os módulos na ordem dada, chama `init` em todos e depois `start` em todos:

```lua
--!strict
export type Context = {
	get: (name: string) -> any,
}

local Lifecycle = {}

function Lifecycle.run(moduleScripts: { ModuleScript })
	local modules = {}
	local byName: { [string]: any } = {}

	for _, moduleScript in moduleScripts do
		local mod = require(moduleScript) :: any
		assert(type(mod.name) == "string", `{moduleScript:GetFullName()} precisa de um campo "name"`)
		assert(byName[mod.name] == nil, `Módulo duplicado: {mod.name}`)
		byName[mod.name] = mod
		table.insert(modules, mod)
	end

	local ctx: Context = {
		get = function(name: string)
			local mod = byName[name]
			assert(mod, `Módulo não encontrado: {name}`)
			return mod
		end,
	}

	for _, mod in modules do
		if mod.init then
			mod:init(ctx)
		end
	end

	for _, mod in modules do
		if mod.start then
			task.spawn(function()
				mod:start()
			end)
		end
	end
end

return Lifecycle
```

`src/server/Domains/Hello/HelloService.luau` — serviço de teste:

```lua
--!strict
local HelloService = {
	name = "HelloService",
}

function HelloService:init(_ctx)
	print("[HelloService] init")
end

function HelloService:start()
	print("[HelloService] start")
end

return HelloService
```

`src/server/Bootstrap.server.luau` — único Script do servidor, com a lista explícita de módulos:

```lua
--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Lifecycle = require(ReplicatedStorage.Shared.Core.Lifecycle)

local Domains = script.Parent.Domains

Lifecycle.run({
	Domains.Hello.HelloService,
})

print("[Server] pronto")
```

`src/client/Bootstrap.client.luau` — único LocalScript do cliente:

```lua
--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Lifecycle = require(ReplicatedStorage.Shared.Core.Lifecycle)

Lifecycle.run({
	-- controladores entram aqui, em ordem
})

print("[Client] pronto")
```

O módulo de rede (`shared/Core/Net`) é criado no primeiro dia de desenvolvimento, seguindo a seção 8 do CLAUDE.md.

---

## 8. Conecte ao Roblox Studio

1. Instale o plugin do Rojo no Studio:
   ```bash
   rojo plugin install
   ```
   (ou pela Creator Store, procurando "Rojo").
2. No terminal, dentro da pasta do projeto:
   ```bash
   rojo serve
   ```
3. Abra o Roblox Studio com um **Baseplate** novo.
4. Na aba **Plugins**, abra o **Rojo** e clique em **Connect**.
5. Aperte **Play**. No Output deve aparecer:
   - `[HelloService] init`
   - `[Server] pronto`
   - `[HelloService] start`
   - `[Client] pronto`

Tudo que você salvar no VS Code aparece no Studio automaticamente.

---

## 9. Libere o DataStore para testes no Studio

1. Publique o place (**File → Publish to Roblox**) — a opção só vale para experiências publicadas.
2. Abra **File → Experience Settings** (nas versões antigas do Studio era **Home → Game Settings**).
3. Na aba **Security**, ative **Enable Studio Access to API Services** e clique em **Save**.

Sem isso, o save/load não funciona dentro do Studio.

Observações:
- Só o dono da experiência consegue alterar essa opção; publique com a sua própria conta.
- Renomear o place raiz pode desligar a opção; se o save parar de funcionar, confira de novo.

---

## 10. Configure o Git

Crie o `.gitignore`:

```
*.rbxl
*.rbxlx
*.rbxl.lock
sourcemap.json
roblox_packages/
roblox_server_packages/
.pesde/
roblox.yml
.luau-lsp/
```

Primeiro commit:

```bash
git add .
git commit -m "Setup inicial: Rojo + bootstrap próprio"
```

(Opcional) Crie um repositório no GitHub e faça o `git push`.

---

## 11. Adicione o CLAUDE.md e comece com o Claude Code

1. Coloque o `CLAUDE.md` na **raiz** do projeto (ao lado do `default.project.json`).
2. No terminal, dentro da pasta:
   ```bash
   claude
   ```
3. Primeiro pedido sugerido:
   > Leia o CLAUDE.md e implemente os dias 1–2 do plano: módulo Net, Core/Types, ModifierStack, DamageCalculator, movimento, câmera isométrica e rolamento com esquiva perfeita. Me mostre o plano antes.

Mantenha o `rojo serve` rodando num terminal separado enquanto o Claude Code edita os arquivos.

---

## Problemas comuns

| Sintoma | Causa provável | Solução |
| --- | --- | --- |
| `rojo` não encontrado | Terminal não recarregou o PATH | Feche e abra o terminal; rode `rokit install` |
| Plugin não conecta | `rojo serve` não está rodando ou porta diferente | Rode `rojo serve` e confira a porta (padrão 34872) |
| "Módulo não encontrado" no Output | Nome em `ctx.get` diferente do campo `name` do módulo | Confira o `name` e a lista do Bootstrap |
| Erro de DataStore no Studio | API Services desligado | Passo 9 |
| Versões diferentes entre máquinas | Ferramentas fora do `rokit.toml` | Sempre use `rokit install` |
