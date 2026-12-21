"""Generate the 2.6 cases locally with Blender's bpy, numpy and Pillow.
Use a separate empty directory as the output argument, then copy its WebP files
to the two mobile glass asset folders. Existing completed frames are skipped.
"""
import sys
import runpy
from pathlib import Path
from time import perf_counter
import numpy as np
from PIL import Image
import finish

def frames():
    for model in (4, 5):
        for part in ('front','back'):
            yield f'm{model}_{part}', model, -1, part, 1120, 24
    for n in range(1,30):
        for model in (4,5):
            yield f't{model}_{n:02}', model, 6*n, 'all', 510, 6

def main(output):
    output.mkdir(parents=True,exist_ok=True)
    scene = Path(__file__).with_name('hourglass.py')
    for name, model, turn, part, height, samples in frames():
        src=output / name
        target=src.with_suffix('.webp')
        if target.exists(): continue
        start=perf_counter()
        sys.argv=[str(scene),'--','--compact','--kind',str(model),'--part',part,'--turn',str(turn),
                  '--height',str(height),'--samples',str(samples),'--grain','.86','--out',str(src)]
        runpy.run_path(str(scene),run_name='__main__')
        pixels=finish.develop(np.load(src.with_suffix('.npy')))
        bitmap=finish.light(Image.fromarray(pixels))
        fixed=part!='all'
        dest=src.with_suffix('.tmp')
        bitmap.save(dest,format='WEBP',quality=92 if fixed else 84,method=5,alpha_quality=91 if fixed else 80)
        dest.replace(target)
        print('BAKED',name,round(perf_counter()-start,2),flush=True)

if __name__=='__main__':main(Path(sys.argv[1]).resolve())
