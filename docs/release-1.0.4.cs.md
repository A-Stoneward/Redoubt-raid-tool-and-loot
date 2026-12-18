# Redoubt Raid Tool 1.0.4

Season 2 pokračuje. Nahraďte složku RedoubtRaidTool v Interface/AddOns, ponechte SavedVariables.

## GP tokenů T1

Pro nově vyhlášené aukce s ML 1.0.4 se počítá cena epické odměny. Všechny tři sady zachovávají své omezení podle povolání. Referenční ilvl 70, cena 50 GP, výchozí koeficienty slotů a OS faktor 0,25:

| Slot | Ilvl odměny | MS GP | OS GP |
| --- | ---: | ---: | ---: |
| Head | 70 | 50 | 13 |
| Shoulders, Hands | 70 | 38 | 10 |
| Feet | 70 | 30 | 8 |
| Chest, Legs | 72 | 53 | 13 |

Již vyhlášené ceny, historické částky, Head of Onyxia a ostatní itemy se nemění. Nové ceny používají stávající formát výpočtu, aby je přijala i 1.0.3. Starší ML při vyhlášení stále použije ilvl 65 a samostatný tooltip starého klienta může mít starý odhad.

## Settings → Sync debug → Copy debug report

Zapněte před pokusem, výpis zkopírujte před dalším přihlášením. Pro login sync zapněte před odhlášením. /reload login sync nespouští.

- U přenosu po autorech ukazuje report pokrytí rozsahů, otisky, poslední přijaté a odeslané zprávy a stav streamEnd / check / done. Shodný lokální otisk a chybějící potvrzení partnera mohou nastat současně. Výpis rozlišuje timeouty 110, 140 a 240 s.
- Čítače podle typu zprávy uvádějí počet zpráv / paketů / bajtů. TX značí předání hernímu API, ne důkaz doručení. Počty unikátních ID se omezují na vzorek 4096; při dosažení limitu se to ve výpisu uvede. Provoz bez jednoznačného směrování může být označen jako Unscoped. Do souhrnu běhu se započítávají i souběžné přenosy.
- Diagnostika uvádí fázi a dobu nejpomalejšího kroku, překryvy požadavků na historii, stav dávek a promítnutí do historie. Review copy uvádí první odlišnost při načtení.
- Jde o zpřesnění měření. Intervaly přenosů, opakování a podmínky dokončení synchronizace zůstávají stejné.

## Ověření

Lokální simulace Lua, nikoliv živý herní klient. Testy z kořene repozitáře:

- texlua tests/raid20.lua trace104 – login i full, vypnutý debug, opakovaně nedoručený konec přenosu, chybějící fragment, ztracené ACK, duplicita přes Background, nová událost během přenosu, neshoda GP po přihlášení.
- RRT_PREVIOUS=../redoubt-1.0.3/RedoubtRaidTool texlua tests/raid20.lua release101 – 18 tokenů, tooltip, stará i nová cena v historii, 20 raiderů + 3 pozorovatelé, záloha a obnova na novém klientovi.
- Stejný simulátor: release102, release103, faults, parallel, ui96.
