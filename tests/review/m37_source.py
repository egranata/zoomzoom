"""Adversarial M3.7 source checks. Fixtures never change the user cache."""
import datetime
import gzip
import hashlib
from io import BytesIO
import json
from pathlib import Path
import sys
from tempfile import TemporaryDirectory
import unittest
from unittest.mock import patch
from urllib.parse import parse_qs, urlsplit

from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from game.live import source as src


class Reply(BytesIO):
    def __init__(self, data, length, url='https://example.org/test'):
        super().__init__(data)
        self.url = url
        self.headers = {} if length is None else {'Content-Length':str(length)}


def raster(n, rgb, fmt='PNG'):
    stream = BytesIO()
    Image.new('RGB', (n,n), rgb).save(stream,fmt)
    return stream.getvalue()


class DEM:
    def fetch(self, name, url, maximum):
        x,y = url.split('/')[-2:]
        return raster(256,(128,int(x)%256,int(y.split('.')[0])%256))


class Aerial:
    def __init__(self, years, clipped=False):
        self.years = years
        self.clipped = clipped
        self.lock = None

    def fetch(self, name, url, maximum):
        if name=='dates':
            return json.dumps(dict(exceededTransferLimit=self.clipped,features=[
                dict(attributes=dict(OBJECTID=i+4,year_ts=y)) for i,y in enumerate(self.years)]))
        query = parse_qs(urlsplit(url).query)
        self.lock = json.loads(query['mosaicRule'][0])['lockRasterIds']
        return raster(3072,(110,110,110),'JPEG')


class Strip:
    def __init__(self, outside, shift=0):
        self.outside = outside
        self.shift = shift

    def getpixel(self, at):
        y = abs(at[1] - 1536 - self.shift)
        return (123,)*3 if y<12 else (self.outside,)*3


