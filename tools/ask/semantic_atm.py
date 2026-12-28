"""Local-only Arabic lookup. Python 3.11, see semantic.md. Returns pointers, never attributions."""
import os
os.environ["OPENBLAS_NUM_THREADS"] = "1"
os.environ["TOKENIZERS_PARALLELISM"] = "false"
import argparse
import hashlib
import json
import re
from pathlib import Path

import numpy as np
import onnxruntime as ort
from tokenizers import Tokenizer

FILES = {
    'model_quantized.onnx': 'b95e7dcb5b6a9142043cc9e52ddcac56fa025abe9ab4e4c913d146477a5184e6',
    'tokenizer.json': '2f7deb269899e8c938e1521f18c9af1d16e040259fbec23c3d0abfc14f19cd89',
}


def digest(file):
    with file.open('rb') as stream:
        return hashlib.file_digest(stream, 'sha256').hexdigest()


class ArabicEncoder:
    def __init__(self, folder):
        for name, expected in FILES.items():
            if digest(folder / name) != expected:
                raise ValueError('Unexpected model file ' + name)
        opts = ort.SessionOptions()
        opts.intra_op_num_threads = 3
        opts.inter_op_num_threads = 1
        opts.add_session_config_entry('session.intra_op.allow_spinning', '0')
        self.session = ort.InferenceSession(str(folder/'model_quantized.onnx'), opts,
                                            providers=['CPUExecutionProvider'])
        self.tokenizer = Tokenizer.from_file(str(folder/'tokenizer.json'))
        self.tokenizer.enable_truncation(max_length=64)
        self.tokenizer.no_padding()

    def encode(self, texts):
        ids = [x.ids for x in self.tokenizer.encode_batch(texts)]
        order = sorted(range(len(ids)), key=lambda i: len(ids[i]))
        vectors = np.empty((len(ids), 768), np.float32)
        for i in range(0, len(ids), 16):
            group = order[i:i+16]
            data = np.zeros((len(group), len(ids[group[-1]])), np.int64)
            mask = np.zeros_like(data)
            for j, k in enumerate(group):
                data[j, :len(ids[k])] = ids[k]
                mask[j, :len(ids[k])] = 1
            args = dict(input_ids=data, attention_mask=mask, token_type_ids=np.zeros_like(data))
            states = self.session.run(None, {v.name: args[v.name] for v in self.session.get_inputs()})[0]
            pooled = (states * mask[:, :, None].astype('float32')).sum(axis=1)
            vectors[group] = pooled / np.maximum(np.linalg.norm(pooled, axis=1, keepdims=True), 1e-9)
        return vectors


class Index:
    def __init__(self, root, name):
        if name not in ('senses', 'sayings', 'extended'):
            raise ValueError('Unknown collection')
        src = root / (name+'.json')
        self.rows = json.loads(src.read_text(encoding='utf8'))
        self.path = root/'atm'/(name+'.npy')
        self.mark = self.path.with_suffix('.progress')
        self.key = digest(src)
        self.size = len(self.rows)

    def completed(self):
        if not self.mark.exists() or not self.path.exists():
            return 0
        checksum, count = self.mark.read_text().split()
        if checksum != self.key or not 0 <= int(count) <= self.size:
            raise ValueError('Index does not match source. Use a new directory.')
        return int(count)

    def build(self, encoder):
        pos = self.completed()
        if self.path.exists() and not pos:
            raise ValueError('Unrecognized existing index')
        matrix = np.lib.format.open_memmap(self.path, mode='r+' if pos else 'w+',
                                           dtype='float32', shape=(self.size, 768))
        if matrix.shape != (self.size, 768):
            raise ValueError('Unexpected matrix size')
        for start in range(pos, self.size, 768):
            chunk = self.rows[start:start+768]
            matrix[start:start+len(chunk)] = encoder.encode([r['t'] for r in chunk])
            matrix.flush()
            tmp = self.mark.with_suffix('.progress.tmp')
            tmp.write_text(self.key+' '+str(start+len(chunk)))
            tmp.replace(self.mark)

    def query(self, vector, word=None, limit=10):
        if self.completed() != self.size:
            raise ValueError('Incomplete index')
        matrix = np.load(self.path, mmap_mode='r', allow_pickle=False)
        if matrix.shape != (self.size, 768) or matrix.dtype != np.float32:
            raise ValueError('Unexpected matrix')
        if word:
            ids = [i for i, row in enumerate(self.rows) if normalize(row['w']) == normalize(word)]
            if not ids:
                return []
            scores = matrix[ids] @ vector
        else:
            ids = range(self.size)
            scores = matrix @ vector
        return [dict(row=ids[i], score=float(scores[i])) for i in np.argsort(-scores)[:limit]]


def normalize(text):
    return re.sub('[^ء-ي]', '', text).translate(str.maketrans('أإآؤئىة', 'اااوييه'))


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('root', type=Path)
    parser.add_argument('action', choices=['build', 'search'])
    parser.add_argument('collection', choices=['senses', 'sayings', 'extended'])
    parser.add_argument('query', nargs='?')
    parser.add_argument('word', nargs='?')
    args = parser.parse_args()
    index = Index(args.root, args.collection)
    if args.action == 'build':
        index.build(ArabicEncoder(args.root/'atm'))
    else:
        if not args.query or (args.collection == 'senses' and not args.word):
            parser.error('Supply query and, for senses, lemma')
        vector = ArabicEncoder(args.root/'atm').encode([args.query])[0]
        ranked = index.query(vector, args.word, limit=64 if args.word else 10)
        weights = args.root/'context.npy'
        if args.word and len(ranked)>=3 and weights.exists():
            from context_rank import apply
            heads = json.loads((args.root/'heads.json').read_text(encoding='utf8'))
            ids = apply(np.load(weights, allow_pickle=False), args.word, args.query,
                        [index.rows[x['row']] for x in ranked[:3]],
                        [x['score'] for x in ranked[:3]], heads)
            ranked[:3] = [ranked[i] for i in ids]
        print(json.dumps(ranked))


if __name__ == '__main__':
    main()


