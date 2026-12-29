<!-- når: ios|iphone|swiftui|swift -->
## iPhone og SwiftUI
- Systemets egne deler: NavigationStack, List, Form, .toolbar, .sheet, .searchable, .refreshable. Lag aldri egne linjer øverst eller nederst.
- Trykk er Button, ikke onTapGesture. En knapp i en listerad trenger .buttonStyle(.bordered) eller .borderless, ellers trykkes hele raden.
- Systemskrift (.font(.body)) og systemfarger (.primary, .secondary). Aldri fast skriftstørrelse eller fast svart/hvit.
- Skjermen er 466 × 678 punkter: bred og lav. Tittelen er .inline. Det viktigste synes uten å rulle.
- Tekst brytes over flere linjer. Aldri lineLimit(1) eller truncationMode.
- Tilstand endres bare i handlinger, .task eller .onChange, aldri mens body regnes ut. @State med verdi utenfra settes i init.
- List og ForEach bruker den faste id-en, aldri plassen i lista.
- SF Symbols: bruk bare navn du er sikker på. En knapp med bare symbol har accessibilityLabel.
- Ingen «!» på noe som kan mangle. Bruk guard eller if let.
- Angre er en boble nederst med .overlay. Ingen .alert for å bekrefte.
- Skjermbilder: kall bilde(Forside(…), "1-forsiden") i AboTester/SkjermbilderTest.swift, også med moerk: true, stor: true, tom liste og lange navn.