class Checks(unittest.TestCase):
    def test_bytes(self):
        with TemporaryDirectory() as home:
            cache = src.Source(Path(home), 8)
            for length,body,total in [(9,b'123456789',0),(6,b'1234',4),(None,b'12345',8)]:
                with patch('urllib.request.urlopen',return_value=Reply(body,length)), self.assertRaises(ValueError):
                    cache.fetch('vector','https://example.org/test',12)
                self.assertEqual(cache.used,total)
                self.assertEqual(cache.inputs,[])
                self.assertFalse((cache.root/'vector').exists())
            with patch('urllib.request.urlopen') as network, self.assertRaises(ValueError):
                cache.fetch('vector','https://example.org/test',12)
            network.assert_not_called()

    def test_exact_budget(self):
        payload = gzip.compress(b'vector')
        with TemporaryDirectory() as home:
            cache = src.Source(Path(home),len(payload))
            with patch('urllib.request.urlopen',return_value=Reply(payload,len(payload))):
                self.assertEqual(cache.fetch('vector','https://example.org/test',len(payload)),b'vector')
            self.assertEqual(cache.inputs[0]['sha'],hashlib.sha256(payload).hexdigest())
            self.assertEqual(cache.left,0)
            self.assertEqual((cache.root/'vector').read_bytes(),payload)

    def test_malformed(self):
        with self.assertRaises(ValueError):
            list(src.paths(bytes([18,2,4,8,2]),4096))  # LineTo before MoveTo.
        with self.assertRaises(ValueError):
            list(src.paths(bytes([9,2,2,15,10,4,4]),4096))  # ClosePath on a point.
        with self.assertRaises(ValueError):
            list(src.fields(b'\x1a\x20abc'))
        with self.assertRaises(ValueError):
            src.image(raster(255,(128,1,0)),256,'PNG')

    def test_road_edges(self):
        self.assertIsNone(src.clip((0,0),(0,0)))
        self.assertIsNone(src.clip((0,1),(1,1)))
        self.assertIsNone(src.clip((1,0),(1,1)))
        self.assertEqual(src.clip((0,0),(0,1)),[(0,0),(0,1)])
        self.assertEqual(src.clip((2,.5),(-1,.5)),[(1,.5),(0,.5)])
        self.assertIsNone(src.clip((-.1,.1),(.1,-.1)))

    def test_elevation_edges(self):
        a,b,c = [src.elevation(DEM(),x,y) for x,y in [(387,393),(388,393),(387,394)]]
        n = src.GRID+1
        self.assertEqual(a[n-1::n],b[::n])
        self.assertEqual(a[-n:],c[:n])
        self.assertNotEqual(a[0],a[-1])

    def test_dates(self):
        now = datetime.date.today().year
        for years,clipped in [([now-10],False),([now+1],False),([None],False),([now],True)]:
            f = Aerial(years,clipped)
            with self.assertRaises(ValueError):
                src.aerial(f,2903,5981)
            self.assertIsNone(f.lock)
        f = Aerial([now-1,None])
        self.assertEqual(src.aerial(f,2903,5981)[1],now-1)
        self.assertEqual(f.lock,[4])

    def test_road_observation(self):
        args = ((.1,.5),(.9,.5),7,1000)
        self.assertFalse(src.evidence(Strip(0),*args))
        self.assertFalse(src.evidence(Strip(190,10),*args))
        self.assertEqual(src.evidence(Strip(190),*args)['edges'],[7,7])

    def test_median(self):
        class Median:
            def getpixel(self, at):
                y = abs(at[1] - 1536)
                return (173,)*3 if y<=2 or y>17 else (85,)*3
        self.assertTrue(src.evidence(Median(),(.1,.5),(.9,.5),11,1000)['median'])

    def test_vertical_crossing(self):
        marks = [int((.4+n/1000)*3072) for n in (27,28.5,30,31.5)]

        class VerticalRoad:
            def getpixel(self, point):
                x,y = point
                if abs(x-1536)>=12:
                    return (190,)*3
                return (200,)*3 if y in marks else (100,)*3

        result = src.evidence(VerticalRoad(),(.5,.4),(.5,.5),7,1000)
        self.assertEqual(result.get('crossing'),[27,28.5,30,31.5])

    def test_ridge_and_parking(self):
        ring = [(0.49,0.49),(0.51,0.49),(0.51,0.51),(0.49,0.51)]
        photo = Image.new('RGB',(3072,3072),(130,)*3)
        self.assertEqual(src.roof_shape(photo,ring),-1)
        photo.paste((162,)*3,(1536,1504,1568,1568))
        self.assertEqual(src.roof_shape(photo,ring),0)
        photo.paste((0,)*3,(1536,1504,1568,1568))
        self.assertEqual(src.roof_shape(photo,ring),-1)
        photo.paste((88,)*3,(1504,1504,1568,1568))
        for i,j in enumerate([5,10,15,20]):
            x=int((.49+j/40*.02)*3072)
            photo.paste((204,)*3,(x,1505,x+1,1519))
            self.assertEqual(len(src.lot_stripes(photo,ring,1000)),4 if i==3 else 0)

    def test_unavailable_aerial(self):
        class Raw:
            inputs = []

            def fetch(self, name, url, maximum):
                if name=='dates':
                    raise TimeoutError('aerial timeout')
                if name.startswith('dem'):
                    return raster(256,(128,12,0))
                if name=='vectors':
                    return b'known'
                raise AssertionError(name)

        street = [('transportation',11,{'class':'minor'},[(.5,.5),(1,.5)])]
        with patch.object(src,'vectors',return_value=street):
            a = src.run(Raw(),2903,5981,True,'20261220_080001_pt')
            b = src.run(Raw(),2903,5981,False,'20261220_080001_pt')
        self.assertEqual(a['fallback'],'aerial timeout')
        self.assertEqual(a['year'],0)
        self.assertEqual(a['roads'],b['roads'])
        self.assertEqual(a['heights'],b['heights'])

    def test_roof(self):
        ring = [(0.49,0.49),(0.51,0.49),(0.51,0.51),(0.49,0.51)]
        photo = Image.new('RGB',(3072,3072),(50,50,50))
        self.assertFalse(src.roof(photo,ring))
        photo.paste((152,128,122),(1506,1506,1566,1566))
        self.assertEqual(src.roof(photo,ring),'98807a')
        photo.paste((0,0,0),(1506,1506,1566,1566))
        self.assertFalse(src.roof(photo,ring))


def adjacent():
    """Optional versioned live read, independent of the mutable game cache."""
    edges = []
    with TemporaryDirectory() as tmp:
        for x in [2903,2904]:
            cache = src.Source(Path(tmp),1<<20)
            payload = cache.fetch('vectors',f'{src.PLANET}/20261220_080001_pt/14/{x}/5981.pbf',1<<20)
            scene = src.generate(payload,None,1770)
            assert all(r[0]!=r[1] for r in scene['roads'])
            edges.append(sorted((p[1],r[3]) for r in scene['roads'] for p in r[:2] if p[0]==2904-x))
            print('Boise',x,cache.used,'bytes',len(edges[-1]),'crossings',cache.inputs[0]['sha'])
    assert len(edges[0])==len(edges[1])>0
    assert all(a[1]==b[1] for a,b in zip(*edges))
    offset = max(abs(a[0]-b[0]) for a,b in zip(*edges))*1770
    print('Maximum centerline difference at edge',offset,'m')
    assert offset<.5


if __name__=='__main__':
    if '--adjacent' in sys.argv:
        adjacent()
    else:
        unittest.main()
