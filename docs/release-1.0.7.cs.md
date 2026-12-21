# Redoubt Raid Tool 1.0.7

Season 2 pokračuje. Nahraďte složku RedoubtRaidTool v Interface/AddOns a ponechte SavedVariables. Pro živý seznam příhozů aktualizujte ML i raidery na 1.0.7.

## Přihlášení a synchronizace

- Komprimované bloky uzavřených raidů vznikají až na vyžádání. Uložený archiv se před použitím zkontroluje. Změna historie zneplatní dotčenou sekci. Limit pro uchovávání balíků je 2 MiB podle odhadované přenosové velikosti.
- Otisky sekcí a adresáře mainů se znovu použijí přes odhlášení. Po čistém odhlášení z 1.0.7 se při startu ověří místní stav bez převodu celého profilu na text. Starší kontrolní údaje 1.0.6 se při prvním načtení ověří původním způsobem. Neplatný stav vede k rekonstrukci z originálů.
- Práce historie, přenosů a adresáře se střídá ve společném rozpočtu na snímek. Jde o cílový čas, jednotlivé kroky jej mohou překročit. Krátce po sobě jdoucí načtení členů guildy sdílejí kompletní roster, změna sestavy cache ruší. Oprávnění a rozhodnutí ML se ověřují z aktuálních dat.
- Automatická kontrola trade timerů běží jen pro účastníky aktivního raidu. Prochází batohy po částech, čte tooltipy epických, legendárních nebo sledovaných itemů a zachovává upozornění. Ruční Scan bags je dostupné i mimo raid.
- Settings → Sync debug → Copy debug report: Login, Phase CPU/peak step a Sections rozlišují režim obnovy, uplynulý čas, odpověď partnera, práci synchronizace, nejdelší krok, počty překročení a využití archivů.

## Active Loot Session

- ML vyhlásí session. Raidery s 1.0.7 aktualizuje přímo raid chat (včetně zpráv leadera): + pro MS, os pro OS a - pro stažení. Nový typ nahrazuje předchozí příhoz. MS má přednost, pak rozhoduje vyšší Prio a při shodě jméno. Během bidování ML nerozesílá jednotlivé příhozy.
- Seznam je předběžný. Při uzavření ML znovu ověří kandidáty a rozešle konečné pořadí s MS/OS. To opraví i zmeškaný příhoz nebo místní odlišnost priorit. Při zjištění starších klientů použije kompatibilní formát uzavření. Starší klient nemusí vidět průběžné příhozy.
- Uzavření neúčtuje GP. ML může ručně změnit výběr podle stávajících pravidel. Až Confirm oznámí vítěze a přenese award a GP do guildy.

## Ověření

Simulace v Lua, bez živého klienta WoW. V testu s 826 transakcemi, 1 159 událostmi, šesti raidy a 114 loot sessions se po třech přihlášeních nespustila žádná komprimace bez žádosti. Při přechodu z 1.0.6 se shodovaly body, historie i otisk. V simulaci 120 FPS s pevnou prodlevou chatu 50 ms se seznam změnil při přijetí chatu, jak pro 10 postupných, tak pro 15 souběžných příhozů. Průběžné addon zprávy o příhozech: 0. Zobrazení na monitoru závisí na dalším snímku a síti.

Z kořene repozitáře:

```sh
texlua tests/raid20.lua release107
texlua tests/raid20.lua release106
texlua tests/raid20.lua release105
texlua tests/raid20.lua release102
texlua tests/raid20.lua parallel
texlua tests/raid20.lua faults
texlua tests/raid20.lua archives
texlua tests/raid20.lua archloss
texlua tests/raid20.lua repair85
texlua tests/raid20.lua both
texlua tests/raid20.lua pullonly
ROWS=1159 texlua tests/raid20.lua startup103
texlua tests/transfer500.lua batchloss
```
