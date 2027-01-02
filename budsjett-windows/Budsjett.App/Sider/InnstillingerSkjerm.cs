using Microsoft.UI.Xaml.Automation;

namespace Budsjett.Win.Sider
{
    /// <summary>Innstillingene, med delene som faner som står fast.</summary>
    internal sealed class InnstillingerSkjerm : Skjerm
    {
        private static readonly (string Nokkel, string Navn)[] Faner =
        {
            ("banker", "Banker"), ("kontoer", "Kontoer"), ("skjulte", "Skjulte kontoer"), ("kategorier", "Kategorier"),
            ("regler", "Regler"), ("planlagte", "Planlagte"), ("innlogging", "Innlogging"), ("stemme", "Stemme"), ("sikkerhet", "Sikkerhet"),
        };

        private readonly BankerSide _banker;
        private readonly KategorierSide _kategorier;
        private readonly ReglerSide _regler;
        private readonly HashSet<string> _merket = new HashSet<string>();
        private string _fane;
        private bool _bekreftUtlogging;
        private Stemmepanel? _stemme;

        public InnstillingerSkjerm(Hovedside h, string fane) : base(h)
        {
            _banker = Koble(new BankerSide(h.Lager), hent: false);
            _kategorier = Koble(new KategorierSide(h.Lager), hent: false);
            _regler = Koble(new ReglerSide(h.Lager), hent: false);
            Folg(h.Lager, nameof(Lager.AngreTilbud), nameof(Lager.Feil), nameof(Lager.FeilKode), nameof(Lager.Laster));
            Folg(h.Lager.Planlagte);
            _fane = Kjent(fane);
            Hent();
        }

        public override string Navn => "Innstillinger";

        private static string Kjent(string fane) => Faner.Any(f => f.Nokkel == fane) ? fane : "banker";

        public void Velg(string fane)
        {
            if (_fane == fane)
            {
                return;
            }
            _fane = Kjent(fane);
            _merket.Clear();
            _bekreftUtlogging = false;
            Hent();
            Rull.ChangeView(null, 0, null, true);
            Oppfrisk();
        }

        private void Hent()
        {
            switch (_fane)
            {
                case "regler": L.Kjor(_regler.LastAsync); break;
                case "planlagte": L.Kjor(L.Planlagte.HentAsync); break;
                case "skjulte": L.Kjor(L.HentSkjulteKontoerAsync); break;
            }
        }

        protected override UIElement? Fast() => new Border
        {
            Padding = new Thickness(Ui.Kant, 12, Ui.Kant, 12),
            BorderBrush = Ui.Linje,
            BorderThickness = new Thickness(0, 0, 0, 1),
            Child = Ui.Valg("Innstillinger", Faner.Select(f => f.Navn), Array.FindIndex(Faner, f => f.Nokkel == _fane), v => Velg(Faner[v].Nokkel)),
        };

        protected override void Tegn()
        {
            if (_fane != "stemme" && _stemme != null)
            {
                _stemme.Lytter = false;
                _stemme = null;
            }
            switch (_fane)
            {
                case "kontoer": Kontoer(); break;
                case "skjulte": Skjulte(); break;
                case "kategorier": Kategorier(); break;
                case "regler": Regler(); break;
                case "planlagte": Planlagte(); break;
                case "innlogging": Innlogging(); break;
                case "stemme": Stemmen(); break;
                case "sikkerhet": Sikkerhet(); break;
                default: Banker(); break;
            }
        }

        private void Topp(string tittel, string? tekst, params UIElement?[] knapper) =>
            Innhold.Children.Add(new Todelt(Ui.Stabel(4, Ui.Overskrift(tittel, 20), tekst == null ? null : Ui.Tekst(tekst, 13, Ui.Graa)), Ui.Flyt(knapper)).Marg(Ui.Kant, 20, Ui.Kant, 12));

        // ---- Banker ----

