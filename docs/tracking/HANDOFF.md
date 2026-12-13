# Overdracht: ochtendrapport

> Stand van **2026-12-13, 08:41** (`main` op `3b5b3b6`). Als er daarna nog PR's zijn gemerged,
> staat dat onderaan in [IMPLEMENTATION_LOG.md](IMPLEMENTATION_LOG.md).

## In het kort

Vannacht hebben tien threads tegelijk aan Driftline gewerkt. Er zijn **ruim 40 PR's** gemerged en de
code is gegroeid van ongeveer 17.700 naar 42.700 regels. Alle automatische controles staan op groen.

Eerlijk is eerlijk: **niets van het nachtwerk is in Roblox Studio gespeeld**, want Claude heeft
geen Studio. "Getest" betekent in dit rapport dus: automatische tests en testscripts zonder
Studio, niet gespeeld. Ook is veel van het nieuwe art pas te zien nadat jij het in Studio
importeert (stap B tot en met H hieronder). Zonder import draait het spel gewoon, maar dan met
de oude blokken, standaardmaterialen, je eigen avatar en zonder geluid.

De **vertical slice** (Coil Station + Kestrel AR + Kestrel + HUD + geluid) is aan de codekant
bijna af. Wat nog ontbreekt: de wanden en vloeren van het interieur zijn nog deels uit blokken
opgebouwd, en of het vizier precies klopt met waar de kogels gaan, kun je alleen in Studio zien.
Alles wat jij in Studio moet afvinken staat nog open.

## Wat er nu op `main` staat (nieuw sinds gisteravond)

| Onderdeel | Wat | Zichtbaar na import? |
|---|---|---|
| Wapens | Kestrel AR v2, Wisp SMG en Breaker-shotgun, gemodelleerd in Blender met echte PBR-textures; de wapenanimatie in beeld is opnieuw opgebouwd uit lagen (sprint, slide, landen, herladen, inspecteren) | Ja, stap G en H |
| Armen | Kestrels eigen handschoenen en mouwen in first-person | Ja, stap E |
| Personage | Kestrel in third-person (pak en pantser) met procedurele animatie | Ja, stap C |
| Coil Station | Benchmark-interieur: gang, schuifdeuren, reactorzaal, observatieramen, dummies om op te schieten | Werkt zonder import; met stap B en F krijgt het echte materialen en meshes |
| Materialen | 12 PBR-materialen (geverfd staal, aluminium, polymeer, beton, rubber, …) | Ja, stap B |
| Wereld | Tidewall, Old Observatory en Glasshouse als echte locaties in de match-map, plus achtergrond (bergen, torens) | Werkt zonder import; Tidewall-machines met stap F |
| Effecten | Schildtreffer en schild-breuk, ability-effecten, betere tracers | Werkt zonder import |
| Licht | 5 grafische presets (Low t/m Cinematic) met schaduwbudget en bloom per gebied | Werkt zonder import |
| HUD en menu's | Nieuwe HUD (minimap, kompas, leven/schild, wapenpaneel), menu onder **P** (legends, wapens, instellingen), debug-info alleen nog onder **F3** | Werkt zonder import |
| Hoofdmenu | Laadscherm, 3D-hangar als hoofdmenu, legend- en wapenvoorvertoning, match-intro, eindscherm met echte statistieken | Werkt zonder import |
| Geluid | 109 eigen gesynthetiseerde geluiden: wapens, voetstappen per ondergrond, treffers, abilities, menu, omgevingsgeluid, muziek | Ja, stap D (anders stil) |
| Beveiliging | Alle remotes gecontroleerd en begrensd; snelheidscontrole op de server (alleen loggen); een lek waarmee je ability-cooldowns kon resetten is gedicht | Werkt zonder import |
| Tests | Automatische tests draaien bij elke PR (unit-, beveiligings- en smoketests) | — |

Details per onderdeel: [PROJECT_STATE.md](PROJECT_STATE.md). Elke PR met wat er wel en niet
getest is: [IMPLEMENTATION_LOG.md](IMPLEMENTATION_LOG.md).

## Opgeloste problemen vannacht

- Het lookdev-gebied stond midden in de schietbaan, tussen jou en de dummies. Het staat nu
  rechts naast de schietbaan.
- Met het menu open sloot gamepad-B het menu én ging je hurken, en kon je nog schieten. Nu negeren
  movement, schieten en abilities alle invoer zolang een menu open is.
- Zeven beveiligingsfouten in het schieten (o.a. kogels die vanaf een valse plek mochten starten)
  en de cooldown-reset bij abilities.
- De Kestrel was te licht en te blauw en de handschoenen te wit (bug B1). Dat is in Kestrel v2
  aangepakt; dit moet jij na stap G nog met eigen ogen bevestigen.
