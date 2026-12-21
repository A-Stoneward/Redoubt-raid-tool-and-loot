# Redoubt Raid Tool 1.0.14 – samostatný adresář mainů a rychlejší synchronizace historie

21. 12. 2026 · WoW Forever · Season 2 pokračuje.

## Aktualizace

Rozbal instalační ZIP do `Interface/AddOns` a nahraď složku `RedoubtRaidTool`. Ponech stávající SavedVariables. Pro plný účinek doporučujeme aktualizaci všem členům guildy, zejména officerům. K doplnění chybějících záznamů musí být online někdo, kdo je má.

## Co se mění

- **Adresář mainů.** Přiřazení, přejmenování a smazání maina se nově synchronizují odděleně od deníku EP/GP. Dříve udělené body i loot zůstávají u původního příjemce. Starší klienti mohou až do aktualizace dál zapisovat změny mainů do historie.
- **Přihlášení a `/reload`.** Addon znovu plošně neověřuje obsah již ověřených uložených transakcí. Při prvním načtení starších dat může jednorázově převést záznamy pro zachování přesnosti čísel. Ruční kontrola je dostupná přes **Settings → Verify local history**.
- **Rychlejší přenos.** S připraveným partnerem může porovnání začít už za jednu až dvě sekundy. Pokud odpověď chybí nebo je zdroj neúplný, addon dál vyhledává dalšího partnera. Dva aktualizovaní klienti mohou vyžádat až tři menší části historie najednou a připravovat další dávku během ověřování. Se starším partnerem se části požadují jednotlivě.
- **Nízké FPS.** Navazující kroky zpracování mohou využít zbývající čas stejného snímku. Při opravě starého záznamu se třídění historie a příprava otisku rozloží mezi více snímků.

## Ochrana historie a decaye

Po přihlášení dostane autor při prvním zápisu novou řadu s vazbou na dosavadní historii. Obnovení starší zálohy tak nevede k pokračování ve stejné řadě s dříve použitým číslem.

Starou konfliktní poznámku o mainovi lze opravit automaticky jen s ověřenými původními zápisy, které jednoznačně dokládají správnou návaznost. Nesmí na ní záviset další místní zápis. Původní poznámka se uloží do místního archivu. Před dokončením opravy addon znovu zohlední změny přijaté během přípravy. Ruční příkaz není potřeba.

Při neslučitelných bodových zápisech addon původní údaje zachová a nepotvrdí shodu. Dokud trvá konflikt, mezera v historii nebo nedokončené ověření, nový decay zůstává zablokovaný. Výpočet zachovává pořadí transakcí, 20% decay a minimum 50 GP.

## Ověření

Z instalačního ZIPu byly ověřeny soubory proti zdrojům, syntaxe všech 55 souborů Lua, přihlášení, opětovné načtení a synchronizace se simulovaným WoW API. Scénáře pokrývají ztracené zprávy, poškozenou dávku, souběžný zápis při opravě, změnu guildy, dvě souběžné raidové skupiny, rozdělení lootu a shodu EP/GP po decayi. Pro kontrolu ve hře lze v **Settings → Sync debug → Copy debug report** porovnat otisky po dokončení synchronizace. Výkon závisí na zatížení klientů a dostupné rychlosti přenosu. V živém klientu WoW Forever zatím vydání ověřeno nebylo.

Testy lze spustit z kořene repozitáře příkazem `texlua tests/raid20.lua auto114`. Další scénáře jsou `startup114`, `directory114`, `fresh114`, `roster114`, `writer114`, `sync114`, `select114`, `pipeline114`, `frame114` a `speed114`. Pro test se starší verzí nastav `RRT_PREVIOUS` na cestu k její rozbalené složce `RedoubtRaidTool`.
