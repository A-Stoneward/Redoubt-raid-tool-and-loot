# Redoubt Raid Tool 1.0.6

Season 2 pokračuje. Nahraďte složku RedoubtRaidTool v Interface/AddOns, ponechte SavedVariables. Formát přenosu a ID záznamů se nemění.

## Synchronizace a start

- Příjemce zpracuje běžné změny podle pořadí transakcí. Aktualizuje dotčené hráče, raid, dropy a loot session. Příjem více zpráv najednou sám o sobě nevyvolá kopii a kontrolu celé historie.
- Změny nastavení, rozhodnutí o profilech a Decay používají stejná pravidla jako úplný přepočet. Decay zachovává seznam účtů původního zápisu a minimum 50 GP. Starší body přijaté později se započtou před ním.
- Login a Full sync rozpoznají navazující záznamy. Při opravách a mezerách se rekonstrukce odkládá do závěrečného porovnání nebo přerušení přenosu. Nezařaditelné záznamy se uchovají, nezávislé změny se mohou uplatnit i přes mezeru.
- Náročný přepočet, kopírování a validace jsou rozdělené mezi snímky. Neaktuální rozpracovaný výsledek se zahodí. Po chybě se zpracování neopakuje po 0,15 s. Stejné varování o překročení času se slučuje i při změně čísla řádku.
- Po čistém odhlášení z této verze může addon obnovit přesná čísla z lokálních dat bez opakovaného výpočtu ID. Při migraci nebo chybě cache zůstává kontrola zachovaná. Verify local history nadále ověří každý originál.

## Diagnostika

Settings → Client info: startup cached/replay měří dobu zpřístupnění lokálních dat včetně čekání mezi snímky. Čas síťového login syncu je samostatný. Background sync počítá protistrany, ne počet zpráv. Newer znamená, že mi něco chybí, older že něco chybí protistraně, diverged že každá strana má něco navíc. Unknown znamená, že ze zprávy směr nelze určit.

Settings → Sync debug → Copy debug report: Projection rozlišuje přírůstkové zpracování a úplný přepočet, u něj uvádí důvod, počet záznamů a čas. Při chybě uvádí fázi, zkrácené ID, typ, velikost fronty, pokus a čas kroku. Údaje o jednotlivých hráčích jsou v Background sync.

## Buff Check a Nythus

- Buff Check zohledňuje přítomné postavy podle classy i bez addonu. Bez druida, mága, priesta nebo paladina nevyžaduje jejich buffy. Jeden paladin znamená jeden vhodný blessing, dva a více Kings i odpovídající Might/Wisdom. Výjimky pro specializace i osobní consumables zůstávají.
- V Hyjal Summit / Mount Hyjal se u Nythuse evidují epic a legendary předměty z truhly. ML může zahájit bidování z Dropu. U truhly bez jména se využije GUID herního objektu a čas zabití či potvrzení do 180 sekund. Dvě stejné kopie se počítají zvlášť, opakované otevření počet nenásobí. Skutečné GUID a chování truhly na Forever je třeba ověřit ve hře.

## Ověření

Lokální simulace v Lua, nikoli živý WoW klient. Z kořene repozitáře:

- texlua tests/raid20.lua delta106: celý raid, 20 účastníků + tři členové guildy mimo raid, shoda s úplným přepočtem na všech klientech bez jediné úplné rekonstrukce v průběhu raidu.
- texlua tests/raid20.lua release106: 1 159 událostí, společný příjem startu, checkpointu a přestávky, duplicity, přerušení, opožděné body před Decayem, obnova desetinných hodnot, složení raidu, truhla, diagnostika.
- texlua tests/transfer500.lua concurrent a restart: 500 záznamů při souběžné živé změně a při přerušení přenosu. Kontrola původních záznamů, GP a konečného otisku.
- Další scénáře tests/raid20.lua: parallel, faults, login85, both, repair85, replay96, wipe, release98, release100, release102, release103, release105, ui96, startup103.
