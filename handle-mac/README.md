# Handle for Mac

Mac-utgaven av den delte handlelista (Tor 22.12.2026). Samme app i App Store Connect som iPhone («Huskelista», bundle-ID `no.sparhell.handle`), bygget av `.github/workflows/handle-mac.yml`.

- Data, rad, «Handlet», angre-boble og innstillinger: `felles/Handle/`. Innloggingen: `handle-ios/Handle/HandleInnlogging.swift`.
- `HandleMac/HandleMacVindu.swift`: vinduet, smalt og bredt. `HandleKommandoer.swift`: menyer og hurtigtaster.
- Design og Tors valg: `handle-ios/DESIGN.md`, «Mac (22.12.2026)».

**Før første opplasting:** macOS må legges til på Huskelista i App Store Connect (Add Platform → macOS), ellers feiler opplastingen.
