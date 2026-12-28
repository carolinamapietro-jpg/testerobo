# Desenho do Setup V na MA20 (velas de exemplo; MA20/MA200 calculadas sobre elas)
import numpy as np, matplotlib; matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.patches import Rectangle
BG,PN,TX,MU="#0d1017","#161b22","#e9edf3","#9aa4b2"
G,R,Y,M2,BL,OR="#22c55e","#f04438","#facc15","#c084fc","#60a5fa","#fb923c"
plt.rcParams.update({"font.family":"DejaVu Sans","text.color":TX,"font.size":13})
def sma(c,n): return np.array([np.nan if i<n-1 else c[i-n+1:i+1].mean() for i in range(len(c))])

def dados():
    rng=np.random.default_rng(4); n=230
    c=list(149.72+np.linspace(0,.26,n)+.03*np.sin(np.arange(n)/7)*np.linspace(1,.3,n))
    c[-4:]=[149.995,149.985,149.975,149.985]
    imp=[.02,.045,.065,.055,.085,.11,.13,.12,.15,.18,.205,.225,.215,.25,.28,.305,.335,.375]
    c+= [150+x for x in imp]; B=len(c)-1
    c+= [150.350,150.318,150.326,150.285]          # recuo
    c+= [150.262]; S=len(c)-1                       # vermelha que toca
    c+= [150.318,150.338,150.332,150.368,150.402,150.425]
    c=np.array(c); o=np.r_[c[0],c[:-1]].copy()
    w=rng.uniform(.004,.013,(2,len(c)))
    h=np.maximum(o,c)+w[0]; l=np.minimum(o,c)-w[1]
    m20,m200=sma(c,20),sma(c,200)
    h[B]=150.390; l[S]=m20[S]; h[S]=o[S]+.006; l[S+1]=c[S]-.004
    tr=np.maximum(h[1:],c[:-1])-np.minimum(l[1:],c[:-1]); atr=tr[S-14:S].mean()
    A=B-18; l[A]=149.965
    assert (c[B:S+1]>m20[B:S+1]).all() and m20[S]>m20[S-5] and m200[S]<m20[S]
    return o,h,l,c,m20,m200,A,B,S,atr

def velas(ax,o,h,l,c,i0,i1,dim=lambda i:1):
    for i in range(i0,i1):
        k=G if c[i]>=o[i] else R
        ax.plot([i,i],[l[i],h[i]],color=k,lw=1.8,alpha=dim(i),zorder=3)
        ax.add_patch(Rectangle((i-.34,min(o[i],c[i])),.68,max(abs(c[i]-o[i]),.001),color=k,alpha=dim(i),zorder=3))

