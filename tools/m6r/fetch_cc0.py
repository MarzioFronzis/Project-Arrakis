"""Scarica le sorgenti CC0 di Poly Haven in .tools/src/ph e ne verifica l'MD5.
Uso: python tools/m6r/fetch_cc0.py   (ripetibile: salta i file gia' validi)
Licenza: https://polyhaven.com/license (CC0). Il registro e' assets/m6r/SOURCES.md."""
import concurrent.futures as cf
import hashlib
import json
import os
import sys
import urllib.request

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, ".tools", "src", "ph")
UA = {"User-Agent": "asset-fetch-script/1.0"}
MODELS = {  # nome: risoluzione
    "namaqualand_cliff_01": "2k", "namaqualand_cliff_02": "2k", "mountainside": "2k",
    "namaqualand_boulder_02": "2k", "namaqualand_boulder_03": "2k", "namaqualand_boulder_04": "2k",
    "namaqualand_boulder_05": "1k", "namaqualand_boulder_06": "1k", "metal_jerrycan": "1k", "ceramic_vase_02": "1k",
}
TEXTURES = {
    "dense_sand": "2k", "aerial_sand": "1k", "sand_01": "1k", "gravelly_sand": "1k", "sandstone_cracks": "2k", "cliff_side": "2k",
    "rough_linen": "1k", "hessian_380": "1k", "caban": "1k", "brown_leather": "1k", "clay_plaster": "2k",
    "patterned_clay_plaster": "1k", "green_metal_rust": "1k", "rusty_metal_02": "1k", "rock_face_03": "2k",
}
HDRIS = {"syferfontein_18d_clear_puresky": "4k", "qwantani_sunset_puresky": "4k", "qwantani_puresky": "4k",
         "belfast_sunset_puresky": "4k", "kloofendal_misty_morning_puresky": "2k"}


def get(url):
    with urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=120) as r:
        return r.read()


def save(job):
    path, info = job
    if os.path.exists(path) and hashlib.md5(open(path, "rb").read()).hexdigest() == info["md5"]:
        return
    for i in range(4):
        try:
            b = get(info["url"])
            if hashlib.md5(b).hexdigest() == info["md5"]:
                os.makedirs(os.path.dirname(path), exist_ok=True)
                open(path, "wb").write(b)
                return
        except OSError:
            pass
    raise RuntimeError("download non valido: " + path)


def main():
    jobs = []
    for n, r in MODELS.items():
        g = json.loads(get("https://api.polyhaven.com/files/" + n))["gltf"][r]["gltf"]
        jobs.append((os.path.join(OUT, n, n + ".gltf"), g))
        for rel, info in g["include"].items():
            p = os.path.normpath(os.path.join(OUT, n, rel))
            assert p.startswith(OUT)
            jobs.append((p, info))
    for n, r in TEXTURES.items():
        f = json.loads(get("https://api.polyhaven.com/files/" + n))
        for k, s in (("Diffuse", "diff"), ("nor_gl", "nor"), ("arm", "arm"), ("Displacement", "disp")):
            if k in f:
                jobs.append((os.path.join(OUT, "tex", f"{n}_{s}.jpg"), f[k][r]["jpg"]))
            else:
                print("manca", n, k)
    for n, r in HDRIS.items():
        jobs.append((os.path.join(OUT, "hdri", n + ".hdr"), json.loads(get("https://api.polyhaven.com/files/" + n))["hdri"][r]["hdr"]))
    with cf.ThreadPoolExecutor(6) as ex:
        list(ex.map(save, jobs))
    print("file", len(jobs), "MB", sum(os.path.getsize(p) for p, _ in jobs) // 2**20)


if __name__ == "__main__":
    sys.exit(main())
