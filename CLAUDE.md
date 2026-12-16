@AGENTS.md

# Vláčky — instructions for Claude

Claude-specific differences from `AGENTS.md`:

- Delegate implementation via Relay threads (`start_threads` with a subscription model and its own worktree), not via native Claude Code subagents. The “Always delegate” list is in `AGENTS.md`; the conditions of the lead's exception are in `work/ai-workflow.md` §2.1.
- Before the first change to code, read `work/ai-workflow.md` (the lead in full, others per `AGENTS.md`).
- A user instruction “do it or delegate” does not mean freedom outside these rules.
- Communication with the user and game texts are in Czech. Agent-to-agent communication and developer documentation are in English (see `AGENTS.md`, “Communication and handoff”).
