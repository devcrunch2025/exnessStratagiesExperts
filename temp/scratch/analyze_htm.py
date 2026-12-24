import re

path = r'C:\Users\venuadmin\Downloads\StrategyTester.htm'
with open(path, 'r', encoding='latin1', errors='ignore') as f:
    html = f.read()

rows = re.findall(r'<tr[^>]*>(.*?)</tr>', html, re.DOTALL | re.I)
records = []
for r in rows:
    cells = re.findall(r'<t[dh][^>]*>(.*?)</t[dh]>', r, re.DOTALL | re.I)
    cleaned = [re.sub(r'<[^>]+>', '', c).strip() for c in cells]
    if len(cleaned) >= 8 and cleaned[0].isdigit():
        records.append(cleaned)

closed_orders = []
open_orders = {}
modify_events = []
order_modifications = {}

for r in records:
    # #, Time, Type, Order, Size, Price, S/L, T/P, Profit, Balance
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
            'type': act_type,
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
        closed_orders.append({
            'order_id': order_id,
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
            'mod_count': len(order_modifications.get(order_id, []))
        })

print(f'Total actions in report: {len(records)}')
print(f'Total orders opened: {len(open_orders)}')
print(f'Total orders closed: {len(closed_orders)}')

profits = [o['profit'] for o in closed_orders]
win_trades = [p for p in profits if p > 0]
be_trades  = [p for p in profits if p == 0]
loss_trades = [p for p in profits if p < 0]

print(f'\n--- SUMMARY ---')
print(f'Wins: {len(win_trades)} ({len(win_trades)/len(closed_orders)*100:.1f}%) | Total +${sum(win_trades):.2f}')
print(f'Breakeven ($0.00): {len(be_trades)} ({len(be_trades)/len(closed_orders)*100:.1f}%)')
print(f'Losses: {len(loss_trades)} ({len(loss_trades)/len(closed_orders)*100:.1f}%) | Total -${abs(sum(loss_trades)):.2f}')
print(f'Net P/L: ${sum(profits):.2f}')
if closed_orders:
    initial_bal = closed_orders[0]['balance'] - closed_orders[0]['profit']
    final_bal = closed_orders[-1]['balance']
    print(f'Initial Balance: ${initial_bal:.2f}')
    print(f'Final Balance: ${final_bal:.2f}')
    print(f'Gain: {((final_bal - initial_bal)/initial_bal)*100:.2f}%')

by_type = {}
for o in closed_orders:
    ct = o['close_type']
    if ct not in by_type:
        by_type[ct] = {'count': 0, 'profit': 0.0, 'wins': 0, 'be': 0, 'losses': 0}
    by_type[ct]['count'] += 1
    by_type[ct]['profit'] += o['profit']
    if o['profit'] > 0:
        by_type[ct]['wins'] += 1
    elif o['profit'] == 0:
        by_type[ct]['be'] += 1
    else:
        by_type[ct]['losses'] += 1

print(f'\n--- BY CLOSE TYPE ---')
for ct, d in by_type.items():
    print(f'  {ct:6s}: {d["count"]:3d} trades | P/L: ${d["profit"]:8.2f} | Wins: {d["wins"]:3d} | BE: {d["be"]:3d} | Losses: {d["losses"]:3d}')
