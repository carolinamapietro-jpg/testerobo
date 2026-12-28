/* Replica das regras de 39-Claude.mq5 sobre velas M1 Bid/Ask.
   uso: bt arquivo.bin minutos digitos filtroHora multSpread inicio fim [chave=valor...]
   Imprime um trade por linha: tempo direcao risco alvo resultadoR spread duracaoMin
   Ambiguidade dentro do mesmo minuto: sempre conta o pior caso (stop primeiro). */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <math.h>
typedef struct{double t,o,h,l,c,ao,ah,al,ac;}M; typedef struct{double t,o,h,l,c;}Bar;
typedef struct{int on,n;double g,s,A,B;}S;
static double TQ=.20,FU=.10,FO=.15,PM=3,RI=.38,RM=.5,I20=.05,I2=-.01,I2X=0;static int VB=3,PB=30,PL=60;
static Bar*b;static double*m20,*m200,*at;
#define HI(i) (s>0?b[i].h:-b[i].l)
#define LO(i) (s>0?b[i].l:-b[i].h)
static int ref(double s,int k,S*o){
 double a=at[k],ma=s*m20[k],cl=s*b[k].c,lo=LO(k);
 if(cl>=s*b[k].o||ma<=s*m200[k]||s*(m20[k]-m20[k-5])/(5*a)<I20)return 0;
 double i2=s*(m200[k]-m200[k-20])/(20*a); if(i2<I2||(I2X>0&&i2>I2X))return 0;
 if(cl<=ma||lo>ma+TQ*a||lo<ma-FU*a)return 0;
 double mx=HI(k),fu=lo;
 for(int i=1;i<=PB;i++){int q=k-i; if(s*b[q].c<=s*m20[q])return 0; double hb=HI(q);
  if(hb>mx){mx=hb;double A=LO(q);
   for(int j=q-1;j>=q-PL&&j>=k-(PB+PL+4);j--){double hj=HI(j);if(hj>hb||hj-A>fmax(a,RI*(hb-A)))break;A=fmin(A,LO(j));}
   if(hb-A>=PM*a){if(hb-fu>RM*(hb-A))return 0;*o=(S){1,0,HI(k),fmin(lo,ma)-FO*a,A,hb};return 1;}}
  fu=fmin(fu,LO(q));}
 return 0;}
int main(int c,char**v){
 FILE*f=fopen(v[1],"rb");fseek(f,0,2);long N=ftell(f)/sizeof(M);rewind(f);M*m=malloc(N*sizeof(M));if(fread(m,sizeof(M),N,f)!=N)return 1;
 int P=atoi(v[2])*60,hf=atoi(v[4]);double tk=pow(10,-atoi(v[3])),mu=atof(v[5]),t0=atof(v[6]),t1=atof(v[7]);
 for(int i=8;i<c;i++){char*e=strchr(v[i],'=');double x=atof(e+1);*e=0;
  if(!strcmp(v[i],"TQ"))TQ=x;else if(!strcmp(v[i],"FU"))FU=x;else if(!strcmp(v[i],"FO"))FO=x;else if(!strcmp(v[i],"PM"))PM=x;else if(!strcmp(v[i],"RI"))RI=x;
  else if(!strcmp(v[i],"I20"))I20=x;else if(!strcmp(v[i],"I2X"))I2X=x;else if(!strcmp(v[i],"VB"))VB=x;else return 2;}
 b=calloc(N,sizeof(Bar));m20=calloc(N,8);m200=calloc(N,8);at=calloc(N,8);
 int k=-1;S st[2]={{0}};int pos=0;double pe=0,ps=0,pt=0,pr=0,psp=0,ptm=0;
 for(long i=0;i<N;i++){M x=m[i];double bt=floor(x.t/P)*P;
  /* alarga o spread pelo multiplicador */
  double sp=(x.ao-x.o);double ex=(mu-1);x.ao+=ex*sp;x.ah+=ex*(x.ah-x.h>0?x.ah-x.h:0);x.al+=ex*(x.al-x.l>0?x.al-x.l:0);
  if(k<0||b[k].t!=bt){
   if(k>=0){/* barra k fechou */
    double s2=0;if(k>=19){for(int j=0;j<20;j++)s2+=b[k-j].c;m20[k]=s2/20;}
    if(k>=199){s2=0;for(int j=0;j<200;j++)s2+=b[k-j].c;m200[k]=s2/200;}
    if(k>=14){s2=0;for(int j=0;j<14;j++)s2+=fmax(b[k-j].h,b[k-j-1].c)-fmin(b[k-j].l,b[k-j-1].c);at[k]=s2/14;}
    if(k>=320&&at[k]>0)for(int d=0;d<2;d++){double s=d?-1:1;S n;if(ref(s,k,&n)){st[d]=n;continue;}
     if(!st[d].on)continue;double lo=LO(k);st[d].n++;st[d].s=fmin(st[d].s,lo-FO*at[k]);
     if(st[d].n>=VB||s*b[k].c<=s*m20[k]||st[d].B-lo>RM*(st[d].B-st[d].A))st[d].on=0;}
   }
   k++;b[k]=(Bar){bt,x.o,x.h,x.l,x.c};
  }
  double op=b[k].o;int novo=0,abriu=0;
  if(pos)abriu=1;
  for(int d=0;d<2;d++){if(!st[d].on)continue;double s=d?-1:1,H=d?-x.l:x.h,L=d?-x.h:x.l,O=s*x.o;
   if(O<=st[d].s){st[d].on=0;continue;}
   double lvl=fmax(st[d].g,s*op)+tk;
   if(H>=lvl-tk*.01){st[d].on=0;int hr=((long)x.t/3600)%24;
    if(pos||abriu||x.t<t0||x.t>=t1||(hf&&(hr<7||hr>=21)))continue;
    double sp2=fmax(sp*mu,0),bid=s*fmax(O,lvl);
    pe=d?bid:bid+sp2;ps=s*st[d].s+(d?sp2:0);pt=s*st[d].B+(d?sp2:0);
    if(s*(pt-pe)<=0){continue;}
    pr=s*(pe-ps);psp=sp2;ptm=x.t;pos=d?-1:1;novo=1;
   }else if(L<=st[d].s)st[d].on=0;}
  if(pos){double lo=pos>0?x.l:-x.ah,hi=pos>0?x.h:-x.al,o=pos>0?x.o:-x.ao,sl=pos*ps,tp=pos*pt,e=pos*pe,out=0;int fim=0;
   if(!novo&&o<=sl){out=o;fim=1;}else if(lo<=sl){out=sl;fim=1;}else if(hi>=tp){out=tp;fim=1;}
   if(fim){printf("%.0f %d %.5f %.5f %.5f %.5f %.0f\n",ptm,pos,pr,pos*(pt-pe),(out-e)/pr,psp,(x.t-ptm)/60);pos=0;}}
  if(x.h>b[k].h)b[k].h=x.h;if(x.l<b[k].l)b[k].l=x.l;b[k].c=x.c;
 }
 return 0;}
