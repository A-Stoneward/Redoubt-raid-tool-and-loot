# Redoubt Raid Tool 1.0.13 – automatický výběr guildy

21. 12. 2026 · WoW Forever · Season 2 pokračuje.

## Co se změní po aktualizaci

Addon vybírá profil podle guildy přihlášené postavy a realmu, který hlásí hra. Stačí aktualizovat složku `RedoubtRaidTool` v `Interface/AddOns` a přihlásit se. Ponech si stávající SavedVariables.

- Postavy na stejném účtu ve stejné guildě a na stejném realmu používají společný profil. Po přechodu do jiné guildy addon otevře její uložený profil nebo založí nový a vyžádá si mainy a historii od online členů s addonem.
- Historie, EP/GP, pravidla a raidy zůstávají u původní guildy. Po návratu na ně lze navázat. Rozhoduje uložená vazba na guildu a realm, takže může zůstat zachovaný i starý název lokálního profilu.
- Při změně členství se zruší rozpracované přenosy a neplatná potvrzení. Addon znovu načte členy a oprávnění. Zápis EP/GP zůstává vyhrazený rankům Guild Master, Officer a Officer Alt.
- Bez potvrzené guildy addon pozastaví synchronizaci a sám zkusí připojení znovu. Pokud Forever vrací prázdný realm, počká dvě sekundy a poté použije samostatný profil pro tuto guildu bez uvedeného realmu. Jakmile klient dodá jméno realmu, addon vybere odpovídající profil. Pokud klient jméno neposkytne vůbec, dvě stejně pojmenované guildy na různých realmech nelze podle těchto údajů rozlišit.
- V **Settings → Sync debug → Copy debug report** uvidíš aktuální guildu, realm, profil a důvod případného čekání. Pokud záznamy v deníku odporují uložené vazbě, addon sporná data skryje a pozastaví zápis i synchronizaci.

## Ověření

Testy proběhly v Lua se simulovaným WoW API. V živém klientu WoW Forever zatím vydání ověřené není.

- `texlua tests/raid20.lua release113` ověřil čistou instalaci, dvě postavy, změnu guildy během přenosu, opožděné odpovědi, přechod bez guildy, návrat, oprávnění, shodná jména guild na různých realmech, prázdný i pozdě načtený realm a rozporný deník. Pro ověření přechodu ze starší verze lze v `RRT_PREVIOUS` zadat cestu k rozbalené složce addonu 1.0.12.
- V samostatné simulaci 32 klientů se Officer Alt s verzí 1.0.13 a starou vazbou na jinou guildu připojil k 31 klientům s verzí 1.0.12. Automaticky získal obě vazby na maina a shodnou historii. Původní profil zůstal beze změny. Test skutečného načtení Core.lua ověřil také přihlášení a `/reload`.
- Prošly scénáře `normal`, `parallel`, `faults`, `ui96`, `release98`, `release100` až `release103`, `release105` až `release109`, `release111` a test osobních cen GP. Ve smíšené skupině s verzí 1.0.12 proběhlo i bidování se starší verzí v roli Master Lootera i zájemce.
- Všech 82 souborů v instalačním ZIPu odpovídá zdrojům. Po rozbalení prošla kontrola syntaxe 55 souborů Lua a testy synchronizace, rozhraní i bidování.
