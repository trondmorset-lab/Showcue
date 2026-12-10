# Fallgruver

Ting som har gått galt eller nesten gått galt, og hvordan det unngås.

## Lyd og avspilling
- **Unntak i en tidsløkke gjentas:** et unntak fra `a.Tick()` i `CueEngine.Tick` (Windows, hver 16. ms) ga samme modale melding igjen og igjen. Fang per cue (`SafeTick.Run`), sett feil på cuen og fjern den, logg én gang.
- **Grenser må gjelde ved lasting, ikke bare i redigeringen:** på Mac ble ikke `volumeDb`, port, tider o.l. begrenset når showet ble lest. Ny cuetype eller nytt felt: legg grensen i begge modeller
  (Windows-setter, Mac `clampLoadedValues`) og i `AppSettings.Normalize`/`normalize` for innstillinger. Antall filkanaler uten øvre grense gir en enorm routingtabell.
- **Uendelig tilbakespoling:** en loop kortere enn én blokk (start og slutt nesten like, eller en fil på ett sample) fikk
  lyd-/dekodertråden til å spole tilbake for alltid. Krav: loop ≥ 10 ms, og avbryt hvis to tilbakespolinger skjer uten lyd imellom.
- **NaN/uendelig:** `Math.Max(0, NaN)` og `Math.Clamp(NaN, …)` gir NaN i C#. I Swift krasjer `Int(NaN)`/`Int(.infinity)` og for store tall
  hele appen. Bruk `Seconds()`/`Range()` (Windows-modellen) og `frameCount()`/`safeSeconds()` (Mac). `JSONEncoder`/`System.Text.Json`
  nekter NaN – et ugyldig tall gjør showet umulig å lagre (Mac: `try!` i `clone()` krasjet).
- `dbToGain(NaN)` ga NaN i hele mikseren. Bruk `db > -60` (usann for NaN), ikke `db <= -60`.
- `TimeSpan.FromSeconds` med enorme verdier kaster; klokkevisninger begrenses til 99:59:59.
- **Ødelagte OSC-pakker:** les aldri utenfor pakken (lengdefelt kan lyve, blob-lengde kan være negativ). Mac krasjet på `d[s..<s]` utenfor tabellen.
- **ASIO:** en driver eies av én økt. Åpne aldri innganger og utganger hver for seg; bruk `InitRecordAndPlayback` og `AudioAvailable`.
  `AsioOut` kan bare initialiseres én gang: feiler `InitRecordAndPlayback`, må objektet kastes og et nytt lages. `InputChannelOffset`
  må settes *før* init (feil gir unntak ved for høy forskyvning). `GetAsInterleavedSamples` kaster for ukjente lydformater; fang det i
  hendelsen, ellers faller driver-tråden. Ingen minnetildeling eller låsing i `AudioAvailable`.
- **Lengdefelt og addisjon:** `(n + 3) & ~3` på en `int` som er nesten `int.MaxValue` blir negativ (Windows). Sjekk `n <= resten av pakken` før du regner med lengden.
- **`double.TryParse` godtar «NaN» og «Infinity»:** `v < 0 || v > 255` er usann for NaN. Skriv `!(v >= 0 && v <= 255)`.
- **`byte.TryParse(…, HexNumber)` godtar mellomrom, Swifts `UInt8(_, radix: 16)` godtar «+»:** sjekk at begge tegn er sifre først (`\xHH`).
- Endre aldri en `ObservableCollection` mens den gjennomgås: bruk `.ToList()` før `Pause()`/`Resume()`/`Stop()` på aktive cuer.

- **Forhåndslasting:** aldri bruk en forberedt fil uten å sjekke at den fortsatt stemmer (størrelse/endringstid, samplingsfrekvens, start/slutt/loop); `Take…` skal returnere null, ikke kaste. En forberedt leser/dekoder har én eier: den som tar den, må lukke den. Ikke rør lydløkken for å «hjelpe» forberedelsen.
- Windows: `MediaCache.Images` brukes nå også fra bakgrunnen (`Warm`), så alle tilganger går gjennom `ImagesLock`.

