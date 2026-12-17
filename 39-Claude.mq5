//+------------------------------------------------------------------+
//|                     EA Falha Exaustao v39.0                      |
//|  Filtro Daily MA50 para SELL | Filtro H4 | 3.5 lots | USDJPY M5  |
//+------------------------------------------------------------------+
//
//  NOVO v39 — NOTIFICACOES (estrategia identica ao v38):
//
//  Avisa a cada ENTRADA e a cada SAIDA (TP, SL ou saida dinamica),
//  com base no deal confirmado pela corretora (OnTradeTransaction),
//  e tambem quando uma ordem e recusada.
//    - Push no app MetaTrader 5 do celular (SendNotification)
//    - E-mail (SendMail)
//    - Alerta sonoro/popup no terminal (Alert)
//
//  CONFIGURACAO NO MT5 (Ferramentas > Opcoes):
//    - Aba "Notificacoes": marcar "Ativar notificacoes push" e colar o
//      MetaQuotes ID (no app do celular: Configuracoes > Chat e mensagens)
//    - Aba "Email": marcar "Ativar" e preencher servidor SMTP, login,
//      senha, De e Para (Gmail: smtp.gmail.com:465 + senha de app)
//  Nada e enviado durante o Strategy Tester.
//
//+------------------------------------------------------------------+
//  HISTORICO v38:
//
//  DIAGNOSTICO v37 — SPIKE DE JULHO-AGOSTO 2024:
//
//  O relatorio 2023-2024 mostrou um salto de saldo de 5.253 → 11.463 EUR
//  entre agosto 2 e agosto 6 de 2024. Causa: intervencao do BOJ (Banco
//  do Japao) em 31/julho/2024 com alta inesperada de juros + reducao
//  de compra de bonds. Isso gerou o "Black Monday Japan" (5/ago/2024):
//    - USDJPY caiu de 161 → 141 em menos de 2 semanas
//    - Um dos maiores crashes do USDJPY em decadas (carry trade unwind)
//    - Os trades SELL capturaram essa queda: 2 trades sozinhos = +5.000 EUR
//    - Sem esse evento, o periodo 2023-2024 seria ~ -5.000 EUR
//
//  PROBLEMA IDENTIFICADO:
//  O SELL gerou 111 trades em 2025-2026 (bull market) com 28.83% win rate,
//  custando ~5.648 EUR. O filtro H4 nao e suficiente para bloquear SELL
//  durante correcoes temporarias num mercado estruturalmente de alta.
//
//  SOLUCAO v38 — FILTRO DAILY MA50 PARA SELL:
//  Novo handle MA50 no timeframe DIARIO.
//  SELL so opera quando: C1 (fechamento M5) < MA50(D1)[1]
//  Ou seja: o preco atual esta abaixo da MA50 Diaria
//    → mercado em bear market estrutural de verdade
//
//  POR QUE MA50 DIARIA:
//    - Em 2025-2026 (bull market): preco acima de MA50 D1 → SELL bloqueado ✓
//    - Em julho-agosto 2024 (crash BOJ): preco despencou abaixo MA50 D1
//      → SELL liberado → capturou os grandes lucros ✓
//    - Em 2023 (range/misto): SELL liberado apenas nos momentos genuinamente
//      bearish → qualidade dos sinais SELL muito maior
//
//  RESULTADO ESPERADO:
//    - 2025-2026: SELL praticamente bloqueado → BUY-only → deve voltar
//      ao nivel de v35 (+4.299 EUR)
//    - 2023-2024: apenas os SELL trades de alta qualidade permanecem
//      (crash BOJ incluido) → deve manter o resultado positivo
//
//+------------------------------------------------------------------+
#property copyright "Seu Nome"
#property version   "39.00"
#property strict

#include <Trade\Trade.mqh>
#include <Trade\PositionInfo.mqh>

CTrade        trade;
CPositionInfo posInfo;

//==================================================================
//  INPUTS
//==================================================================

input group "=== DIRECOES ==="
input bool   PermitirCompra          = true;
input bool   PermitirVenda           = true;    // v36: ativado

input group "=== PARAMETROS DE OPERACAO ==="
input double LoteInicial             = 3.5;
input double RiscoRetorno            = 2.0;

