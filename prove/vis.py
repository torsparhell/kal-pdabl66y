import glob,os,base64,sys
d=os.environ['RUNNER_TEMP']+'/ut/'; alle=[]
for f in sorted(glob.glob(d+'*.jpg')):
    b=base64.b64encode(open(f,'rb').read()).decode(); n=os.path.basename(f)[:-4]; k=[b[i:i+45000] for i in range(0,len(b),45000)]
    alle+=[(f'{n}|{i}|{len(k)}',x) for i,x in enumerate(k)]
for t,x in alle[int(sys.argv[1])*9:int(sys.argv[1])*9+9]: print(f'::notice title={t}::{x}')