## Showfiler
- Windows leste en cue med ett ugyldig felt (f.eks. `"FadeTime": "tre"`) som feil for hele filen. Nå leses feltene hver for seg (`CueJsonConverter.ReadFieldByField`),
  og «null» i `Cues`, `Files` og `Routes` fjernes i egenskapene. Mac har alltid brukt standardverdi per felt.
- Mac gjettet cuetype `stop` når `type` manglet; en slik cue stopper alt ved GO. Mangler eller er typen ukjent, avvises filen (som på Windows).

## Avslutning
- Mac: et vindu som bare skjules når det lukkes (utgangsvinduet), hindrer «avslutt når siste vindu lukkes». Hovedvinduet må avslutte appen selv.
- Fullskjerm-utgang ligger over vanlige vinduer: skjul den før `NSAlert`/`MessageBox`, ellers ser programmet ut til å henge.
- Windows: `OnClosing` kjører hvert oppryddingssteg for seg (`Try`), ellers kunne én feil hoppe over `Engine.Dispose()`.
- Windows: skjulte vinduer holder WPF-prosessen i gang med standard `ShutdownMode`; én feil i oppryddingen kan hindre resten.

## WPF / XAML
- `{local:T '…'}`: krøllparenteser i teksten må escapes (`\{ \}`), ellers byggefeil «Unexpected closing brace».
- `Loc.T(...)` kan ikke brukes i `is`-mønstre, `case` eller `const` (må være konstant).
- En `OneWay`-binding brytes hvis brukeren endrer verdien (f.eks. `Slider`); bruk `TwoWay` mot en egenskap som tolker endringen.
- `TabControl` følger ikke de mørke temaene uten en stor mal; inspektørfanene er vanlige knapper med stil som markerer valgt fane (`ActiveInspectorTab`).
- `ProgressBar`/`Slider` trenger egen stil for å se riktig ut i mørke temaer (se `Themes/Controls.xaml`).
- Ikonfiler med bare PNG-bilder vises ikke alltid i små størrelser; bruk BMP (med AND-maske) for 16–128 px.

## SwiftUI / macOS
- `.uiFont(…)` returnerer en `View`; der SwiftUI krever `Text` (f.eks. `ctx.draw(Text(...))` i `Canvas`) må `.font(...)` brukes.
- `scaleEffect` flytter ikke AppKit-kontrollers treff-områder; bruk skalerte fonter/mål for zoom.
- macOS husker app-ikoner: etter nytt ikon, `touch /Applications/ShowCue.app && killall Dock`. Appen setter også ikonet selv ved oppstart.
- Kjøring fra Xcode gir ingen app-pakke (ikonet hentes da fra ressurspakken ved siden av programfila).
- ⌘0 er brukt («gå til»-cue); Option-tastene gir spesialtegn på norsk tastatur.
- En metode med standardargument (`go(explicitStart: Bool = false)`) oppfyller ikke en protokollkrav `go()` og kan ikke brukes som `() -> Void` (`Button(action: model.go)`). Lag en egen overload uten argument og bruk lukning i knappen.
- ⌘R er brukt av øvelsesmodus (Windows: Ctrl+R).

- SwiftUI: en `ViewBuilder`-blokk tar høyst 10 elementer. En `switch` med mange felt per `case` (inspektørfanene) må gruppere i `VStack`.

## Tester
- Tidsstempler: to filer skrevet rett etter hverandre kan få samme tid på Windows. Sett eldre tid eksplisitt når testen sammenligner.
- Tester med statisk språkstatus (`Loc`) må ikke endre språket globalt (testene kjører parallelt).

