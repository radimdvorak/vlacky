# Ochrana soukromí

Vláčky jsou hra pro děti. Nemají účty, reklamy ani analytiku a nesbírají jméno, e-mail, polohu, fotografie ani kontakty. Postavený svět a nastavení zůstávají v zařízení.

Hra se k internetu připojuje jen ve třech případech. Dva z nich jsou ve výchozím stavu **vypnuté** a zapnout je může jen dospělý v nabídce ☰ → *Pro rodiče* podržením tlačítka.

## 1. Kontrola aktualizací (zapnutá)

Hra krátce po spuštění, při návratu do hry a během hraní nejvýše jednou za šest hodin stáhne malý soubor s číslem nejnovější verze z GitHubu (`github.com/radimdvorak/vlacky-releases`). Nic o hráči ani o světě neposílá. GitHub při tom jako každý web vidí IP adresu zařízení; řídí se [zásadami GitHubu](https://docs.github.com/site-policy/privacy-policies/github-general-privacy-statement). Stažení a instalaci nové verze vždy potvrzuje uživatel.

## 2. Hlášení chyb (vypnuté)

Po zapnutí hra při pádu nebo chybě pošle technickou zprávu službě [Sentry](https://sentry.io/privacy/) (data uložená v EU, region DE). Zpráva obsahuje:

- popis chyby a místo v programu,
- verzi hry, typ zařízení, operační systém a grafickou kartu,
- počty objektů ve světě a stav 3D kamery,
- omezený seznam posledních akcí ve hře.

Neobsahuje uložený svět, screenshoty, logy, jméno ani jiné osobní údaje. IP adresu a údaje o uživateli Sentry podle nastavení projektu odstraňuje. Zprávy slouží jen k opravě chyb a čte je jen autor hry.

## 3. Posílání světů (vypnuté)

Po zapnutí hra při založení nového světa odešle ten dosavadní autorovi hry, aby mohl zjistit, jak se hra skutečně hraje, a najít chyby ve stavění. Posílá se jen:

- postavený svět (koleje, silnice, stavby, vozidla),
- verze hry,
- čas uložení a důvod (nový nebo vygenerovaný svět),
- náhodné číslo zařízení, které neodhaluje, o jaké zařízení jde.

Tyto údaje kromě světa se nešifrují. Server autora je vidí v hlavičkách požadavku; GitHub dostane číslo zařízení ve složce souboru, čas a důvod v názvu souboru a verzi hry ve zprávě k uložení (commitu). Samotný svět zůstává zašifrovaný.

Svět se před odesláním v zařízení **zašifruje**; přečíst ho může jen autor hry svým soukromým klíčem. Posílá se přes malý server autora hry ve službě [Cloudflare Workers](https://www.cloudflare.com/privacypolicy/). Cloudflare při tom jako každý web vidí IP adresu zařízení; server autora ji neukládá ani nezapisuje do záznamů, k omezení zahlcení používá jen její jednosměrný otisk v krátkodobém počítadle. Server svět nerozšifruje, jen ho předá do soukromého repozitáře na GitHubu. Tam se ukládá, nesdílí se s nikým dalším a nepoužívá se k reklamě ani k profilování.

## Nastavení zvuku

Zapnutí hudby, hlasitost hudby a herních zvuků a zvolený seznam skladeb se ukládají jen v zařízení, v souboru `audio.cfg` (s místní záložní kopií `audio.cfg.bak`). Nejsou součástí světa a nikam se neodesílají.

## Vypnutí a smazání

- Hlášení chyb a Posílání lze kdykoli vypnout ve stejné nabídce. Po vypnutí hra nezačne žádné další odesílání; odeslání jednoho světa, které už právě probíhá, může ještě doběhnout.
- Smazání hry smaže i uložený svět a nastavení v zařízení.
- Odeslané světy ani hlášení chyb nejde přiřadit konkrétnímu člověku. Pokud si přeješ jejich smazání, napiš přes [issue na GitHubu](https://github.com/radimdvorak/vlacky/issues) (bez osobních údajů) přibližné datum a verzi hry; odeslaná data z toho období smažeme.

Změny těchto zásad budou uvedené v [novinkách](CHANGELOG.md).

---

## English

*Vláčky* is a game for children. It has no accounts, ads or analytics, and it does not collect names, e-mail addresses, location, photos or contacts. Your world and settings stay on the device.

The game connects to the internet in only three cases. Two of them are **off by default**; only an adult can turn them on in ☰ → *Pro rodiče* (For parents) by holding the button.

1. **Update check (on):** the game downloads a small version file from GitHub. It sends nothing about the player or the world; GitHub sees the device's IP address like any website.
2. **Crash reports (off):** a technical report (error, game version, device model and OS, object counts, recent in-game actions) is sent to [Sentry](https://sentry.io/privacy/), stored in the EU. No saved world, screenshots, logs or personal data; IP addresses are removed.
3. **World sharing (off):** when a new world is started, the previous world is encrypted on the device and sent to the game's author together with the game version, the time and reason it was saved (new or generated world) and a random device number. These details are not encrypted: the author's server sees them in the request headers, and GitHub receives the device number in the file's folder, the time and reason in the file name and the game version in the commit message; the world itself stays encrypted. It passes through the author's small server on [Cloudflare Workers](https://www.cloudflare.com/privacypolicy/), which sees the device's IP address like any website but does not store or log it (only a one-way hash is used in a short-lived rate-limit counter); the server cannot decrypt the world and stores it in a private GitHub repository. Only the author can decrypt it. It is used solely to improve the game.

Sound settings (music on or off, music and game sound volumes, chosen music list) are stored only on the device, in `audio.cfg` (with a local backup copy, `audio.cfg.bak`). They are not part of a world and are never sent.

Both options can be turned off at any time; after that no new upload starts, though one already under way may still finish. Uninstalling the game deletes all local data. Uploaded data cannot be linked to a person; to have it deleted, open an [issue on GitHub](https://github.com/radimdvorak/vlacky/issues) (no personal details) with the approximate date and game version.
