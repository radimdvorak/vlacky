# Modely s přepínáním LOD: telefon

Navazuje na [LOD na tabletu](3d-model-lod-tablet.md). Jen návrhový experiment (profil `model_lod_tune`), modely nejsou v běžné hře. 2026-11-12, Moto G73 přes Tailscale, viewport 2000 × 900 (faktor 1,25), pojistka vypnutá, skutečně jedoucí doprava, dva průchody každé varianty (obrácené pořadí). Limit P95 ≤ 33,3 ms. `near` = nadhled ze vzdálenosti 20, `cab` = kabina lokomotivy, `driver` = řidič auta.

## Výsledky (P95 ms; současné modely → LOD)

| Pohled | `regular`, prahy tabletu 100 / 25 px | `stress`, prahy tabletu | `regular`, prahy telefonu 160 / 40 px |
| --- | --- | --- | --- |
| `near` | 31,0 / 32,7 → **37,6 / 37,9** | 32,1 / 31,9 → **38,7 / 39,5** | 31,0 / 31,3 → **35,1 / 35,5** |
| `cab` | 21,8 / 21,5 → **34,6 / 33,6** | 23,0 / 22,5 → **33,8 / 33,9** | 21,6 / 21,7 → 30,1 / 32,2 |
| `driver` | 28,2 / 26,7 → 31,9 / 31,5 | 28,2 / 25,8 → 32,0 / 31,7 | 27,8 / 27,1 → 30,3 / 30,1 |

Průměr: LOD přidává asi 3–4 ms (`near` 26,9 → 29,8–32,6 ms, `cab` 17,4 → 19,5–21,8 ms); vykreslovací volání +8 až +18; ojedinělé snímky 51–67 ms.

## Závěr

- **Prahy z tabletu pro telefon nestačí:** `near` překračuje limit o 4–6 ms a `cab` o 0,3–1,3 ms. Telefon je nejmenší rezervou právě v blízkém nadhledu, kde už současné modely stojí 31–32 ms (meadow detaily při přiblížení).
- **Přísnější prahy** (LOD 0 až nad 160 px, LOD 1 nad 40 px; politika `logical-px-v3-phone` v `experiments/view3d/model_cost.gd`) pomohly: `cab` a `driver` pod limitem (30,1–32,2 ms), `near` stále o 1,8–2,2 ms nad (35,1 a 35,5 ms), při základu 31 ms.
- **Doporučení:** do hry LOD s detailním LOD 0 na telefonu nepřenášet. Možné cesty: LOD 0 jen v kabině a při jízdě autem, nikoli v nadhledu; nebo vypnout další drobnosti v blízkém nadhledu, aby vznikla rezerva; nebo ostřejší prahy (LOD 0 nad 220 px). Telefon i tablet mají v blízkém nadhledu a řidiči rezervu jen jednotky ms.
- **Neověřeno:** `stress` s prahy telefonu, přechody LOD při pohybu (ověřovány jen statické pohledy), delší hraní.

## Cena blízkého nadhledu na telefonu (2026-11-12, profil `near`)

Moto G73, `regular`, nadhled ze vzdálenosti 20 (2000 × 900), současné modely, P95 / průměr ms, pojistka vypnutá:

| Varianta | P95 | Průměr |
| --- | --- | --- |
| Základ (dva běhy) | 31,1 / 30,5 | 27,0 / 26,9 |
| Bez louky | 30,1 | 25,7 |
| Pevný dosah drobností (24 místo podle zoomu) | 30,1 | 26,6 |
| **Bez slunečního stínu** | **20,1** | **16,8** |
| Kmeny a keře bez stínu (`lite_casters`) | 31,1 | 27,2 |
| Kratší dosah stínu 30 místo 45 | 32,9 | 28,1 |

- **Stín tvoří ~10 ms** blízkého nadhledu; louka a dosah drobností dohromady ~1 ms. Z levných úprav stínu nepomohla žádná: kmeny bez stínu a kratší dosah ne (kratší dosah je dokonce horší).
- První pokus o jemnost filtrování stínu (tvrdý a velmi měkký) byl zkreslený: před každým případem jsem vracel hodnotu z nastavení projektu, která se liší od skutečné za běhu a základ zpomalila o ~4 ms. Nepoužívat; filtrování se zatím nezměřilo spolehlivě.
- **Závěr:** základ 30,5 ms je pod limitem 33,3 ms s rezervou ~3 ms. Rezervu pro detailní LOD by dalo jen omezení stínu (např. stín jen pro části kolem ohniska); to je samostatný pokus s vizuálním kompromisem, proto zatím nezavedeno.
