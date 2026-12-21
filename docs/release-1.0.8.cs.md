# Redoubt Raid Tool 1.0.8

[Instalační ZIP](https://github.com/A-Stoneward/Redoubt-raid-tool-and-loot/releases/download/v1.0.8/RedoubtRaidTool-1.0.8-Forever.zip) · WoW Forever · Season 2

Nahraďte složku `RedoubtRaidTool` v `Interface/AddOns`. Ponechte SavedVariables i historii. Ve smíšeném raidu aktualizujte také ostatní členy guildy: starší klienti neumějí přijímat nové směrování skupinových zpráv přes GUILD.

## Co se mění

- **Full history sync:** shodný otisk se potvrdí při přijetí odpovědi, i když probíhá přenos s někým jiným. Vyhledávání dalších členů pokračuje. U rozdílů si spouštějící klient nejprve doplní vlastní historii, po skončení hledání pak doplní ostatní. Původní shodu se starým otiskem znovu prověří. Nedokončené porovnání hlásí jako částečné.
- **Login sync:** shoda s Guild Masterem, Officerem nebo Officer Altem z místního rosteru může ihned ukončit synchronizaci. Jinak zůstává desetisekundové hledání a doplnění pouze vlastní historie od jednoho partnera.
- **Smíšené skupiny:** členství se ověřuje i před odesláním čekajících whisperů. Při neúplném rosteru se s neověřeným partnerem data nevyměňují. Skupinové zprávy o lootu a kontrolní otisky jdou ve smíšených skupinách přes GUILD, přičemž skupinová oznámení zpracovávají jen spoluhráči ze stejné skupiny. Hlášky do /r a /rw se nemění.
- **GP / Item Factors:** společný řádek Libram / Idol / Totem, výchozí faktor 0,2. Při různých původních hodnotách uvidí officer obě v nastavení a vyplní nový faktor. Do uložení se pro nové výpočty používá původní faktor Libramu. Dříve účtované GP se nepřepočítávají.

## Porovnání s 1.0.7

Simulace načetla kód obou verzí se stejnou kopií historie: 1 500 řádků v devíti raidech, 40 řádků v šesti skupinách mimo raid a jeden Decay. Dohromady 1 541 viditelných řádků, 500 transakcí, 150 postav, 87 potvrzených vazeb. Všechny databáze byly shodné. Čas běží od spuštění synchronizace, bez načítání postavy. Obě verze přenesly nula transakcí.

| Další hráči s odpovědí | Bez odpovědi | Poslední shoda 1.0.7 → 1.0.8 | Celý Full sync 1.0.7 → 1.0.8 |
|---:|---:|---:|---:|
| 1 | 0 | 0,42 → 0,10 s | 7,50 → 7,50 s |
| 5 | 0 | 2,08 → 0,10 s | 7,50 → 7,50 s |
| 10 | 0 | 4,17 → 0,10 s | 7,50 → 7,50 s |
| 10 | 10 | 4,17 → 0,10 s | 11,25 → 11,25 s |
| 10 | 30 | 4,17 → 0,10 s | 19,58 → 19,58 s |
| 20 | 0 | 8,33 → 0,10 s | 8,75 → 7,50 s |
| 20 | 20 | 8,33 → 0,10 s | 15,42 → 15,42 s |
| 30 | 0 | 12,50 → 0,10 s | 12,92 → 7,50 s |
| 40 | 0 | 16,67 → 0,10 s | 17,08 → 7,50 s |

Model: 120 FPS, 50 ms jedním směrem, bez ztrát a serverového throttlingu. Již přihlášení partneři při měření nespouštěli periodické opravy. Všichni odpověděli v prvním kole; proto 0,10 s odpovídá nastavené odezvě. Při 60 FPS byly výsledky pro 10 a 40 odpovídajících hráčů stejné. Závěrečné hledání partnerů, včetně dotazů na hráče bez odpovědi, má stejné časování. Login sync s odpovídajícím officerem v těchto dvou testech (40 + 0 a 10 + 30 při 120 FPS) klesl z 10,42 a 10,83 s na 0,10 s.

Zrychlení při shodě nelze vztáhnout na samotné přenosy chybějících dat. U rozdílných historií může být potřeba další kolo porovnání. V samostatném testu dostal iniciátor od posledního partnera tři nové záznamy, poté odeslal čtyři a tři chybějící záznamy dvěma dalším hráčům. Všechny čtyři otisky i výsledné body se shodovaly.

## Ověření a opakování

[Naměřené hodnoty CSV](../benchmarks/1.0.8-fullsync.csv) · [Měřicí skript](../tests/fullsync108.lua) · [Scénáře 1.0.8](../tests/release108.lua)

Z kořene repozitáře s rozbalenými verzemi 1.0.6 a 1.0.7 (1.0.6 pouze vytváří výchozí historii jako při minulém měření):

```sh
RRT_SEED=/path/to/106/RedoubtRaidTool texlua tests/fullsync108.lua /path/to/107/RedoubtRaidTool RedoubtRaidTool
texlua tests/raid20.lua release108
```

Dále ověřeno v simulaci: souběžné raidy, výpadky zpráv, obousměrné rozdíly, jednosměrný login, oprava poškozeného záznamu, archiv uzavřeného raidu, změna guildy během synchronizace, relikvie a načtení UI. Skutečné časy ve hře ovlivňuje provoz a dostupnost partnerů.