input group "=== THRESHOLDS EM ATR ==="
input double MinAfastamentoATR       = 1.7;
input double PavioMinimoATR          = 0.25;
input double SL_Folga_ATR            = 0.2;
input double MaxSLDistanciaATR       = 2.5;   // 0 = desabilitado

input group "=== FILTRO DIARIO PARA VENDA ==="
input bool   UsarFiltroMaDiaria      = true;
input int    MA_Diaria_Period         = 50;    // MA50 no Daily — SELL so opera se
                                               // C1 < MA50(D1): preco em bear market real
                                               // Bloqueia SELL em bull markets estruturais

input group "=== FILTRO DE TENDENCIA H4 ==="
input bool   UsarFiltroTendenciaH4   = true;
input int    MA_H4_Period             = 50;    // MA no H4 para detectar tendencia
input int    SlopeH4_Barras          = 10;    // comparar MA_H4[1] vs MA_H4[1+N]
                                               // 10 barras H4 = 40 horas (~2 dias)

input group "=== FILTRO DE REGIME DE VOLATILIDADE ==="
input bool   UsarFiltroVolatilidade  = true;
input int    ATR_Longo_Periodo       = 100;
input double MaxRazaoATR             = 1.8;

input group "=== SAIDA DINAMICA ==="
input bool   UsarSaidaDinamica       = true;
input int    MinBarrasHold           = 15;
input double SaidaDinamicaMinRR      = 2.0;

input group "=== FILTRO DE MEDIAS ==="
input int    MA200_Period             = 200;
input int    MA20_Period              = 20;
input bool   UsarFiltroMA200          = true;

input group "=== ATR ==="
input int    ATR_Periodo             = 14;

input group "=== FILTRO DE HORARIO ==="
input bool   UsarFiltroHorario       = true;
input int    HoraInicio              = 7;
input int    HoraFim                 = 21;

input group "=== COOLDOWN POS-SL ==="
input int    CooldownBarrasSL        = 3;

input group "=== GERAL ==="
input ulong  MagicNumber             = 202409;

input group "=== NOTIFICACOES (v39) ==="
input bool   NotificarPush           = true;   // push no app MT5 do celular
input bool   NotificarEmail          = true;   // e-mail (configurar SMTP no MT5)
input bool   NotificarAlerta         = false;  // popup/som no terminal

//==================================================================
//  HANDLES
//==================================================================
int hMA200, hMA20, hATR, hATR_Longo, hMA_H4, hMA_D1;

//==================================================================
//  FLOORS
//==================================================================
double gMinAfastamentoATR;
double gSL_Folga_ATR;

//==================================================================
//  ESTADO PERSISTENTE
//==================================================================
datetime lastBar        = 0;

bool   setupCompraAtivo  = false;
bool   setupVendaAtivo   = false;
double precoGatilho      = 0.0;
double precoStopLoss     = 0.0;
double precoTakeProfit   = 0.0;
double lastATR           = 0.0;

int    cooldownCompra    = 0;
int    cooldownVenda     = 0;


