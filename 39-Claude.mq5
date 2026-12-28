//+------------------------------------------------------------------+
//|                      EA Setup V na MA20 - v39                    |
//|        Pullback ate a MA20 em tendencia | compra e venda         |
//+------------------------------------------------------------------+
//  Desenho aprovado: pasta setup-v-ma20 (1-compra, 2-venda).
//
//  COMPRA (a venda e o espelho):
//   1. MA200 abaixo da MA20; MA200 flat ou subindo; MA20 subindo.
//   2. Perna A->B (movimento fluido): pelo menos 3x ATR, sem recuo
//      grande no meio. B = topo onde comecou o pullback.
//   3. Pullback de no maximo 50% da perna, com fechamentos acima da MA20.
//   4. Barra vermelha chega perto/toca a MA20. O pavio pode furar um
//      pouco; o fechamento tem que ficar acima da media.
//   5. Uma das 3 barras seguintes, verde, rompe a maxima da vermelha:
//      compra na hora do rompimento. Outra vermelha valida vira a nova
//      referencia e a contagem recomeca.
//   6. Stop abaixo da MA20 e da barra que tocou. Alvo = B.
//  Nao existe filtro de risco/retorno: nenhum trade e descartado por isso.
//
//  Todas as decisoes usam barras FECHADAS (nao repinta). Uma posicao por vez.
//  Internamente os precos sao multiplicados por +1 (compra) ou -1 (venda),
//  assim a mesma regra serve para os dois lados.
//+------------------------------------------------------------------+
#property copyright "Seu Nome"
#property version   "39.00"
#property strict

#include <Trade\Trade.mqh>
CTrade trade;

input group "=== DIRECOES ==="
input bool   PermitirCompra     = true;
input bool   PermitirVenda      = true;

input group "=== RISCO ==="
input double RiscoPercentual    = 0.5;    // % do saldo por trade (0 = usar LoteFixo)
input double LoteFixo           = 0.10;   // usado so se RiscoPercentual = 0

input group "=== MEDIAS ==="
input int    MA20_Period        = 20;
input int    MA200_Period       = 200;
input int    ATR_Periodo        = 14;
input double Incl20Min          = 0.05;   // inclinacao minima da MA20 (ATR por barra, em 5 barras)
input double Incl200Min         = -0.01;  // MA200: quanto pode ir contra e ainda ser "flat"
input double Incl200Max         = 0.0;    // teto da inclinacao da MA200 (0 = sem teto)

input group "=== PERNA E PULLBACK ==="
input double PernaMinATR        = 3.0;    // tamanho minimo do movimento fluido
input double RecuoInternoMax    = 0.38;   // recuo no meio da perna (fracao da perna; minimo 1 ATR)
input double RecuoMax           = 0.50;   // pullback maximo
input int    PullbackMaxBarras  = 30;
input int    PernaMaxBarras     = 60;

input group "=== BARRA DE REFERENCIA E GATILHO ==="
input double ToqueATR           = 0.20;   // "perto da 20"
input double FuroPavioATR       = 0.10;   // quanto o pavio pode furar a 20
input int    ValidadeBarras     = 3;      // rompimento em ate N barras
input double FolgaStopATR       = 0.15;

input group "=== HORARIO (servidor) ==="
input bool   UsarFiltroHorario  = true;
input int    HoraInicio         = 7;
input int    HoraFim            = 21;

input group "=== GERAL ==="
input ulong  MagicNumber        = 202639;

struct Setup
{
   bool   ativo;
   double gatilho;   // maxima da barra de referencia
   double stop;
   double A, B;
   int    barras;    // barras fechadas desde a referencia
   int    falhas;    // ordens recusadas
};

Setup    st[2];              // 0 = compra, 1 = venda (precos ja multiplicados pelo sinal)
int      hMA20, hMA200, hATR;
datetime lastBar = 0;

//+------------------------------------------------------------------+
int OnInit()
{
   if(MA20_Period < 2 || MA200_Period <= MA20_Period || ValidadeBarras < 1 ||
      RecuoMax <= 0 || PernaMinATR <= 0 || PullbackMaxBarras < 2 || PernaMaxBarras < 2 ||
      (RiscoPercentual <= 0 && LoteFixo <= 0))
      return INIT_PARAMETERS_INCORRECT;

   trade.SetExpertMagicNumber(MagicNumber);
   trade.SetTypeFillingBySymbol(_Symbol);
   hMA20  = iMA (_Symbol, _Period, MA20_Period,  0, MODE_SMA, PRICE_CLOSE);
   hMA200 = iMA (_Symbol, _Period, MA200_Period, 0, MODE_SMA, PRICE_CLOSE);
   hATR   = iATR(_Symbol, _Period, ATR_Periodo);
   if(hMA20 == INVALID_HANDLE || hMA200 == INVALID_HANDLE || hATR == INVALID_HANDLE)
      return INIT_FAILED;

   ZeroMemory(st[0]);
   ZeroMemory(st[1]);
   lastBar = 0;
   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason)
{
   IndicatorRelease(hMA20);
   IndicatorRelease(hMA200);
   IndicatorRelease(hATR);
}

