"""Train a compact dictionary projection using the local ATM2 definition vectors."""
import os,sys,json,hashlib,re,struct
from pathlib import Path
os.environ['OPENBLAS_NUM_THREADS']='1'
import numpy as np

def normalize(s):
    return re.findall('[ء-ي]+',s.translate(str.maketrans('أإآؤئىةٱ','اااوييها')).replace('ء',''))

def key(w):
    h=0
    for c in w:h=(31*h+ord(c))&4294967295
    return h

def main(root):
    src=root/'senses.json'
    rows=json.loads(src.read_text('utf8'))
    mark=(root/'atm/senses.progress').read_text().split()
    assert mark==[hashlib.sha256(src.read_bytes()).hexdigest(),str(len(rows))]
    mat=np.load(root/'atm/senses.npy',mmap_mode='r')
    # Centering makes frequent background concepts less dominant.
    mean=mat.mean(axis=0,dtype=np.float64).astype('f')
    cov=mat.T@mat/len(mat)-np.outer(mean,mean)
    values,vectors=np.linalg.eigh(cov)
    basis=(vectors[:,-64:]/np.maximum(values[-64:],1e-8)**.25).astype('f')
    emb=mat@basis-mean@basis
    emb/=np.maximum(1.e-8,np.linalg.norm(emb,axis=1,keepdims=True))
    stop=set(normalize('الذي التي الذين هذه هذا ذلك تلك هناك اي ان احد كان عليه اذا ممن غير لا على قال الى في عند من هو هو او كل بين ليس بعد قبل له فيه لها قد ولا كما هذا بن ابن ابو ابي بها هذه عن حتى وقال فقال لان وهو وهي وما فلا بما الا ثم وقد ولما وما كان فلا منه اذا مثل منها باب فلان رجل شيء يكون وما وهم قد تلك انما اليه انها عليه فيه'))
    terms={}
    for row,y in zip(rows,emb):
        heads=set(normalize(row['w']))
        for word in set(normalize(row['t']))|heads:
            if word in stop or len(word)<3:continue
            for token in set([word,re.sub('^[وفب]?ال(?=.{3})','',word)]):
                if token in stop:continue
                if token not in terms:terms[token]=[np.zeros(64,'f'),0]
                t=terms[token]
                t[0]+=y*(2 if word in heads else 1)
                t[1]+=1
    # Affix-independent trigrams give unseen inflections a lower-weight vector.
    grams={}
    for word,(v,n) in terms.items():
        if n>180:continue
        for start in range(len(word)-2):
            tri=word[start:start+3]
            if tri not in grams:grams[tri]=[np.zeros(64,'f'),0]
            grams[tri][0]+=v/max(np.linalg.norm(v),1e-6)
            grams[tri][1]+=1
    folder=root/'library'
    folder.mkdir(exist_ok=True)
    with (folder/'projection.bin').open('xb') as f:
        for lex,limit in ((terms,180),(grams,250)):
            chosen={key(w):v for w,v in lex.items() if v[1]<=limit}
            f.write(struct.pack('>I',len(chosen)))
            for h,(v,n) in chosen.items():
                f.write(struct.pack('>I',h))
                v=v/max(np.linalg.norm(v),1e-6)
                f.write(np.rint(v*(95.0-9.0*np.log(n))).astype('i1').tobytes())
            print(len(chosen))
    np.savez(folder/'transform.npz',mean=mean,basis=basis)
if __name__=='__main__':main(Path(sys.argv[1]))
