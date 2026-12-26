import glob,os,base64,sys
alle=[]
t=open('ut/logg.txt',encoding='utf-8',errors='replace').read()[:11000]
alle+=[(f'logg{i}',t[i:i+3500].replace('%','%25').replace('\r','').replace('\n','%0A')) for i in range(0,len(t),3500)]
for f in sorted(glob.glob('ut/*.webp')):
    b=base64.b64encode(open(f,'rb').read()).decode(); n=os.path.basename(f)[:-5]; k=[b[i:i+4000] for i in range(0,len(b),4000)]
    alle+=[(f'{n}|{i}|{len(k)}',x) for i,x in enumerate(k)]
print(len(alle)); j=int(sys.argv[1])*5+int(sys.argv[2])
for t,x in alle[j*9:j*9+9]: print(f'::notice title={t}::{x}')