//+------------------------------------------------------------------+
void OnTick()
{
   datetime t = iTime(_Symbol, _Period, 0);
   if(t == 0) return;
   if(t != lastBar)
   {
      if(!ProcessarBarraFechada()) return;   // dados ainda nao prontos: tenta no proximo tick
      lastBar = t;
   }
   VerificarGatilho(0);
   VerificarGatilho(1);
}

//+------------------------------------------------------------------+
bool ProcessarBarraFechada()
{
   int n = PullbackMaxBarras + PernaMaxBarras + 5;
   MqlRates r[];
   double m20[], m200[], atr[];
   ArraySetAsSeries(r, true);
   ArraySetAsSeries(m20, true);
   ArraySetAsSeries(m200, true);
   ArraySetAsSeries(atr, true);
   // indice 0 = ultima barra FECHADA
   if(CopyRates(_Symbol, _Period, 1, n, r) != n)       return false;
   if(CopyBuffer(hMA20,  0, 1, n,  m20)  != n)         return false;
   if(CopyBuffer(hMA200, 0, 1, 21, m200) != 21)        return false;
   if(CopyBuffer(hATR,   0, 1, 1,  atr)  != 1)         return false;
   if(atr[0] <= 0 || m200[20] <= 0 || m200[20] == EMPTY_VALUE) return true;

   for(int d = 0; d < 2; d++)
   {
      double s = (d == 0) ? 1.0 : -1.0;
      if((d == 0 && !PermitirCompra) || (d == 1 && !PermitirVenda)) continue;

      Setup novo;
      ZeroMemory(novo);
      if(AvaliarReferencia(s, r, m20, m200, atr[0], n, novo))
      {
         st[d] = novo;
         Print("REFERENCIA ", (d == 0 ? "COMPRA" : "VENDA"), " | gatilho ", Fmt(s * novo.gatilho),
               " stop ", Fmt(s * novo.stop), " alvo ", Fmt(s * novo.B));
         continue;
      }
      if(!st[d].ativo) continue;

      // ainda esperando o rompimento
      double lo = Baixa(s, r[0]);
      st[d].barras++;
      st[d].stop = MathMin(st[d].stop, lo - FolgaStopATR * atr[0]);
      bool rompeuMedia = (s * r[0].close <= s * m20[0]);
      bool recuoDemais = (st[d].B - lo > RecuoMax * (st[d].B - st[d].A));
      if(st[d].barras >= ValidadeBarras || rompeuMedia || recuoDemais)
         st[d].ativo = false;
   }
   return true;
}

double Alta (double s, const MqlRates &b) { return (s > 0) ? b.high : -b.low;  }
double Baixa(double s, const MqlRates &b) { return (s > 0) ? b.low  : -b.high; }
string Fmt(double p) { return DoubleToString(p, _Digits); }

//+------------------------------------------------------------------+
//| A ultima barra fechada e uma barra de referencia valida?         |
//+------------------------------------------------------------------+
bool AvaliarReferencia(double s, const MqlRates &r[], const double &m20[],
                       const double &m200[], double atr, int n, Setup &out)
{
   double ma = s * m20[0];
   double cl = s * r[0].close;
   double lo = Baixa(s, r[0]);

   if(cl >= s * r[0].open) return false;               // tem que ser barra contraria
   if(ma <= s * m200[0])   return false;               // ordem das medias
   if(s * (m20[0] - m20[5]) / (5.0 * atr) < Incl20Min) return false;
   double i200 = s * (m200[0] - m200[20]) / (20.0 * atr);
   if(i200 < Incl200Min)   return false;
   if(Incl200Max > 0 && i200 > Incl200Max) return false;
   if(cl <= ma)                      return false;     // fechou alem da media
   if(lo > ma + ToqueATR * atr)      return false;     // nao chegou perto
   if(lo < ma - FuroPavioATR * atr)  return false;     // furou demais

   // Procura B andando para tras: cada maxima maior que todas as mais novas e
   // candidata; vale a primeira que tiver uma perna fluida chegando nela.
   double maxAlta = Alta(s, r[0]);
   double fundo   = lo;
   for(int b = 1; b <= PullbackMaxBarras; b++)
   {
      if(s * r[b].close <= s * m20[b]) return false;   // pullback fechou alem da media
      double hb = Alta(s, r[b]);
      if(hb > maxAlta)
      {
         maxAlta = hb;
         double A = InicioDaPerna(s, r, b, atr, n);
         if(hb - A >= PernaMinATR * atr)
         {
            if(hb - fundo > RecuoMax * (hb - A)) return false;
            out.ativo   = true;
            out.gatilho = Alta(s, r[0]);
            out.stop    = MathMin(lo, ma) - FolgaStopATR * atr;
            out.A       = A;
            out.B       = hb;
            out.barras  = 0;
            out.falhas  = 0;
            return true;
         }
      }
      fundo = MathMin(fundo, Baixa(s, r[b]));
   }
   return false;
}

