def pdf(sider,rot=None):
    o=[b"<</Type/Catalog/Pages 2 0 R>>",None,b"<</Type/Font/Subtype/Type1/BaseFont/Helvetica/Encoding/WinAnsiEncoding>>"]
    kids=[]
    for i,t in enumerate(sider):
        s=("BT /F1 24 Tf 72 700 Td (%s) Tj ET"%t).encode('cp1252')
        o.append(b"<</Length %d>>stream\n"%len(s)+s+b"\nendstream"); c=len(o)
        o.append(b"<</Type/Page/Parent 2 0 R/MediaBox[0 0 595 842]/Contents %d 0 R/Resources<</Font<</F1 3 0 R>>>>%s>>"%(c,b"/Rotate 90" if rot==i else b"")); kids.append(len(o))
    o[1]=b"<</Type/Pages/Count %d/Kids[%s]>>"%(len(kids),b" ".join(b"%d 0 R"%k for k in kids))
    ut=b"%PDF-1.4\n"; pos=[]
    for n,x in enumerate(o,1): pos.append(len(ut)); ut+=b"%d 0 obj\n"%n+x+b"\nendobj\n"
    xr=len(ut); ut+=b"xref\n0 %d\n0000000000 65535 f \n"%(len(o)+1)+b"".join(b"%010d 00000 n \n"%p for p in pos)
    return ut+b"trailer<</Size %d/Root 1 0 R>>\nstartxref\n%d\n%%%%EOF\n"%(len(o)+1,xr)
import sys; open(sys.argv[1],'wb').write(pdf(["Faktura fra Eksempel AS, side en","Side to med blåbær","Side tre"]))
