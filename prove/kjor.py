# Starter Brev med oppdiktede data på en GitHub-maskin og tar skjermbilder (ingen ekte kontoer eller e-post).
import os,json,sqlite3,datetime,subprocess,sys,time,base64,io,glob
import uiautomation as a
from PIL import ImageGrab
H=os.path.dirname(os.path.abspath(__file__)); A=os.path.join(os.environ['APPDATA'],'Brev'); L=os.path.join(os.environ['LOCALAPPDATA'],'Brev')
K='11111111-1111-1111-1111-111111111111'; UT=sys.argv[2]; os.makedirs(UT,exist_ok=True); os.makedirs(A,exist_ok=True); os.makedirs(os.path.join(L,'sok'),exist_ok=True)
json.dump([dict(id=K,displayName='Ola Nordmann',label='Eksempel',email='ola@example.invalid',username='ola@example.invalid',imapHost='imap.example.invalid',imapPort=993,smtpHost='smtp.example.invalid',smtpPort=465,kind='imap',colorIndex=2)],open(A+r'\kontoer.json','w'))
naa=datetime.datetime.now(datetime.timezone.utc); rader={}; tider={}
db=sqlite3.connect(os.path.join(L,'sok','epost.db')); db.execute('create table if not exists epost(konto text not null,mid text not null,dato integer not null,hode text not null,sok text not null,tekst text,html text,primary key(konto,mid)) without rowid')
def ny(n,navn,emne,timer,lest=True,ref=None,html=None,til='ola@example.invalid',fra=None):
    mid=f'm{n}@example.invalid'; d=(naa-datetime.timedelta(hours=timer)).isoformat()
    m=dict(AccountId=K,Folder='INBOX',Uid=n,UidValidity=1,MessageId=mid,InReplyTo=ref,References=[ref] if ref else [],ThreadKey=ref or mid,FromName=navn,FromAddress=fra or navn.split()[0].lower()+'@example.invalid',To=[dict(Name='',Address=til)],Cc=[],ReplyTo=[],Subject=emne,RawSubject=emne,Preview='Hei! Her kommer litt tekst som forhåndsvisning av e-posten.',Date=d,IsRead=lest,IsFlagged=n==3,HasAttachments=n==2)
    rader[mid]=m; tider[mid]=d
    db.execute('insert or replace into epost values(?,?,?,?,?,?,?)',(K.replace('-',''),mid,int(time.time()),json.dumps(m),emne.lower(),'Hei',html))
sig='<html><body><p>Se vedlegg.</p><p style="color:#000">Svart signatur</p><p style="color:#1F3864"><b>Marineblå linje</b> <a href="https://example.org" style="color:#000080">lenke</a></p></body></html>'
ny(1,'Kari Nordmann','Sv: Deltakerliste',2,False,'rot@example.invalid',sig); ny(2,'Per Hansen','Sv: Deltakerliste',3,True,'rot@example.invalid',sig); ny(3,'Anne Lise Kristoffersen','Sv: Deltakerliste',200,True,'rot@example.invalid',sig)
ny(4,'Eksempel AS','Faktura',5,True,None,sig); ny(5,'Annet firma','Faktura',30,True,None,sig); ny(6,'Nora Eksempel','Et ganske langt emne som må gå over to linjer i den smale lista',50,False,None,sig)
db.commit(); db.close()
json.dump(dict(UtsattEpost=tider,UtsattRader=rader),open(A+r'\innstillinger.json','w'))
kid='22222222-2222-2222-2222-222222222222'; m=os.path.join(A,'kladder',kid); os.makedirs(m,exist_ok=True)
subprocess.check_call([sys.executable,os.path.join(H,'lagpdf.py'),os.path.join(m,'Faktura.pdf')])
json.dump(dict(Id=kid,KontoId=K,Type='Ny',Status='Skriver',Til=[dict(Name='Kari',Address='kari@example.invalid')],Emne='Kladd med PDF',Tekst='Hei på deg',Signatur='',Vedlegg=[dict(Navn='Faktura.pdf',Fil='Faktura.pdf',Type='application/pdf',Storrelse=1200)]),open(os.path.join(A,'kladder',kid+'.json'),'w'))
p=subprocess.Popen([sys.argv[1]]); time.sleep(25)
logg=[]
def si(*x):
    open(os.path.join(UT,'logg.txt'),'a',encoding='utf-8').write(' '.join(map(str,x))+'\n')
