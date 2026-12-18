# Redoubt Raid Tool 1.0.3

Season 2 pokračuje. Při aktualizaci ponechte SavedVariables. Stačí nahradit složku RedoubtRaidTool v Interface/AddOns. Nové ceny platí pro aukce vyhlášené master looterem s verzí 1.0.3.

## Historie a start

- Po čistém odhlášení nebo /reload lze příště použít uložené výsledky. První start po aktualizaci počítá historii znovu. Při nesouladu profilu, sezóny, formátu, kontrolního součtu, otisku nebo nedokončené obnově zůstává úplný přepočet. Kontrola příchozích transakcí i ochrana citlivých čísel zůstávají zapnuté.
- Settings → Client info ukazuje startup: cached nebo replay a čas poslední fáze lokálního načtení. Čas nezahrnuje síťový přenos ani předchozí čekání na guildu. Verify local history po úspěšné kontrole obnoví výsledky z původních záznamů. Login sync se po /reload nespouští.
- Decay odděluje skupiny Outside raids, i když mají události stejný čas. Starší historie se zobrazí v novém členění bez přepisování záznamů.

## Loot a účty

- Hunter: slotový faktor 0,2 pro jednoruční a obouruční zbraně včetně skutečné zbraně do druhé ruky. Při výchozím nastavení stojí epická zbraň ilvl 100 pro huntera 20 GP MS / 5 GP OS. Ranged, štíty a držené předměty mají dosavadní pravidla. Vyhlášené aukce si zachovávají ceny.
- Tooltip předmětu zobrazuje ceny pro aktuální classu. U aukcí mají přednost vyhlášené ceny, v Award History a u předání skutečná částka.
- Guild → Show all accounts: přesné ID v tooltipu, hledání, upozornění na shodu jmen a filtr Unlinked only. Chybějící vazba nemusí znamenat odchod z guildy.
- Změna velikosti písmen v Officer Note může upravit zobrazené jméno bez změny ID. Při shodě více účtů rozhodne u ručního zápisu jediná potvrzená vazba na aktuální guildu. Při nejasnosti addon místo zápisu ukáže kandidáty. Undo používá přesné ID z ocenění. Účty se automaticky neslučují.

## Ověření

V Lua simulaci (20 raiderů a tři pozorovatelé mimo raid) prošly přenosy se ztrátou i opakováním zpráv, dvě souběžné skupiny, obnova historie, ceny a priorita MS/OS, kolize identit, opožděný zápis před Decay a ruční audit. Kontrola UI používá náhrady herního API, nikoli vykreslení ve WoW.

Na stejných 10 000 řádcích / 10 004 transakcích (raid, loot a převážně ruční změny; medián tří startů, včetně načtení modulů simulátoru): 1.0.2 1 300 ms, 1.0.3 s přepočtem 1 245 ms, 1.0.3 s uloženým stavem 232 ms. Všechny výsledky měly shodné body, řádky historie, raid, loot a fingerprint. Doba startu ve hře se může lišit.

Příkazy z kořene repozitáře:
- texlua tests/raid20.lua release103
- RRT_PREVIOUS=../redoubt-1.0.2/RedoubtRaidTool texlua tests/raid20.lua startup103
- texlua tests/raid20.lua faults
- texlua tests/raid20.lua parallel
- texlua tests/raid20.lua ui96
- RRT_PREVIOUS=../redoubt-1.0.2/RedoubtRaidTool texlua tests/raid20.lua release102