//+------------------------------------------------------------------+
int OnInit()
{
   trade.SetExpertMagicNumber(MagicNumber);

   gMinAfastamentoATR = MathMax(MinAfastamentoATR, 1.5);
   gSL_Folga_ATR      = MathMax(SL_Folga_ATR,      0.1);

   if(gMinAfastamentoATR != MinAfastamentoATR)
      Print("AVISO v39: MinAfastamentoATR elevado ao floor de ", gMinAfastamentoATR);
   if(gSL_Folga_ATR != SL_Folga_ATR)
      Print("AVISO v39: SL_Folga_ATR elevado ao floor de ", gSL_Folga_ATR);

   Print("v39 | Lote:", LoteInicial,
         " | MaxSLDistATR:", MaxSLDistanciaATR,
         " | FiltroVol:", (UsarFiltroVolatilidade ? "ON" : "OFF"),
         " | MaxRazaoATR:", MaxRazaoATR,
         " | FiltroH4:", (UsarFiltroTendenciaH4 ? "ON" : "OFF"),
         " | MA_H4:", MA_H4_Period, "p SlopeH4:", SlopeH4_Barras, "b",
         " | FiltroD1:", (UsarFiltroMaDiaria ? "ON" : "OFF"),
         " | MA_D1:", MA_Diaria_Period,
         " | Compra:", (PermitirCompra ? "ON" : "OFF"),
         " | Venda:", (PermitirVenda ? "ON" : "OFF"));

   hMA200  = iMA  (_Symbol, _Period,    MA200_Period,    0, MODE_SMA, PRICE_CLOSE);
   hMA20   = iMA  (_Symbol, _Period,    MA20_Period,     0, MODE_SMA, PRICE_CLOSE);
   hATR    = iATR (_Symbol, _Period,    ATR_Periodo);
   hATR_Longo = iATR(_Symbol, _Period,  ATR_Longo_Periodo);
   hMA_H4  = iMA  (_Symbol, PERIOD_H4,  MA_H4_Period,   0, MODE_SMA, PRICE_CLOSE);
   hMA_D1  = iMA  (_Symbol, PERIOD_D1,  MA_Diaria_Period,0, MODE_SMA, PRICE_CLOSE);

   if(hMA200  == INVALID_HANDLE || hMA20   == INVALID_HANDLE ||
      hATR    == INVALID_HANDLE || hATR_Longo == INVALID_HANDLE ||
      hMA_H4  == INVALID_HANDLE || hMA_D1  == INVALID_HANDLE)
   {
      Print("ERRO v39: falha ao criar handle de indicador.");
      return INIT_FAILED;
   }
   if(NotificarPush && !TerminalInfoInteger(TERMINAL_NOTIFICATIONS_ENABLED))
      Print("AVISO v39: push desativado no terminal (Ferramentas > Opcoes > Notificacoes).");
   if(NotificarEmail && !TerminalInfoInteger(TERMINAL_EMAIL_ENABLED))
      Print("AVISO v39: e-mail desativado no terminal (Ferramentas > Opcoes > Email).");

   return INIT_SUCCEEDED;
}

//+------------------------------------------------------------------+
void OnDeinit(const int r)
{
   IndicatorRelease(hMA200);
   IndicatorRelease(hMA20);
   IndicatorRelease(hATR);
   IndicatorRelease(hATR_Longo);
   IndicatorRelease(hMA_H4);
   IndicatorRelease(hMA_D1);
}

