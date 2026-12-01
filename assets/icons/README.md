# Ikony rozhraní

```text
assets/icons/
  custom/       vlastní SVG používané ve hře
    train.svg   parní lokomotiva
    wagon.svg   osobní vagon
  tabler/       převzatá sada, vlastní README a licence MIT
```

Společný katalog a vykreslování: `scripts/ui/icons.gd`. Herní miniatury
postaviček, krajiny, stanic a domků zůstávají kreslené jejich vlastními skripty.

## Přidání další ikony

1. Vlastní vektor dej do `custom/`, novou převzatou sadu do samostatné složky
   s její licencí a původem. Název souboru anglicky, malými písmeny a s pomlčkami.
2. SVG má mít průhledné pozadí, platný `viewBox` a konkrétní bílou barvu
   `#ffffff` pro tahy i případné výplně. Při kreslení se tónuje podle vzhledu UI.
   Nepoužívej vložené bitmapy, externí odkazy, fonty, CSS ani skripty.
3. Výchozí šířku a výšku nastav podle poměru stran, přibližně 96–192 px.
   Godot SVG při importu rasterizuje; tato velikost stačí pro zdejší ovládací
   ikony. Pro výrazně větší použití zvyš velikost importu, místo přidávání PNG.
4. Přidej jeden `preload` pod stabilním významovým klíčem do `TEXTURES`
   v `scripts/ui/icons.gd`. Tlačítka odkazují na klíč, nikoli na soubor přímo.
   Obdélník pro kreslení má zachovat poměr stran SVG.
5. Otevři projekt v Godotu, přidej vzniklý soubor `.svg.import` do Gitu
   a ověř skutečný render ve světlém/tmavém vzhledu a v úzkém okně.

Pracovní předlohy do repozitáře nepřidávej, pokud nejsou vlastní; licence Tableru (MIT) platí jen pro soubory v `tabler/`.

## Původ ikon vláčku a vagonu

`custom/train.svg` a `custom/wagon.svg` jsou ručně překreslené do upravitelných cest, oblouků, obdélníků a kruhů podle dvou obrázků vytvořených generativním nástrojem OpenAI (listopad 2026; metadata C2PA to dokládají). Původní PNG předlohy do repozitáře nepatří, hra je nepoužívá. SVG jsou součástí projektu pod licencí MIT, ostatní ikony pocházejí z Tableru (MIT).
