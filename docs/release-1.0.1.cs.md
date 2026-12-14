# Redoubt Raid Tool 1.0.1

Season 2 pokračuje. Historie, body i nastavení zůstávají zachované. Verze 1.0.0 může přijímat záznamy, ale před vyhlášením nových předmětů a úpravou nastavení přejděte na 1.0.1, zejména na postavách master looterů a officerů.

## Loot a ceny

- U 18 tokenů na T1 počítáme GP z výsledného epického dílu (ilvl 65) a aktuálních pravidel guildy. Při výchozím nastavení stojí hlava, hrudník a nohy 36 GP, ramena a ruce 27 GP, boty 21 GP. Bidovat mohou pouze classy odpovídající tokenu.
- Obě varianty **Head of Onyxia** stojí ve výchozím nastavení 30 GP. V **Settings → GP / Item Factors → Head of Onyxia (GP)** lze nastavit pevnou cenu bez dalších násobitelů. Uložená cena platí až pro další vyhlášení.
- Rozpoznaný předmět bez pravidla ocenění lze vyhlásit z Dropu nebo z batohu za 0 GP. Vítěz bude v Award History i při nulové ceně. Dokud hra nenačte údaje o předmětu, vyhlášení se nespustí.

## Zobrazení a přenos

- Raid Monitor zobrazuje manu healerů v procentech. Pokud hra zpřístupní pouze ukazatel, u čísla je pomlčka.
- **Consumes → Icon size** nastaví velikost ikon chybějících consumek od 16 do 64 px. Klikněte na **Move icons**, přetáhněte náhled a stiskněte **Lock icons**. Poloha a velikost se ukládají lokálně. **Reset** vrátí ikony do levého horního rohu a nastaví 32 px.
- Při souběžné změně dropu zůstává příkaz `/rr progress` samostatnou kompaktní zprávou.

## Ověření

V simulaci 20 raiderů a tří pozorovatelů (včetně jednoho s verzí 1.0.0) prošel přenos pěti aukcí, shoda otisků, načtení zálohy i obnova na čistém klientovi. Ověřili jsme také původní cenu při úpravě nastavení v průběhu bidování, chování dvou raidů a ovládání ikon v simulovaném rozhraní. Nešlo o test v živé hře.
