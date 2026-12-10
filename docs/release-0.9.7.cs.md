# Redoubt Raid Tool 0.9.7 — dva raidy v jedné guildě

Každá skupina řídí vlastní raid, i když obě ve stejnou chvíli začnou stejnou instanci. EP a GP zůstávají společné pro každého maina. U hlavičky „Active raid“ lze ukázat přehled otevřených raidů; History ukazuje oba, ale její prohlížení nemění ovládanou skupinu.

## Jednorázový přechod ze Season 1

1. Mezi raidy ještě na staré verzi proveďte Full history sync. Porovnejte otisk na důvěryhodných klientech a pořiďte export. Pokud některému chybí legitimní zápisy, nejdřív je dohodněte na staré verzi.
2. Aktualizujte addon na officerově postavě s úplnou historií. Po dokončení místní kontroly spusťte jednou v guildě `/rr baseline confirm`. Ostatní hráči vlastní základ nepotvrzují. Stav zobrazí `/rr baseline status`.
3. Ostatní hráči aktualizují addon. Při prvním převzetí seznamu původních ID musí být online aktualizovaný officer, officer alt nebo guild master, který tento základ má. Záznamy pak mohou doplnit z libovolné kompatibilní kopie pomocí Full history sync. Starší klienti spolu mohou dál komunikovat, nikoliv s 0.9.7.
4. Odlišný místní starý záznam, který officer do základu nezahrnul, se nepřenáší a neovlivní nové zůstatky. Originál se uchová lokálně, předchozí stav je dostupný v Export → Review copy. Season 1 se neresetuje.

## Při raidu

- `/rr raids` vypíše otevřené skupiny a jejich ID.
- Při výměně RL se používá stejný raid. Pokud je třeba výslovně obnovit vazbu, aktuální RL s oprávněním použije `/rr raidresume ID`.
- Pokud se během otevřené aukce změní herní Master Looter, může ji nový oprávněný ML převzít příkazem `/rr lootclaim` (případně s ID session). Příkaz nepřesouvá fyzický předmět z batohu.
- Odchod jednoho hráče neukončuje druhou skupinu. Pokud bývalý zakladatel zůstal bez skupiny a rozpad se nepodařilo rozpoznat, může uzavřít vlastní opuštěný raid příkazem `/rr raidclose ID`.

Testy: `texlua tests/raid20.lua multi`, `parallel`, `faults`, `ui96`. Pro migraci: `RRT_PREVIOUS=/cesta/k/0.9.6/RedoubtRaidTool texlua tests/raid20.lua cutover`. Testy používají skutečný Lua kód addonu a simulované herní API.