//+------------------------------------------------------------------+
void OnTick()
{
   datetime barAtual = iTime(_Symbol, _Period, 0);

   if(barAtual != lastBar)
   {
      lastBar = barAtual;

      if(cooldownCompra > 0) cooldownCompra--;
      if(cooldownVenda  > 0) cooldownVenda--;

      setupCompraAtivo = false;
      setupVendaAtivo  = false;

      if(HasPosition())
      {
         if(UsarSaidaDinamica) VerificarSaidaDinamica();
         return;
      }

      if(UsarFiltroHorario)
      {
         MqlDateTime dt;
         TimeToStruct(TimeCurrent(), dt);
         if(dt.hour < HoraInicio || dt.hour >= HoraFim) return;
      }

      double ma20      = GetBuffer(hMA20,      1);
      double ma200     = GetBuffer(hMA200,     1);
      double atr       = GetBuffer(hATR,       1);
      double atr_longo = GetBuffer(hATR_Longo, 1);

      if(ma20 <= 0 || atr <= 0) return;
      if(UsarFiltroMA200 && ma200 <= 0) return;

      // --- FILTRO DE REGIME DE VOLATILIDADE ---
      if(UsarFiltroVolatilidade && MaxRazaoATR > 0 && atr_longo > 0)
      {
         double razao = atr / atr_longo;
         if(razao > MaxRazaoATR)
         {
            Print("REGIME BLOQUEADO: ATR(", ATR_Periodo, ")/ATR(", ATR_Longo_Periodo,
                  ") = ", NormalizeDouble(razao, 2), " > ", MaxRazaoATR,
                  " | ATR=", NormalizeDouble(atr, _Digits),
                  " ATRlongo=", NormalizeDouble(atr_longo, _Digits));
            return;
         }
      }

      // --- FILTRO DE TENDENCIA H4 ---
      double ma_h4_now = GetBuffer(hMA_H4, 1);
      double ma_h4_old = GetBuffer(hMA_H4, 1 + SlopeH4_Barras);

      bool tendencia_alta_h4  = !UsarFiltroTendenciaH4 ||
                                 (ma_h4_now <= 0) ||
                                 (ma_h4_old <= 0) ||
                                 (ma_h4_now >= ma_h4_old);

      bool tendencia_baixa_h4 = !UsarFiltroTendenciaH4 ||
                                 (ma_h4_now <= 0) ||
                                 (ma_h4_old <= 0) ||
                                 (ma_h4_now <= ma_h4_old);

      // --- FILTRO DAILY MA50 PARA SELL ---
      // SELL so opera quando preco esta abaixo da MA50 Diaria
      // Garante que so vendemos em bear markets estruturais reais
      // (bull market corrections bloqueadas: preco acima MA50 D1)
      double ma_d1 = GetBuffer(hMA_D1, 1);

      double C1 = iClose(_Symbol, _Period, 1);
      double H1 = iHigh (_Symbol, _Period, 1);
      double L1 = iLow  (_Symbol, _Period, 1);
      double O1 = iOpen (_Symbol, _Period, 1);
      double H2 = iHigh (_Symbol, _Period, 2);
      double L2 = iLow  (_Symbol, _Period, 2);

      double distMA20  = MathAbs(C1 - ma20);
      double distMin   = atr * gMinAfastamentoATR;
      double pavioMin  = atr * PavioMinimoATR;
      double slBuffer  = atr * gSL_Folga_ATR;
      double gatOff    = atr * 0.08;
      double maxRisco  = (MaxSLDistanciaATR > 0) ? atr * MaxSLDistanciaATR : 0.0;

      lastATR = atr;

      bool sell_cond = (H1 > H2 && C1 <= H2);
      bool buy_cond  = (L1 < L2 && C1 >= L2);

      bool ok_padrao_venda  = sell_cond && (!buy_cond  || C1 < O1);
      bool ok_padrao_compra = buy_cond  && (!sell_cond || C1 > O1);

      //------------------------------------------------------------
      // SETUP DE VENDA - Falha de Topo
      // C1 < ma20: preco ABAIXO da MA20 em downtrend (espelho do BUY)
      // Tendencia de baixa: MA200 > MA20 > Preco (ordem invertida do uptrend)
      // Filtro D1: C1 < MA50(D1) — preco em bear market estrutural real
      //------------------------------------------------------------
      bool ok_diaria_venda = !UsarFiltroMaDiaria || (ma_d1 <= 0) || (C1 < ma_d1);
      if(PermitirVenda && C1 < ma20 && distMA20 >= distMin && tendencia_baixa_h4 && ok_diaria_venda)
      {
         double pavioSup = H1 - MathMax(O1, C1);

         bool ok_MA200 = !UsarFiltroMA200 || (ma20 < ma200);
         bool ok_pavio = (pavioSup >= pavioMin);
         bool ok_cd    = (cooldownVenda == 0);

         if(ok_MA200 && ok_pavio && ok_padrao_venda && ok_cd)
         {
            double gatilho = L1 - gatOff;
            double sl      = NormalizeDouble(H1 + slBuffer, _Digits);
            double risco   = sl - gatilho;
            double tp      = (RiscoRetorno > 0)
                             ? NormalizeDouble(gatilho - risco * RiscoRetorno, _Digits)
                             : 0.0;

            bool ok_sl_dist = (maxRisco <= 0) || (risco <= maxRisco);

            if(!ok_sl_dist)
               Print("VENDA ignorada (SL teto): ", NormalizeDouble(risco/atr,2), "xATR > ", MaxSLDistanciaATR);
            else if(ValidarStops(gatilho, sl, ORDER_TYPE_SELL))
            {
               precoGatilho    = gatilho;
               precoStopLoss   = sl;
               precoTakeProfit = tp;
               setupVendaAtivo = true;
               Print("SETUP VENDA | SL:", sl, " TP:", tp,
                     " risco:", NormalizeDouble(risco/atr,2), "xATR",
                     " MA50H4:", NormalizeDouble(ma_h4_now,3),
                     " slope:", NormalizeDouble(ma_h4_now-ma_h4_old,3));
            }
         }
      }

      //------------------------------------------------------------
      // SETUP DE COMPRA - Falha de Fundo
      //------------------------------------------------------------
      if(PermitirCompra && C1 < ma20 && distMA20 >= distMin && tendencia_alta_h4)
      {
         double pavioInf = MathMin(O1, C1) - L1;

         bool ok_MA200 = !UsarFiltroMA200 || (ma20 > ma200);
         bool ok_pavio = (pavioInf >= pavioMin);
         bool ok_cd    = (cooldownCompra == 0);

         if(ok_MA200 && ok_pavio && ok_padrao_compra && ok_cd)
         {
            double gatilho = H1 + gatOff;
            double sl      = NormalizeDouble(L1 - slBuffer, _Digits);
            double risco   = gatilho - sl;
            double tp      = (RiscoRetorno > 0)
                             ? NormalizeDouble(gatilho + risco * RiscoRetorno, _Digits)
                             : 0.0;

            bool ok_sl_dist = (maxRisco <= 0) || (risco <= maxRisco);

            if(!ok_sl_dist)
               Print("COMPRA ignorada (SL teto): ", NormalizeDouble(risco/atr,2), "xATR > ", MaxSLDistanciaATR);
            else if(ValidarStops(gatilho, sl, ORDER_TYPE_BUY))
            {
               precoGatilho     = gatilho;
               precoStopLoss    = sl;
               precoTakeProfit  = tp;
               setupCompraAtivo = true;
               Print("SETUP COMPRA | SL:", sl, " TP:", tp,
                     " risco:", NormalizeDouble(risco/atr,2), "xATR",
                     " MA50H4:", NormalizeDouble(ma_h4_now,3),
                     " slope:", NormalizeDouble(ma_h4_now-ma_h4_old,3));
            }
         }
      }
   }

   if(HasPosition()) return;

   double bid    = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double ask    = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double maxGap = (lastATR > 0) ? lastATR * 0.5 : 0.0;

   if(setupCompraAtivo && ask >= precoGatilho)
   {
      double overshoot = ask - precoGatilho;
      if(maxGap <= 0 || overshoot <= maxGap)
      {
         if(trade.Buy(LoteInicial, _Symbol, ask, precoStopLoss, precoTakeProfit, "Falha de Fundo v39")
            && OrdemOk(trade.ResultRetcode()))
            Print("COMPRA executada | Ask:", ask, " SL:", precoStopLoss, " TP:", precoTakeProfit);
         else
            Notificar("COMPRA RECUSADA", "Ordem de compra " + _Symbol + " falhou: " +
                      IntegerToString(trade.ResultRetcode()) + " " + trade.ResultRetcodeDescription());
      }
      else
         Print("COMPRA cancelada (anti-gap): ", DoubleToString(overshoot/lastATR,2), "xATR");
      setupCompraAtivo = false;
   }

   if(setupVendaAtivo && bid <= precoGatilho)
   {
      double overshoot = precoGatilho - bid;
      if(maxGap <= 0 || overshoot <= maxGap)
      {
         if(trade.Sell(LoteInicial, _Symbol, bid, precoStopLoss, precoTakeProfit, "Falha de Topo v39")
            && OrdemOk(trade.ResultRetcode()))
            Print("VENDA executada | Bid:", bid, " SL:", precoStopLoss, " TP:", precoTakeProfit);
         else
            Notificar("VENDA RECUSADA", "Ordem de venda " + _Symbol + " falhou: " +
                      IntegerToString(trade.ResultRetcode()) + " " + trade.ResultRetcodeDescription());
      }
      else
         Print("VENDA cancelada (anti-gap): ", DoubleToString(overshoot/lastATR,2), "xATR");
      setupVendaAtivo = false;
   }
}

