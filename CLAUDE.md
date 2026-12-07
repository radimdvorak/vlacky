@AGENTS.md

# Vláčky — pokyny pro Claude

Claude-specifické rozdíly k `AGENTS.md`:

- Implementaci deleguj přes vlákna Relay (`start_threads` s modelem z předplatného a vlastním worktree), ne nativními subagenty Claude Code. Výjimka pro vedoucího a seznam „Vždy deleguj“ jsou v `work/ai-workflow.md`.
- Před prvním zásahem do kódu si načti `work/ai-workflow.md`.
- Pokyn uživatele „udělej nebo deleguj“ neznamená volnost mimo tato pravidla.
- Komunikace s uživatelem a texty hry jsou česky.
