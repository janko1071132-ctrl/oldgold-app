# OldGold

Aplikacja na Maca, która otwiera programy, jakich stary macOS już nie chce uruchomić. Przeciągasz program (albo plik DMG lub ZIP) do okna, OldGold robi jego dopasowaną kopię i ją otwiera. Drugi system nie jest potrzebny, oryginał zostaje bez zmian.

Działa na Macach z procesorem Intel i macOS 11 lub nowszym (na macOS 11 nikt go jeszcze nie uruchomił). Potwierdzone na macOS 12.7.6: Claude 19.39161.7, razem z logowaniem i pisaniem. W chmurze na macOS 15 działały też Google Chrome i GitHub Desktop 4.0.1.

## Jak używać

1. Pobierz plik `.dmg` ze [strony z wydaniami](https://github.com/janko1071132-ctrl/oldgold-app/releases), otwórz go i przeciągnij OldGold do Aplikacji. Przycisk **Code → Download ZIP** daje tylko kod, bez gotowego programu.
2. Kliknij OldGold prawym przyciskiem myszy i wybierz **Otwórz**, bo aplikacja nie jest podpisana u Apple.
3. Przeciągnij program do okna albo kliknij **Add Applications**.
4. Następnym razem kliknij jego kafelek w **My Library**. Oryginał nie jest już potrzebny.

Ograniczenia:

- Nie każdy program ruszy, a funkcje wymagające nowszego macOS mogą nie działać.
- Kopia nie aktualizuje się sama. Nową wersję trzeba pobrać i przeciągnąć, dane zostaną.
- Przeglądarki i programy na Electronie mają osobny folder danych. Otwieraj je z OldGold, bo otwarte inaczej użyją danych zwykłej wersji i mogą je zepsuć. Nie ustawiaj takiej kopii Chrome jako domyślnej przeglądarki.
- macOS może zapytać o hasło do pęku kluczy (na przykład „Claude Safe Storage”), bo kopia ma inny podpis.

Kopie, dane i zapisy błędów są w `~/Library/Application Support/OldGold` (`Aplikacje`, `Dane`, `<nazwa>.log`; komunikaty samego OldGold są w `OldGold.log`).

Co się zmieniło w kolejnych wersjach: [lista zmian](CHANGELOG.md).

---

# Jak powstaje OldGold

## Zasady

- Zanim napiszesz, że coś działa, sprawdź to. Jeśli czegoś nie sprawdziłeś, napisz to wprost.
- Do każdej zmiany w programie zbuduj wersję próbną (ZIP) z właściwego commita. Główny komputer testowy to Mac z Intelem i macOS 12.7.6.
- Nie dodawaj emulacji całego systemu. Próba z QEMU została porzucona, bo zajmuje za dużo miejsca i mocy.

## Jak to działa

| Plik | Co robi |
| --- | --- |
| `Sources/main.swift` | okno i przyjmowanie przeciąganych plików |
| `Sources/RootView.swift` | cały wygląd (SwiftUI): pasek, menu, kafelki, edycja biblioteki (trzy kropki), ustawienia, logowanie, kolory w `Theme` |
| `Sources/Library.swift` | biblioteka programów, otwieranie, lista zablokowanych i sugerowanych |
| `Sources/Catalog.swift` | ręczna lista popularnych programów, które wymagają nowszego macOS |
| `Icons/` | obrazki sugerowanych programów, nazwa pliku to nazwa programu w `Catalog.swift` |
| `Sources/TimeLeft.swift` | szacuje, ile jeszcze potrwa instalacja |
| `Sources/AppUnpacker.swift` | znajduje program w DMG, ZIP, skrócie lub folderze |
| `Sources/AppInspector.swift` | czyta wymaganą wersję macOS i typ procesora |
| `Sources/AppUnlocker.swift` | sprawdza podpis, kopiuje, dopasowuje i podpisuje kopię |
| `Sources/MachOPatcher.swift` | zmienia plik programu |
| `Compat/og.c` | zamienniki tego, czego nie ma w macOS 11 |
| `Tests/main.swift` | testy logiki, wymagają Maca |

Dopasowanie kopii:

1. `spctl` musi zaakceptować oryginał, bo kopia traci podpis producenta.
2. Wymagana wersja macOS jest obniżana w `Info.plist` **i** w samym pliku programu (`LC_BUILD_VERSION`). Samo `Info.plist` nie wystarcza: macOS zwraca błąd -10825.
3. Symbole i biblioteki, których ten macOS nie ma, są oznaczane jako nieobowiązkowe, żeby program w ogóle wystartował. Dodatki `.node` są celowo pomijane.
4. Kopia powstaje bez atrybutów Findera, bo `codesign` je odrzuca, i dostaje podpis ad hoc.

## Budowanie i testy

Na Macu: `./build-app.sh`. Pełny test jest w `.github/workflows/build.yml`: otwiera przez OldGold najnowszego Claude i Chrome na macOS 15. Udawanie starszego systemu: `defaults write local.oldgold macOS 12.7.6`.

Testy działają na Macach GitHuba przy każdym pull requeście. Gotową kopię i zrzuty okna znajdziesz w wyniku testu, w części Artifacts.

Bez Maca da się program zbudować na Linuksie, ale nie uruchomić. Tak powstała wersja 0.7:

- Swift 5.8 dla Linuksa i SDK `MacOSX12.3` z wydań `joseluisq/macosx-sdks`,
- do `usr/lib/swift` w SDK dołóż pliki `apinotes` z repozytorium Swift (gałąź `release/5.8`) i folder `clang/include` kompilatora,
- `swiftc -O -wmo -c -module-name OldGold -swift-version 5 -target x86_64-apple-macosx11.0 -sdk SDK -resource-dir SDK/usr/lib/swift -runtime-compatibility-version none -o og.o Sources/*.swift`,
- połącz `ld64.lld` (`-platform_version macos 11.0 12.3 -syslibroot SDK -LSDK/usr/lib/swift -LSDK/usr/lib -lSystem -lobjc`) i podpisz pakiet `rcodesign sign`,
- plik DMG: `OldGold.app` i skrót do `/Applications` w jednym folderze, potem `xorrisofs -D -l -V OldGold -no-pad -r -dir-mode 0755 -o OldGold.dmg folder`.

## Co dalej

1. **Dopracować wygląd.** Okno z wersji 0.7 było otwierane na macOS 12.7.6. Menu, ustawienia i profil z nowszych wersji sprawdza test na macOS 15. Paska postępu, trzech kropek i kategorii nikt jeszcze nie obejrzał na macOS 12.
2. **Logowanie.** W planie są Google i Apple, a e-mail w ostateczności. Ekran jest, przyciski są wyłączone i mówią to wprost. Potrzeba:
   - Google: klient OAuth typu „Desktop app” z Google Cloud Console (zakłada go właściciel repozytorium), powrót przez `http://127.0.0.1:port`, PKCE. [Dokumentacja](https://developers.google.com/identity/protocols/oauth2/native-app).
   - Apple: najpewniej płatne członkostwo Apple Developer i podpis Developer ID. Niepotwierdzone, sprawdź u Apple.
   - Po zalogowaniu w menu profilu mają być **Account, Settings, Log out**. Bez konta wszystko ma działać dalej.
3. **Do czego ma służyć konto?** To jeszcze nie jest ustalone, a od tego zależy, czy potrzebny jest serwer.
4. **Motywy.** Na razie jest tylko szary. Ustawienia mają dotyczyć wyglądu, a nie profilu.
5. **Lista sugerowanych programów** (77 w 10 kategoriach) jest wpisana ręcznie na podstawie danych Homebrew. Warto pobierać ją z sieci. Większości nikt nie próbował w OldGold. Przy części podany jest link producenta do ostatniej wersji na macOS 12, na przykład Word i Excel. Brakuje programów bez dobrej ikony (między innymi Camtasia, ScreenFlow, Bartender, Maccy) oraz tych, które są instalatorem PKG bez starszej wersji (Acrobat, Teams, OneDrive). Obsługa PKG to dobry następny krok: `pkgutil --expand-full`. Photoshop i reszta Adobe instaluje się tylko przez Creative Cloud.
6. **GitHub Desktop na macOS 12.** Na Macu testowym system zablokował oryginalny plik pobrany przez Operę GX. Oficjalny ZIP działał w chmurze na macOS 15, na macOS 12 jeszcze niepotwierdzony.
7. **Drobny błąd:** przy jednym małym programie w Chrome `MachOPatcher` przypisuje symbole do sąsiedniej biblioteki. Na razie bez skutków, ale zacznij od tego, jeśli Chrome nie ruszy na macOS 12.
8. **Programy pisane w Swifcie na macOS 13+** (na przykład instalator „Install ChatGPT”) padają od razu na macOS 12. Szukają funkcji Swifta w `Foundation`, a w macOS 12 te same funkcje są w `/usr/lib/swift/libswiftFoundation.dylib`. `MachOPatcher` mógłby przepinać je na tę bibliotekę, zamiast oznaczać jako nieobowiązkowe. W logu instalatora dotyczyło to 167 ze 173 braków.
9. **ChatGPT.** Strona pobierania daje instalator, który nie działa. Pełny program na Intela jest pod stałym adresem z `Catalog.swift`. Wersja 26.1218.42203 otworzyła się na macOS 12.7.6, ale padała jej część `codex`. OldGold 0.8 niepotrzebnie zmieniał ten plik (błędnie uznawał `dyld_stub_binder` za brakujący), a `codesign --deep` nie podpisuje ponownie programów w `Resources`, więc macOS go zamykał. Poprawione w 0.9, na macOS 12 jeszcze niepotwierdzone. Dodatki do głosu i sterowania komputerem wymagają macOS 14.
10. **macOS 11.** OldGold ma pomagać też na systemach starszych niż 12, ale nie ma Maca, na którym można to sprawdzić. **Nikt tego nie uruchomił.** `Compat/og.c` to biblioteka z zamiennikami 13 brakujących funkcji i stałych. OldGold kładzie ją obok silnika i podstawia w miejsce CoreFoundation, którą ta biblioteka przekazuje dalej, bo w plikach programów nie ma miejsca na dopisanie nowej biblioteki. Na macOS 12 nie jest używana. Sprawdzone na plikach Claude i ChatGPT: odwołania wskazują, gdzie trzeba. Nieznane pozostają metody Objective-C, których macOS 11 nie ma; te wyjdą dopiero w działaniu. Systemy starsze niż 11 odpadają: brakuje w nich części SwiftUI, na których stoi okno.

Wzór wyglądu to ekran biblioteki GeForce NOW: menu w lewym górnym rogu, samo zdjęcie profilowe po prawej, na początku kafelek z plusem, obok ostatnio uruchomione programy, niżej programy, których ten macOS już nie obsługuje, z miejscem do pobrania. Napisy w programie są po angielsku.

## Ikony programów

Logo należą do ich właścicieli i służą tylko do rozpoznania programu. Ikona Claude pochodzi z samego programu, a pozostałe ze zbiorów [dashboard-icons](https://github.com/homarr-labs/dashboard-icons), [selfhst/icons](https://github.com/selfhst/icons), [lobe-icons](https://github.com/lobehub/lobe-icons) i [simple-icons](https://github.com/simple-icons/simple-icons) oraz z repozytoriów samych programów (OBS, Kdenlive, Rectangle, NetNewsWire, Prism Launcher, Cherry Studio, Hidden Bar, Moonlight). Dla GitHub Desktop użyto znaku GitHuba.

## Licencja

© 2026 janko1071132-ctrl. Kod można czytać, pobierać i uruchamiać do celów niekomercyjnych. Nie wolno go zmieniać ani rozpowszechniać. Dokładne warunki: [PolyForm Strict 1.0.0](LICENSE.md). Licencja nie obejmuje logo w folderze `Icons`. OldGold nie jest powiązany z producentami programów, które otwiera.