//+------------------------------------------------------------------+
void VerificarSaidaDinamica()
{
   double C1     = iClose(_Symbol, _Period, 1);
   double H2     = iHigh (_Symbol, _Period, 2);
   double L2     = iLow  (_Symbol, _Period, 2);
   long   segBar = (long)PeriodSeconds();
   if(segBar <= 0) segBar = 300;

   datetime barAbertura = iTime(_Symbol, _Period, 0);
   double   bid         = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double   ask         = SymbolInfoDouble(_Symbol, SYMBOL_ASK);

   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(!PositionSelectByTicket(ticket))                           continue;
      if(PositionGetString(POSITION_SYMBOL)  != _Symbol)           continue;
      if(PositionGetInteger(POSITION_MAGIC)  != (long)MagicNumber) continue;

      datetime openTime    = (datetime)PositionGetInteger(POSITION_TIME);
      long     barrasDecor = (long)(barAbertura - openTime) / segBar;
      if(barrasDecor < MinBarrasHold) continue;

      ENUM_POSITION_TYPE tipo       = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
      double             abertura   = PositionGetDouble(POSITION_PRICE_OPEN);
      double             slPos      = PositionGetDouble(POSITION_SL);
      double             riscoPreco = MathAbs(slPos - abertura);

      double lucroPreco = (tipo == POSITION_TYPE_SELL)
                          ? abertura - ask
                          : bid - abertura;

      if(lucroPreco < riscoPreco * SaidaDinamicaMinRR) continue;

      if(tipo == POSITION_TYPE_SELL && C1 > H2)
      {
         trade.PositionClose(ticket);
         Print("SAIDA VENDA (din) RR:", (riscoPreco > 0 ? lucroPreco/riscoPreco : 0));
      }
      else if(tipo == POSITION_TYPE_BUY && C1 < L2)
      {
         trade.PositionClose(ticket);
         Print("SAIDA COMPRA (din) RR:", (riscoPreco > 0 ? lucroPreco/riscoPreco : 0));
      }
   }
}

