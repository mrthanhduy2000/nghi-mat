#!/usr/bin/env python3
"""Cold-start comparison changing only HistoryStore.swift, using the Mac headless harness."""
import argparse
import datetime
import json
import os
from pathlib import Path
import runpy
import shutil
import sqlite3
from statistics import median
import subprocess
import tempfile

def generate(fixture):
    # Preserve the most recent 180x18 segments used by the two-day assertion.
    with sqlite3.connect(fixture/'history-v5.sqlite') as db:
        low,n = db.execute('select min(start),count(*) from work').fetchone()
        db.executemany('insert into work values(?,?,?)', (
            (low-i*1500000,low-i*1500000+1200000,'Đủ phiên') for i in range(1,100001-n)))
    db.close()
    shutil.copyfile(fixture/'history-v5.sqlite',fixture/'history-v5-recovery.sqlite')

def measure(root,exe,fixture):
    with tempfile.TemporaryDirectory(dir=root) as tmp:
        profile = Path(tmp) / 'profile'
        shutil.copytree(fixture,profile)
        env = dict(os.environ,HOME=tmp,CFFIXED_USER_HOME=tmp,TMPDIR=tmp+'/')
        p = subprocess.run([exe,profile],cwd=tmp,env=env,capture_output=True,text=True,timeout=45)
        if p.returncode: raise RuntimeError(p.stdout+p.stderr)
        stats = {}
        for x in p.stdout.splitlines():
            if x.startswith('RAM '):
                _,stage,value,peak=x.split()
                stats[stage] = [int(value),int(peak)]
        for key in ('','-recovery'):
            with sqlite3.connect(profile/('history-v5'+key+'.sqlite')) as db:
                totals = db.execute('select count(*),sum(finish-start) from work').fetchone()
                if totals != (100000,120000000000): raise RuntimeError('Invalid profile')
        return stats

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--before',required=True,type=Path)
    parser.add_argument('--after',type=Path,default=Path(__file__).resolve().parent)
    parser.add_argument('--trials',type=int,default=5)
    parser.add_argument('--output',required=True,type=Path)
    args=parser.parse_args()
    if args.trials < 1: parser.error('Need at least one trial')
    old=args.before.resolve()
    harness=runpy.run_path(str(old/'measure-memory.py'))
    swift=harness['SWIFT']
    swift=swift[:swift.index('  for i in 1...10')] + swift[swift.index('  withExtendedLifetime(c)'):]
    swift=swift.replace('m.silent = true','m.silent = true\n  precondition(m.rows.count == 100000)')
    harness['build'].__globals__['SWIFT']=swift
    with tempfile.TemporaryDirectory(prefix='history-load-') as temp:
        root=Path(temp)
        seed=root/'seed'
        harness['seed'](seed,datetime.date.today())
        generate(seed)
        src=root/'source'
        src.mkdir()
        for path in old.glob('*.swift'): shutil.copyfile(path,src / path.name)
        resources = old/'Resources'
        if not resources.is_dir(): resources=old/'NghiMat.app/Contents/Resources'
        shutil.copytree(resources,src/'Resources')
        model=src/'Model.swift'
        s=model.read_text()
        assert s.count('    rows = ledger.load()') == 1
        model.write_text(s.replace('    rows = ledger.load()',
            '    sample("beforeSQL")\n    rows = ledger.load()\n    sample("afterSQL")'))
        labels=['before','after']
        probes={}
        data=dict(rows=100000,flags=harness['FLAGS'],columns=['phys_footprint','ledger_phys_footprint_peak'],
                  hashes={},runs=[])
        for label,source in zip(labels,[old,args.after]):
            shutil.copyfile(source/'HistoryStore.swift',src/'HistoryStore.swift')
            probes[label],data['hashes'][label]=harness['build'](src,root/label,root/'cache')
        for i in range(args.trials):
            for label in (labels if i%2==0 else labels[::-1]):
                stats=measure(root,probes[label],seed)
                data['runs'].append(dict(build=label,trial=i+1,bytes=stats))
        args.output.parent.mkdir(exist_ok=True,parents=True)
        args.output.write_text(json.dumps(data,indent=2)+'\n')
        for label in labels:
            values=[r['bytes'] for r in data['runs'] if r['build']==label]
            for stage in ('beforeSQL','afterSQL','idle'):
                print(label,stage,*[round(median(r[stage][i] for r in values)/2**20,3) for i in [0,1]])

if __name__=='__main__': main()