## Arbeidsmiljø og git
- Git-proxyen i utviklingsmiljøet er autentisert: et skript med `git push` pusher selv om tokenet er «falskt». Kjør aldri slike skript som test.
- `pkill -f <mønster>` kan drepe skallet som kjører kommandoen (mønsteret står i egen kommandolinje). Bruk prosess-ID.
- `pip download`/verktøy som skriver i arbeidsmappa: en tilfeldig `.whl` ble sjekket inn i 0.11.0. Se over `git status` før commit.
- `git filter-branch` på commits signert av GitHub: begrens området (`<commit>^..main`), ellers skrives hele historikken om.
- En PR med en annen PR-gren som base blir lukket/merget sammen med den; sett base til `main`.
- Byggesjekken på `main` kan feile selv om PR-en var grønn (ustabil test). Utgivelsen stopper da; rett testen i en ny PR.

## Logging
- **Logging må aldri vente på disk eller kaste:** `ShowLog.Record` er det eneste som kalles fra motoren, og det gjør ingen I/O. Ikke kall `Flush`/`Dispose` fra tidsløkka (bare ved avslutning og i tester).
- **`FileShare`:** loggfila holdes åpen mens programmet kjører. Åpne den for lesing med `FileShare.ReadWrite` (`ShowLogExport.ReadFile`), ellers feiler «Åpne eldre logg» på den fila som er i bruk. Skriveren bruker `FileShare.Read` så den kan leses mens den skrives.
- **Mac: `\r\n` er ett tegn:** i Swift er «\r\n» ett `Character`. Gå gjennom `unicodeScalars` ved escaping og CSV, og sjekk `unicodeScalars.contains` i stedet for `contains("\n")`.
- **Regneark og formler:** et CSV-felt som begynner med `= + - @` (også tabulator og CR) kjøres som formel. Tiden i CSV skrives derfor uten «+» foran. Test med `=cmd|…`.
- **Trådlokal kilde:** `ShowLog.Via` gjelder bare tråden den settes på. Hvis en fjernstyring hopper til en annen tråd (`Dispatcher.BeginInvoke`) før den kaller showet, må `Via` settes på den siste tråden (Windows `RemoteControl` gjør det inne i UI-tråd-metodene).

## Nettside (0.26.0)
- `HttpListener` med `http://+:port/` krever administrator (URL-reservasjon); bruk `TcpListener`. `ExclusiveAddressUse = true` hindrer at et annet program deler porten.
- `NWListener` lages uten feil selv om porten er opptatt; feilen kommer først i `stateUpdateHandler` (`.failed`). Tjenerens `onFailure` oppdaterer statuslinja.
- Swift: «\r\n» er ÉN `Character`; del byte-matrisen på CRLF i stedet for å splitte en `String` på tegn. Tolkeren arbeider på byte og avviser alt over ASCII på forhånd.
- Språk i nettsiden: tekstene bygges ved start av tjeneren (ikke per forespørsel), så et språkbytte (som alltid krever omstart) følger med. Nye tekster i `PageTexts` må ha `{{navn}}` i begge malene og engelsk i `i18n/en.json`.
- Skriptet i siden må aldri bruke `innerHTML` med data fra showet (cuenavn kan inneholde `<`); bruk `textContent`. Testen `PagesAreSelfContained` sjekker at siden ikke har `src=`, `href=`, `http://` eller `innerHTML`.
- JSON til siden escaper også `<`, `>` og `&` (og U+2028/2029), så innholdet aldri kan tolkes som HTML selv om det en dag settes inn feil.
- Stresstesten (`tools/stress`) kompilerer `RemoteControl.cs`, så `WebServer.cs` måtte med i `stress.csproj`.

