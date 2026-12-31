# Loot bidding pro příští verzi

| Priorita | Bid | Zpráva v raid chatu | Výchozí faktor GP |
| --- | --- | --- | --- |
| 1 | Main Spec | `ms` | 100 % |
| 2 | Situační BiS | `sit` | 25 % |
| 3 | Minor Upgrade | `minor` | 20 % |
| 4 | Off Spec | `os` | 10 % |
| 5 | PvP | `pvp` | 10 % |

V nejvyšší obsazené kategorii rozhoduje Prio. Nový bid nahrazuje předchozí, `-` ho ruší. Samotné `+` už žádný bid nezadá ani nezmění.

V Active Loot Session má každá kategorie tlačítko s cenou pro daného hráče. V Settings lze upravit faktory pro Situační BiS, Minor Upgrade, Off Spec a PvP v rozsahu 0 až 1. Cena se počítá z plné GP ceny pro příslušnou classu a zaokrouhluje se na celé GP. Faktor platný při vyhlášení zůstává stejný až do potvrzení výhry.

Nové příkazy zpracovává aktualizovaný Master Looter. Hráči na 1.1.5 mohou použít chat, jejich původní tlačítko Main Spec ještě posílá `+`. Výsledek a cenu GP přijmou i na 1.1.5, která Minor Upgrade v seznamu bidů zobrazuje jako Off Spec.

Při vyhlášení itemu se běžnému raiderovi automaticky neotevře okno ani nepřepne aktivní záložka. Již otevřená Active Loot Session zobrazí aktuální item.
