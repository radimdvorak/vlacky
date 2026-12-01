# PC pokus s lampami

Srovnávací scéna nad běžnou 2D simulací a sdíleným 3D rendererem. Lampy jsou také v běžné hře v nabídce Stavby; tato pomocná scéna neukládá do hráčova kolejiště. Všechny snímky a logy patří do systémového temp. Engine předávej jako v hlavním README přes `GODOT_CONSOLE` nebo `-Godot`.

```powershell
.\tools\lamps-pc.ps1 -Mode Play -Godot $env:GODOT_CONSOLE
.\tools\lamps-pc.ps1 -Mode Benchmark -Fixture stress -Godot $env:GODOT_CONSOLE
.\tools\lamps-pc.ps1 -Mode Benchmark -Fixture regular -Godot $env:GODOT_CONSOLE
.\tools\lamps-pc.ps1 -Mode Capture -Godot $env:GODOT_CONSOLE
```

## Ruční prohlídka

V nadhledu zapni „Tažení lamp / kamera“ a táhni levým tlačítkem po silnici. Náhled přibývá po 120 jednotkách délky trasy; stranu určuje začátek tahu. Puštění vytvoří řadu a Zpět ji odstraní jedním krokem. Tlačítka 0/20/80 předvedou rozložení po světě, Záře / +2 / +4 mění místní světla. Horní herní ovládání přepíná kabiny, nadhled a prostředí. Pro pohodlí ručního pokusu je strop 60 FPS; měření ho vypíná.

Tažení zatím zůstává na jedné vybrané silniční křivce. Přechod mezi větvemi křižovatky, finální kolize, nástroje pro jednotlivou lampu, Znovu a ukládání jsou součástí budoucího herního zapojení. Vyvýšené trasy se při rozmísťování v tomto pokusu vynechávají; povrchy mostů a náspů nejsou hotové. Presety obsahují lampy u silnic i u kolejí.

## Měření

0 lamp a 20/80 lamp s úspornou září, dvěma nebo čtyřmi skutečnými světly. Vždy stejný výchozí JSON a běžný provoz, 1,5 s zahřátí při pauze a 4 s jízdy; druhé opakování obrací pořadí variant. Kabina vlaku, řidič a blízký nadhled, celkem 42 případů pro každý svět. VSync a strop FPS jsou vypnuté, rozlišení je pevné 1280 × 720 s 2× MSAA, FPS pojistka vypnutá, večer bez mlhy. Výstup kontroluje skutečně ujetou vzdálenost a uvádí počet aktivních světel, nikoli jen jejich povolený limit. P95, průměr a maximum jsou celé snímky; není to izolovaný čas GPU.

Lampy sdílejí modely a prostorové dávky, nemají další živé stíny. Záře na zemi používá malou hloubkově testovanou přičítací plochu; sama neosvětluje vozidla. Skutečné reflektory jsou omezené na 2/4 bez stínů, mají omezený dosah a při změně výběru zhasínají a rozsvěcejí se. V nadhledu se výběr řídí bodem zájmu na zemi, v kabině pozicí kamery. Samotné přepnutí večera nepřestavuje modely.

`Capture` porovnává zastavený stejný svět v různých úrovních svícení a všech obdobích, včetně zimních čepic lamp a mapové ilustrace. Mapa je pouze náhled vzhledu, není předmětem tohoto měření FPS. Automatické obnovení lamp po libovolném přestavění světa, vzdálenostní LOD drobností, zakrytí světla zdmi a maskování skvrn na složitých površích je ještě potřeba dořešit před integrací.

Krátká technická kontrola: `-Mode Smoke`. Výpočet řady ověří `godot --headless --path . --script res://experiments/lamps/checks.gd`; skutečné tažení myší a jedno Zpět ověří grafický `pc.gd -- --play-smoke --output=<temp>`.

[Výsledek a omezení PC měření](../../work/lamps-pc.md).

## Předpočítané světlo a LOD (PC i telefon)

Přepínač `-Hybrid` vybírá nový srovnávací pokus: bez lamp, 80 lamp s původní dekorativní září, čtyři původní živá světla, předpočítané povrchy a hybrid. Hybrid má předpočítané osvětlení statické vozovky, země a pevných modelů; živé reflektory osvětlují pouze pohyblivé objekty. Z výšky nad zemí a s hysterezí volí 4 / 2 / 0 reflektorů. Přepnutí den/večer mění intenzitu bez opakování výpočtu. Jde o přibližné osvětlení bez stínů od lamp a odrazů, nikoli o LightmapGI. Stromy v MultiMesh a průhledné povrchy předpočítané světlo zatím nepřebírají. Změna řady přepočítává celou cache, nikoli pouze dotčenou oblast.

```powershell
.\tools\lamps-pc.ps1 -Hybrid -Mode Benchmark -Fixture stress -Godot $env:GODOT_CONSOLE
.\tools\lamps-pc.ps1 -Hybrid -Mode Capture -Fixture stress -Godot $env:GODOT_CONSOLE
.\tools\experiment-3d-android.ps1 -Profile lamps -Fixture stress -Device '<adresa:port>' -KeepInstalled -TimeoutSeconds 600 -Godot $env:GODOT_CONSOLE
# Další běh stejného APK: přidej -Apk <předchozí.apk> -ReuseInstalled.
```

Pět variant × čtyři pohledy (vlak, auto, blízký a vzdálený nadhled) × dvě obrácená pořadí = 40 případů. PC měří 4 s, telefon 6 s skutečného provozu po 1,5 s zahřátí. Výpočet cache a snímky pro vizuální porovnání leží mimo zamýšlený měřený interval. Telefon používá běžné materiály a rozlišení experimentu s vypnutou FPS pojistkou; skutečný viewport a MSAA jsou v každém záznamu. PC používá 1280 × 720 / 2× MSAA. Během každého snímku se kontroluje viditelnost statické vrstvy, na konci skutečně ujetá vzdálenost všech skupin i zvoleného vozidla. Samotný počet FPS není kontrolou správného vzhledu.

Cílená grafická kontrola: `godot --path . --script res://experiments/lamps/pc.gd -- --hybrid-checks --output=<temp>`. Ověřuje přechody 4/2/0, den/večer bez nové přípravy, masky statických a pohyblivých objektů, zachování uloženého světa a vrácení původních modelů po vypnutí pokusu. Výsledky: `work/lamps-hybrid.md`.

Skutečnou herní podobu ve všech obdobích zachytí grafický `game_capture.gd -- --output=<temp>` (samostatný vstup přes `--script res://experiments/lamps/game_capture.gd`). Používá běžné menu a sdílené ukládané objekty, nikoli světelný preset.
