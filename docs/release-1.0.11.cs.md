# Redoubt Raid Tool 1.0.11 – Active Loot Session a Consumes

21. 12. 2026 · WoW Forever · Season 2 pokračuje se zachováním bodů a historie.

## Active Loot Session

- Okno využívá celou šířku záložky Raid. Vlevo zůstává ikona, název podle kvality, samostatný herní tooltip, tvoje ceny MS a OS, zdroj a autor vyhlášení. Na ostatních raidových záložkách zůstávají Raid Control, Boss Progress a Attendance.
- Vpravo vidíš odpočet, počty MS a OS, tabulku zájemců a vlastní bid s cenou. Tlačítka **Main Spec**, **Offspec** a **Withdraw bid** posílají do skupiny `+`, `os` a `-`. Pořadí bidů se nemění.
- Po uzavření vidíš vybranou postavu, maina, typ bidu a cenu pro příjemce. Master Looter může kliknout na jiný řádek nebo použít **Other raider…**. Výběr se zvýrazní bez hlášky o výhře a bez zápisu do historie.
- Až **Confirm award** připíše GP a oznámí vítěze. **Undo GP** vyžaduje důvod a vrátí body. Fyzicky předaný předmět zůstane příjemci. Pokud se nikdo nepřihlásil, může oprávněný Master Looter zvolit **Guild Bank** nebo **Disenchant**.
- Pro zobrazení konkrétní varianty předmětu a aktualizací ručně změněného příjemce u ostatních hráčů doporučujeme verzi 1.0.11 také u Master Lootera.

## Consumes

- Nabídky **Class** a **Specialization** mají řádky 216 × 40 se stejnou velikostí písma a polohou ikon jako výběrové pole. Počet řádků se přizpůsobí třídě.
- V přehledu jsou vždy všechny požadavky specializace. Zmizely přepínače **Needs restock** a **All requirements**, nadpis **View**, nákupní seznam a odhad po doplnění zásob.
- Zůstávají počty v batohu, chybějící množství, alternativy, oblíbené položky a upozornění na buffy. V **Accepted items** se nyní vejde sedm možností najednou.

## Ověření

V simulaci Lua s náhradami WoW API prošly následující scénáře.

- `texlua tests/raid20.lua release111` s 20 raidery a 3 pozorovateli. Pět session, 17 současných zájemců, posun seznamu, druhý tooltip, 35řádkový tooltip při změně velikosti, rozdílné ceny stejné zbraně pro Warriora a Huntera, ruční změna příjemce na obou klientech, jediný příděl a oznámení, Undo, archiv, předání do banky, disenchant a zrušení.
- `texlua tests/session-costs111.lua` pro 18 tokenů T1 a 9 tříd, ceny 0 GP, historické nabídky bez OS a odlišné GUID.
- `texlua tests/raid20.lua ui96` a `release109` pro obě nabídky, 28 specializací ve 2 raidech, oblíbené položky, změnu zásob a opakované bidování.
- Další běhy `tests/raid20.lua` s parametry `normal`, `parallel`, `faults`, `release98`, `release100`, `release101`, `release102`, `release103`, `release105`, `release106`, `release107` a `release108`. Ověřeny i smíšené skupiny se starším klientem 1.0.10 v roli Master Lootera i běžného člena.
- Instalační ZIP obsahuje 81 souborů odpovídajících zdrojům. Všech 54 Lua souborů z TOC prošlo kompilací. Scénáře `release111` a `ui96` prošly také po rozbalení ZIPu.

V živém klientu zbývá vizuálně zkontrolovat tooltip a nabídky při různých nastaveních měřítka a s dalšími UI addony.