        private void Banker()
        {
            Topp("Bankkoblinger", "Hentes tre ganger om dagen. Forny med BankID hvert halvår.",
                Ui.Knapp(L.Synker ? "Henter" : "Hent", () => L.Kjor(L.SynkAsync), "\uE72C", hjelp: "Hent fra banken nå (Ctrl+Shift+R)", paa: !L.Synker),
                Ui.Hovedknapp("Koble til bank", () => H.Aapne(new KobleBankSkjerm(H, null)), "\uE710"));
            if (_banker.Banker.Count == 0)
            {
                Innhold.Children.Add(Ui.Avsnitt("Ingen banker koblet til"));
                return;
            }
            foreach (Bankrute b in _banker.Banker)
            {
                Kobling k = b.Kobling;
                Button forny = Ui.Knapp("Forny", () => H.Aapne(new KobleBankSkjerm(H, k.Bank)), hjelp: "Forny samtykket med BankID");
                AutomationProperties.SetName(forny, "Forny " + k.Bank);
                Button fjern = Ui.Knapp("Fjern", () => _banker.Fjern(k), hjelp: "Kontoene og kjøpene blir liggende");
                AutomationProperties.SetName(fjern, "Fjern " + k.Bank);
                Innhold.Children.Add(Ui.Listerad(Ui.Kolonner(16, new double[] { -1, 0 },
                    Ui.Stabel(3,
                        Ui.Flyt(Ui.Tekst(k.Bank, 15), Ui.Merke(k.StatusTekst, k.StatusFarge)),
                        k.FeilTekst == null ? null : Ui.Tekst(k.FeilTekst, 13, Ui.Farge(Fargetone.Oransje)),
                        k.SamtykkeTekst == null ? null : Ui.Tekst(k.SamtykkeTekst, 13, b.SamtykkeFarge == Fargetone.Oransje ? Ui.Farge(Fargetone.Oransje) : Ui.Graa),
                        b.SistHentet == null ? null : Ui.Tekst(b.SistHentet, 13, Ui.Graa)),
                    Ui.Rad(8, forny, fjern).Med(p => p.VerticalAlignment = VerticalAlignment.Center)), 12));
            }
        }

        // ---- Sikkerhet ----

        private void Sikkerhet()
        {
            Topp("Sikkerhet", "Budsjettet ligger på PC-en og låses opp ved å godkjenne på iPhone.");
            if (H.Pc is not PcKlient pc)
            {
                Innhold.Children.Add(Ui.Avsnitt("Ikke med i prøvedata"));
                return;
            }
            TextBox adresse = Ui.Felt("Adresse til PC-en", pc.Adresse, _ => { }, bredde: 380);
            adresse.IsSpellCheckEnabled = false;
            TextBlock feil = Ui.Tekst("Adressen må slutte på ts.net", 13, Ui.Farge(Fargetone.Oransje));
            feil.Visibility = Visibility.Collapsed;
            void Lagre()
            {
                // Tomt felt fjerner ikke adressen ved et uhell
                if (adresse.Text.Trim().Length == 0 || adresse.Text.Trim() == pc.Adresse)
                {
                    feil.Visibility = Visibility.Collapsed;
                    return;
                }
                feil.Visibility = pc.SettAdresse(adresse.Text) ? Visibility.Collapsed : Visibility.Visible;
                L.Kjor(H.SporPcAsync);
            }
            adresse.LostFocus += (_, _) => Appvert.Vern("Adresse til PC-en", Lagre);
            Ui.VedEnter(adresse, Lagre);
            Innhold.Children.Add(Ui.Stabel(4, adresse, feil).Marg(Ui.Kant, 0, Ui.Kant, 12));
            if (!pc.IBruk)
            {
                return;
            }
            (string hentet, bool gammel) = PcTekst.Hentet(pc.SistHentet, L.Naa);
            Innhold.Children.Add(Ui.Tekst(hentet, 13, gammel ? Ui.Farge(Fargetone.Oransje) : Ui.Graa).Marg(Ui.Kant, 0, Ui.Kant, 12));
            ComboBox etter = Ui.Rullevalg("Lås etter", new[] { ("15", "15 minutter"), ("30", "30 minutter"), ("60", "1 time"), ("120", "2 timer"), ("240", "4 timer") },
                pc.LaasEtterMin.ToString(), v => L.Kjor(() => PcValget(() => pc.SettLaasetidAsync(int.Parse(v)))), overskrift: true, minst: 180);
            etter.IsEnabled = pc.Apen;
            Innhold.Children.Add(etter.Marg(Ui.Kant, 0, Ui.Kant, 12));
            Innhold.Children.Add(Ui.Rad(8, Ui.Knapp("Lås nå", () => L.Kjor(() => PcValget(() => pc.LaasAsync())), "\uE72E", paa: pc.Apen)).Marg(Ui.Kant, 0, Ui.Kant, 20));
        }

