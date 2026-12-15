# Redoubt Raid Tool 1.0.2

Season 2 pokračuje. Aktualizace zachová stávající historii a body. Nové bidování vyžaduje verzi 1.0.2 u master lootera. Doporučujeme ji i všem officerům, kteří upravují Settings nebo přebírají rozběhnutou aukci.

## Active Loot Session

V okně zvolte **+ Main Spec** nebo **OS Offspec**. Stejné volby fungují v chatu raidu nebo party: `+` pro MS, `os` pro OS. Poslední nabídka nahradí předchozí. Zájem stáhnete pomocí `-`.

MS má vždy přednost před OS, i když má hráč na OS vyšší Prio. Uvnitř každé skupiny se zachovává dosavadní pořadí podle main/alt, guild ranku a Prio. Při výběru i potvrzení addon zkontroluje přednost MS.

## GP a nastavení

V **Settings → GP / item factors → OS factor** lze zadat číslo od 0 do 1 včetně. Výchozí faktor je 0,25. Změnu může uložit Guild Master, Officer nebo Officer Alt. Nastavení se synchronizuje v guildě a platí až pro další vyhlášení.

Cena OS se počítá z již stanovené ceny MS pro konkrétní classu a zaokrouhluje se na celé GP. Například 75 GP za MS znamená 19 GP za OS. Obě ceny se ukazují při vyhlášení. Confirm zapíše výslednou částku jednou, Undo vrátí skutečně účtovanou částku. V detailu historie zůstávají typy nabídek a v tooltipu výhry na OS původní cena i faktor.

## Ověření

V simulaci 20 raiderů a tří pozorovatelů včetně jednoho s verzí 1.0.1 prošlo řazení MS/OS, změna i stažení nabídky, pozdě načtený main, změna faktoru při bidování, Undo, přenos do Award History, obnova na čistém klientovi a shoda otisků. Proběhla také samostatná simulace dvou souběžných raidů. Testy využívají simulované herní API.
