// Prøve av flettingen mellom appen og Safari (etter-ro-04). På en Mac:
//   swiftc ro-ios/Delt/RoInnstillinger.swift ro-tester/flett/main.swift -o /tmp/flett && /tmp/flett
import Foundation

func sjekk(_ hva: String, _ ok: Bool) { print((ok ? "ok    " : "FEIL  ") + hva); if !ok { exit(1) } }
func blokk(_ s: String) -> Blokkering { var b = Blokkering(side: s); b.pusterom = true; return b }

var g = RoInnstillinger()
g.endret = 1
g.blokkert = [blokk("a.example"), blokk("b.example")]
var j = Justering(); j.fjernet = ["#en", "#to"]; j.navn = ["#en": "En", "#to": "To"]
g.sider["a.example"] = j

var app = g, safari = g
app.reklame = false
app.blokkert.removeAll { $0.side == "a.example" }
app.sider["a.example"]!.fjernet = ["#to"]
app.sider["a.example"]!.navn = ["#to": "To"]
safari.endret = 2
safari.blokkert.append(blokk("c.example"))
safari.sider["a.example"]!.mork = "mork"
safari.sider["a.example"]!.fjernet.append("#tre")
safari.sider["b.example"] = { var n = Justering(); n.pauset = true; return n }()

for (hva, ut) in [("appen sist", RoInnstillinger.flett(grunnlag: g, mine: app, deres: safari)),
                  ("Safari sist", RoInnstillinger.flett(grunnlag: g, mine: safari, deres: app))] {
    sjekk("\(hva): bryteren fra appen", !ut.reklame)
    sjekk("\(hva): slettet i appen, lagt til i Safari", ut.blokkert.map(\.side) == ["b.example", "c.example"])
    sjekk("\(hva): begges endringer på samme nettsted", ut.sider["a.example"]?.mork == "mork"
          && Set(ut.sider["a.example"]?.fjernet ?? []) == ["#to", "#tre"])
    sjekk("\(hva): nytt nettsted", ut.sider["b.example"]?.pauset == true)
}
sjekk("ingen endring gir det som lå der", RoInnstillinger.flett(grunnlag: g, mine: g, deres: safari) == safari)
var b = g; b.blokkert[0].modus = "tider"
sjekk("samme ting endret: mine vinner", RoInnstillinger.flett(grunnlag: g, mine: b, deres: safari).blokkert[0].modus == "tider")
