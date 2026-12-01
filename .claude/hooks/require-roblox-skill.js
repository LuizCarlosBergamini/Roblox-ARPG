// PreToolUse (Edit|Write|MultiEdit): bloqueia edição de arquivos .luau enquanto a skill
// `roblox-game` não tiver sido invocada nesta sessão (CLAUDE.md §13).
const fs = require("fs");
const path = require("path");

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

	// Chamada real da ferramenta Skill (não texto citado, que aparece com aspas escapadas).
	const SKILL_CALL = /"name":"Skill","input":\{"skill":"(?:[\w-]+:)?roblox-game"/;

	// Num subagente, `transcript_path` é o da sessão principal; a chamada da skill feita pelo
	// subagente fica no transcript dele: <dir>/<sessão>/subagents/agent-<agent_id>.jsonl.
	const paths = [];
	if (input.agent_transcript_path) paths.push(input.agent_transcript_path);
	if (input.transcript_path && input.agent_id) {
		const sessionDir = input.transcript_path.replace(/\.jsonl$/i, "");
		paths.push(path.join(sessionDir, "subagents", `agent-${input.agent_id}.jsonl`));
	}
	if (input.transcript_path) paths.push(input.transcript_path);

	let readAny = false;
	for (const p of paths) {
		let transcript;
		try {
			transcript = fs.readFileSync(p, "utf8");
		} catch {
			continue;
		}
		readAny = true;
		if (SKILL_CALL.test(transcript)) process.exit(0);
	}
	if (!readAny) process.exit(0); // sem transcript não dá para checar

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
