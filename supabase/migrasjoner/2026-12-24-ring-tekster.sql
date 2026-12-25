-- «Ring meg»: all ordlyd i databasen (Tor 24.12.2026). Endres her uten ny appversjon.
insert into public.config (id, tekst) values ('ring_tekster', $json${
 "ofreord": "Hei, ",
 "ventetid_ms": "600",
 "navn": "Husk: {tittel}",
 "innledning": "Dette er en påminnelse om følgende gjøremål: ",
 "sporsmal": " Si gjort eller ikke nå.",
 "bedt_av": " {hvem} ba deg om det.",
 "gjort": "Krysset av.",
 "ikke_naa": "Lagt bort.",
 "uten_svar": "Den blir stående.",
 "avslutning": "God tur.",
 "prove": "Dette er et prøveanrop fra Gjøreliste.",
 "prove_gjort": "Jeg hørte gjort. Alt virker.",
 "prove_ikke_naa": "Jeg hørte ikke nå. Alt virker.",
 "prove_uten_svar": "Jeg hørte ikke noe svar.",
 "handle_navn": "Handle: {vare}",
 "handle_navn_flere": "Handle: {vare} og {antall} til",
 "handle_liste": "Du er ved {butikk}. På handlelista står: {varer}.",
 "handle_igjen": "En gang til: {varer}."
}$json$)
on conflict (id) do nothing;