def principal(venda):
    o,h,l,c,m20,m200,A,B,S,atr=dados()
    pa,pb=l[A],h[B]; meio=pb-.5*(pb-pa); tick=.001
    ent=h[S]+tick; stp=min(l[S],m20[S])-.15*atr; alvo=pb
    rr=(alvo-ent)/(ent-stp); rec=(pb-l[S])/(pb-pa)
    f=(lambda x:300-x) if venda else (lambda x:x)
    s=-1 if venda else 1
    if venda: o,c,h,l,m20,m200=f(o),f(c),f(l),f(h),f(m20),f(m200)
    lado=dict(t="VENDA",alta="baixa",sup="mínima",cor=R,sin="verde",gat="vermelha",ac="acima",ab="abaixo",res="suporte",topo="fundo",barr="a máxima") if venda else \
         dict(t="COMPRA",alta="alta",sup="máxima",cor=G,sin="vermelha",gat="verde",ac="abaixo",ab="acima",res="resistência",topo="topo",barr="a mínima")
    fig=plt.figure(figsize=(16,12.4),facecolor=BG)
    fig.text(.04,.957,f"SETUP V NA MÉDIA DE 20: {lado['t']}",fontsize=27,weight="bold")
    fig.text(.04,.927,f"Mercado de {lado['alta']}. Preços ilustrativos, não são de um trade real.",fontsize=15,color=MU)
    ax=fig.add_axes([.04,.30,.92,.605],facecolor=PN)
    i0,i1=A-9,S+7; x=np.arange(i0,i1)
    velas(ax,o,h,l,c,i0,i1,lambda i:.45 if i<A else 1)
    ax.plot(x,m20[i0:i1],color=Y,lw=3,zorder=2); ax.plot(x,m200[i0:i1],color=M2,lw=3,zorder=2)
    X=i1+.2
    for p,k,t in[(alvo,BL,"ALVO"),(ent,lado["cor"],"ENTRADA"),(stp,OR,"STOP")]:
        x0=B if t=="ALVO" else S-.5
        ax.plot([x0,X],[f(p)]*2,color=k,lw=2.4,ls="--",zorder=4)
        ax.text(X+.3,f(p),f"{t}\n{f(p):.3f}".replace(".",","),color=k,weight="bold",fontsize=15,va="center")
    ax.plot([A,S+.6],[f(meio)]*2,color=MU,lw=1.6,ls=":")
    ax.text(A-.4,f(meio),"Limite: 50%\nda perna",color=TX,fontsize=13,va="center",ha="right")
    ax.add_patch(Rectangle((S+1.6,min(f(ent),f(alvo))),X-S-1.6,abs(alvo-ent),color=BL,alpha=.10,zorder=1))
    ax.add_patch(Rectangle((S+1.6,min(f(ent),f(stp))),X-S-1.6,abs(ent-stp),color=OR,alpha=.16,zorder=1))
    va=lambda up:"bottom" if up^venda else "top"
    ax.annotate("",(B-1.2,f(pb-.03)),(A-.3+.3,f(pa+.06)),arrowprops=dict(arrowstyle="-|>",color=TX,lw=1.6,alpha=.55,connectionstyle=f"arc3,rad={-.12*s}"))
    ax.text(A+6,f(pa+.285),"Movimento\nfluido",fontsize=14,ha="center",va="center")
    ax.text(A,f(pa-.012),"A  início da perna",ha="center",va=va(False),fontsize=14,weight="bold")
    ax.text(B,f(pb+.010),f"B  {lado['topo']}: começo do pullback",ha="center",va=va(True),fontsize=14,weight="bold")
    def num(n,i,p,k):ax.text(i,f(p),str(n),ha="center",va="center",fontsize=14,weight="bold",color=BG,zorder=9,bbox=dict(boxstyle="circle,pad=.28",fc=k,ec="none"))
    num(1,S,h[S]+.02 if not venda else f(l[S])+.02,TX); num(2,S+1.0,pb-.033,TX)
    ax.annotate(f"1  Barra {lado['sin']} toca\na 20 e não rompe",(S-.1,f((f(h[S]) if venda else l[S])-.003)),(S-1.6,f(150.075)),fontsize=14,ha="center",va="center",arrowprops=dict(arrowstyle="-|>",color=TX,lw=1.5))
    ax.annotate(f"2  Barra {lado['gat']} supera a {lado['sup']}\nda barra 1: dispara a {lado['t'].lower()}",(S+1,f(ent-.004)),(S+4.6,f(150.14)),fontsize=14,ha="center",va="center",arrowprops=dict(arrowstyle="-|>",color=TX,lw=1.5))
    ax.text(i0+.2,f(m20[S]*0+150.045),"MA20",color=Y,fontsize=15,weight="bold",va="center")
    ax.text(B+1,f(149.862),f"MA200  {'acima' if venda else 'abaixo'} da 20, flat ou {'descendo' if venda else 'subindo'} pouco",color=M2,fontsize=14,weight="bold",ha="center",va="center")
    ax.text(i0+3.2,f(150.045),"descendo" if venda else "subindo",color=Y,fontsize=14,va="center")
    lo,hi=f(149.835),f(150.445); ax.set_ylim(min(lo,hi),max(lo,hi)); ax.set_xlim(i0-.5,X+4.6)
    ax.set_xticks([]);ax.set_yticks([])
    for q in ax.spines.values(): q.set_color("#30363d")
    col1=[("Condições",TX),
      (f"MA200 {lado['ac']} da MA20 e a MA20 {'descendo' if venda else 'subindo'}",None),
      (f"Preço {'abaixo' if venda else 'acima'} da 20 durante todo o recuo",None),
      (f"Recuo de no máximo 50% da perna A–B (aqui: {rec:.0%})",None),
      (f"Barra {lado['sin']} chega na 20 e fecha {'abaixo' if venda else 'acima'} dela",None)]
    col2=[("Operação",TX),
      (f"Entrada: rompimento da {lado['sup']} da barra 1",None),
      (f"Stop: {'acima' if venda else 'abaixo'} da MA20 e da barra que tocou",None),
      (f"Alvo: o {lado['topo']} B, próximo {lado['res']}" if venda else "Alvo: o topo B, próxima resistência",None),
      (f"Aqui: risco {abs(ent-stp)*100:.1f} pips, ganho {abs(alvo-ent)*100:.1f} pips ({rr:.1f} para 1)".replace(".",","),None)]
    for xx,cc in((.04,col1),(.52,col2)):
        for j,(t,k) in enumerate(cc):
            fig.text(xx,.25-j*.043,t if k else "•  "+t,fontsize=18 if k else 15.5,weight="bold" if k else "normal")
    fig.savefig("2-venda.png" if venda else "1-compra.png",dpi=130,facecolor=BG); plt.close(fig)
    print(lado["t"],"recuo %.3f RR %.2f atr %.4f slope200/ATR/barra %.3f slope20 %.3f"%(rec,rr,atr,abs(m200[S]-m200[S-20])/20/atr,abs(m20[S]-m20[S-5])/5/atr))

