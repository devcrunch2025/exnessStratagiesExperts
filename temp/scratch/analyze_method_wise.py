import re
import os

htm_path = r'C:\Users\venuadmin\Downloads\StrategyTester.htm'
log_path = r'c:\Users\venuadmin\AppData\Roaming\MetaQuotes\Terminal\2191F4A3D14D7B4B1EBB84F924777883\tester\logs\20261109.log'

# 1. Parse StrategyTester.htm
with open(htm_path, 'r', encoding='latin1', errors='ignore') as f:
    html = f.read()

rows = re.findall(r'<tr[^>]*>(.*?)</tr>', html, re.DOTALL | re.I)
records = []
for r in rows:
    cells = re.findall(r'<t[dh][^>]*>(.*?)</t[dh]>', r, re.DOTALL | re.I)
    cleaned = [re.sub(r'<[^>]+>', '', c).strip() for c in cells]
    if len(cleaned) >= 8 and cleaned[0].isdigit():
        records.append(cleaned)

open_orders = {}
order_modifications = {}
closed_orders = {}

for r in records:
    deal_num = r[0]
    time_str = r[1]
    act_type = r[2]
    order_id = r[3]
    size_str = r[4]
    price_str = r[5]
    sl_str = r[6]
    tp_str = r[7]
    profit_str = r[8] if len(r) > 8 else ''
    bal_str = r[9] if len(r) > 9 else ''

    if act_type in ['buy', 'sell']:
        open_orders[order_id] = {
            'deal': deal_num,
            'time': time_str,
            'type': act_type.upper(),
            'size': float(size_str),
            'price': float(price_str),
            'sl': float(sl_str),
            'tp': float(tp_str)
        }
    elif act_type == 'modify':
        order_modifications.setdefault(order_id, []).append({
            'deal': deal_num,
            'time': time_str,
            'sl': float(sl_str),
            'tp': float(tp_str)
        })
    elif act_type in ['close', 's/l', 't/p']:
        p = float(profit_str) if profit_str != '' else 0.0
        b = float(bal_str) if bal_str != '' else 0.0
        op = open_orders.get(order_id, {})
        closed_orders[order_id] = {
            'order_id': order_id,
            'close_deal': deal_num,
            'close_type': act_type,
            'open_time': op.get('time', ''),
            'open_type': op.get('type', ''),
            'open_price': op.get('price', 0.0),
            'close_time': time_str,
            'size': float(size_str),
            'close_price': float(price_str),
            'sl': float(sl_str),
            'tp': float(tp_str),
            'profit': p,
            'balance': b,
            'mods': order_modifications.get(order_id, [])
        }

print(f'Parsed {len(closed_orders)} closed orders from StrategyTester.htm.')

# 2. Parse Log from test start (offset ~244588424)
log_events = {}
method_mod_records = {} # ticket -> list of methods that modified it
close_reasons = {} # ticket -> close reason log string
order_open_origins = {} # ticket -> how it was created

with open(log_path, 'rb') as f:
    f.seek(244588000)
    for raw_line in f:
        line = raw_line.decode('latin1', errors='ignore')
        
        # Check order origin
        m_circ = re.search(r'CIRCLE ORDER CREATED \| Ticket=(\d+)', line)
        if m_circ:
            order_open_origins[m_circ.group(1)] = 'CircleOrder'
            
        m_rec = re.search(r'RECOVERY ORDER CREATED \| Ticket=(\d+)', line)
        if m_rec:
            order_open_origins[m_rec.group(1)] = 'Recovery'
            
        m_pend = re.search(r'ORDER #(\d+) EXECUTED FROM PENDING', line)
        if m_pend:
            order_open_origins[m_pend.group(1)] = 'PendingOrder'

        # Check method modifications
        # e.g., RecordMethodModification or SafeOrderModify caller
        for meth_num in range(1, 7):
            if f'Method {meth_num}' in line or f'METHOD {meth_num}' in line:
                m_tkt = re.search(r'Ticket\s*#?=?\s*(\d+)', line, re.I)
                if m_tkt:
                    tkt = m_tkt.group(1)
                    method_mod_records.setdefault(tkt, set()).add(f'Method {meth_num}')

        if 'EMA ANGLE BREAKEVEN BREATHING' in line or 'BE SL TO BREATHING SL' in line:
            m_tkt = re.search(r'Ticket\s*#?=?\s*(\d+)', line, re.I)
            if m_tkt:
                tkt = m_tkt.group(1)
                method_mod_records.setdefault(tkt, set()).add('EmaAngleBreathingSL')

        if 'EQUITY PROFIT LADDER' in line or 'EQUITY LADDER $5 SL MODIFIED' in line:
            m_tkt = re.search(r'Ticket\s*#?=?\s*(\d+)', line, re.I)
            if m_tkt:
                tkt = m_tkt.group(1)
                method_mod_records.setdefault(tkt, set()).add('EquityProfitLadder5')

        if 'DRAWDOWN RELIEF' in line or 'DrawdownRelief50Pct' in line:
            m_tkt = re.search(r'Ticket\s*#?=?\s*(\d+)', line, re.I)
            if m_tkt:
                tkt = m_tkt.group(1)
                method_mod_records.setdefault(tkt, set()).add('DrawdownRelief50Pct')

        if 'COMMON LADDER ENFORCED' in line or 'CalculateProportionalLadderSL' in line:
            m_tkt = re.search(r'Ticket\s*#?=?\s*(\d+)', line, re.I)
            if m_tkt:
                tkt = m_tkt.group(1)
                method_mod_records.setdefault(tkt, set()).add('ProportionalLadderSL')

        if 'Step-Trailing' in line:
            m_tkt = re.search(r'Ticket\s*#?=?\s*(\d+)', line, re.I)
            if m_tkt:
                tkt = m_tkt.group(1)
                method_mod_records.setdefault(tkt, set()).add('Step-Trailing')

        # Check Close Reasons
        if 'BASKET CLOSE' in line or 'BASKET PROFIT CLOSE' in line:
            m_tkt = re.search(r'Ticket\s*#?=?\s*(\d+)', line, re.I)
            if m_tkt:
                close_reasons[m_tkt.group(1)] = 'BasketProfitClose'
        if 'SafeOrderClose' in line:
            m_tkt = re.search(r'Ticket\s*#?=?\s*(\d+)', line, re.I)
            if m_tkt:
                close_reasons.setdefault(m_tkt.group(1), 'SafeOrderClose')

print(f'Method modification records collected for {len(method_mod_records)} tickets.')
print(f'Close reasons logged for {len(close_reasons)} tickets.')

# Sample check on some tickets
for tkt in list(closed_orders.keys())[:10]:
    co = closed_orders[tkt]
    meths = list(method_mod_records.get(tkt, []))
    cr = close_reasons.get(tkt, '')
    print(f'Ticket #{tkt}: Type={co["open_type"]} Lots={co["size"]} P/L=${co["profit"]:.2f} CloseType={co["close_type"]} SL={co["sl"]} Open={co["open_price"]} Close={co["close_price"]} Mods={len(co["mods"])} Meths={meths} Reason={cr}')
