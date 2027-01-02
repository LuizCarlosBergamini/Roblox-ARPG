--!strict
-- Roda todos os ModuleScripts "*.spec" abaixo de ServerStorage.Tests (CLAUDE.md §9, regra 11).
-- Cada spec retorna `function(t)` e usa t.describe / t.test / t.expect.
-- Testes são síncronos e determinísticos: tempo e RNG são injetados nas regras.
-- Também falham: teste que passa sem chamar nenhum expect, nome de teste repetido no mesmo spec
-- e describe sem nenhum teste.
local TestRunner = {}

local function fmt(value: any): string
	if type(value) == "string" then
		return string.format("%q", value)
	end
	return tostring(value)
end

local expect = {}

-- Só cresce: cada teste compara o valor de antes e depois, então um runner dentro de um teste
-- (TestRunner.spec) não zera a conta do de fora.
local assertions = 0

function expect.equal(actual: any, expected: any)
	assertions += 1
	if actual ~= expected then
		error(`expected {fmt(expected)}, got {fmt(actual)}`, 2)
	end
end

function expect.near(actual: any, expected: number, tolerance: number?)
	assertions += 1
	local tol = tolerance or 1e-6
	if type(actual) ~= "number" or math.abs(actual - expected) > tol then
		error(`expected {fmt(expected)} (±{tol}), got {fmt(actual)}`, 2)
	end
end

function expect.truthy(value: any, message: string?)
	assertions += 1
	if not value then
		error(message or `expected truthy, got {fmt(value)}`, 2)
	end
end

function expect.falsy(value: any, message: string?)
	assertions += 1
	if value then
		error(message or `expected falsy, got {fmt(value)}`, 2)
	end
end

-- Afirma que fn lança erro (opcionalmente contendo `messagePart`); devolve a mensagem.
function expect.throws(fn: () -> (), messagePart: string?): string
	assertions += 1
	local ok, err = pcall(fn :: () -> any)
	if ok then
		error("expected the function to throw, but it returned normally", 2)
	end
	local message = tostring(err)
	if messagePart and not string.find(message, messagePart, 1, true) then
		error(`expected error containing {fmt(messagePart)}, got {fmt(message)}`, 2)
	end
	return message
end

function expect.deepEqual(actual: any, expected: any)
	assertions += 1
	local function eq(a: any, b: any): boolean
		if a == b then
			return true
		end
		if type(a) ~= "table" or type(b) ~= "table" then
			return false
		end
		for k, v in a do
			if not eq(v, b[k]) then
				return false
			end
		end
		for k in b do
			if a[k] == nil then
				return false
			end
		end
		return true
	end
	if not eq(actual, expected) then
		error("tables are not deeply equal", 2)
	end
end

export type Totals = { run: number, passed: number, failed: number, skipped: number }

local function collectSpecs(root: Instance, filter: string?): { ModuleScript }
	local specs = {}
	for _, descendant in root:GetDescendants() do
		if descendant:IsA("ModuleScript") and string.sub(descendant.Name, -5) == ".spec" then
			if filter == nil or string.find(descendant.Name, filter, 1, true) then
				table.insert(specs, descendant)
			end
		end
	end
	table.sort(specs, function(a, b)
		return a:GetFullName() < b:GetFullName()
	end)
	return specs
end

export type Options = {
	verbose: boolean?,
	skip: { [string]: boolean }?,
	log: ((message: string) -> ())?,
	warn: ((message: string) -> ())?,
}

-- Roda um spec já carregado e soma o resultado em `totals`.
function TestRunner.runSpec(specName: string, specFn: any, totals: Totals, options: Options?)
	local opts: Options = options or {}
	local log: (string) -> () = opts.log or function(message)
		print(message)
	end
	local report: (string) -> () = opts.warn or function(message)
		warn(message)
	end
	local prefixes: { string } = {}
	local labels: { [string]: boolean } = {}
	local declared = 0

	local function fail(label: string, message: string)
		totals.run += 1
		totals.failed += 1
		report(`[FAIL] {specName} > {label} | {message}`)
	end

	local t = { expect = expect }

	function t.describe(name: string, fn: () -> ())
		table.insert(prefixes, name)
		local label = table.concat(prefixes, " > ")
		local before = declared
		local ok, err = pcall(fn :: () -> any)
		table.remove(prefixes)
		if not ok then
			fail(name, `erro no describe: {tostring(err)}`)
		elseif declared == before then
			fail(label, "describe sem nenhum teste")
		end
	end

	function t.test(name: string, fn: () -> ())
		local label = table.concat(prefixes, " > ")
		label = if label == "" then name else `{label} > {name}`
		declared += 1
		if labels[label] then
			fail(label, "nome de teste repetido no mesmo spec")
			return
		end
		labels[label] = true
		if opts.skip and opts.skip[`{specName} > {label}`] then
			totals.skipped += 1
			log(`[SKIP] {specName} > {label}`)
			return
		end
		local before = assertions
		local ok, err = pcall(fn :: () -> any)
		if not ok then
			fail(label, tostring(err))
		elseif assertions == before then
			fail(label, "teste sem nenhum expect")
		else
			totals.run += 1
			totals.passed += 1
			if opts.verbose then
				log(`[PASS] {specName} > {label}`)
			end
		end
	end

	local ok, err = pcall(specFn, t)
	if not ok then
		fail("(montar)", tostring(err))
	end
end

-- root: pasta dos specs (padrão: a pasta deste runner). filter: só specs cujo nome contém o texto.
-- verbose: imprime também os testes que passaram.
-- skip: "Arquivo.spec > nome do teste" dos testes que este ambiente não consegue rodar (a CI não tem
-- a física da engine); são listados na saída, nunca somem em silêncio.
function TestRunner.run(root: Instance?, filter: string?, verbose: boolean?, skip: { [string]: boolean }?): Totals
	local totals: Totals = { run = 0, passed = 0, failed = 0, skipped = 0 }
	local started = os.clock()

	for _, specModule in collectSpecs(root or script.Parent :: Instance, filter) do
		local specName = specModule.Name
		local okRequire, specFn = pcall(require, specModule)
		if not okRequire or type(specFn) ~= "function" then
			totals.run += 1
			totals.failed += 1
			warn(`[FAIL] {specName} > (carregar) | spec não retornou uma função: {tostring(specFn)}`)
		else
			TestRunner.runSpec(specName, specFn, totals, { verbose = verbose, skip = skip })
		end
	end

	local skipped = if totals.skipped > 0 then `, {totals.skipped} skipped` else ""
	local summary = string.format(
		"[Tests] %d passed, %d failed%s (%.3fs)",
		totals.passed,
		totals.failed,
		skipped,
		os.clock() - started
	)
	if totals.failed > 0 then
		warn(summary)
	else
		print(summary)
	end
	return totals
end

return TestRunner