        private async Task PcValget(Func<Task> gjor)
        {
            try
            {
                await gjor();
            }
            catch (PcFeil f)
            {
                Feilbanner.Vis("Budsjett på PC-en", f.Kode, f.Message, () => PcValget(gjor), f);
            }
            Oppfrisk();
        }

        // ---- Kontoer ----

        private void Kontoer()
        {
            Topp("Kontoer", null, Ui.Hovedknapp("Legg til konto for hånd", () => H.Aapne(new NyKontoSkjerm(H)), "\uE710"));
            if (L.Kontoer.Count == 0)
            {
                Innhold.Children.Add(Ui.Avsnitt("Ingen kontoer ennå"));
            }
            foreach (Konto k in L.Kontoer)
            {
                Button navn = Ui.Knapp("Endre navn", null, "\uE70F");
                AutomationProperties.SetName(navn, "Endre navn på " + k.Navn);
                navn.Click += (_, _) => Kategorivelger.Skriv(navn, "Navn på kontoen", k.Navn, "Lagre det nye navnet", t => t.Trim().Length > 0, t => L.Kjor(() => L.EndreKontoAsync(k, navn: t.Trim())));
                Button skjul = Ui.Knapp("Skjul", () => L.Kjor(() => L.SkjulKontoAsync(k)));
                AutomationProperties.SetName(skjul, "Skjul " + k.Navn);
                ComboBox type = Ui.Rullevalg("Type for " + k.Navn, (Konto.Typer.Contains(k.Type) ? Konto.Typer : Konto.Typer.Append(k.Type)).Select(t => (t, Konto.Navnet(t))), k.Type, v => L.Kjor(() => L.EndreKontoAsync(k, type: v)), overskrift: false, minst: 150);
                CheckBox med = Ui.Avkryssing("I budsjettet", k.Navn + " er i budsjettet", k.PaBudsjett, v => L.Kjor(() => L.EndreKontoAsync(k, paBudsjett: v)));
                Innhold.Children.Add(Ui.Listerad(Ui.Stabel(8,
                    Ui.Kolonner(16, new double[] { -1, 0 }, Ui.Stabel(1, Ui.Tekst(k.Navn, 15), k.Bank == null ? null : Ui.Liten(k.Bank)), Ui.Tall(Fmt.Belop(k.Saldo))),
                    Ui.Flyt(type, med, navn, skjul).Med(f => f.Mellomrom = 14)), 12));
            }
            if (L.SkjulteKontoer.Count > 0)
            {
                Innhold.Children.Add(Ui.Knapperad(Ui.Tekst("Skjulte kontoer " + L.SkjulteKontoer.Count, 14, Ui.Lenke), "Skjulte kontoer", () => Velg("skjulte")));
            }
        }

