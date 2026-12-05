# PhoneSnap

En native Mac-app för snabba bilder och videor från iPhone via Apples Continuity Camera. macOS 14 eller senare. Inga externa bibliotek eller molntjänster.

## Kör

```sh
./scripts/build.sh
open build/PhoneSnap.app
```

Appen kan flyttas till Program. Den måste vara igång för att det globala kortkommandot ska fungera; stängning av fönstret lämnar den i menyraden. Avsluta via menyraden eller ⌘Q.

- **⌘⇧2:** öppna kamerafönstret. En befintlig tagning ligger kvar tills du väljer Ta om.
- **Mellanslag:** tryck och släpp för foto. Håll över 0,28 sekunder för att starta video, släpp för att avsluta.
- **Bild:** dra en rektangel för beskärning. Dra igen för en ny markering eller välj Återställ. Kopiering och sparande använder markeringen.
- **Video:** granska med uppspelningskontrollerna. Ingen beskärning.
- **⌘C:** kopiera bilden som PNG eller videon som en filreferens.
- **⌘S:** spara PNG respektive MOV. **⌘R:** ta om.
- **Escape:** avsluta pågående inspelning, annars stäng fönstret.
- Mikrofonknappen slår på ljud för video (systemets standardmikrofon). Ljud är av från början.

Video på urklipp fungerar i program som accepterar inklistrade filer, exempelvis Finder. Videofilerna behålls i `~/Library/Caches/PhoneSnap` även efter Ta om, så filreferensen på urklipp fortsätter fungera. De rensas inte automatiskt av appen. Sparade filer påverkas inte av cache-rensning. Bilder och video behandlas lokalt.

## iPhone

Använd samma Apple-konto med tvåfaktorsautentisering på Mac och iPhone. Slå på Wi-Fi och Bluetooth och aktivera Kontinuitetskamera under iPhones Inställningar → Allmänt → AirPlay och kontinuitet. Ha iPhone nära och låst; USB är ett alternativ. Välj iPhone i appens kamerameny. Macens kamera kan användas som reserv.

Apple hanterar tillgänglighet, anslutning och strömning. Appen kan inte kringgå iPhones krav för Continuity Camera eller fjärröppna en otillgänglig iPhone-kamera. Se [Apples dokumentation](https://developer.apple.com/documentation/avfoundation/supporting-continuity-camera-in-your-macos-app).

Tillåt kamera vid första starten. Mikrofonbehörighet efterfrågas endast när ljud aktiveras. Om åtkomst nekats: Systeminställningar → Integritet och säkerhet.

## Utveckling och kontroll

```sh
CLANG_MODULE_CACHE_PATH="$PWD/.build/ModuleCache" SWIFTPM_MODULECACHE_OVERRIDE="$PWD/.build/ModuleCache" swift test --disable-sandbox --build-system native -Xswiftc -disable-sandbox
open build/PhoneSnap.app --args --demo
```

`--demo` öppnar en syntetisk testbild för granskning av beskärning, sparande och kopiering utan kamera. Byggskriptet skapar en lokalt ad hoc-signerad app; distribution till andra Macar behöver Developer ID-signering och notarization.

Manuell hårdvarukontroll: anslut iPhone, prova kort tryck och långt tryck, släpp strax efter inspelningsstart, byt kamera, stäng fönstret under strömning, testa frånkoppling samt spara och klistra in båda medietyperna. Dessa steg kräver en tillgänglig kamera och systembehörigheter.

## Skärminspelning

Välj **Skärm** längst upp (macOS 15+). Slå på **Systemljud** för ljud från appar och valfritt **Mikrofon** för din röst. Tryck **Välj område**, dra en rektangel på valfri skärm och släpp. Efter tre sekunder startar inspelningen. Esc avbryter områdesvalet; Avbryt eller ⌘⇧2 avbryter nedräkningen.

Tryck **Stopp** i den flytande kontrollen, **Stoppa skärminspelning** i menyraden eller **⌘⇧2** för att avsluta. Vänta tills filen är färdig; då öppnas videogranskningen med uppspelning, Spara som, Copy to Clipboard och Visa i Finder. Appen behåller en MP4-fil under `~/Library/Caches/PhoneSnap`. Spara till en egen mapp för permanent lagring. Inspelningen är H.264, 30 fps och högst 3840 pixlar på längsta sidan. Systemljud och mikrofon kan användas var för sig eller tillsammans. PhoneSnaps fönster och eget ljud exkluderas.

Första gången krävs macOS-tillstånd för **Skärm- och systemljudinspelning**, samt mikrofontillstånd om mikrofonen används. Vid nekad behörighet visar appen ett fel; tillåt PhoneSnap i Systeminställningar → Integritet och säkerhet och försök igen. Kameraläget fungerar fortfarande på macOS 14.
