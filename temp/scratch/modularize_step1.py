# Modularize Step 1: Dashboard Extraction
import os, sys, subprocess, shutil

mq4_file = 'V_EMAMULTIPLE_SMALL_LOTS.mq4'
backup_file = 'V_EMAMULTIPLE_SMALL_LOTS.mq4.bak'
inc_dir = 'V_EMAMULTIPLE_SMALL_LOTS_INCLUDE'
inc_file = os.path.join(inc_dir, 'V_Small_Dashboard.mqh')

shutil.copyfile(mq4_file, backup_file)
print('Backup created.')

with open(mq4_file, 'r', encoding='utf-8', errors='ignore') as f:
    lines = f.readlines()

print('Original line count:', len(lines))