def bilde(n):
    i=ImageGrab.grab(); i=i.crop((0,0,1190,870)); i.thumbnail((1000,740)); b=io.BytesIO(); i.convert('RGB').save(b,'WEBP',quality=38,method=6); open(os.path.join(UT,n+'.webp'),'wb').write(b.getvalue()); si('bilde',n,len(b.getvalue()),'lever' if p.poll() is None else 'AVSLUTTET %s'%p.returncode)
def steg(n,f):
    try: f()
    except Exception as e: si('FEIL',n,type(e).__name__,str(e)[:200])
    time.sleep(3); bilde(n)
si('kjører' if p.poll() is None else 'AVSLUTTET %s'%p.returncode)
def logger():
    for f in glob.glob(os.path.join(L,'logg','*.log')): si(open(f,encoding='utf-8',errors='replace').read()[-9000:])
if p.poll() is not None:
    logger(); si(subprocess.run(['powershell','-c','Get-WinEvent -FilterHashtable @{LogName="Application";Level=2} -MaxEvents 4 | ForEach-Object Message'],capture_output=True,text=True).stdout[:6000]); bilde('00'); sys.exit()
v=lambda navn='Brev': a.WindowControl(searchDepth=1,Name=navn)
def trykk(c): 
    assert c.Exists(6),'fant ikke '+str(c); c.Click(simulateMove=False)
def forst():
    w=v(); w.SetActive(); w.MoveWindow(0,0,1180,860) if w.Exists(5) else si('uten vindu')
steg('01-start',forst)
steg('02-samtale',lambda: trykk(v().ListItemControl(searchDepth=25)))
steg('03-lys',lambda: trykk(v().ButtonControl(searchDepth=25,Name='Lys modus')))
steg('04-meny',lambda: trykk(v().ButtonControl(searchDepth=25,Name='Velg postkasse')))
def kladd():
    trykk(a.MenuItemControl(searchDepth=12,Name='Kladd')); time.sleep(3); trykk(v().ListItemControl(searchDepth=25))
steg('05-kladd',kladd)
steg('06-pdf',lambda: trykk(v().ButtonControl(searchDepth=25,Name='Vedlegg Faktura.pdf')))
def sok():
    w=v('Faktura.pdf'); w.SetActive(); e=w.EditControl(searchDepth=12); trykk(e); e.SendKeys('blåbær')
steg('07-pdfsok',sok)
def pdfvalg(navn):
    w=v('Faktura.pdf'); r=w.BoundingRectangle; a.RightClick(r.left+500,r.top+300); time.sleep(1); trykk(a.MenuItemControl(searchDepth=12,Name=navn)); time.sleep(1)
def kopi():
    pdfvalg('Merk alt'); pdfvalg('Kopier'); si('utklipp',repr(a.GetClipboardText())[:200])
steg('08-pdfkopi',kopi)
def under():
    w=v('Faktura.pdf'); w.SendKeys('{Esc}'); time.sleep(1); w.SendKeys('{Esc}'); time.sleep(1); si('pdf lukket',not v('Faktura.pdf').Exists(1))
    w=v(); w.SetActive(); trykk(w.ButtonControl(searchDepth=25,Name='Velg postkasse')); time.sleep(1); k=a.MenuItemControl(searchDepth=12,Name='Eksempel'); r=k.BoundingRectangle; a.MoveTo(r.left+30,r.top+10)
steg('09-undermeny-lys',under)
def innboks():
    a.SendKeys('{Esc}{Esc}'); time.sleep(1); w=v(); trykk(w.ButtonControl(searchDepth=25,Name='Velg postkasse')); time.sleep(1); a.MenuItemControl(searchDepth=12,Name='Innboks').GetInvokePattern().Invoke(); time.sleep(2); trykk(w.ListItemControl(searchDepth=25)); time.sleep(8)
steg('10-innboks-lys',innboks)
def slett():
    trykk(v().ButtonControl(searchDepth=25,Name='Slett')); time.sleep(1); bilde('11-slettet')
steg('12-etter',slett)
def inn():
    trykk(v().ButtonControl(searchDepth=25,Name='Innstillinger'))
steg('13-innst',inn)
p.kill(); time.sleep(3)
x=json.load(open(A+r'\innstillinger.json',encoding='utf-8')); si('LysModus lagret',x.get('LysModus')); x['Design']='Klassisk'; json.dump(x,open(A+r'\innstillinger.json','w'))
p=subprocess.Popen([sys.argv[1]]); time.sleep(15); steg('14-klassisk-lys',lambda:(forst(),trykk(v().ListItemControl(searchDepth=25)),time.sleep(6)))
steg('15-klassisk-mork',lambda: trykk(v().ButtonControl(searchDepth=25,Name='Mørk modus')))
logger()
p.kill()