        private void Skjulte()
        {
            Topp("Skjulte kontoer", "De teller ikke i budsjettet eller nettoformuen, men kjøpene er tatt vare på.");
            if (L.SkjulteKontoer.Count == 0)
            {
                Innhold.Children.Add(Ui.Avsnitt("Ingen skjulte kontoer"));
            }
            foreach (SkjultKonto k in L.SkjulteKontoer)
            {
                Button vis = Ui.Knapp("Vis igjen", () => L.Kjor(() => L.VisKontoIgjenAsync(k)), "\uE7B3");
                AutomationProperties.SetName(vis, "Vis " + k.Navn + " igjen");
                Innhold.Children.Add(Ui.Listerad(Ui.Kolonner(16, new double[] { -1, 0 },
                    Ui.Stabel(1, Ui.Tekst(k.Navn), Ui.Liten(string.Join(" · ", new[] { Konto.Navnet(k.Type), k.Bank }.Where(s => !string.IsNullOrEmpty(s))))), vis)));
            }
        }

        // ---- Kategorier ----

        private void Kategorier()
        {
            Button gruppe = Ui.Hovedknapp("Ny gruppe", null, "\uE710");
            gruppe.Click += (_, _) => Kategorivelger.Skriv(gruppe, "Navn på gruppen", "", "Lag gruppen", t => t.Trim().Length > 0, t => L.Kjor(() => _kategorier.NyGruppeAsync(t)));
            Topp("Kategorier", "En skjult kategori er borte fra budsjettet, men beholder kjøpene sine.", gruppe);
            foreach (Kategorigruppe g in _kategorier.Grupper)
            {
                Button ny = Ui.Knapp("Ny kategori", null, "\uE710");
                AutomationProperties.SetName(ny, "Ny kategori i " + g.Gruppe.Navn);
                AutomationProperties.SetAutomationId(ny, "ny-" + g.Gruppe.Id);
                ny.Click += (_, _) => Kategorivelger.Skriv(ny, "Ny kategori i " + g.Gruppe.Navn, "", "Lag kategorien", KategorierSide.GyldigNavn, t => L.Kjor(() => _kategorier.NyKategoriAsync(g.Gruppe.Id, t)), KategorierSide.Hjelpetekst);
                Innhold.Children.Add(Ui.Gruppe(g.Gruppe.Navn, null, ny));
                foreach (KategoriInfo k in g.Kategorier)
                {
                    Button navn = Ui.Knapp("Endre navn");
                    AutomationProperties.SetName(navn, "Endre navn på " + k.Navn);
                    AutomationProperties.SetAutomationId(navn, "navn-" + k.Id);
                    navn.Click += (_, _) => Kategorivelger.Skriv(navn, "Navn på kategorien", k.Navn, "Lagre det nye navnet", KategorierSide.GyldigNavn, t => L.Kjor(() => _kategorier.EndreNavnAsync(k, t)), KategorierSide.Hjelpetekst);
                    Button skjul = Ui.Knapp(k.Skjult ? "Vis" : "Skjul", () => L.Kjor(() => _kategorier.SettSkjultAsync(k, !k.Skjult)));
                    skjul.MinWidth = 70;
                    AutomationProperties.SetName(skjul, (k.Skjult ? "Vis " : "Skjul ") + k.Navn);
                    AutomationProperties.SetAutomationId(skjul, "skjul-" + k.Id);
                    Innhold.Children.Add(Ui.Listerad(Ui.Kolonner(16, new double[] { -1, 0 },
                        Ui.Rad(10, Ui.Tekst(k.Navn, 14, k.Skjult ? Ui.Graa : null), k.Skjult ? Ui.Merke("Skjult") : null), Ui.Rad(8, navn, skjul)), 5));
                }
            }
        }

        // ---- Regler ----

