import csv

csv_path = r'c:\Users\venuadmin\AppData\Roaming\MetaQuotes\Terminal\2191F4A3D14D7B4B1EBB84F924777883\tester\files\Tester_Order_Analysis.csv'

# Check the tickets that were in EquityProfitLadder5 from our previous script
from check_method_involvement import method_tickets

eq5_tkts = method_tickets.get('EquityProfitLadder5', set())
print(f'Total tickets modified by EquityProfitLadder5: {len(eq5_tkts)}')

with open(csv_path, 'r', encoding='latin1', errors='ignore') as f:
    reader = csv.DictReader(f)
    for r in reader:
        tkt = r['Ticket']
        if tkt in eq5_tkts and int(tkt) <= 325:
            p = float(r['NetProfitUSD'])
            cfunc = r['ClosingFunction']
            otype = r['Type']
            lots = float(r['Lots'])
            open_p = float(r['OpenPrice'])
            close_p = float(r['ClosePrice'])
            sl = float(r['StopLoss'])
            dur = float(r['DurationMin'])
            print(f'#{tkt:3s} | {otype:4s} {lots:.2f}L | Open={open_p:.2f} SL={sl:.2f} Close={close_p:.2f} | P/L=${p:6.2f} | Dur={dur:5.1f}m | CloseFunc={cfunc}')
