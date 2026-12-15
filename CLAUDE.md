@AGENTS.md

# Vláčky — pokyny pro Claude

Claude-specifické rozdíly k `AGENTS.md`:

- Implementaci deleguj přes vlákna Relay (`start_threads` s modelem z předplatného a vlastním worktree), ne nativními subagenty Claude Code. Seznam „Vždy deleguj“ je v `AGENTS.md`; podmínky výjimky pro vedoucího v `work/ai-workflow.md` §2.1.
- Před prvním zásahem do kódu si načti `work/ai-workflow.md` (vedoucí celý, ostatní dle `AGENTS.md`).
- Pokyn uživatele „udělej nebo deleguj“ neznamená volnost mimo tato pravidla.
- Komunikace s uživatelem a texty hry jsou česky.