- CI faalde soms doordat GitHub een download weigerde; de tools worden nu via de GitHub-API
  geïnstalleerd.

## Wat jij moet doen (volgorde)

1. Haal de nieuwste versie binnen in PowerShell:
   ```
   cd Driftline
   git checkout main
   git pull
   ```
2. Start `rojo serve` en verbind in Studio met de Rojo-plugin.
3. Sla eerst een reservekopie van je place op: **Bestand → Opslaan als bestand…**
4. Doe de importstappen uit de tabel bovenaan [docs/ASSET_IMPORT.md](../ASSET_IMPORT.md):
   - **B** materialen (~5 min)
   - **C** Kestrel-personage (~5 min)
   - **D** geluiden (~10 min)
   - **E** Kestrel-armen (~3 min)
   - **F** props voor Coil Station en Tidewall (~5 min, optioneel)
   - **G** Kestrel AR v2: vervangt het oude Kestrel-model (~5 min)
   - **H** Wisp en Breaker (~5 min)

   Sla daarna op (Ctrl+S).
5. Speel de vertical slice volgens de testroute in [VERTICAL_SLICE.md](VERTICAL_SLICE.md): kies
   Kestrel, ga via het blauwe vlak naar Coil Station, slide, klim, schiet op de dummies, gebruik
   **Q** en **Z**.
6. Open **Beeld → Performance Stats** en noteer je FPS op High en op Low (wissel met `[`).
7. Stuur een screenshot van de reactorzaal, je FPS en alles wat raar is in de projectchat.

Er is ook een uitgebreidere checklist voor alles: [docs/qa/STUDIO_TEST_CHECKLIST.md](../qa/STUDIO_TEST_CHECKLIST.md).
Het QA-rapport van vannacht (alle tests en wat er nog open staat): [docs/qa/QA_REPORT.md](../qa/QA_REPORT.md).

## Nog open bugs

Zie [BUG_TRACKER.md](BUG_TRACKER.md). De belangrijkste: de server ziet speed- en vlieghacks
nog niet echt (alleen loggen; de echte oplossing is later Server Authority), en een aantal
typewaarschuwingen in de code die nu geen bug zijn maar wel bugs kunnen verbergen.

## Prestaties

Er zijn **nog geen echte metingen**: dat kan alleen in Studio. In
[PERFORMANCE_REPORT.md](PERFORMANCE_REPORT.md) staan de budgetten (bijvoorbeeld hoeveel lampen
schaduw mogen werpen per preset). Jouw FPS-meting uit stap 6 is de eerste echte meting.

## Geblokkeerd (heeft jou nodig)

Zie [BLOCKERS.md](BLOCKERS.md). Kort:
- Alles wat geüpload moet worden (meshes, textures, geluiden, animaties, afbeeldingen) kan alleen
  via jouw Studio. Daarom bestaan stap B tot en met H.
- Echte, met de hand gemaakte animaties (herladen, inspecteren, third-person) moeten geüpload
  worden. Tot die tijd zijn alle animaties procedureel (met code).
- Spelen, FPS meten en een test met 2 spelers kan alleen jij.
- Er is niets gekocht, niets gepubliceerd en er zijn geen betaalde diensten gebruikt.

## Wat hierna het meest oplevert

1. Jouw Studio-test van de vertical slice: dat is de enige manier om te weten of het er echt
   uitziet zoals de referentie.
2. Op basis van je screenshot: wanden en vloeren van Coil Station als echte meshes, en het vizier
   bijstellen als het niet klopt.
3. FPS-metingen en daarna optimaliseren waar het nodig is.
4. Daarna pas de rest van de map en meer legends uitbreiden.

## Terugdraaien

- Elke wijziging is een eigen PR. Op GitHub open je de PR en klik je op **Revert**; dat maakt een
  nieuwe PR die je merget. Of vraag het aan Claude.
- De stand vóór de nachtelijke overhaul is commit `817143b`. Bekijken zonder iets kapot te maken:
  `git checkout 817143b`, en terug met `git checkout main`.
- Geïmporteerde modellen en geluiden zitten in je place-bestand, niet in git. Daarom stap 3
  hierboven: met die reservekopie ga je terug naar je place van voor de import.

## Waar staat wat

- Alle taken met status: [MASTER_BACKLOG.md](MASTER_BACKLOG.md)
- De kwaliteitsdrempel: [VERTICAL_SLICE.md](VERTICAL_SLICE.md)
- Hoe de code in elkaar zit: [ARCHITECTURE.md](ARCHITECTURE.md)
- Wat er per PR is gebeurd: [IMPLEMENTATION_LOG.md](IMPLEMENTATION_LOG.md)
