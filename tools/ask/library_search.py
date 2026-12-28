"""Search compact ATM2 projections without loading the entire library in RAM."""
from pathlib import Path
import json,sys
from semantic_atm import ArabicEncoder,np

def search(root, query, encoder):
    folder=root/'library'
    meta=json.loads((folder/'manifest.json').read_text(encoding='utf8'))
    if len(meta['parts'])!=8:raise ValueError('Incomplete library')
    with np.load(folder/'transform.npz') as f:
        q=(encoder.encode([query])[0]-f['mean'])@f['basis']
    q/=max(float(np.linalg.norm(q)),1.e-8)
    signature=np.packbits((q>0)[::-1]).astype('u1')
    counts=np.array([i.bit_count() for i in range(256)],dtype='u1')
    shortlist=[]
    for p,n in enumerate(meta['parts']):
        if (folder/f'{p}.signs').stat().st_size!=8*n or (folder/f'{p}.vectors').stat().st_size!=64*n:
            raise ValueError('Incomplete index shard')
        with (folder/f'{p}.signs').open('rb') as stream:
            base=0
            while base<n:
                signs=np.fromfile(stream,dtype='u1',count=min(65536,n-base)*8).reshape(-1,8)
                distances=counts[signs^signature].sum(axis=1,dtype='i2')
                distances[~signs.any(axis=1)]=100
                for i in np.argpartition(distances,min(24,len(distances)-1))[:24]:
                    shortlist.append((int(distances[i]),p,base+int(i)))
                base+=len(signs)
    # Only the candidate rows need random disk I/O.
    best=sorted(sorted(shortlist)[:192],key=lambda item:item[1:])
    ranked=[]
    for p in range(8):
        with (folder/f'{p}.vectors').open('rb') as stream:
            for _,part,row in best:
                if p!=part:continue
                stream.seek(64*row)
                x=np.frombuffer(stream.read(64),dtype='i1')
                ranked.append((float(q@x)/125,p*100000000+row))
    return [i for _,i in sorted(ranked,reverse=True)[:48]]

if __name__=='__main__':
    root=Path(sys.argv[1])
    model=ArabicEncoder(root/'atm')
    query=sys.argv[2]
    print(json.dumps(search(root,query,model)),flush=True)
    # The parent reopens these positions and filters out excluded content.
    line=sys.stdin.readline()
    if line:
        rows=json.loads(line)
        if len(rows)>84:raise ValueError('Too many candidates')
        if rows:
            y=model.encode([query]+rows)
            print(json.dumps(np.argsort(-(y[1:]@y[0])).tolist()),flush=True)
        else:print('[]',flush=True)

