// PreToolUse (Edit|Write|MultiEdit): bloqueia edição de arquivos .luau enquanto a skill
// `roblox-game` não tiver sido invocada nesta sessão (CLAUDE.md §13).
const fs = require("fs");

let raw = "";
process.stdin.on("data", (chunk) => (raw += chunk));
process.stdin.on("end", () => {
	let input;
	try {
		input = JSON.parse(raw);
	} catch {
		process.exit(0); // entrada inesperada: não bloqueia
	}

	const filePath = (input.tool_input && (input.tool_input.file_path || input.tool_input.path)) || "";
	if (!/\.luau?$/i.test(filePath)) process.exit(0);

	let transcript = "";
	try {
		transcript = fs.readFileSync(input.transcript_path, "utf8");
	} catch {
		process.exit(0); // sem transcript não dá para checar
	}

	// Chamada real da ferramenta Skill (não texto citado, que aparece com aspas escapadas).
	const invoked = /"name":"Skill","input":\{"skill":"(?:[\w-]+:)?roblox-game"/.test(transcript);
	if (invoked) process.exit(0);

	process.stdout.write(
		JSON.stringify({
			hookSpecificOutput: {
				hookEventName: "PreToolUse",
				permissionDecision: "deny",
				permissionDecisionReason:
					"CLAUDE.md §13: invoque a skill `roblox-game` (ferramenta Skill) antes de escrever código Luau, siga as boas práticas dela e então refaça esta edição.",
			},
		}),
	);
});