        private void Regler()
        {
            _merket.IntersectWith(_regler.Regler.Select(r => r.Id));
            Topp("Regler", ReglerSide.Hjelpetekst, _regler.Regler.Count == 0 ? null
                : Ui.Knapp(_merket.Count == 0 ? "Slett valgte" : $"Slett {_merket.Count} valgte", SlettRegler, "\uE74D", hjelp: "Delete", paa: _merket.Count > 0));
            if (_regler.Regler.Count == 0)
            {
                Innhold.Children.Add(_regler.Lastet ? Ui.Tomt(ReglerSide.TomTittel, ReglerSide.TomTekst) : Ui.Venter(_regler));
                return;
            }
            double[] bredder = { 28, -3, -2, 34 };
            Innhold.Children.Add(Ui.Listerad(Ui.Kolonner(12, bredder, null, Ui.Liten("Mottaker inneholder"), Ui.Liten("Kategori")), 2).Med(b => b.MinHeight = 32));
            foreach (Regel r in _regler.Regler)
            {
                Innhold.Children.Add(Ui.Listerad(Ui.Kolonner(12, bredder,
                    Merk(r.Id, r.Monster), Ui.Tekst(r.Monster), Ui.Tekst(r.Kategori ?? "Uten kategori", 14, r.Kategori == null ? Ui.Graa : null),
                    Ui.Ikonknapp("\uE74D", "Slett regelen for " + r.Monster, () => _regler.Slett(new[] { r.Id }))), 4));
            }
        }

        private CheckBox Merk(string id, string navn)
        {
            CheckBox b = Ui.Avkryssing(null, "Merk " + navn, _merket.Contains(id), paa =>
            {
                if (paa)
                {
                    _merket.Add(id);
                }
                else
                {
                    _merket.Remove(id);
                }
                Oppfrisk();
            });
            AutomationProperties.SetAutomationId(b, "merk-" + id);
            return b;
        }

        private void SlettRegler()
        {
            _regler.Slett(_merket.ToList());
            _merket.Clear();
        }

        // ---- Planlagte ----

        private void Planlagte()
        {
            Planlagte p = L.Planlagte;
            List<Planlagt> valgte = p.Rader.Where(r => _merket.Contains(r.Id)).ToList();
            Topp("Planlagte", "Føres i budsjettet av seg selv på datoen.",
                p.Rader.Count == 0 ? null : Ui.Knapp(valgte.Count == 0 ? "Slett valgte" : $"Slett {valgte.Count} valgte", SlettPlanlagte, "\uE74D", hjelp: "Delete", paa: valgte.Count > 0),
                Ui.Hovedknapp("Ny planlagt", () => H.Aapne(new PlanlagtSkjerm(H, null)), "\uE710", hjelp: "Ctrl+Shift+N"));
            if (p.Rader.Count == 0)
            {
                Innhold.Children.Add(Ui.Tomt(Budsjett.Core.Planlagte.TomTittel, Budsjett.Core.Planlagte.TomTekst));
                return;
            }
            foreach (Planlagt r in p.Rader)
            {
                var knapp = Ui.Knapperad(Ui.Kolonner(14, new double[] { 28, 76, -1, 0 }, null, Ui.Tekst(p.DatoTekst(r), 13, Ui.Graa),
                    Ui.Stabel(1, Ui.Tekst(r.Navn), Ui.Liten(r.GjentasTekst + " · " + p.KategoriTekst(r))), Ui.Tall(r.BelopTekst, Ui.Farge(r.Farge))),
                    $"{r.Navn}, {p.DatoTekst(r)}, {r.BelopTekst}, {r.GjentasTekst}", () => H.Aapne(new PlanlagtSkjerm(H, r)));
                AutomationProperties.SetAutomationId(knapp.Child, "planlagt-" + r.Id);
                CheckBox merk = Merk(r.Id, r.Navn);
                merk.HorizontalAlignment = HorizontalAlignment.Left;
                merk.Margin = new Thickness(Ui.Kant, 0, 0, 0);
                var g = new Grid();
                g.Children.Add(knapp);
                g.Children.Add(merk);
                g.ContextFlyout = Ui.Meny(Ui.Punkt("Rediger", () => H.Aapne(new PlanlagtSkjerm(H, r)), "\uE70F"), Ui.Punkt("Slett", () => p.Slett(new[] { r }), "\uE74D"));
                Innhold.Children.Add(g);
            }
        }

