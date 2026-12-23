"""Scarica le riprese CMU usate dal gioco in .tools/src/cmu. Uso libero anche commerciale; vietata la rivendita dei dati."""
import concurrent.futures as cf, os, urllib.request
R = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
O = os.path.join(R, ".tools", "src", "cmu")
B = "https://raw.githubusercontent.com/una-dinosauria/cmu-mocap/master/data/"
T = ("16_05 16_08 16_11 16_12 16_13 16_14 16_15 16_16 16_17 16_18 16_19 16_20 16_21 16_22 16_33 16_34 16_35 16_36 16_37 16_38 16_39 16_40 16_41 16_42 16_43 16_44 "
     "16_48 16_49 16_51 16_53 16_55 16_57 09_01 02_01 02_03 35_01 35_17 17_03 40_10 40_11 82_08 69_16 69_18 69_13 77_01 77_02 77_04 77_14 77_29 77_30 77_32 77_34 "
     "13_11 13_39 16_01 75_01 91_39 82_02 104_06 74_14 62_01 80_08 69_73 69_70 18_09 14_31 13_35 38_04 77_10 86_09 79_38").split()


def get(t):
    p = os.path.join(O, t + ".bvh")
    if not os.path.exists(p):
        rq = urllib.request.Request(B + "%03d/%s.bvh" % (int(t.split("_")[0]), t), headers={"User-Agent": "asset-fetch-script/1.0"})
        b = urllib.request.urlopen(rq, timeout=120).read()
        assert b[:9] == b"HIERARCHY", t
        open(p, "wb").write(b)


if __name__ == "__main__":
    with cf.ThreadPoolExecutor(6) as ex:
        list(ex.map(get, T))
    print("riprese", len(T))