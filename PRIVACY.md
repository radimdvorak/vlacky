# Ochrana soukromí

**Česky** | [English](#english)

Vláčky jsou hra pro děti. Nemají účty, reklamy ani analytiku a nesbírají jméno, e-mail, polohu, fotografie ani kontakty. Postavený svět a nastavení zůstávají v zařízení.

Hra se k internetu připojuje jen ve třech případech. Dva z nich jsou ve výchozím stavu **vypnuté** a zapnout je může jen dospělý v nabídce ☰ → *Pro rodiče* podržením tlačítka.

## 1. Kontrola aktualizací (zapnutá)

Hra krátce po spuštění, při návratu do hry a během hraní nejvýše jednou za šest hodin stáhne malý soubor s číslem nejnovější verze z GitHubu (`github.com/radimdvorak/vlacky-releases`). Nic o hráči ani o světě neposílá. GitHub při tom jako každý web vidí IP adresu zařízení; řídí se [zásadami GitHubu](https://docs.github.com/site-policy/privacy-policies/github-general-privacy-statement). Stažení a instalaci nové verze vždy potvrzuje uživatel.

## 2. Hlášení chyb (vypnuté)

Po zapnutí hra při pádu nebo chybě pošle technickou zprávu službě [Sentry](https://sentry.io/privacy/) (data uložená v EU, region DE). Zpráva obsahuje:

- popis chyby a místo v programu,
- verzi hry, typ zařízení, operační systém a grafickou kartu,
- počty objektů ve světě a stav 3D kamery,
- omezený seznam posledních akcí ve hře,
- náhodné číslo instalace, které si v zařízení vytvoří součást Sentry (neříká, o koho jde, ale spojí hlášení ze stejné instalace),
- pokud se od spuštění hry založil nový vytvořený svět: číslo, ze kterého vznikl, jeho druh (náhodná krajina, Vesnička, Městečko nebo U vody) a případně číslo varianty, když se liší od čísla, ze kterého vznikl.

Hra do zprávy nepřidává uložený svět, screenshoty, logy, jméno ani jiné osobní údaje.

**Pozor u Linuxu:** při pádu celé hry se posílá také výpis části její paměti (minidump), který může obsahovat hodnoty proměnných prostředí. Hlášení chyb se v Linuxu proto zapne jen v čistém prostředí připraveném spouštěčem `./Vlacky.sh`; běžné přímé spuštění `./Vlacky.x86_64` hlášení chyb nezapne, takže celé prostředí shellu se nikdy neodešle. `./Vlacky.sh` předává jen minimální systémové proměnné potřebné pro obraz, zvuk, jazyk, cesty a grafiku a ostatní proměnné shellu (například typická hesla a přístupové klíče) zahodí. Hodnoty předaných proměnných (`HOME`, `PATH`, `LD_LIBRARY_PATH`, `DBUS_SESSION_BUS_ADDRESS` a podobně) se ale předávají beze změny a ve výpisu se mohou objevit – nedávejte do nich citlivé údaje. Včetně domácí složky (`HOME`, může obsahovat uživatelské jméno), cest k souborům hry a čísla instalace Sentry (`device_unique_identifier`). Pokud to nechceš, nech hlášení chyb v Linuxu vypnuté.

IP adresu a údaje o uživateli Sentry podle nastavení projektu odstraňuje. Zprávy slouží jen k opravě chyb a čte je jen autor hry.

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
- Odeslané světy ani hlášení chyb neobsahují údaj, podle kterého bychom je přiřadili konkrétnímu člověku (výjimkou může být výše popsaný obsah hlášení z Linuxu). Pokud si přeješ jejich smazání, napiš přes [issue na GitHubu](https://github.com/radimdvorak/vlacky/issues) (bez osobních údajů) přibližné datum a verzi hry; odeslaná data z toho období smažeme.

Změny těchto zásad budou uvedené v [novinkách](CHANGELOG.md).

---

## English

*Vláčky* is a game for children. It has no accounts, ads or analytics, and it does not collect names, e-mail addresses, location, photos or contacts. The world you build and your settings stay on the device.

The game connects to the internet in only three cases. Two of them are **off by default**, and only an adult can turn them on in ☰ → *Pro rodiče* (For parents) by holding the button.

### 1. Update check (on)

Shortly after start, on returning to the game and at most once every six hours during play, the game downloads a small file with the latest version number from GitHub (`github.com/radimdvorak/vlacky-releases`). It sends nothing about the player or the world. As with any website, GitHub sees the device's IP address; the [GitHub privacy statement](https://docs.github.com/site-policy/privacy-policies/github-general-privacy-statement) applies. Downloading and installing a new version is always confirmed by the user.

### 2. Crash reports (off)

When turned on, after a crash or an error the game sends a technical report to [Sentry](https://sentry.io/privacy/) (data stored in the EU, DE region). The report contains:

- the error description and the place in the program,
- the game version, device type, operating system and graphics card,
- counts of objects in the world and the state of the 3D camera,
- a limited list of recent actions in the game,
- a random installation number that the Sentry component creates on the device (it does not say who you are, but it links reports from the same installation),
- if a new generated world was created since the game started: the number it was made from, its kind (random country, Vesnička, Městečko or U vody) and, when it differs from that number, the variant number.

The game does not add the saved world, screenshots, logs, a name or other personal data to the report.

**Note for Linux:** when the whole game crashes, a dump of part of its memory (a minidump) is sent too, and it can contain environment variable values. On Linux, crash reporting therefore activates only in the clean environment prepared by `./Vlacky.sh`; an ordinary direct launch of `./Vlacky.x86_64` leaves crash reporting inactive, so your full shell environment is never sent. `./Vlacky.sh` forwards only the minimal system variables needed for display, sound, language, paths and graphics, and drops other shell variables (such as typical passwords and access keys). The forwarded values (`HOME`, `PATH`, `LD_LIBRARY_PATH`, `DBUS_SESSION_BUS_ADDRESS` and similar) are passed unchanged and can appear in the dump, so do not put sensitive data in them. Even then, the dump can contain your home folder (`HOME`, which may contain your user name), paths of the game's files and the Sentry installation ID (`device_unique_identifier`). If you do not want this, leave crash reports off on Linux.

According to the project settings, Sentry removes the IP address and user data. The reports serve only to fix bugs and are read only by the game's author.

### 3. World sharing (off)

When turned on, on starting a new world the game sends the previous one to the game's author, so that they can find out how the game is really played and find bugs in building. Only the following is sent:

- the built world (tracks, roads, buildings, vehicles),
- the game version,
- the time of saving and the reason (new or generated world),
- a random device number that does not reveal which device it is.

The data other than the world is not encrypted. The author's server sees it in the request headers; GitHub receives the device number in the file's folder, the time and reason in the file name and the game version in the commit message. The world itself stays encrypted.

The world is **encrypted** on the device before sending; only the game's author can read it, with their private key. It is sent through the author's small server on [Cloudflare Workers](https://www.cloudflare.com/privacypolicy/). As with any website, Cloudflare sees the device's IP address; the author's server does not store or log it and uses only its one-way hash in a short-lived counter to limit flooding. The server does not decrypt the world, it only passes it on to a private repository on GitHub. It is stored there, is not shared with anyone else and is not used for advertising or profiling.

## Sound settings

Whether music is on, the volumes of music and game sounds and the chosen song list are stored only on the device, in `audio.cfg` (with a local backup copy `audio.cfg.bak`). They are not part of the world and are not sent anywhere.

## Turning off and deletion

- Crash reports and World sharing can be turned off at any time in the same menu. After turning them off the game starts no further sending; the sending of one world that is already in progress may still finish.
- Deleting the game also deletes the saved world and settings on the device.
- Sent worlds and crash reports hold nothing by which we would link them to a specific person (the Linux report content described above can be an exception). If you want them deleted, write through an [issue on GitHub](https://github.com/radimdvorak/vlacky/issues) (without personal data) with the approximate date and game version; we will delete the data sent from that period.

Changes to this policy will be stated in the [release notes](CHANGELOG.en.md).