        private void SlettPlanlagte()
        {
            L.Planlagte.Slett(L.Planlagte.Rader.Where(r => _merket.Contains(r.Id)).ToList());
            _merket.Clear();
        }

        // ---- Innlogging ----

        private void Innlogging()
        {
            Topp("Innlogging", L.Innlogget ? "Samme innlogging som Gjøreliste. Bankene er koblet på serveren og følger kontoen." : "Bruk samme innlogging som i Gjøreliste.");
            if (L.Innlogget)
            {
                Innhold.Children.Add(Ui.Listerad(Ui.Kolonner(16, new double[] { -1, 0 }, Ui.Tekst("Logget inn som"), Ui.Tekst(L.Konto ?? "ukjent konto"))));
                int n = L.Ko.Count;
                if (n > 0)
                {
                    Innhold.Children.Add(Ui.Listerad(Ui.Kolonner(16, new double[] { -1, 0 }, Ui.Tekst("Endringer som venter på nett"), Ui.Tall(n.ToString()))));
                }
                string antall = n == 1 ? "1 endring" : n + " endringer";
                if (L.LoggUtNarSendt)
                {
                    Innhold.Children.Add(Ui.Avsnitt(n == 1 ? "Logger ut når 1 endring er sendt" : $"Logger ut når {n} endringer er sendt"));
                }
                else if (_bekreftUtlogging && n > 0)
                {
                    // Bare når noe går tapt. Valgene står på siden, ikke i en boks
                    Innhold.Children.Add(Ui.Stabel(10, Ui.Tekst(antall + " er ikke sendt ennå."), Ui.Flyt(
                        Ui.Hovedknapp("Logg ut når de er sendt", () => L.Kjor(L.LoggUtNarKoErSendtAsync)),
                        Ui.Knapp($"Logg ut og kast {antall}", () => L.Kjor(L.LoggUtAsync)),
                        Ui.Knapp("Avbryt", () =>
                        {
                            _bekreftUtlogging = false;
                            Oppfrisk();
                        }))).Marg(Ui.Kant, 16, Ui.Kant, 8));
                }
                else
                {
                    Innhold.Children.Add(Ui.Knapp("Logg ut", () =>
                    {
                        if (L.Ko.Count > 0)
                        {
                            _bekreftUtlogging = true;
                            Oppfrisk();
                        }
                        else
                        {
                            // Tar med det som er på vei, og en sletting som venter på angre-tiden
                            L.Kjor(L.LoggUtNarKoErSendtAsync);
                        }
                    }, "\uF3B1").Marg(Ui.Kant, 16, Ui.Kant, 8));
                }
            }
            Innhold.Children.Add(Ui.Gruppe("Om appen"));
            Innhold.Children.Add(Ui.Listerad(Ui.Kolonner(16, new double[] { -1, 0 }, Ui.Tekst("Versjon"), Ui.Tekst(UpdateService.Felles.DenneVersjonen, 14, Ui.Graa))));
            Innhold.Children.Add(Ui.Knapperad(Ui.Tekst(OmMetoden.Tittel), OmMetoden.Tittel, () => H.Aapne(new OmSkjerm(H))));
        }

        // ---- Stemme ----

