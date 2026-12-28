"""Baixa velas M1 Bid e Ask da Dukascopy -> <simbolo>.bin
uso: baixar.py USDJPY 2023-01-01 2026-12-24 pasta"""
import sys,lzma,struct,datetime as D,urllib.request,time,os,numpy as np
from concurrent.futures import ThreadPoolExecutor
from zoneinfo import ZoneInfo
SYM={"USDJPY":("USDJPY",1e3),"US100":("USATECHIDXUSD",1e3)}
nome,ini,fim,pasta=sys.argv[1:5]; cod,div=SYM[nome]; os.makedirs(f"{pasta}/{nome}",exist_ok=True)
def pega(dia,lado):
    f=f"{pasta}/{nome}/{dia}_{lado}"
    if os.path.exists(f): return open(f,"rb").read()
    u=f"https://datafeed.dukascopy.com/datafeed/{cod}/{dia.year}/{dia.month-1:02d}/{dia.day:02d}/{lado}_candles_min_1.bi5"
    for k in range(25):
        try:
            b=urllib.request.urlopen(urllib.request.Request(u,headers={"User-Agent":"Mozilla/5.0"}),timeout=12).read(); open(f,"wb").write(b); return b
        except urllib.error.HTTPError as e:
            if e.code==404: open(f,"wb").close(); return b""
            time.sleep(min(2**k,8))
        except Exception: time.sleep(min(2**k,8))
    raise RuntimeError(f"falhou {u}")
def dia(d):
    v=[]
    for lado in("BID","ASK"):
        b=pega(d,lado); b=lzma.decompress(b) if b else b""
        v.append({x[0]:x for x in struct.iter_unpack(">5If",b)})
    t0=int(D.datetime(d.year,d.month,d.day,tzinfo=D.timezone.utc).timestamp())
    # registro da Dukascopy: tempo, abertura, fechamento, minima, maxima, volume
    return [(t0+t,b[1]/div,b[4]/div,b[3]/div,b[2]/div,v[1][t][1]/div,v[1][t][4]/div,v[1][t][3]/div,v[1][t][2]/div)
            for t,b in sorted(v[0].items()) if b[5]>0 and t in v[1]]
a,b=map(D.date.fromisoformat,(ini,fim)); ds=[a+D.timedelta(i) for i in range((b-a).days+1)]; ds=[d for d in ds if d.weekday()!=5]
with ThreadPoolExecutor(int(os.environ.get("CONEXOES","4"))) as ex:
    list(ex.map(lambda x:pega(*x),[(d,l) for d in reversed(ds) for l in("BID","ASK")]))
    L=[x for r in ex.map(dia,ds) for x in r]
m=np.array(L); ny=ZoneInfo("America/New_York")
# hora do servidor = Nova York + 7h (padrao da maioria das corretoras MT5)
off={}
def srv(t):
    h=int(t)//3600
    if h not in off: off[h]=int(D.datetime.fromtimestamp(h*3600,ny).utcoffset().total_seconds())+7*3600
    return t+off[h]
m[:,0]=[srv(t) for t in m[:,0]]
m.astype("<f8").tofile(f"{pasta}/{nome}.bin"); print(nome,len(m),"minutos",m[:,3].min(),m[:,2].max(),"spread mediano",np.median(m[:,5]-m[:,1]),"spread min",(m[:,5]-m[:,1]).min())
