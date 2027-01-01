# Redoubt Raid Tool 1.1.10

## Cozy Sidebar Refinement

- Left sidebar shell and its vertical bronze rails now extend cleanly to the lower frame edge.
- Added a dedicated warm footer band with a clear separator for author, guild, faction and runtime version labels.
- Shortened the navigation scroll viewport to end before the footer, avoiding overlap and the lower-left visual collision.
- Runtime version in Core.lua is now synchronized with the TOC version (1.1.10).
- Release workflow now verifies that Core.lua and TOC versions match before packaging, preventing the in-game version label from becoming stale.

## Texture map (existing art retained)

- UIAtlas.tga: shared content/panel fill and tab strip atlas.
- HeaderReference.tga: main window frame, header, section headings and bronze edge slices.
- PanelReference.tga: checkbox and ready-state details.
- SidebarShell.tga: sidebar center and vertical shell texture; new footer band is a warm solid fill with bronze separator.
- Sidebar*.tga: individual Raid, Guild, Loot, History, Consumables, Export, Import and Settings icons.
- ActionAtlas.tga: Raid Control button faces, borders and icons.
- RaidControlIcon.tga, BossProgressIcon.tga, AttendanceSnapshotIcon.tga: right-column section icons.
- Raids/RaidHyjalSummit.tga and Raids/RaidOnyxiasLair.tga: Start Raid picker art.
- Bosses/Boss*.tga: boss portraits in Boss Progress.
- HealerMana.tga: healer mana bar art.
- RedoubtEmblem.tga, ShieldFrame.tga and ShieldSilhouette.tga: main logo and shield mask/frame.

No existing image assets were replaced in this release; the changes are layout and texture tint/placement adjustments.
