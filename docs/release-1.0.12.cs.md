# Redoubt Raid Tool 1.0.12 – Active Loot Session

21. 12. 2026 · WoW Forever · Season 2 pokračuje. Body a historie zůstávají zachované.

## Co uvidíš při bidování

- Vlevo zůstává ikona, název a celý herní tooltip. Tooltip je vystředěný vodorovně i svisle v rámci celého panelu. Pokud je příliš dlouhý, zmenší se tak, aby nezasahoval do záhlaví.
- Osobní cenu vidíš už před kliknutím přímo na tlačítkách **Main Spec** a **Offspec**. Například u stejného luku může Warrior vidět **Main Spec (20 GP)** a **Offspec (5 GP)**, zatímco Hunter vidí **Main Spec (200 GP)** a **Offspec (50 GP)**. Zobrazí se i nulová cena.
- Z levého panelu zmizely oba samostatné cenové panely, zdroj, jméno vyhlašovatele, datum a čas. V tabulce zájemců zůstaly čtyři sloupce **Character**, **Main**, **Bid** a **Priority**. Označení **Winner** má vyhrazené místo vedle priority.
- Po uzavření nabídek se vedle vybraného příjemce dál zobrazuje jeho cena. GP se připíšou až po **Confirm award**. Pravidla pro řazení, oprávnění a podrobnosti v **Award History** zůstávají stejná.

## Ověření

Testy proběhly v Lua se simulovaným WoW API.

- `texlua tests/raid20.lua release111` ověřil pět loot sessions, 20 raiderů a tři pozorovatele. Test zahrnul změny velikosti tooltipu, dva různé předměty, přepínání mezi nabídkami, ceny pro dvě třídy, 17 zájemců najednou, výběr jiného příjemce, Confirm, Undo, Guild Bank, Disenchant, Cancel a archiv.
- `texlua tests/raid20.lua ui96` ověřil popisky tlačítek včetně 0 a 100 000 000 GP, rozložení sloupců a prostor pro Winner. `texlua tests/session-costs111.lua` ověřil také 18 tokenů T1 pro devět tříd a nabídky bez ceny OS.
- Prošly také scénáře `normal`, `parallel`, `faults`, `release98`, `release100` až `release103` a `release105` až `release109`. Ve smíšené skupině proběhl test se starší verzí 1.0.11 u Master Lootera i u běžného člena. Po přechodu na 1.0.12 souhlasily EP, GP, docházka a historie.
- Všech 81 souborů v instalačním ZIPu odpovídá zdrojům. Po rozbalení prošla kontrola syntaxe 54 souborů Lua a testy `release111`, `ui96` a `session-costs111.lua`.

V živém klientu zbývá ověřit vykreslení textu a tooltipu při různém měřítku UI a s dalšími addony.
