import csv, re
from collections import defaultdict

htm_path = r'C:\Users\venuadmin\Downloads\StrategyTester.htm'
with open(htm_path, 'r', encoding='latin1', errors='ignore') as f:
    html = f.read()

rows = re.findall(r'<tr[^>]*>(.*?)</tr>', html, re.DOTALL | re.I)
htm_closed = set()
for r in rows:
    cells = re.findall(r'<t[dh][^>]*>(.*?)</t[dh]>', r, re.DOTALL | re.I)
    cleaned = [re.sub(r'<[^>]+>', '', c).strip() for c in cells]
    if len(cleaned) >= 8 and cleaned[0].isdigit() and cleaned[2] in ['close', 's/l', 't/p']:
        htm_closed.add(cleaned[3])

csv_path = r'c:\Users\venuadmin\AppData\Roaming\MetaQuotes\Terminal\2191F4A3D14D7B4B1EBB84F924777883\tester\files\Tester_Order_Analysis.csv'

method_stats = defaultdict(lambda: {'count': 0, 'wins': 0, 'losses': 0, 'be': 0, 'gross_profit': 0.0, 'gross_loss': 0.0, 'net_profit': 0.0})
closing_func_stats = defaultdict(lambda: {'count': 0, 'wins': 0, 'losses': 0, 'be': 0, 'gross_profit': 0.0, 'gross_loss': 0.0, 'net_profit': 0.0})
exit_reason_stats = defaultdict(lambda: {'count': 0, 'wins': 0, 'losses': 0, 'be': 0, 'gross_profit': 0.0, 'gross_loss': 0.0, 'net_profit': 0.0})
order_type_stats = defaultdict(lambda: {'count': 0, 'wins': 0, 'losses': 0, 'be': 0, 'gross_profit': 0.0, 'gross_loss': 0.0, 'net_profit': 0.0})

matched_records = []

with open(csv_path, 'r', encoding='latin1', errors='ignore') as f:
    reader = csv.DictReader(f)
    for r in reader:
        if r['Ticket'] not in htm_closed:
            continue
        matched_records.append(r)
        p = float(r['NetProfitUSD'])
        meth = r['MethodName']
        cfunc = r['ClosingFunction']
        reason = r['ExitReason']
        otype = r['Type']

        def update_stat(d, key):
            d[key]['count'] += 1
            d[key]['net_profit'] += p
            if p > 0:
                d[key]['wins'] += 1
                d[key]['gross_profit'] += p
            elif p < 0:
                d[key]['losses'] += 1
                d[key]['gross_loss'] += abs(p)
            else:
                d[key]['be'] += 1

        update_stat(method_stats, meth)
        update_stat(closing_func_stats, cfunc)
        update_stat(exit_reason_stats, reason)
        update_stat(order_type_stats, otype)

print(f"Total matched trades: {len(matched_records)}")
tot_p = sum(float(r['NetProfitUSD']) for r in matched_records)
print(f"Total Net P/L: ${tot_p:.2f}")

print("\n=== 1. BY ENTRY STRATEGY / ORDER SOURCE METHOD ===")
print(f"{'Method Name':25s} | {'Count':5s} | {'Net P/L':9s} | {'Gross Win':9s} | {'Gross Loss':10s} | {'WinRate':7s} | {'W/BE/L':10s}")
print("-" * 88)
for k, v in sorted(method_stats.items(), key=lambda x: x[1]['net_profit'], reverse=True):
    wr = (v['wins'] / v['count'] * 100) if v['count'] else 0
    wbel = f"{v['wins']}/{v['be']}/{v['losses']}"
    print(f"{k:25s} | {v['count']:5d} | ${v['net_profit']:8.2f} | +${v['gross_profit']:7.2f} | -${v['gross_loss']:8.2f} | {wr:6.1f}% | {wbel:10s}")

print("\n=== 2. BY CLOSING FUNCTION (HOW ORDERS WERE CLOSED) ===")
print(f"{'Closing Function':25s} | {'Count':5s} | {'Net P/L':9s} | {'Gross Win':9s} | {'Gross Loss':10s} | {'WinRate':7s} | {'W/BE/L':10s}")
print("-" * 88)
for k, v in sorted(closing_func_stats.items(), key=lambda x: x[1]['net_profit'], reverse=True):
    wr = (v['wins'] / v['count'] * 100) if v['count'] else 0
    wbel = f"{v['wins']}/{v['be']}/{v['losses']}"
    print(f"{k:25s} | {v['count']:5d} | ${v['net_profit']:8.2f} | +${v['gross_profit']:7.2f} | -${v['gross_loss']:8.2f} | {wr:6.1f}% | {wbel:10s}")

print("\n=== 3. BY DIRECTION (BUY vs SELL) ===")
print(f"{'Direction':10s} | {'Count':5s} | {'Net P/L':9s} | {'Gross Win':9s} | {'Gross Loss':10s} | {'WinRate':7s} | {'W/BE/L':10s}")
print("-" * 72)
for k, v in sorted(order_type_stats.items(), key=lambda x: x[1]['net_profit'], reverse=True):
    wr = (v['wins'] / v['count'] * 100) if v['count'] else 0
    wbel = f"{v['wins']}/{v['be']}/{v['losses']}"
    print(f"{k:10s} | {v['count']:5d} | ${v['net_profit']:8.2f} | +${v['gross_profit']:7.2f} | -${v['gross_loss']:8.2f} | {wr:6.1f}% | {wbel:10s}")

print("\n=== 4. BY DETAILED EXIT REASON ===")
for k, v in sorted(exit_reason_stats.items(), key=lambda x: x[1]['net_profit'], reverse=True):
    wr = (v['wins'] / v['count'] * 100) if v['count'] else 0
    wbel = f"{v['wins']}/{v['be']}/{v['losses']}"
    print(f"{k[:45]:45s} | {v['count']:3d} | Net: ${v['net_profit']:7.2f} (+${v['gross_profit']:.2f}/-${v['gross_loss']:.2f}) | W:{v['wins']} BE:{v['be']} L:{v['losses']}")
