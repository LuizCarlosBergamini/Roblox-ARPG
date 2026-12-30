--!strict
-- TechniqueText: frases dos tooltips. Defs fixas (não dependem do balanceamento) para os textos
-- exatos, e os dados reais para garantir que toda tag, tipo e suporte tem texto de verdade.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage.Shared
local Constants = require(Shared.Core.Constants)
local ptBR: { [string]: string } = require(Shared.Core.Strings["pt-BR"]) :: any
local Supports = require(Shared.Domains.Techniques.Data.Supports)
local Techniques = require(Shared.Domains.Techniques.Data.Techniques)
local TechniquePreview = require(Shared.Domains.Techniques.TechniquePreview)
local TechniqueText = require(Shared.Domains.Techniques.TechniqueText)
local TechniqueTypes = require(Shared.Domains.Techniques.TechniqueTypes)

local function instanceWith(techniqueId: string, supports: { string }?): TechniqueTypes.TechniqueInstance
	local instance = TechniqueTypes.newInstance(techniqueId, 4)
	local ids: { string } = supports or {}
	for index, id in ids do
		instance.supportSlots[index] = id
	end
	return instance
end

local function joined(lines: { string }): string
	return table.concat(lines, "\n")
end

return function(t: any)
	local expect = t.expect

	t.describe("strings", function()
		t.test("every tag and damage type has a name", function()
			for _, tag in Constants.TAGS do
				expect.truthy(ptBR[`tag.{tag}`])
			end
			for _, damageType in Constants.DAMAGE_TYPES do
				expect.truthy(ptBR[`damageType.{damageType}`])
			end
		end)

		t.test("every modifier of every support has a dedicated line (no generic fallback)", function()
			for id, support in Supports do
				for _, modifier in support.modifiers do
					local line = TechniqueText.modifierLine(modifier)
					if string.find(line, modifier.stat .. ":", 1, true) then
						error(`{id}: o modificador {modifier.stat} cai no texto genérico`)
					end
				end
			end
		end)

		t.test("descriptions no longer carry hand-typed numbers", function()
			for _, def in Techniques do
				expect.falsy(string.find(ptBR[def.descriptionKey], "%d"))
			end
			for _, def in Supports do
				expect.falsy(string.find(ptBR[def.descriptionKey], "%d"))
			end
		end)
	end)

	t.describe("modifierLine", function()
		t.test("damage more and less", function()
			expect.equal(
				TechniqueText.modifierLine({ stat = "Damage", kind = "More", value = 0.6, source = "x" }),
				"60% mais dano"
			)
			expect.equal(
				TechniqueText.modifierLine({ stat = "Damage", kind = "More", value = -0.3, source = "x" }),
				"30% menos dano"
			)
		end)

		t.test("counts, area, repeat and conversion", function()
			expect.equal(
				TechniqueText.modifierLine({ stat = "ProjectileCount", kind = "Flat", value = 2, source = "x" }),
				"+2 projéteis ou feixes"
			)
			expect.equal(
				TechniqueText.modifierLine({ stat = "AreaOfEffect", kind = "Increased", value = 0.5, source = "x" }),
				"+50% de área e largura"
			)
			expect.equal(
				TechniqueText.modifierLine({ stat = "RepeatCount", kind = "Flat", value = 1, source = "x" }),
				"Dispara 1 vez(es) a mais"
			)
			expect.equal(
				TechniqueText.modifierLine({ stat = "ConvertToFire", kind = "Flat", value = 1, source = "x" }),
				"Converte todo o dano em Fogo"
			)
			expect.equal(
				TechniqueText.modifierLine({ stat = "ConvertToIce", kind = "Flat", value = 0.4, source = "x" }),
				"Converte 40% do dano em Gelo"
			)
		end)

		t.test("an unknown stat never breaks", function()
			expect.equal(
				TechniqueText.modifierLine({ stat = "Mystery", kind = "Flat", value = 2.5, source = "x" }),
				"Mystery: 2.5"
			)
		end)
	end)

	t.describe("tagsLine", function()
		t.test("lists the tags and bolds the ones the support requires", function()
			local tags = Techniques.CelestialCannon.tags
			expect.equal(TechniqueText.tagsLine(tags, nil), "Energia · Canalizada · Feixe")
			expect.equal(TechniqueText.tagsLine(tags, Supports.DoubleCharge), "Energia · <b>Canalizada</b> · Feixe")
			-- Suporte sem tags exigidas não destaca nada.
			expect.equal(TechniqueText.tagsLine(tags, Supports.Overcharge), "Energia · Canalizada · Feixe")
		end)
	end)

	t.describe("technique tooltip", function()
		t.test("a charged beam shows the damage range, hits and charge time", function()
			local def = Techniques.CelestialCannon
			local preview =
				TechniquePreview.compute(def, instanceWith("CelestialCannon", { "DoubleCharge" }), Supports, nil)
			local text = TechniqueText.technique(def, preview)
			local body = joined(text.lines)
			expect.equal(text.name, "Onda Celeste")
			expect.truthy(string.find(body, "por acerto, conforme a carga", 1, true))
			expect.truthy(string.find(body, "antes das defesas do inimigo", 1, true))
			expect.truthy(string.find(body, "2 acertos por uso", 1, true))
			expect.truthy(string.find(body, "Carga: solte depois de", 1, true))
		end)

		t.test("a beam that widens has its own width line; one that does not keeps the short one", function()
			local def = Techniques.CelestialCannon
			local preview = TechniquePreview.compute(def, instanceWith("CelestialCannon"), Supports, nil)
			preview.beamCount, preview.width, preview.widthEnd = 1, 3, 6
			local lines = TechniqueText.technique(def, preview).lines
			expect.truthy(table.find(lines, "Feixes: 1"))
			expect.truthy(table.find(lines, "Largura: 3 → 6 studs enquanto dispara"))
			preview.widthEnd = 3
			lines = TechniqueText.technique(def, preview).lines
			expect.truthy(table.find(lines, "Feixes: 1 · largura 3"))
			expect.falsy(string.find(joined(lines), "enquanto dispara", 1, true))
		end)

		t.test("the echo describes clones and no damage per hit", function()
			local def = Techniques.PhantomEcho
			local text =
				TechniqueText.technique(def, TechniquePreview.compute(def, instanceWith("PhantomEcho"), Supports, nil))
			local body = joined(text.lines)
			expect.truthy(string.find(body, "Clones: 2 por 8s", 1, true))
			expect.truthy(string.find(body, "50% do dano", 1, true))
			expect.falsy(string.find(body, "por acerto", 1, true))
			expect.falsy(string.find(body, "Alcance", 1, true))
		end)

		t.test("spiral reads differently on a beam and on a projectile", function()
			local cannon = Techniques.CelestialCannon
			local slash = Techniques.GaleSlash
			local beam = joined(
				TechniqueText.technique(
					cannon,
					TechniquePreview.compute(cannon, instanceWith("CelestialCannon", { "Spiral" }), Supports, nil)
				).lines
			)
			local projectile = joined(
				TechniqueText.technique(
					slash,
					TechniquePreview.compute(slash, instanceWith("GaleSlash", { "Spiral" }), Supports, nil)
				).lines
			)
			expect.truthy(string.find(beam, "Giram", 1, true))
			expect.falsy(string.find(beam, "em anel", 1, true))
			expect.truthy(string.find(projectile, "Giram em anel a 6 studs de você por 2.5 s", 1, true))
			expect.falsy(string.find(projectile, "ao redor de você", 1, true))
		end)

		t.test("the info line lists tags and the converted damage type", function()
			local def = Techniques.GaleSlash
			local plain =
				TechniqueText.technique(def, TechniquePreview.compute(def, instanceWith("GaleSlash"), Supports, nil))
			local fire = TechniqueText.technique(
				def,
				TechniquePreview.compute(def, instanceWith("GaleSlash", { "FireSeal" }), Supports, nil)
			)
			expect.equal(plain.info, "Projétil · Golpe · Físico")
			expect.equal(fire.info, "Projétil · Golpe · Fogo")
		end)

		t.test(
			"every real technique produces a tooltip with damage or clones, cost and no unresolved fields",
			function()
				for id, def in Techniques do
					local text =
						TechniqueText.technique(def, TechniquePreview.compute(def, instanceWith(id), Supports, nil))
					expect.truthy(#text.lines >= 2)
					for _, line in text.lines do
						if string.find(line, "{", 1, true) then
							error(`{id}: campo sem valor em "{line}"`)
						end
					end
				end
			end
		)
	end)

	t.describe("support tooltip", function()
		t.test("lists each modifier and the energy cost", function()
			local text = TechniqueText.support(Supports.Overcharge)
			expect.equal(text.name, "Sobrecarga")
			expect.deepEqual(text.lines, { "60% mais dano", "Custo de Energia ×1.6" })
		end)

		t.test("a support without cost change shows no cost line", function()
			local support: any = {
				id = "X",
				displayNameKey = "support.Spiral.name",
				requiredTags = {},
				modifiers = { { stat = "Pierce", kind = "Flat", value = 1, source = "x" } },
				costMultiplier = 1,
			}
			expect.deepEqual(TechniqueText.support(support).lines, { "+1 de perfuração" })
		end)

		t.test("before → after names the technique and shows the totals", function()
			local def = Techniques.CelestialCannon
			local effect =
				TechniquePreview.supportEffect(def, instanceWith("CelestialCannon"), "DoubleCharge", Supports, nil)
			local line = TechniqueText.supportEffect("Onda Celeste", effect :: any)
			expect.truthy(string.find(line, "Onda Celeste: ", 1, true))
			expect.truthy(string.find(line, " → ", 1, true))
			expect.truthy(string.find(line, "2 × ", 1, true))
			expect.truthy(string.find(line, "se todos acertarem", 1, true))
			expect.truthy(string.find(line, "custo ", 1, true))
		end)

		t.test("a conversion shows the new damage type", function()
			local def = Techniques.GaleSlash
			local effect = TechniquePreview.supportEffect(def, instanceWith("GaleSlash"), "FireSeal", Supports, nil)
			local line = TechniqueText.supportEffect("Lua Cortante", effect :: any)
			expect.truthy(string.find(line, "dano vira Fogo", 1, true))
		end)

		t.test("the echo has no damage number, only what changed", function()
			local def = Techniques.PhantomEcho
			local effect = TechniquePreview.supportEffect(def, instanceWith("PhantomEcho"), "Overcharge", Supports, nil)
			local line = TechniqueText.supportEffect("Eco Fantasma", effect :: any)
			expect.truthy(string.find(line, "Eco Fantasma: custo 35 → 56", 1, true))
			expect.falsy(string.find(line, "→ 0", 1, true))
		end)

		t.test("same damage but a bigger area shows cost and radius, without a 30 → 30", function()
			local def = Techniques.SpiralCore
			local effect = TechniquePreview.supportEffect(def, instanceWith("SpiralCore"), "WidenedArea", Supports, nil)
			local line = TechniqueText.supportEffect("Esfera Turbilhão", effect :: any)
			expect.truthy(string.find(line, "Esfera Turbilhão: custo ", 1, true))
			expect.truthy(string.find(line, "raio 7 → 10.5", 1, true))
			expect.falsy(string.find(line, "30 → 30", 1, true))
		end)

		t.test("a bigger area on a widening beam shows both ends", function()
			local def = Techniques.CelestialCannon
			local effect: any =
				TechniquePreview.supportEffect(def, instanceWith("CelestialCannon"), "WidenedArea", Supports, nil)
			effect.before.width, effect.before.widthEnd = 3, 6
			effect.after.width, effect.after.widthEnd = 4.5, 9
			local line = TechniqueText.supportEffect("Onda Celeste", effect)
			expect.truthy(string.find(line, "largura 3–6 → 4.5–9", 1, true))
		end)

		t.test("no change in the numbers says so", function()
			local def = Techniques.SpiralCore
			local effect =
				TechniquePreview.supportEffect(def, instanceWith("SpiralCore"), "DoubleCharge", Supports, nil)
			expect.equal(
				TechniqueText.supportEffect("Esfera Turbilhão", effect :: any),
				"Esfera Turbilhão: sem mudança nos números"
			)
		end)
	end)

	t.describe("elemental effects", function()
		t.test("a Fire, Ice or Lightning technique shows its effect line; Physical does not", function()
			local function body(id: string, supports: { string }?): string
				local def = Techniques[id]
				local preview = TechniquePreview.compute(def, instanceWith(id, supports), Supports, nil)
				return joined(TechniqueText.technique(def, preview).lines)
			end
			expect.truthy(
				string.find(body("CelestialCannon"), "Choque: o alvo sofre 15% a mais de dano por 3s", 1, true)
			)
			expect.truthy(
				string.find(
					body("GaleSlash", { "FireSeal" }),
					"Queimadura: 30% do dano causado, ao longo de 3s",
					1,
					true
				)
			)
			expect.falsy(string.find(body("GaleSlash"), "Queimadura", 1, true))
			expect.falsy(string.find(body("GaleSlash"), "Choque", 1, true))
		end)

		t.test("the echo (no damage) shows no effect line", function()
			local def = Techniques.PhantomEcho
			local lines = joined(
				TechniqueText.technique(def, TechniquePreview.compute(def, instanceWith("PhantomEcho"), Supports, nil)).lines
			)
			expect.falsy(string.find(lines, "Queimadura", 1, true))
		end)

		-- O Selo do Fogo vale a vaga por isso: o tooltip do suporte diz que passa a causar Queimadura.
		t.test("a conversion support says it now causes the effect", function()
			local def = Techniques.GaleSlash
			local effect = TechniquePreview.supportEffect(def, instanceWith("GaleSlash"), "FireSeal", Supports, nil)
			local line = TechniqueText.supportEffect("Lua Cortante", effect :: any)
			expect.truthy(string.find(line, "dano vira Fogo", 1, true))
			expect.truthy(string.find(line, "passa a causar Queimadura", 1, true))
		end)

		t.test("ailmentLine and ailmentName are nil for elements with no effect", function()
			expect.equal(TechniqueText.ailmentLine("Physical"), nil)
			expect.equal(TechniqueText.ailmentName("Shadow"), nil)
			expect.equal(TechniqueText.ailmentName("Ice"), "Resfriamento")
		end)
	end)
end
