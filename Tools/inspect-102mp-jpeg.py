#!/usr/bin/env python3
"""Independent marker/hash checks; standard library only, no PostEngine imports."""
import hashlib, json, pathlib, struct, sys
folder = pathlib.Path(sys.argv[1])
checks=[]
for report in sorted(folder.glob('*.json')):
    record=json.loads(report.read_text())
    for run in record.get('runs', []):
        path=pathlib.Path(run['output']); data=path.read_bytes(); manifest=run['manifest']
        assert data[:2]==b'\xff\xd8' and data[-2:]==b'\xff\xd9', path
        p=2; width=height=None; sampling=[]; parts={}; total=None; markers=[]
        while p<len(data):
            assert data[p]==255
            while data[p]==255: p+=1
            marker=data[p]; p+=1
            if marker in (0xda,0xd9): break
            length=struct.unpack_from('>H',data,p)[0]; segment=data[p+2:p+length]; assert len(segment)==length-2
            markers.append(marker)
            if marker in (0xc0,0xc1,0xc2):
                assert segment[0]==8
                height,width=struct.unpack_from('>HH',segment,1); count=segment[5]
                sampling=[segment[7+i*3] for i in range(count)]
            if marker==0xe2 and segment.startswith(b'ICC_PROFILE\0'):
                number,n=segment[12:14]; assert number not in parts; parts[number]=segment[14:]; total=n
            p+=length
        assert (width,height)==(manifest['width'],manifest['height'])
        assert sampling==[17,17,17] and 0xe1 not in markers
        assert total and len(parts)==total
        icc=b''.join(parts[i] for i in range(1,total+1))
        assert len(icc)>128 and icc[36:40]==b'acsp' and b'sRGB' in icc
        digest=hashlib.sha256(data).hexdigest(); assert digest==manifest['outputSHA256']
        checks.append(dict(file=path.name,sha256=digest,width=width,height=height,sampling='4:4:4',iccBytes=len(icc),exif=False))
    runs=record.get('runs',[])
    if runs: assert len({r['manifest']['outputSHA256'] for r in runs})==1, report
assert checks
root=folder
while root.name!='102mp' and root!=root.parent: root=root.parent
assert root.name=='102mp' and not list((root/'outputs').glob('.post-*.tmp'))
(folder/'validation-markers.json').write_text(json.dumps(dict(checked=len(checks),checks=checks),indent=2)+'\n')
print(f'Validated {len(checks)} JPEGs: dimensions, 4:4:4, sRGB ICC, EXIF stripped, SHA-256, repeat equality, no owned temporary leaks')
