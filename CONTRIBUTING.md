# Jak přispět

Děkuji za zájem! Vláčky jsou malý rodinný projekt, takže:

- **Chyby a nápady jsou vítané.** Založ [issue](https://github.com/radimdvorak/vlacky/issues/new/choose); u chyby pomůže verze hry, zařízení a postup, jak chybu vyvolat. Screenshot nebo krátké video ocení každý.
- **Pull requesty po domluvě.** Než začneš psát kód, popiš záměr v issue. Hra má pevný směr (klidné volné hraní bez bodů, prohrávání a povinných úkolů) a ne každá funkce do ní zapadne.
- **Do issues nepiš osobní údaje** ani jména dětí, a nepřikládej fotky, na kterých jsou vidět.

## Vývoj

Hra je v Godotu 4 (GDScript), grafika je převážně kreslená kódem. Jak hru spustit, otestovat a sestavit, popisuje [README](README.md#vývoj); pravidla kódu, testů a dokumentace jsou v [AGENTS.md](AGENTS.md). Před PR spusť odpovídající profil testů přes `.\tests\run.ps1` podle pravidel výběru profilů v [AGENTS.md](AGENTS.md) (cílený profil nebo sadu dotčené oblasti pro malou změnu, `-Profile Full` pro větší změnu herního stavu nebo společných pomocníků; u čistě dokumentačních změn bez funkčního dopadu nejsou lokální herní testy nutné) a změnu viditelnou pro hráče zapiš česky do [CHANGELOG.md](CHANGELOG.md) (část `Nevydáno`) a anglicky do [CHANGELOG.en.md](CHANGELOG.en.md) (část `Unreleased`). Jazyk: texty ve hře jsou česky; novinky jsou česky i anglicky; návod pro hráče je česky ([docs/hrani.md](docs/hrani.md)) i anglicky ([docs/how-to-play.md](docs/how-to-play.md)); vývojářská dokumentace a nové komentáře v kódu jsou anglicky; README a PRIVACY jsou dvojjazyčné. Příspěvky se přijímají pod stejnou [licencí MIT](LICENSE) jako zbytek projektu.

---

## English

Thanks for your interest! This is a small family project:

- **Bug reports and ideas are welcome** — please [open an issue](https://github.com/radimdvorak/vlacky/issues/new/choose) (English is fine). Include the game version, device and steps to reproduce.
- **Pull requests by agreement only** — please describe your idea in an issue first. The game has a clear direction (calm open-ended play: no scores, no losing, no required tasks) and not every feature fits.
- **Development:** the game is built with Godot 4 (GDScript). How to run, test and build it is described in the [README](README.md#development); code, test and documentation rules are in [AGENTS.md](AGENTS.md). Before a PR, run the matching test profile via `.\tests\run.ps1` following the profile selection rules in [AGENTS.md](AGENTS.md) (the targeted profile or suite for the affected area after a small change, `-Profile Full` for a larger change to game state or shared helpers; local game tests are not needed for purely documentation changes with no functional impact) and record any player-visible change in Czech in [CHANGELOG.md](CHANGELOG.md) (the `Nevydáno` section) and in English in [CHANGELOG.en.md](CHANGELOG.en.md) (the `Unreleased` section).
- **Contributions are accepted under the project's [MIT License](LICENSE).**
- **Languages:** game texts are in Czech; the news is in Czech ([CHANGELOG.md](CHANGELOG.md)) and English ([CHANGELOG.en.md](CHANGELOG.en.md)); the player guide is in Czech ([docs/hrani.md](docs/hrani.md)) and English ([docs/how-to-play.md](docs/how-to-play.md)); developer documentation and new code comments are in English; README and PRIVACY are bilingual.
- **Please do not post personal data**, children's names or photos of children.
