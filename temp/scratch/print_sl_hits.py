import csv

csv_path = r'c:\Users\venuadmin\AppData\Roaming\MetaQuotes\Terminal\2191F4A3D14D7B4B1EBB84F924777883\tester\files\Tester_Order_Analysis.csv'

sl_hits = []
with open(csv_path, 'r', encoding='latin1', errors='ignore') as f:
    reader = csv.DictReader(f)
    for r in reader:
        # Check only tickets in StrategyTester.htm (up to ticket 325)
        if int(r['Ticket']) <= 325 and r['ClosingFunction'] == 'STOP_LOSS_HIT':
            sl_hits.append(r)

print(f'Total STOP_LOSS_HIT trades in HTM report: {len(sl_hits)}')
tot_loss = sum(float(r['NetProfitUSD']) for r in sl_hits)
print(f'Total loss: ${tot_loss:.2f}\n')

print(f"{'Ticket':7s} | {'Type':4s} {'Lots':5s} | {'OpenPrice':10s} {'StopLoss':10s} {'ClosePrice':10s} | {'Loss USD':9s} | {'Dur(m)':6s} | {'Strategy':11s} | {'Regime':20s} | {'Loss Explanation'}")
print("-" * 130)
for r in sl_hits:
    p = float(r['NetProfitUSD'])
    dur = float(r['DurationMin'])
    tkt = r['Ticket']
    otype = r['Type']
    lots = float(r['Lots'])
    open_p = float(r['OpenPrice'])
    close_p = float(r['ClosePrice'])
    sl = float(r['StopLoss'])
    meth = r['MethodName']
    reg = r['OscillationRegime']
    loss_exp = r['LossReasonWithinTick']
    print(f"#{tkt:6s} | {otype:4s} {lots:4.2f}L | {open_p:10.2f} {sl:10.2f} {close_p:10.2f} | ${p:8.2f} | {dur:6.1f} | {meth:11s} | {reg:20s} | {loss_exp}")
