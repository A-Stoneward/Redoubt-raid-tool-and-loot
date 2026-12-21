# Redoubt Raid Tool 1.0.10 – Consumes

21. 12. 2026 · WoW Forever

- Nabídky **Class** a **Specialization** se otevírají přímo pod příslušným tlačítkem.
- Vpravo v **Accepted items** klikni na oblíbenou položku. Dalším kliknutím ji odznačíš. Výběr se ukládá pro danou postavu a požadavek. Zobrazí se v přehledu, v detailu a při upozornění na chybějící buff. Pokud je vybraný item v daném raidu nebo specializaci nepovolený, použije se platná alternativa.
- Například oblíbené **Juju Might** neruší platnost obou Firewater. Při shodném pokrytí v nákupním seznamu dostane přednost oblíbený item. Pokud lze jedním nákupem pokrýt dva chybějící efekty, zůstává výhodnější společná možnost.
- **HP5:** počítá se Troll's Blood Elixir (3826). Major Troll's Blood Elixir (20004) se už pro HP5 nepočítá.
- **Hunter:** Beast Mastery, Marksmanship i Survival mohou použít také Flask of Distilled Wisdom (13511).

## Ověření

Simulace Lua s náhradami WoW API, bez grafického vykreslení herního klienta:

- `texlua tests/raid20.lua ui96`: ukotvení a ovládání obou nabídek, klikání na položky včetně dvou Firewater se stejnou aurou, ikona upozornění, uznání alternativy, zrušení volby, obnova z uloženého nastavení, oddělení postav, omezení flasky na konkrétní raid, HP5 a všechny tři specializace Huntera.
- `texlua tests/raid20.lua release109`: nákupní seznam a zásoby pro 28 specializací ve dvou raidech, doplnění zásob z 9/13 na 13/13, ověření opakovaného bidování.
- `texlua tests/raid20.lua release98`: pravidla pro elixíry a zbraně, kontrola dropu a přidělení lootu.
