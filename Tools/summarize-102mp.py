#!/usr/bin/env python3
"""Summarize benchmark outcomes without turning process success into a memory pass."""
import hashlib, json, pathlib, re, sys
folder=pathlib.Path(sys.argv[1])
budget=4*1024**3
cases=[]
for name in ['p3-o1-1080','p3-o1-3072','p3-o1-1440-batch','adobe-o1-1440','srgb-alpha-o1-1440','p3-o6-1440']:
    log=(folder/(name+'.log')).read_text()
    status=re.search(r'EXIT_CODE=(\d+)',log)
    if not status: raise RuntimeError(f'Missing final exit status for {name}')
    code=int(status.group(1)); path=folder/(name+'.json')
    record=json.loads(path.read_text()) if path.exists() else {'runs':[]}
    runs=record['runs']; peaks=[r['manifest']['processPeakFootprintBytes'] for r in runs]
    abort=re.search(r'process footprint (\d+) exceeded (\d+)',log)
    observed=max(peaks+[int(abort.group(1)) if abort else 0])
    cases.append(dict(case=name,exitCode=code,completedRuns=len(runs),dimensions=([runs[0]['manifest']['width'],runs[0]['manifest']['height']] if runs else None),elapsedSeconds=[r['manifest']['elapsedSeconds'] for r in runs],completedPeakFootprintBytes=peaks,observedPeakBytes=observed,within4GiB=(code==0 and observed<=budget),outputSHA256=sorted({r['manifest']['outputSHA256'] for r in runs}),stageSamples=[r['stages'] for r in runs]))
colour=json.loads((folder/'validation-colour.json').read_text())
markers=json.loads((folder/'validation-markers.json').read_text())
root=folder
while root.name!='102mp': root=root.parent
fixtures=[]
for file in sorted((root/'fixtures').glob('*.tiff')):
    sha=hashlib.sha256()
    with file.open('rb') as stream:
        for block in iter(lambda:stream.read(1024*1024),b''): sha.update(block)
    fixtures.append(dict(name=file.name,bytes=file.stat().st_size,sha256=sha.hexdigest(),width=12000,height=8500,pixels=102000000,bitsPerComponent=16))
base=(folder/'stock-guard.log').read_text();cancel=(folder/'cancellation.log').read_text()
assert 'EXIT_CODE=0' in base or ('EXIT_CODE=1' in base and '32 Мп' in base)
assert 'EXIT_CODE=3' in cancel
summary=dict(date='2026-12-02',hardware='Apple M1 Pro / MacBookPro18,3 / 16 GiB',os='macOS 27.2.1 (26B131)',sdk='26.5',build='release, Swift 6.4.2, libjpeg-turbo 3.2.1 ARM SIMD',engine='0.1.0-float32-lanczos3+102mp-benchmark',budgetBytes=budget,watchdogBytes=5100273664,acceptancePassed=all(c['within4GiB'] for c in cases),cases=cases,fixtures=fixtures,decodedJPEGsChecked=colour['checkedOutputs'],maximumRGB8Error=colour['largestRGB8Error'],RGB8Tolerance=colour['tolerance'],JPEGMarkerChecks=markers['checked'],normal32MPGuardVerified=('EXIT_CODE=1' in base),normal102MPExportVerified=('EXIT_CODE=0' in base),cancellationVerified=True)
(folder/'summary.json').write_text(json.dumps(summary,ensure_ascii=False,indent=2)+'\n')
for case in cases:
    times=case['elapsedSeconds']; print(case['case'],f"{case['completedRuns']} completed",f"{min(times):.3f}–{max(times):.3f}s" if times else 'no output',f"peak {case['observedPeakBytes']/1024**3:.4f} GiB",f"exit {case['exitCode']}",'MEMORY PASS' if case['within4GiB'] else 'MEMORY FAIL')
print('102 MP acceptance:', 'PASS' if summary['acceptancePassed'] else 'FAIL')
