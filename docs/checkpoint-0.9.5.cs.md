# Kontrola historie v Redoubt Raid Tool 0.9.5

Po bossovi může kterýkoli člen raidové skupiny spustit `/rr checkpoint`.
Odpověď v chatu porovnává vlastní historii s online členy guildy v aktuální
skupině. Porovnává se celý ověřený otisk historie stejné guildy a sezóny.
Neověřují se nastavení rozhraní ani identita mainů.

| Výstup | Co znamená | Co udělat |
|---|---|---|
| verified matches | Uvedený počet členů odpověděl shodným otiskem. | Pro tyto členy není potřeba nic dělat. |
| different history | Obě strany mají platný, ale rozdílný otisk. | Nechat doběhnout přenos; při přetrvávajícím rozdílu spustit Full history sync. |
| not verified | Některý otisk nebyl připravený nebo má člen starší addon bez ověřené odpovědi. | Počkat a kontrolu zopakovat, případně aktualizovat addon. |
| no reply | Během kontroly nepřišla použitelná odpověď. | Zkontrolovat spojení a verzi; absence odpovědi sama nedokazuje odlišnou historii. |

Pokud se historie u zadavatele během kontroly změnila, spusťte checkpoint znovu.
V Settings → Client info je `fingerprint:` krátký náhled ověřeného otisku;
`pending` není shoda. Číslo `journal:` a údaj `waiting: 0` samy o sobě
neprokazují, že sedí body či historie. Starší addon může stále přijímat historii;
jeho vlastní starý příkaz checkpoint ale nelze používat k ověření shody.

Po vymazání dříve používané lokální historie se officerovi zápisy neodemknou
samotným checkpointem. Před startem raidu dokončete synchronizaci s členem,
který má potřebnou historii (například `/rr historysync`).