## Scener
- **Filtrert liste og valgt cue:** i WPF setter `DataGrid` `SelectedItem` til null når valgt rad skjules av filteret. Bytte av scene og redigering av scenelista må skje med `_switchingScene` satt, ellers nullstilles GO-markøren til scenen (og «slutt på lista» vises). Sett valgt cue eksplisitt etterpå.
- **Scenenavn i mållister:** `:`, `,`, `;`, `/` og `\` er skilletegn i mål og OSC-adresser og fjernes fra navn (`SceneLogic.CleanName`). Et cuenummer som selv inneholder «:» finnes fortsatt som vanlig nummer hvis scenen før kolonet ikke har cuer.
- Nye cuer, innlimte og flyttede cuer må alltid få `Scene` = aktiv scene (`InsertCues`/`insert`), ellers havner de i en scene som ikke vises.

## Klokke og tid
- `DateTime`-subtraksjon på lokale tidspunkter regner i veggklokketid og ser ikke sommertid: et hopp fra 01:59:59 til 03:00:00 gir «ett sekund». `ClockTriggers.Crossed` sammenligner derfor også faktisk tid (UTC), og Mac sammenligner tidssonens forskyvning før og etter.

## Samspill mellom funksjoner (0.27.1)
Funksjonene i 0.21–0.27 ble slått sammen tekstlig, og feilene satt i skjøtene. Sjekk alltid disse når en ny funksjon rører GO, mål eller cuelista:
- **Mål som «Scene:» er ikke et cuenummer:** `FindByNumber("Akt 2:")` gir null. Hovedvinduet slo opp «gå til»-målet med `FindCue` før `ResolveGoto`, så «gå til scene» ga alltid «fant ikke cue». Bruk `SceneLogic.ResolveGoto` alene.
- **«Gå til» som starter «gå til» uten pause går i evig løkke:** hver kjøring legges i dispatcherkøen (`BeginInvoke` / `DispatchQueue.main.async`) og hopper over dobbel-GO-sperren. På Windows har `Normal`-prioritet foran tegning og inndata, så vinduet fryser. `GotoLoopGuard` stopper kjeden etter 25 hopp tett etter hverandre.
- **To steder som velger «neste cue» må bruke samme regler:** forhåndslastingens planlegger (`PreloadPlanner`) fulgte listen på tvers av scener og hoppet ikke over merkede cuer, mens GO og motoren (`SceneLogic.NextEnabledAfter`, `Rehearsal`) gjør begge deler. Tåler planen feil, er det bare bortkastet arbeid, men hold dem like (testen `PreloadChainNeverLeavesTheScene` og stresstesten «Scenes x rehearsal»).
- **Nettsiden viser én scene:** samme cuenummer kan finnes i flere scener, og siden finner cuer på nummer. Bygg cuelista og posisjonen for aktiv scene.
- **Drivere kan levere NaN:** `LiveRing.Write` slipper bare gjennom endelige samples. Et NaN i mikseren når utgangen.
- **Kontroller som kjører hvert tick (16 ms):** tolk ikke tekst for alle cuer hver gang (klokke-triggere sjekker først om feltet er tomt).
- **Windows og `ExclusiveAddressUse`:** tjeneren lukker først (`Connection: close`), så porten har forbindelser i TIME_WAIT. Stresstesten «Web server sockets» starter tjeneren på nytt på samme port rett etter at klienter har vært koblet til; feiler den, må omstart prøve igjen.
- **Ikke rettet, men kjent (se agentloggen):** ASIO-enhet som mistes (ingen `DriverResetRequest`; må prøves på ekte utstyr), felles PIN-sperre på nettsiden og ingen grense for antall kommandoer etter riktig PIN. Høstens overgang til vintertid (02:xx) utløser en klokketrigger to ganger (veggklokka passerer klokkeslettet to ganger, og hvert intervall er gyldig), og vårens overgang utløser den ikke (hoppet regnes som klokkestilling).

## Rettet i 0.27.2
- **Auto-fortsett-kjeder:** `FireNextAfter` legger neste cue i `ChainDrain` og den ytterste kallen kjører køen i en løkke. Ikke kall `Fire` rekursivt fra `StartActive`; stakken til WPF-tråden er 1 MB.
- **Showloggen ruller til ny fil** ved 5 MB (`OpenFile(continued: true)`). Skriv aldri en «full»-flagg som stopper skrivingen for resten av kjøringen.
- **Loggfilnavn sorteres med `SortKey`** (tid, så løpenummer som tall), ikke som tekst: `(10)` er nyere enn `(2)`, og `(2)` nyere enn navnet uten nummer.
- **Klokketrigger og hang:** `ClockTriggers.Missed` melder (status + logg) en trigger som ble passert i en hang på 2–30 s uten klokkehopp. Cuen startes fortsatt ikke. Klokkestilling, sommertid og dvale gir ingen melding.
- **`Scenes` med feil type** åpner showet på Windows (`TolerantStringListConverter`), som på Mac. Andre felt med samme risiko bør få samme omformer.

## Forhåndsvisning av utgang (Mac, 0.27.3)
- Forhåndsvisningen (`PreviewView`) viser samme lag som utgangsvinduet, men som lag under en vanlig lagdelt `NSView` (ikke «layer-hosting» med det delte rotlaget som visningens eget lag). Lag som legges til før visningen er tegnet bruker `OutputCompositor.previewSize`, ellers får de størrelse null og er usynlige. Ikke bekreftet på ekte maskin: årsaken til en tom forhåndsvisning er ikke funnet med sikkerhet.
- **Touch Bar og emoji-knappen:** kræsj i `NSCharacterPickerTouchBarItem showPopover:` (HIToolbox, null-peker) på macOS 27.2.1, MacBook Pro med Touch Bar, meldt ved trykk på Esc. Feilen er i systemet. `TouchBarGuard` slår av `allowsCharacterPickerTouchBarItem` i tekstfelt-editoren. Ikke bekreftet at det hjelper.

## Forhåndsvisning og flere utganger (Mac, 0.27.4)
- `CueEngine.output(forScreen:)` gir hver skjerm som ikke er standardskjermen sin egen `OutputCompositor` (`extraOutputs`) med eget `previewRoot`. `PreviewView` må vise **alle** (`allOutputs`), ellers er UTGANG-panelet tomt når cuen går til en utvidet skjerm. Utganger opprettes først når en cue bruker dem, så visningen sjekker lista på nytt hver 0,25 s. Den egentlige årsaken til «tom forhåndsvisning» (0.27.0–0.27.3) var trolig dette, ikke lagoppsettet. Ikke bekreftet på ekte maskin.

## Sammenslåing av parallelle grener
- Parallelle funksjonsgrener rører de samme delte stedene (`GO`, `FireNextAfter`, `PreflightCheck.Run`, `CodingKeys`, `AppModel`-didSet, innstillinger). En tekstlig sammenslåing som beholder begge sider gir duplikater som kompilerer feil eller, verre, kompilerer med feil oppførsel. Slå dem sammen semantisk til én versjon og les resultatet; ikke stol på at konfliktløseren «bare tok begge».
- Rekkefølgen på parametere i en felles signatur (`Run(cues, settings, env, scenes, rehearsalMode)`) må velges én gang; oppdater alle kallesteder og tester.
- Sjekk etter sammenslåing: `grep` etter `<<<<<<<`, doble `case`-linjer i `CodingKeys`, doble metoder med samme navn, og at `python3 tools/i18n.py` gir 0 feil. Bare CI kompilerer, så vent på grønn Windows og Mac før merge.

## Fade og dra-og-slipp (0.28.0)
- **CALayer-fade må være en eksplisitt animasjon.** Et lag som er lagt til i samme runde som opasiteten endres, har ikke vært tegnet, så den implisitte animasjonen hoppes over og bildet kommer rett på. `animateOpacity` setter modellverdien uten animasjon og legger på en `CABasicAnimation` fra det som vises nå.
- **Dra og slipp:** `Reorder` flytter bare cuer i målets scene og lar cuer i andre scener stå (lista er flettet). WPF: lagre de dratte cuene i `PreviewMouseLeftButtonDown`, før `DataGrid` endrer valget. SwiftUI: filer fra Finder (`.fileURL`) går foran interne drag (`.plainText`), så et gammelt drag ikke tolkes som fildrop.