//+------------------------------------------------------------------+
//| Anda para tras a partir de B e devolve o preco A. A perna acaba  |
//| quando ha preco alem de B ou um recuo interno grande.            |
//+------------------------------------------------------------------+
double InicioDaPerna(double s, const MqlRates &r[], int b, double atr, int n)
{
   double B = Alta(s, r[b]);
   double A = Baixa(s, r[b]);
   for(int j = b + 1; j < n && j <= b + PernaMaxBarras; j++)
   {
      double hj = Alta(s, r[j]);
      if(hj > B) break;
      if(hj - A > MathMax(atr, RecuoInternoMax * (B - A))) break;
      A = MathMin(A, Baixa(s, r[j]));
   }
   return A;
}

//+------------------------------------------------------------------+
void VerificarGatilho(int d)
{
   if(!st[d].ativo) return;
   double s = (d == 0) ? 1.0 : -1.0;
   MqlTick tk;
   if(!SymbolInfoTick(_Symbol, tk) || tk.bid <= 0 || tk.ask <= 0) return;

   // o grafico do MT5 e desenhado no Bid: gatilho sempre no Bid
   double p = s * tk.bid;
   if(p <= st[d].stop) { st[d].ativo = false; return; }          // perdeu o nivel antes de romper
   if(p <= st[d].gatilho) return;
   if(p <= s * iOpen(_Symbol, _Period, 0)) return;               // a barra precisa estar a favor

   if(TemPosicao() || !HorarioOk()) { st[d].ativo = false; return; }

   // Na venda, stop e alvo disparam no Ask: soma o spread para seguir o grafico
   double spread = tk.ask - tk.bid;
   double sl = s * st[d].stop + (d == 1 ? spread : 0.0);
   double tp = s * st[d].B    + (d == 1 ? spread : 0.0);
   sl = Arredondar(sl);
   tp = Arredondar(tp);
   double preco = (d == 0) ? tk.ask : tk.bid;

   if(s * (tp - preco) <= 0)
   {
      Print("Sem entrada: o preco ja esta no alvo.");
      st[d].ativo = false;
      return;
   }
   ENUM_ORDER_TYPE tipo = (d == 0) ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
   double lote = CalcularLote(tipo, preco, sl);
   bool ok = lote > 0 && trade.PositionOpen(_Symbol, tipo, lote, preco, sl, tp, "Setup V MA20 v39");
   uint rc = trade.ResultRetcode();
   if(ok && (rc == TRADE_RETCODE_DONE || rc == TRADE_RETCODE_DONE_PARTIAL || rc == TRADE_RETCODE_PLACED))
   {
      st[d].ativo = false;
      Print((d == 0 ? "COMPRA" : "VENDA"), " enviada | lote ", lote, " SL ", Fmt(sl), " TP ", Fmt(tp));
      return;
   }
   st[d].falhas++;
   Print("ORDEM RECUSADA (", st[d].falhas, "/3): ", rc, " ", trade.ResultRetcodeDescription());
   if(st[d].falhas >= 3) st[d].ativo = false;
}

//+------------------------------------------------------------------+
double Arredondar(double p)
{
   double ts = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   return (ts > 0) ? NormalizeDouble(MathRound(p / ts) * ts, _Digits) : NormalizeDouble(p, _Digits);
}

double CalcularLote(ENUM_ORDER_TYPE tipo, double preco, double sl)
{
   double mn = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double mx = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   double st_ = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   double lote = LoteFixo;
   if(RiscoPercentual > 0)
   {
      double perda1 = 0;
      if(!OrderCalcProfit(tipo, _Symbol, 1.0, preco, sl, perda1) || perda1 >= 0) return 0;
      lote = AccountInfoDouble(ACCOUNT_BALANCE) * RiscoPercentual / 100.0 / (-perda1);
   }
   if(st_ > 0) lote = MathFloor(lote / st_ + 1e-9) * st_;
   if(lote < mn)
   {
      Print("AVISO: lote calculado menor que o minimo; usando ", mn, " (risco acima do configurado).");
      lote = mn;
   }
   return NormalizeDouble(MathMin(lote, mx), 8);
}

bool HorarioOk()
{
   if(!UsarFiltroHorario) return true;
   MqlDateTime dt;
   TimeToStruct(TimeCurrent(), dt);
   return dt.hour >= HoraInicio && dt.hour < HoraFim;
}

bool TemPosicao()
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
      if(PositionGetTicket(i) > 0 &&
         PositionGetString(POSITION_SYMBOL) == _Symbol &&
         PositionGetInteger(POSITION_MAGIC) == (long)MagicNumber)
         return true;
   return false;
}