        private void Stemmen()
        {
            Topp("Stemme", "Trykk på mikrofonen eller Ctrl+M. Lyden gjøres om til tekst på PC-en og lagres ikke.");
            if (_stemme == null)
            {
                _stemme = new Stemmepanel { Lytter = !Vert.Prove };
                // Siden har alt overskriften «Stemme»
                if (_stemme.Content is Panel p && p.Children.FirstOrDefault() is TextBlock tittel)
                {
                    tittel.Visibility = Visibility.Collapsed;
                }
            }
            _stemme.Margin = new Thickness(Ui.Kant, 4, Ui.Kant, 12);
            Innhold.Children.Add(Ui.Gjenbruk(_stemme));
            Innhold.Children.Add(Ui.Gruppe("Du kan si"));
            foreach ((string si, string gjor) in new[]
            {
                ("Fordel 500 til dagligvarer", "Setter beløpet i Fordelt. «Legg til 200 på dagligvarer» øker det"),
                ("Flytt 200 fra kafé til dagligvarer", "Flytter i budsjettet, aldri i banken. Er kategorien åpen, holder det med «flytt 200 fra kafé»"),
                ("Fordel automatisk", "Dekker mål og forbruk"),
                ("Vis dagligvarer", "Åpner kategorien"),
                ("Neste måned, gå til mars", "Bytter måned"),
                ("Søk etter bakeri", "Søker i alle transaksjoner"),
                ("Til gjennomgang, plan, framover, inntekter", "Åpner siden"),
                ("Godta alle", "Godtar forslagene som har kategori"),
                ("Ny transaksjon, hent fra banken", "Som knappene"),
                ("Angre", "Angrer det siste"),
            })
            {
                Innhold.Children.Add(Ui.Listerad(Ui.Kolonner(16, new double[] { -1, -1 }, Ui.Tekst("«" + si + "»"), Ui.Tekst(gjor, 13, Ui.Graa)), 7).Med(b => b.MinHeight = 38));
            }
        }

        public override bool Tast(Windows.System.VirtualKey tast, bool ctrl, bool shift)
        {
            if (tast != Windows.System.VirtualKey.Delete || _merket.Count == 0)
            {
                return false;
            }
            if (_fane == "regler")
            {
                SlettRegler();
                return true;
            }
            if (_fane == "planlagte")
            {
                SlettPlanlagte();
                return true;
            }
            return false;
        }

        public override void Rydd()
        {
            if (_stemme != null)
            {
                _stemme.Lytter = false;
            }
            base.Rydd();
        }
    }

    /// <summary>Innloggingen, midt i vinduet. Går gjennom motoren, som henter tallene etterpå.</summary>
    internal sealed class Innloggingsskjerm : Grid
    {
        private readonly Lager _lager;
        private readonly TextBox _epost;
        private readonly PasswordBox _passord;
        private readonly Button _knapp;
        private readonly TextBlock _feil = Ui.Tekst("", 13, Ui.Farge(Fargetone.Oransje));
        private readonly StackPanel _passordside;
        private readonly StackPanel _kodeside;
        private readonly TextBox _kode = new();
        private readonly TextBlock _kodefeil = Ui.Tekst("", 13, Ui.Farge(Fargetone.Oransje));

