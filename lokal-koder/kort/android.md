<!-- når: android|kotlin|compose -->
## Android og Compose
- Hver hel side ligger i Surface eller Scaffold med farge fra temaet. Ellers skinner siden under igjennom.
- Vis én side om gangen (when på valgt side). Legg aldri en ny side oppå den gamle.
- Farger kommer fra MaterialTheme.colorScheme, aldri faste farger på flater og tekst. Mørkt tema følger da med.
- Ikoner: material-icons-extended er med. Bruk et ikon eller ingenting, aldri forbokstaver.
- Endre aldri tilstand direkte i en @Composable. Bruk onClick, LaunchedEffect eller derivedStateOf. Ellers tegnes siden i ring og appen henger.
- remember(id) når innholdet hører til én rad. rememberSaveable for det som skal overleve at skjermen snus.
- Tilbake virker med både knappen på skjermen og BackHandler.
- Lister er LazyColumn med key = id. Innholdet har luft nederst, så menyen aldri dekker siste rad.
- Skjermbilder: lag SkjermbilderTest med ett bilde per side i build/skjermbilder/, pluss mørkt tema, tom liste, lang tekst og skrift i 1.5x.
