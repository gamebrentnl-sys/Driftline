# Overdracht: ochtendrapport

> **Tussenversie** (2026-12-13, 05:45). Dit bestand wordt in de loop van de nacht bijgewerkt naarmate
> de andere threads hun werk mergen. De laatste versie staat altijd op `main`.

## In het kort

Er is nog **geen vertical slice die af is**, maar er is veel bijgekomen. Op `main` staan nu ook het
benchmark-interieur in Coil Station (gang, schuifdeuren, reactor, observatieramen), een PBR-materiaal-
bibliotheek, schild-effecten, een nieuwe HUD met minimap en kompas, een menu (P) met legends,
wapens en instellingen, een wapen-state-machine met attachments, beveiliging van alle remotes,
het Kestrel-personage in third-person, de locatie Tidewall in de match-map, en 109 eigen geluiden
(die pas hoorbaar zijn nadat je ze importeert).
Er draaien nu 126 automatische tests en 16 beveiligingstests bij elke PR, en die slagen allemaal.
Niets van wat vannacht is gebouwd is in Roblox Studio gespeeld, want Claude heeft geen Studio.
"Getest" betekent hier dus: automatische tests, niet gespeeld.

## Wat er echt op `main` staat

Zie [PROJECT_STATE.md](PROJECT_STATE.md) voor de tabel per onderdeel en
[IMPLEMENTATION_LOG.md](IMPLEMENTATION_LOG.md) voor elke PR met wat er wel en niet getest is.

## Opgeloste problemen vannacht

- Het lookdev-gebied (de testballen, container en het huisje) stond midden in de schietbaan, tussen
  jou en de dummies. Het staat nu rechts achter de spawn, naast de schietbaan.
- Met het menu open sloot gamepad-B het menu én ging je hurken. Nu negeert de movement alle
  invoer zolang het menu open is. (Schieten met het menu open wordt door de gunplay-thread opgelost.)
- Een beveiligingslek waarmee een speler de cooldown van abilities kon resetten (networking-thread).

## Wat jij moet doen (volgorde)

1. Haal de nieuwste versie binnen in PowerShell:
   ```
   cd Driftline
   git checkout main
   git pull
   ```
2. Start `rojo serve` en verbind in Studio met de Rojo-plugin.
3. Sla eerst een reservekopie van je place op: **Bestand → Opslaan als bestand…**
4. Doe alle importstappen in [docs/ASSET_IMPORT.md](../ASSET_IMPORT.md), van boven naar beneden.
5. Speel de vertical slice volgens de testroute in [VERTICAL_SLICE.md](VERTICAL_SLICE.md) en vink
   af wat goed is.
6. Stuur een screenshot van de reactorruimte en je FPS (Beeld → Performance Stats) in de projectchat.

## Geblokkeerd (heeft jou nodig)

Zie [BLOCKERS.md](BLOCKERS.md). Kort: alles wat geüpload moet worden (afbeeldingen, geluiden,
animaties, meshes) kan alleen via jouw Studio, en alles wat "getest" moet heten kan alleen jij spelen.

## Terugdraaien

- Elke wijziging is een eigen PR. Op GitHub open je de PR en klik je op **Revert**; dat maakt een
  nieuwe PR die je merget. Of vraag het aan Claude.
- De stand vóór de nachtelijke overhaul is commit `817143b`. Bekijken zonder iets kapot te maken:
  `git checkout 817143b`, en terug met `git checkout main`.
- Geïmporteerde modellen zitten in je place-bestand, niet in git. Daarom stap 3 hierboven.

## Waar staat wat

- Alle taken met status: [MASTER_BACKLOG.md](MASTER_BACKLOG.md)
- De kwaliteitsdrempel: [VERTICAL_SLICE.md](VERTICAL_SLICE.md)
- Hoe de code in elkaar zit: [ARCHITECTURE.md](ARCHITECTURE.md)
