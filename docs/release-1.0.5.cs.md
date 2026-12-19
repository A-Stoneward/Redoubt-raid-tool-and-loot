# Redoubt Raid Tool 1.0.5

Season 2 pokračuje. Nahraďte složku RedoubtRaidTool v Interface/AddOns, ponechte SavedVariables. Pro stejné pořadí bidů a vyřazení profilů aktualizujte také Master Lootera a ostatní členy guildy. Starší verze nepoužívají nová pravidla.

## Active Loot Session

Nejdřív Main Spec (+), potom Offspec (os). V každé skupině rozhoduje vyšší Prio (EP/GP), při shodě jméno postavy podle abecedy. Rank v guildě ani status Main/Alt pořadí neovlivní. Stejné pravidlo používá předvýběr vítěze. ML může nadále ručně vybrat příjemce a potvrdit výsledek.

## Kontrola Master Lootera

Pokud je v aktivním raidu nastavený jiný způsob dělení lootu, účastníci uvidí červené varování s názvem režimu i při zavřeném okně addonu. Zmizí po přepnutí na Master Lootera, ukončení raidu nebo odchodu ze skupiny. Addon nemění nastavení hry ani nepíše varování do chatu.

## Nepoužívané účty

V Guild → Show all accounts → Unlinked only zvolte Remove profile. Guild Master, Officer a Officer Alt uvidí před potvrzením ID, jméno, uložené postavy, EP/GP, poslední aktivitu a počet událostí. Po potvrzení addon znovu ověří oprávnění a vazby v guildě. Neověřený seznam, aktivní účast v raidu nebo nedořešený loot odebrání zablokují.

- Archive vyřadí účet z aktivního používání a Decay. Historie, body a loot zůstávají pod původním ID. Restore profile účet vrátí.
- Remove odebere jen prázdný účet s 0 EP a 50 GP bez vazeb a historie. Záznam o odebrání zabrání samovolnému návratu ze starší kopie. Pokud se ID znovu objeví v Officer Note, může ho officer výslovně obnovit.
- Rozhodnutí se synchronizuje s guildou včetně autora a času. Žádné automatické mazání ani slučování účtů.

## Ověření

Lokální simulace v Lua s náhradou herních API, nikoli živý klient. Spouštění z kořene repozitáře: nastavte RRT_PREVIOUS na adresář RedoubtRaidTool verze 1.0.4 a spusťte texlua tests/raid20.lua s názvem scénáře.

- release105: pořadí bidů, ruční potvrzení, kontrola práv a změny údajů během rozhodování, odebrání, obnova, Decay, načtení po 1.0.4, Full sync ze starší i prázdné databáze a návrat hráče.
- parallel: dvě souběžné skupiny v UBRS, upozornění jen v příslušném raidu, změna ML, oddělený loot a shodný výsledek na 23 klientech.
- ui96: viditelnost varování, náhled před odebráním a zablokování akce u neověřeného adresáře.
- release102, release103 a faults: ceny a výsledky MS/OS, historie, načítání po přihlášení, vynechané a duplicitní zprávy.