//+------------------------------------------------------------------+
void OnTradeTransaction(const MqlTradeTransaction &trans,
                        const MqlTradeRequest     &request,
                        const MqlTradeResult      &result)
{
   if(trans.type != TRADE_TRANSACTION_DEAL_ADD) return;
   if(!HistoryDealSelect(trans.deal))           return;
   if(HistoryDealGetInteger(trans.deal, DEAL_MAGIC) != (long)MagicNumber) return;

   ENUM_DEAL_ENTRY entry = (ENUM_DEAL_ENTRY)HistoryDealGetInteger(trans.deal, DEAL_ENTRY);
   ENUM_DEAL_TYPE  tipo  = (ENUM_DEAL_TYPE)HistoryDealGetInteger(trans.deal, DEAL_TYPE);

   NotificarDeal(trans.deal, entry, tipo);

   if(CooldownBarrasSL <= 0) return;
   if(entry != DEAL_ENTRY_OUT && entry != DEAL_ENTRY_OUT_BY) return;

   double profit = HistoryDealGetDouble(trans.deal, DEAL_PROFIT);
   if(profit >= 0.0) return;

   // Fechar posicao comprada gera deal SELL => cooldown BUY
   if(tipo == DEAL_TYPE_SELL)
   {
      cooldownCompra = CooldownBarrasSL;
      Print("COOLDOWN COMPRA: ", CooldownBarrasSL, " barras");
   }
   // Fechar posicao vendida gera deal BUY => cooldown SELL
   else if(tipo == DEAL_TYPE_BUY)
   {
      cooldownVenda = CooldownBarrasSL;
      Print("COOLDOWN VENDA: ", CooldownBarrasSL, " barras");
   }
}

