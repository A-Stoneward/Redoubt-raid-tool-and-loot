# Redoubt Raid Tool 1.0.9

[Instalační ZIP](https://github.com/A-Stoneward/Redoubt-raid-tool-and-loot/releases/download/v1.0.9/RedoubtRaidTool-1.0.9-Forever.zip) · WoW Forever · Season 2 · 21. 12. 2026

Nahraďte složku `RedoubtRaidTool` v `Interface/AddOns`. Ponechte historii a SavedVariables. Pro opakované bidování aktualizujte ML i ostatní hráče na 1.0.9. Starší klienti neumí skrýt nahrazenou session a mohou ukazovat původní příděl se stornem. Nová sezóna nezačíná.

## Použití

- **Active Loot Session:** ML při aktivním raidu stiskne **Shift + Ctrl + levé tlačítko** na konkrétní kopii v batohu. Zkratka funguje během bidování, po uzavření i po potvrzení, pokud má ML stejný kus stále v batohu. Nejdřív ukončete případný trade. Identita se ověřuje podle GUID. Zdroj dropu zůstává stejný, čas běží od začátku, zájemci a výběr se vynulují. Jiná probíhající aukce se nepřepíše.
- Rozpracované nabídky jsou dočasným stavem skupiny. V guild historii, Award History a exportu zůstane pouze poslední výsledek. Již potvrzené GP se při novém vyvolání vrátí. Pro dorovnání offline klientů zůstává v interním synchronizačním deníku původní potvrzená transakce a oprava. Nepotvrzená bidování ani jejich nahrazení se do něj nezapisují.
- **Raid leader:** červené upozornění `WARNING: MISSING MAIN!` uvádí členy vlastní guildy v aktuálním raidu bez potvrzeného maina. Neověřené členství a hosté se vynechávají. Upozornění nekryje varování Master Loot a zmizí po opravě nebo předání vedení.
- **Consumes** při otevření předvolí vlastní class a specializaci. V All requirements kliknutím zobrazíte alternativy a počty v batohu. Needs restock navrhne společný nákup pro překrývající se účinky. Počty se při změnách v batohu obnoví. Neznámé množství se nepočítá jako nula. Dole jsou ovládací prvky Raid alerts.
- **Full history sync** při kompletním rosteru skončí s hledáním po poslední odpovědi. Známou verzi v rámci přihlášení nezjišťuje podruhé, při chybějící odpovědi si ověří otisk. Po individuálních dotazech čeká na opozdilce 1,5 s místo 4 s. Probíhající přenos rozdílů pokračuje.
- **Main sync:** officer s úplným rosterem a čitelnými Officer Notes nemusí hledat zdroj. Člen s nabídkou od běžného hráče čeká na officera nejvýše 2,5 s. Při rozdílu stáhne od jednoho partnera komprimovaný adresář. Až po kontrole všech částí a celého otisku přijme novější revize včetně vymazání identity. Starší partneři dál používají původní přenos.

## Měření v simulaci

120 FPS, RTT 100 ms. 1 500 raidových řádků v devíti raidech, 40 mimo raid v šesti skupinách a jeden decay. Main sync: 150 postav, výchozích 87 potvrzených vazeb. Časy představují samotné synchronizace, nikoli délku načítací obrazovky WoW.

| Scénář | 1.0.8 | 1.0.9 |
|---|---:|---:|
| Full sync, 1 až 40 odpovědí, všichni online se shodují | 7,50 s | 0,42 s |
| Full sync, 10 odpovědí a 10 bez reakce | 11,25 s | 8,75 s |
| Full sync, 10 odpovědí a 30 bez reakce | 19,58 s | 17,08 s |
| Main sync, shodný adresář od officera | 0,33 s | 0,33 s |
| Main sync, jedna změna | 6,38 s / 61 paketů | 2,00 s / 12 paketů |
| Prázdný adresář, zdrojem officer | 3,50 s / 32 paketů | 1,68 s / 11 paketů |
| Prázdný adresář, zdrojem řádný člen | 13,53 s | 3,92 s |

Počet paketů je na příjmu. Zahrnuje vyjednání přenosu. V testu s úplnými vlastními Officer Notes nepoužil 1.0.9 žádný paket adresáře. Čas a objem závisí na skutečném obsahu, odezvě a provozu v klientovi.

[Full sync CSV](../benchmarks/1.0.9-fullsync.csv) · [Main sync CSV](../benchmarks/1.0.9-mains.csv)

## Ověření

Simulace načítá kód addonu a nahrazuje WoW API, čas a dopravu zpráv. Zahrnuje 20 raiderů a tři pozorovatele, ztracené a opožděné zprávy, dvě fyzické kopie, nové vyvolání po potvrzení GP, samostatnou úpravu GP původního příjemce, export, reload, prázdnou databázi, dva souběžné raidy, převzetí ML a dvě guildy v jednom raidu. Nákupní plán se ověřil pro 28 specializací ve dvou raidech včetně příkladu Protection Warrior 9/13 → 13/13. Grafické rozložení a skutečné chování zkratky ve WoW Forever je potřeba ověřit ve hře.

Z kořene repozitáře, s rozbalenými 1.0.6 pro zdrojový vzorek a 1.0.8 pro porovnání:

```sh
texlua tests/raid20.lua release109
texlua tests/raid20.lua release108
texlua tests/raid20.lua parallel
texlua tests/raid20.lua faults
texlua tests/raid20.lua both
texlua tests/raid20.lua ui96
RRT_SEED=/path/to/106/RedoubtRaidTool texlua tests/fullsync108.lua /path/to/108/RedoubtRaidTool RedoubtRaidTool
RRT_SEED=/path/to/106/RedoubtRaidTool texlua tests/mains109.lua /path/to/108/RedoubtRaidTool
RRT_SEED=/path/to/106/RedoubtRaidTool texlua tests/mains109.lua
```