def recusas():
    fig,axs=plt.subplots(2,2,figsize=(16,12.4),facecolor=BG)
    fig.subplots_adjust(.04,.04,.96,.83,.06,.30)
    fig.text(.04,.95,"QUANDO O ROBÔ NÃO ENTRA",fontsize=27,weight="bold")
    fig.text(.04,.918,"Exemplos na compra. Na venda vale o espelho.",fontsize=15,color=MU)
    def cena(ax,c,m20,m200,tit,sub):
        c=np.array(c,float);o=np.r_[c[0]-.4,c[:-1]];h=np.maximum(o,c)+.25;l=np.minimum(o,c)-.25
        ax.set_facecolor(PN);velas(ax,o,h,l,c,0,len(c));x=np.arange(len(c))
        ax.plot(x,np.interp(x,*m20),color=Y,lw=3);ax.plot(x,np.interp(x,*m200),color=M2,lw=3)
        ax.set_title(tit+"\n",loc="left",fontsize=17,weight="bold",color=TX,pad=8)
        ax.text(0,1.025,sub,transform=ax.transAxes,fontsize=14,color=MU)
        ax.set_xticks([]);ax.set_yticks([]);ax.set_xlim(-1,len(c)+1.5);ax.set_ylim(-2.2,12.2)
        for q in ax.spines.values(): q.set_color("#30363d")
        n=len(c)-1
        ax.text(n+(-.0 if tit[0]!="R" or "50" in tit else -2.2),np.interp(n,*m20)-(.55 if "Rompeu" not in tit else 1.5),"MA20",color=Y,weight="bold",va="top",ha="center");ax.text(n-.5,np.interp(n,*m200)+(-.35),"MA200",color=M2,weight="bold",va="top",ha="center")
        return ax
    up=[.5,1.5,2.5,2.1,3.6,5,6.2,7.4,8.8,10]
    a=cena(axs[0,0],up+[8.6,7,5.4,3.9],([0,9,13],[-.6,2.0,3.4]),([0,13],[-1.2,-.8]),"Recuo maior que 50%","Devolveu mais da metade do movimento A–B")
    a.axhline(5.1,color=MU,ls=":",lw=2);a.text(.0,5.35,"50%",color=TX)
    cena(axs[0,1],up+[9,8,7.1,5.6],([0,9,13],[0,5.0,6.8]),([0,13],[-1.2,-.8]),"Rompeu a média de 20","A barra fechou abaixo da MA20")
    cena(axs[1,0],[5,6,7,6.4,7.4,8.4,7.6,6.8,7.6,8.4,7.5,6.6,7.3,6.7],([0,13],[6.1,6.1]),([0,13],[2.2,2.4]),"MA20 sem inclinação","Mercado lateral: a 20 precisa estar subindo")
    cena(axs[1,1],up[:]+[9.2,8.4,7.7,7.0],([0,9,13],[0,5.0,6.7]),([0,13],[11.6,11.2]),"MA200 acima da MA20","Médias na ordem errada para comprar")
    fig.savefig("3-quando-nao-entra.png",dpi=130,facecolor=BG)
principal(False);principal(True);recusas()