//+------------------------------------------------------------------+
//  v39: monta a mensagem de um deal confirmado (entrada ou saida)
//+------------------------------------------------------------------+
void NotificarDeal(ulong deal, ENUM_DEAL_ENTRY entry, ENUM_DEAL_TYPE tipo)
{
   if(tipo != DEAL_TYPE_BUY && tipo != DEAL_TYPE_SELL) return;

   int    dig    = (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS);
   string sym    = HistoryDealGetString (deal, DEAL_SYMBOL);
   double preco  = HistoryDealGetDouble (deal, DEAL_PRICE);
   double volume = HistoryDealGetDouble (deal, DEAL_VOLUME);
   string moeda  = AccountInfoString(ACCOUNT_CURRENCY);

   if(entry == DEAL_ENTRY_IN)
   {
      string lado = (tipo == DEAL_TYPE_BUY) ? "COMPRA" : "VENDA";
      double sl = precoStopLoss, tp = precoTakeProfit;
      ulong  posId = (ulong)HistoryDealGetInteger(deal, DEAL_POSITION_ID);
      if(PositionSelectByTicket(posId))
      {
         sl = PositionGetDouble(POSITION_SL);
         tp = PositionGetDouble(POSITION_TP);
      }
      string msg  = "ENTRADA " + lado + " " + sym +
                    " | " + DoubleToString(volume, 2) + " lotes @ " + DoubleToString(preco, dig) +
                    " | SL " + DoubleToString(sl, dig) +
                    " | TP " + DoubleToString(tp, dig);
      Notificar("ENTRADA " + lado + " " + sym, msg);
   }
   else if(entry == DEAL_ENTRY_OUT || entry == DEAL_ENTRY_OUT_BY)
   {
      // deal SELL fecha uma compra; deal BUY fecha uma venda
      string lado   = (tipo == DEAL_TYPE_SELL) ? "COMPRA" : "VENDA";
      double lucro  = HistoryDealGetDouble(deal, DEAL_PROFIT)
                    + HistoryDealGetDouble(deal, DEAL_SWAP)
                    + HistoryDealGetDouble(deal, DEAL_COMMISSION);
      string motivo = "manual/outro";
      ENUM_DEAL_REASON r = (ENUM_DEAL_REASON)HistoryDealGetInteger(deal, DEAL_REASON);
      if(r == DEAL_REASON_TP)          motivo = "Take Profit";
      else if(r == DEAL_REASON_SL)     motivo = "Stop Loss";
      else if(r == DEAL_REASON_EXPERT) motivo = "saida dinamica";
      else if(r == DEAL_REASON_SO)     motivo = "stop out";

      string msg = "SAIDA " + lado + " " + sym + " (" + motivo + ")" +
                   " | @ " + DoubleToString(preco, dig) +
                   " | Resultado: " + (lucro >= 0 ? "+" : "") + DoubleToString(lucro, 2) + " " + moeda +
                   " | Saldo: " + DoubleToString(AccountInfoDouble(ACCOUNT_BALANCE), 2) + " " + moeda;
      Notificar("SAIDA " + lado + " " + sym + " " + (lucro >= 0 ? "+" : "") + DoubleToString(lucro, 2), msg);
   }
}

//+------------------------------------------------------------------+
bool OrdemOk(uint rc)
{
   return (rc == TRADE_RETCODE_DONE || rc == TRADE_RETCODE_DONE_PARTIAL ||
           rc == TRADE_RETCODE_PLACED);
}

//+------------------------------------------------------------------+
//  v39: envia a mensagem pelos canais ativados
//+------------------------------------------------------------------+
void Notificar(string assunto, string msg)
{
   Print("NOTIF | ", msg);
   if(MQLInfoInteger(MQL_TESTER) || MQLInfoInteger(MQL_OPTIMIZATION)) return;

   string texto = "[EA v39] " + msg;

   if(NotificarAlerta) Alert(texto);

   if(NotificarPush && TerminalInfoInteger(TERMINAL_NOTIFICATIONS_ENABLED))
   {
      if(!SendNotification(StringSubstr(texto, 0, 255)))
         Print("Falha no push: erro ", GetLastError());
   }

   if(NotificarEmail && TerminalInfoInteger(TERMINAL_EMAIL_ENABLED))
   {
      if(!SendMail("[EA v39] " + assunto, texto + "\nConta: " +
                   IntegerToString(AccountInfoInteger(ACCOUNT_LOGIN)) +
                   "\nHora: " + TimeToString(TimeCurrent(), TIME_DATE|TIME_SECONDS)))
         Print("Falha no e-mail: erro ", GetLastError());
   }
}

//+------------------------------------------------------------------+
bool ValidarStops(double gatilho, double sl, ENUM_ORDER_TYPE tipo)
{
   long   nivelPts   = SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL);
   double nivelPreco = nivelPts * _Point;
   if(nivelPreco <= 0) return true;

   double preco  = (tipo == ORDER_TYPE_BUY)
                   ? SymbolInfoDouble(_Symbol, SYMBOL_ASK)
                   : SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double distSL = MathAbs(preco - sl);

   if(distSL < nivelPreco)
   {
      Print("Setup ignorado: SL a ", distSL/_Point, " pts (min:", nivelPts, ")");
      return false;
   }
   return true;
}

//+------------------------------------------------------------------+
double GetBuffer(int handle, int idx)
{
   double buf[1];
   if(CopyBuffer(handle, 0, idx, 1, buf) > 0) return buf[0];
   return 0.0;
}

bool HasPosition()
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(PositionSelectByTicket(ticket))
         if(PositionGetString(POSITION_SYMBOL) == _Symbol &&
            PositionGetInteger(POSITION_MAGIC)  == (long)MagicNumber)
            return true;
   }
   return false;
}
