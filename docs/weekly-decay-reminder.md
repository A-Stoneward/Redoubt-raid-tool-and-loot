# Týdenní připomínka decaye

Týden začíná ve středu přesně v 05:00 podle serverového času a trvá do následující středy 05:00. Kontrolka v Guild upozorní oprávněné officery včetně GM a Officer Alt, pokud v aktuálním období chybí decay. Během úvodní synchronizace zobrazit ověřování historie. Během raidu připomenout provedení po skončení. Kontrolka čeká i při pozdějším přihlášení a zhasne po ověření zápisu decaye od kteréhokoli officera. Decay spouští pouze officer ručně.

Hraniční případy: středa 04:59:59 patří do předchozího období, 05:00:00 již do nového. Stejná hranice platí pro hráče přihlášeného přes 05:00 i pro klienty v různých časových pásmech.

## Ruční přeskočení připomínky

Příkaz `/rr decay skip` smí použít Guild Master, Officer a Officer Alt. Pro aktuální guildu a období začínající ve středu v 05:00 serverového času uloží rozhodnutí připomínku přeskočit. Synchronizovat období i autora, aby stav platil po přihlášení či reloadu u všech officerů. Opakování příkazu ve stejném období je bez dalšího účinku. Od následující středy 05:00 se připomínka vyhodnocuje znovu. Pozdě doručené přeskočení z minulého týdne nesmí potlačit novou připomínku.

Přeskočení nemění EP ani GP, nevytváří událost decaye a nemění datum posledního skutečného decaye. Officer může během téhož týdne stále spustit `/rr decay` za běžných podmínek.