        public Innloggingsskjerm(Lager lager, Action? lukk)
        {
            _lager = lager;
            Background = Ui.Bakgrunn;
            RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
            RowDefinitions.Add(new RowDefinition { Height = new GridLength(1, GridUnitType.Star) });
            Children.Add(new Border { Background = Ui.Toppfarge, Padding = new Thickness(Ui.Kant, 14, Ui.Kant, 18), Child = Ui.Overskrift("Budsjett", 32, Ui.Topptekst) });

            _epost = Ui.Felt("E-post", lager.Innstillinger.Epost ?? "", _ => Vurder());
            _epost.InputScope = new Microsoft.UI.Xaml.Input.InputScope { Names = { new Microsoft.UI.Xaml.Input.InputScopeName(Microsoft.UI.Xaml.Input.InputScopeNameValue.EmailSmtpAddress) } };
            _epost.IsSpellCheckEnabled = false;
            _passord = new PasswordBox { Header = "Passord" };
            Ui.Navn(_passord, "Passord");
            _passord.PasswordChanged += (_, _) => Vurder();
            _knapp = Ui.Hovedknapp("Logg inn", () => _lager.Kjor(LoggInnAsync));
            _knapp.HorizontalAlignment = HorizontalAlignment.Stretch;
            _knapp.MinHeight = 38;
            Ui.VedEnter(_epost, () => _passord.Focus(FocusState.Keyboard));
            _passord.KeyDown += (_, e) =>
            {
                if (e.Key == Windows.System.VirtualKey.Enter && _knapp.IsEnabled)
                {
                    e.Handled = true;
                    _lager.Kjor(LoggInnAsync);
                }
            };
            _feil.Visibility = Visibility.Collapsed;
            _passordside = Ui.Stabel(16,
                Ui.Overskrift("Logg inn"),
                Ui.Tekst("Bruk samme innlogging som i Gjøreliste. Uten den kan appen ikke hente budsjettet.", 14, Ui.Graa),
                _epost, _passord, _feil, _knapp,
                lukk == null ? null : Ui.Knapp("Se tallene fra sist", lukk));

            // Koden fra kode-appen, etter riktig passord (tofaktor, Tor 29.12.2026)
            _kodefeil.Visibility = Visibility.Collapsed;
            Button tilbake = Ui.Knapp("Tilbake", () =>
            {
                _lager.AvbrytKode();
                VisRiktig();
                _passord.Focus(FocusState.Programmatic);
            });
            tilbake.HorizontalAlignment = HorizontalAlignment.Left;
            _kodeside = Ui.Stabel(16, Ui.Overskrift(Kodefelt.Tittel), Ui.Tekst(Kodefelt.Forklaring, 14, Ui.Graa), _kode, _kodefeil, tilbake);
            Kodefelt.Koble(_kode, _kodefeil, _lager.BekreftKodeAsync, () =>
            {
                VisRiktig();
                if (!_lager.Innlogget && !_lager.VenterPaaKode)
                {
                    _feil.Text = _kodefeil.Text;
                    _feil.Visibility = Visibility.Visible;
                }
            });
            foreach (StackPanel s in new[] { _passordside, _kodeside })
            {
                s.Width = 380;
                s.HorizontalAlignment = HorizontalAlignment.Center;
                s.VerticalAlignment = VerticalAlignment.Center;
                SetRow(s, 1);
                Children.Add(s);
            }
            VisRiktig();
            Loaded += (_, _) => (_lager.VenterPaaKode ? _kode : _epost.Text.Length == 0 ? (Control)_epost : _passord).Focus(FocusState.Programmatic);
            Vurder();
        }

        private void VisRiktig()
        {
            bool venter = _lager.VenterPaaKode;
            _passordside.Visibility = venter ? Visibility.Collapsed : Visibility.Visible;
            _kodeside.Visibility = venter ? Visibility.Visible : Visibility.Collapsed;
        }

        private void Vurder() => _knapp.IsEnabled = _epost.Text.Trim().Length > 0 && _passord.Password.Length > 0;

        private async Task LoggInnAsync()
        {
            _knapp.IsEnabled = false;
            _feil.Visibility = Visibility.Collapsed;
            try
            {
                if (await _lager.LoggInnAsync(_epost.Text, _passord.Password))
                {
                    _passord.Password = "";
                    return;
                }
                if (_lager.VenterPaaKode)
                {
                    _passord.Password = "";
                    _kodefeil.Visibility = Visibility.Collapsed;
                    VisRiktig();
                    _kode.Focus(FocusState.Programmatic);
                    return;
                }
                // Rett ved feltet, der det kan rettes
                _feil.Text = _lager.Feil ?? "Innloggingen gikk ikke. Prøv igjen.";
                _feil.Visibility = Visibility.Visible;
            }
            finally
            {
                Vurder();
            }
        }
    }
}
