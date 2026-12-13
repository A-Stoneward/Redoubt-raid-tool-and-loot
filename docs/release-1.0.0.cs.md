# Redoubt Raid Tool 1.0.0

Season 2 pokračuje. Přechod z 0.9.9 zachová body, historii, přiřazení postav i nastavení. Před aktualizací dokončete rozběhnuté raidy, případné mezery v historii doplňte přes Full history sync a uložte si export. Aktualizujte celou guildu: 0.9.9 nezná nová pravidla a s 1.0.0 si nepředává živé změny ani historii.

## Nastavení guildy

- **Settings → EP Values → On-time attendance**: výchozí odměna je 10 EP. Potvrzení docházky uloží tehdejší hodnotu. Při pozdější změně se starší odměny nepřepočítají. Stejná hodnota slouží jako základ pro automatické Standby EP. Opravili jsme i ukládání procenta a automatického přidělování Standby během raidu.
- **Settings → GP / Item Factors → GP at reference item level**: základní cena je standardně 100 GP před násobiteli slotu a kvality. Lze ji měnit nezávisle na referenčním ilvl. Nová cena platí až pro další vyhlášení. Rozběhnuté bidování i dříve přidělené předměty si zachovají původní cenu.

Obě hodnoty může změnit Guild Master, Officer nebo Officer Alt. Po uložení se přenesou ostatním v guildě.

## Odměna za progress

Raid leader s právem měnit EP/GP zadá například `/rr progress 50` a přidá 50 EP každému aktuálnímu účastníkovi svého aktivního raidu s ověřenou identitou. Funguje i zápis `/rr progess 50`. Částka musí být kladná.

Počítá se aktuální sestava včetně altů a později příchozích. Každý hráč dostane odměnu jednou za příkaz na svůj sdílený účet. Hráče mimo raid, členy jiného raidu, PUGy i zatím nepřiřazené postavy příkaz přeskočí. V historii má každý příjemce vlastní řádek s důvodem Progress.

## Ověření

V simulaci 20 raiderů ve dvou souběžných raidech a tří pozorovatelů v guildě prošly změny sestavy, opakování příkazu, přenos do historie a kontrola stejných otisků. Dále prošel přechod z 0.9.9, obnova ze zálohy, plné načtení historie na čistém klientovi a změna ceny během bidování.
