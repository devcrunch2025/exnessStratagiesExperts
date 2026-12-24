import re
from collections import defaultdict

log_path = r'c:\Users\venuadmin\AppData\Roaming\MetaQuotes\Terminal\2191F4A3D14D7B4B1EBB84F924777883\tester\logs\20261109.log'
htm_path = r'C:\Users\venuadmin\Downloads\StrategyTester.htm'

with open(htm_path, 'r', encoding='latin1', errors='ignore') as f:
    html = f.read()

rows = re.findall(r'<tr[^>]*>(.*?)</tr>', html, re.DOTALL | re.I)
htm_closed = {}
for r in rows:
    cells = re.findall(r'<t[dh][^>]*>(.*?)</t[dh]>', r, re.DOTALL | re.I)
    cleaned = [re.sub(r'<[^>]+>', '', c).strip() for c in cells]
    if len(cleaned) >= 8 and cleaned[0].isdigit() and cleaned[2] in ['close', 's/l', 't/p']:
        htm_closed[cleaned[3]] = float(cleaned[8]) if len(cleaned) > 8 and cleaned[8] != '' else 0.0

method_triggers = defaultdict(int)
method_tickets = defaultdict(set)
method_profits = defaultdict(float)

ladder_levels_hit = defaultdict(int)
equity_ladder_steps = 0
dd_relief_executions = 0
ema_breathing_triggers = 0

with open(log_path, 'rb') as f:
    f.seek(244588000)
    for raw_line in f:
        line = raw_line.decode('latin1', errors='ignore')
        
        # Stop scanning when simulated time exceeds 2026.10.02 00:46
        m_time = re.search(r'2026\.10\.02 00:46', line)
        if m_time:
            # We reached the end of the HTM report time window
            pass

        # Method 1 - 6 modifications
        for m_num in range(1, 7):
            if f'Method {m_num}' in line or f'METHOD {m_num}' in line:
                m_tkt = re.search(r'Ticket\s*#?=?\s*(\d+)', line, re.I)
                if m_tkt and m_tkt.group(1) in htm_closed:
                    tkt = m_tkt.group(1)
                    method_triggers[f'Method {m_num}'] += 1
                    method_tickets[f'Method {m_num}'].add(tkt)

        # Proportional Ladder Level
        m_lad = re.search(r'Secured Lot-Based Ladder:\s*(\d+)X', line)
        if m_lad:
            lvl = int(m_lad.group(1))
            ladder_levels_hit[lvl] += 1
            m_tkt = re.search(r'Ticket=(\d+)', line)
            if m_tkt and m_tkt.group(1) in htm_closed:
                method_tickets[f'ProportionalLadder_L{lvl}'].add(m_tkt.group(1))

        # Equity Profit Ladder 5
        if 'EQUITY PROFIT LADDER $5 STEP' in line:
            equity_ladder_steps += 1
        if 'EQUITY LADDER $5 SL MODIFIED' in line:
            m_tkt = re.search(r'Ticket\s*#?(\d+)', line)
            if m_tkt and m_tkt.group(1) in htm_closed:
                method_tickets['EquityProfitLadder5'].add(m_tkt.group(1))

        # Drawdown Relief
        if 'DRAWDOWN RELIEF' in line and '50%' in line:
            dd_relief_executions += 1
            m_tkt = re.search(r'Ticket\s*#?(\d+)', line)
            if m_tkt and m_tkt.group(1) in htm_closed:
                method_tickets['DrawdownRelief50Pct'].add(m_tkt.group(1))

        # EMA Angle Breakeven Breathing SL
        if 'EMA ANGLE BREAKEVEN BREATHING' in line or 'BE SL TO BREATHING SL' in line:
            ema_breathing_triggers += 1
            m_tkt = re.search(r'Ticket\s*#?(\d+)', line)
            if m_tkt and m_tkt.group(1) in htm_closed:
                method_tickets['EmaAngleBreathingSL'].add(m_tkt.group(1))

        # Step-Trailing
        if 'Step-Trailing' in line:
            m_tkt = re.search(r'#(\d+)', line)
            if m_tkt and m_tkt.group(1) in htm_closed:
                method_tickets['Step-Trailing'].add(m_tkt.group(1))

print("=== METHOD / MECHANISM INVOLVEMENT ON HTM REPORT TRADES ===")
print(f"{'Method / Feature':25s} | {'Unique Tickets':15s} | {'Total Net P/L of Involved Tickets':35s}")
print("-" * 80)

for m_name, tkts in sorted(method_tickets.items()):
    tot_p = sum(htm_closed[t] for t in tkts if t in htm_closed)
    wins = sum(1 for t in tkts if htm_closed.get(t, 0) > 0)
    bes  = sum(1 for t in tkts if htm_closed.get(t, 0) == 0)
    losses = sum(1 for t in tkts if htm_closed.get(t, 0) < 0)
    print(f"{m_name:25s} | {len(tkts):3d} tickets     | Net: ${tot_p:8.2f} (W:{wins} BE:{bes} L:{losses})")

print("\n--- Event Counters ---")
print("Proportional Ladder steps hit:", dict(ladder_levels_hit))
print("Equity Profit Ladder 5 step triggers:", equity_ladder_steps)
print("Drawdown Relief executions:", dd_relief_executions)
print("EMA Angle Breathing SL triggers:", ema_breathing_triggers)
