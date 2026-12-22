import re
f='gjoreliste-mac/GjorelisteMac/GjorelisteMacApp.swift'; s=open(f).read()
s=re.sub(r'if store\.loggedIn \{ MacMainView\(\) \} else \{ MacLoginView\(\) \}','MacMainView()',s)
s,n=re.subn(r'\.task \{ if store\.loggedIn .*\}\n','.task { await KortTest.kjor(store, ui) }\n',s,count=1); assert n==1
s=s.replace('GjoreLive.shared.start(store)','()').replace('        VarselKnapper.registrer()\n','',1)
s=re.sub(r'\n\s+Krasjrapport\.start\([^\n]*','',s)
s+=open('/tmp/bt/Kort.swift').read(); open(f,'w').write(s)
f='gjoreliste-mac/GjorelisteMac/MacViews.swift'; s=open(f).read()
s,n=re.subn(r'KlarKort\(task: k\) \{ ui\.selectedId = k\.id \}',r'KlarKort(task: k) { ui.selectedId = k.id }.background(KortMaal(id: k.id))',s); print('kort',n); assert n
open(f,'w').write(s)
f='gjoreliste-ios/Gjoreliste/SpillViews.swift'; s=open(f).read()
i=s.index('struct KlarKort: View'); j=s.index('        .padding(12)\n',i)
v='        .onReceive(NotificationCenter.default.publisher(for: .init("ko4-veksle"))) { n in if n.object as? String == task.id { VEKSLE } }\n'.replace('VEKSLE','veksle()' if 'private func veksle()' in s[i:i+9000] else '_ = 0')
s=s[:j]+v+s[j:]; open(f,'w').write(s)
