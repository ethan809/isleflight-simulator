"""Build an Isleflight mesh from pinned FlightGear 737-800 AC3D flight deck files.

Usage: python convert-737-cockpit.py SOURCE_DIRECTORY OUTPUT_JSON_GZIP
Input files and attribution are listed in THIRD-PARTY-MODELS.txt.
Requires Pillow to build the static texture atlas.
"""
import gzip
import json
from pathlib import Path
import shlex
import sys

IDENTITY = (1,0,0,0,1,0,0,0,1,0,0,0)

def transform(matrix, point):
    return tuple(sum(matrix[row*3+k]*point[k] for k in range(3))+matrix[9+row]
                 for row in range(3))

def read_ac(path):
    with path.open() as stream:
        lines = iter(stream.read().splitlines())
    assert next(lines) == 'AC3Db'
    materials = []
    row = next(lines)
    while row.startswith('MATERIAL '):
        words = shlex.split(row)
        rgb = words.index('rgb')
        materials.append(tuple(map(float, words[rgb+1:rgb+4])))
        row = next(lines)

    def read_object(header, parent):
        assert header.startswith('OBJECT '), header
        vertices, faces = [], []
        name, texture = '', ''
        loc, rot = (0,0,0), IDENTITY[:9]
        while True:
            key, _, data = next(lines).strip().partition(' ')
            if key == 'name':
                name = data.strip('"')
            elif key == 'texture':
                texture = data.strip('"')
            elif key == 'loc':
                loc = tuple(map(float, data.split()))
            elif key == 'rot':
                rot = tuple(map(float, data.split()))
            elif key == 'data':
                next(lines)
            elif key == 'numvert':
                vertices = [tuple(map(float, next(lines).split()[:3])) for _ in range(int(data))]
            elif key == 'numsurf':
                for _ in range(int(data)):
                    flags = int(next(lines).split()[1],16)
                    material = int(next(lines).split()[1])
                    refs = [next(lines).split() for _ in range(int(next(lines).split()[1]))]
                    if flags & 15 == 0 and len(refs)>=3:
                        faces.append((material, refs))
            elif key == 'kids':
                children = int(data)
                break
        rotation = tuple(sum(parent[row*3+k]*rot[k*3+col] for k in range(3))
                         for row in range(3) for col in range(3))
        matrix = rotation+transform(parent,loc)
        vertices = [transform(matrix, v) for v in vertices]
        if faces:
            yield name, texture, vertices, [(materials[mat], refs) for mat, refs in faces]
        for _ in range(children):
            yield from read_object(next(lines), matrix)

    return read_object(row,IDENTITY)

def build(source, output):
    from PIL import Image

    size = 256
    textures = ['737-panel.png','OH-PANEL.png','cent-panel.png','du-panel.png']
    atlas = Image.new('RGB',(size*2,size*2))
    for i, filename in enumerate(textures):
        image = Image.open(source/filename).convert('RGB').resize((size,size),Image.Resampling.LANCZOS)
        atlas.paste(image, ((i%2)*size,(i//2)*size))
    atlas.save(output.with_name('737-flightdeck.webp'),quality=85)

    vertices, index, polygons = [], {}, []
    def vertex(point):
        key = tuple(round(component,3) for component in point)
        if key not in index:
            index[key] = len(vertices)//3
            vertices.extend(key)
        return index[key]

    for filename, offset in [('cockpit.ac',(0,0,0)),('flightdesk.ac',(.430,.91,0)),('pedestal.ac',(.115,-.075,0))]:
        for name, texture, points, faces in read_ac(source/filename):
            # Remove radio dial subdivisions that are smaller than a screen pixel.
            if filename=='pedestal.ac' and len(faces)>160 and name.lower().startswith(('comm','adf','vor','atc')):
                continue
            points = [(z+offset[2], y+offset[1]-.12, 1.65-x-offset[0]) for x,y,z in points]
            indexes=[vertex(pt) for pt in points]
            tile = textures.index(texture) if texture in textures else -1
            for rgb, refs in faces:
                colour = ''.join(f'{round(255*c):02x}' for c in rgb)
                if tile>=0:
                    uvs = []
                    for ref in refs:
                        u,v = (min(.998,max(.002,float(component))) for component in ref[1:])
                        uvs.extend([round((tile%2+u)*.5,4),round((1-tile//2+v)*.5,4)])
                else:
                    uvs = None
                polygons.append([[indexes[int(ref[0])] for ref in refs],colour,uvs])

    displays = []
    for x, channel in [(-.532,0),(-.318,1),(.002,2),(.276,1),(.489,0)]:
        y,z,w,h=.91-.062-.12,1.65-.430+.036,.188,.186
        displays.append([[[x-w/2,y+h/2,z],[x+w/2,y+h/2,z],[x+w/2,y-h/2,z],[x-w/2,y-h/2,z]],channel])
    data = json.dumps([vertices,polygons,displays],separators=(',',':')).encode()
    output.write_bytes(gzip.compress(data,mtime=0))

if __name__=='__main__':
    build(Path(sys.argv[1]),Path(sys.argv[2]))
