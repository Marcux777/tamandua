"""Random sequences of operations applied by tamandua and by an independent model written from docs/especificacao.md.

Compared: the type of every column, every value (an F32 bit by bit), the order of
rows and columns, and which requests are refused.
"""
import csv, io, math, os, random, re, subprocess, sys, tempfile
from fractions import Fraction

sys.argv, ARGS = [sys.argv[0], "none", "0"], sys.argv[1:]
sys.path.insert(0, os.path.dirname(__file__))
from compare import INT, MISSING, NUM, f32_bits, fail, kind, nearest  # noqa: E402

BIN, RUNS = ARGS[0], int(ARGS[1]) if len(ARGS) > 1 else 600
TEXTS = ["a", "b", "ab", "B", "ç", "€uro", "🐻", "x,y", "x;y", 'q"q', "1.5 kg", "12a", "z z"]

CONDS = ("lt", "le", "gt", "ge", "eq", "one_of", "missing", "negate", "both", "either")


class Refused(Exception):
    pass


def number(written):
    """A written value as tamandua understands it: an exact integer, or the nearest F32."""
    if INT.match(written) and abs(int(written)) < 2**31:
        return int(written)
    return nearest(Fraction(written))


def f32(x):
    return nearest(Fraction(x)) if not isinstance(x, float) or math.isfinite(x) else x


class Table:
    """cols: [name, kind, values]; a missing value is None."""

    def __init__(self, cols):
        self.cols, self.conds = cols, []

    def find(self, name):
        for c in self.cols:
            if c[0] == name:
                return c
        raise Refused(name)

    def rows(self):
        return len(self.cols[0][2])

    def value(self, k, written):
        if written in MISSING:
            raise Refused("missing")
        if k == "Str":
            return written
        if not NUM.match(written):
            raise Refused("not a number")
        v = number(written)
        if k == "Int" and not isinstance(v, int):
            raise Refused("not an int")
        return v if k == "Int" else f32(v)

    def compare(self, op, name, written):
        _, k, vs = self.find(name)
        if k == "Str" or written in MISSING or not NUM.match(written):
            raise Refused("compare")
        # exact for Int; as the column is for Num
        x = Fraction(written) if k == "Int" else nearest(Fraction(written))
        f = {"lt": lambda v: v < x, "le": lambda v: v <= x, "gt": lambda v: v > x, "ge": lambda v: v >= x}[op]
        return [None if v is None else f(v) for v in vs]

    def among(self, name, written):
        _, k, vs = self.find(name)
        xs = [self.value(k, w) for w in written]
        return [None if v is None else v in xs for v in vs]

    def cats(self, name):
        _, k, vs = self.find(name)
        if k != "Str":
            raise Refused("not text")
        return sorted({v for v in vs if v is not None})

    def check_list(self, cats):
        if not cats or len(set(cats)) < len(cats) or any(c in MISSING for c in cats):
            raise Refused("list")

    def put(self, name, k, vs):
        for c in self.cols:
            if c[0] == name:
                c[1], c[2] = k, vs
                return
        self.cols.append([name, k, vs])

    def as_f32(self, name):
        _, k, vs = self.find(name)
        if k == "Str":
            raise Refused("text")
        return [None if v is None else f32(v) for v in vs]

    def fill(self, name, written):
        c = self.find(name)
        promote = c[1] == "Int" and NUM.match(written) and not INT.match(written)
        v = self.value("Num" if promote else c[1], written)
        if None not in c[2]:
            return
        if promote:
            c[1], c[2] = "Num", self.as_f32(name)
        c[2] = [v if x is None else x for x in c[2]]

    def do(self, op, name, value):
        items = value.split("|")
        if op in ("lt", "le", "gt", "ge"):
            self.conds.append(self.compare(op, name, value))
        elif op == "eq":
            self.conds.append(self.among(name, [value]))
        elif op == "one_of":
            self.conds.append(self.among(name, items))
        elif op == "missing":
            self.conds.append([v is None for v in self.find(name)[2]])
        elif op == "negate":
            self.conds.append([None if x is None else not x for x in self.conds.pop()])
        elif op in ("both", "either"):
            b, a = self.conds.pop(), self.conds.pop()
            win = op == "either"
            self.conds.append([win if win in (x, y) else None if None in (x, y) else not win for x, y in zip(a, b)])
        elif op == "keep":
            m = self.conds.pop()
            for c in self.cols:
                c[2] = [v for v, x in zip(c[2], m) if x is True]
            self.conds = []
        elif op == "select":
            if len(set(items)) < len(items):
                raise Refused("twice")
            self.cols = [self.find(n) for n in items]
        elif op == "drop":
            if len(set(items)) < len(items) or any(self.find(n) is None for n in items) or len(items) == len(self.cols):
                raise Refused("drop")
            self.cols = [c for c in self.cols if c[0] not in items]
        elif op == "fill":
            self.fill(name, value)
        elif op in ("mean", "median"):
            c = self.find(name)
            vs = sorted(v for v in c[2] if v is not None) if c[1] != "Str" else []
            if not vs or (op == "mean" and -math.inf in vs and math.inf in vs):
                raise Refused("no values")
            if op == "mean":
                m = sum(vs) if math.inf in vs or -math.inf in vs else nearest(sum(map(Fraction, vs)) / len(vs))
                if None not in c[2]:
                    return
                c[1], c[2] = "Num", [m if v is None else v for v in self.as_f32(name)]
            else:
                a, b = vs[(len(vs) - 1) // 2], vs[len(vs) // 2]
                if math.inf in (a, b) or -math.inf in (a, b):
                    m = a + b
                    if math.isnan(m):
                        raise Refused("infinities")
                else:
                    m = (Fraction(a) + Fraction(b)) / 2
                    if None not in c[2]:
                        return
                    if c[1] == "Int" and m.denominator > 1:
                        c[1], c[2] = "Num", self.as_f32(name)
                    m = int(m) if c[1] == "Int" else nearest(m)
                c[2] = [m if v is None else v for v in c[2]]
        elif op == "most":
            cats, vs = self.cats(name), self.find(name)[2]
            if not cats:
                raise Refused("no values")
            self.fill(name, max(reversed(cats), key=lambda c: (vs.count(c), -cats.index(c))))
        elif op in ("categories", "encode"):
            cats = self.cats(name) if op == "categories" else items
            self.cats(name), self.check_list(cats)
            c = self.find(name)
            c[1], c[2] = "Int", [cats.index(v) if v in cats else None for v in c[2]]
        elif op in ("hot", "one_hot"):
            cats = self.cats(name) if op == "hot" else items
            self.cats(name), self.check_list(cats)
            i = [c[0] for c in self.cols].index(name)
            vs = self.cols[i][2]
            self.cols[i:i + 1] = [[f"{name}={x}", "Int", [int(v == x) for v in vs]] for x in cats]
            if len({c[0] for c in self.cols}) < len(self.cols):
                raise Refused("names")
        elif op == "as_text":
            c = self.find(name)
            if c[1] == "Num" and any(v is not None for v in c[2]):
                raise Refused("num")
            c[1], c[2] = "Str", [None if v is None else str(v) for v in c[2]]
        elif op == "floats":
            self.put(value, "Num", self.as_f32(name))
        elif op == "ints":
            c = self.find(name)
            if c[1] != "Int":
                raise Refused("int")
            self.put(value, "Int", list(c[2]))
        elif op == "matrix":
            cols = [self.as_f32(n) for n in items]
            self.put(name, "Num", [x for row in zip(*cols) for x in row][: self.rows()])
        else:
            raise AssertionError(op)
        if op not in CONDS:
            self.conds = []


def make_column(rng, n):
    c = rng.randrange(7)
    miss = rng.choice([0, .1, .5, 1] if rng.random() < .3 else [0, .2])
    def one():
        if rng.random() < miss:
            return rng.choice(["", "NA"])
        if c == 0: return str(rng.randint(-3, 3))
        if c == 1: return str(rng.randint(-2**31 + 1, 2**31 - 1))
        if c == 2: return f"{rng.uniform(-5, 5):.{rng.randint(0, 2)}f}"
        if c == 3: return f"{rng.gauss(0, 1000):.4f}"
        if c == 4: return rng.choice(TEXTS[:4])
        if c == 5: return f"t{rng.randint(0, 60)}"
        return rng.choice(TEXTS)
    return [one() for _ in range(n)]


HUGE = ["3e38", "-3e38", "3.4e38", "2e38", "-1e38", "1", ""]


def make_huge(rng, n):
    """Finite sums outside F32 range and both signs of infinity."""
    some = HUGE + rng.choice([[], [], ["1e39"], ["-1e39"], ["1e39", "-1e39"]])
    return [rng.choice(some) for _ in range(n)]


def make_request(rng, t):
    """A request over the table as it is, and mostly one that makes sense."""
    names = [c[0] for c in t.cols]
    def name(*kinds):
        good = [c[0] for c in t.cols if c[1] in kinds]
        return rng.choice(good) if good and rng.random() < .99 else rng.choice(names + ["nope"])
    def value(n):
        vs = [v for c in t.cols if c[0] == n for v in c[2] if v is not None]
        k = [c[1] for c in t.cols if c[0] == n]
        r = rng.random()
        if vs and r < .7:
            v = rng.choice(vs)
            return v if isinstance(v, str) else repr(v) if isinstance(v, float) and "e" not in repr(v) else str(v)
        if k == ["Str"] and r < .97:
            return rng.choice(TEXTS)
        if r < .97:
            return rng.choice(["0", "1", "-1", "2", "-0.0", "7", "16777217", "-2147483647"] + ["0.5", "-1.5", "1e20", "2147483648"] * (k == ["Num"] or r > .9))
        return rng.choice(["0", "1", "-1.5", "0.5", "2.5", "-0.0", "16777217", "2147483648", "-2147483648", "-2147483649.5", "1e20", "-1e20", "a", "zz", "NA", "1600000001"])
    def limit(n):
        """Around the values of an Int column, and around its ends."""
        vs = [v for c in t.cols if c[0] == n and c[1] == "Int" for v in c[2] if v is not None]
        near = [f"{v}{d}" for v in rng.sample(vs, min(3, len(vs))) for d in (".5", ".0", ".0000001", ".00000000000001", ".9999999999999", "5e-1", "9999999999e-10", "0000000000e-10", "e0")]
        ends = ["2147483647", "2147483583.5", "2147483647.5", "2147483648", "1e10", "-2147483647", "-2147483583.5", "-2147483648", "-1e10", "1e400", "-1e400", "1e-400", "-1e-400", "0.00000000021e10", "-0.000000000215E+10"]
        return rng.choice(near * 2 + ends)
    def cond(depth):
        r = rng.random()
        if depth and r < .5:
            return cond(depth - 1) + cond(depth - 1) + [(rng.choice(["both", "either"]), "-", "-")]
        if depth and r < .7:
            return cond(depth - 1) + [("negate", "-", "-")]
        if r < .8:
            n = name("Int", "Num")
            return [(rng.choice(["lt", "le", "gt", "ge"]), n, limit(n) if rng.random() < .4 else value(n))]
        n = name("Int", "Num", "Str")
        if r < .85: return [("missing", n, "-")]
        if r < .95: return [("eq", n, value(n))]
        return [("one_of", n, "|".join(value(n) for _ in range(rng.randint(1, 4))))]
    some = lambda k: "|".join(rng.sample(names, min(k, len(names))))
    def texts(n):
        known = sorted({v for c in t.cols if c[0] == n and c[1] == "Str" for v in c[2] if v is not None and "|" not in v} | set(TEXTS[:4]))
        return "|".join(rng.sample(known, rng.randint(1, min(len(known), rng.choice([3, 30])))) + ["NA"] * (rng.random() < .03) + ["a"] * (rng.random() < .03))
    kinds = {c[1] for c in t.cols}
    can = ["keep"] * 5 + ["select", "drop", "fill", "fill"]
    can += ["mean", "median", "median", "floats", "matrix"] * bool(kinds & {"Int", "Num"})
    can += ["as_text"] * any(all(v is None for v in c[2]) for c in t.cols)
    can += ["ints", "as_text"] * ("Int" in kinds) + ["most", "categories", "encode", "hot", "one_hot"] * ("Str" in kinds)
    op = rng.choice(can)
    if op == "keep":
        return cond(rng.randint(0, 3)) + [("keep", "-", "-")]
    if op in ("select", "drop"):
        return [(op, "-", some(rng.randint(1, 3)))]
    if op == "fill":
        n = name("Int", "Num", "Str")
        return [(op, n, value(n))]
    if op in ("mean", "median"):
        return [(op, name("Int", "Num"), "-")]
    if op in ("most", "categories", "hot"):
        return [(op, name("Str"), "-")]
    if op in ("encode", "one_hot"):
        n = name("Str")
        return [(op, n, texts(n))]
    if op == "as_text":
        bare = [c[0] for c in t.cols if all(v is None for v in c[2])]
        return [(op, rng.choice(bare) if bare and rng.random() < .5 else name("Int", "Int", "Num") if rng.random() < .3 else name("Int"), "-")]
    if op == "floats":
        return [(op, name("Int", "Num"), rng.choice(["new", names[0]]))]
    if op == "ints":
        return [(op, name("Int"), rng.choice(["new", names[0]]))]
    return [(op, rng.choice(["m", names[-1]]), "|".join(name("Int", "Num") for _ in range(rng.randint(1, 3))))]


def check(seed, t, path, sep, dec, shown, src):
    kinds = [l.split("  ") for l in shown.split("\n")[1:] if l]
    rows = [r or [""] for r in csv.reader(io.StringIO(open(path, encoding="utf-8", newline="").read(), newline=""), delimiter=sep, strict=True)]
    if rows[0] != [c[0] for c in t.cols]:
        fail(seed, f"columns {rows[0]} instead of {[c[0] for c in t.cols]}", src)
    if len(rows) - 1 != t.rows():
        fail(seed, f"{len(rows) - 1} rows instead of {t.rows()}", src)
    got = [next(w.strip() for w in k[1:] if w.strip() in ("Int", "Num", "Str")) for k in kinds]
    if got != [c[1] for c in t.cols]:
        fail(seed, f"types {got} instead of {[c[1] for c in t.cols]}", src)
    for j, (name, k, vs) in enumerate(t.cols):
        for i, v in enumerate(vs):
            g = rows[i + 1][j]
            if v is None: ok = g == ""
            elif k == "Str": ok = g == v
            elif k == "Int": ok = g != "" and int(g) == v
            else:
                x = nearest(Fraction(g.replace(dec, "."))) if g and (dec == "." or "." not in g) else math.nan
                ok = f32_bits(x + 0.0) == f32_bits(v + 0.0)
            if not ok:
                fail(seed, f"column {name} ({k}) row {i}: {g!r} instead of {v!r}", src)


def main():
    tmp = tempfile.mkdtemp(prefix="tamandua-")
    src, dst = os.path.join(tmp, "in.csv"), os.path.join(tmp, "out.csv")
    done, refused, seen = 0, 0, {}
    # Regressions use the same read, operation, write path as the random sequences.
    for data, ops, expected in [
        ("1.0\n1.0000001", ["eq", "x", "1.0000000596046448", "keep", "-", "-"], ["1.0000001"]),
        ("16777217\n16777218", ["fill", "x", "1.5"], ["16777217", "16777218"]),
        ("3.4028234e38\nNA", ["mean", "x", "-"], ["3.4028235e+38"] * 2),
        ("3.4028234e38\nNA", ["median", "x", "-"], ["3.4028235e+38"] * 2),
        ("3.4e38\n3.4e38\n-3.4e38\n-3.4e38\n1e-38\nNA", ["mean", "x", "-"], None),
    ]:
        with open(src, "w") as stream:
            stream.write("x\n" + data + "\n")
        subprocess.run([BIN, src, dst, ",", "."] + ops, check=True, capture_output=True)
        with open(dst) as stream:
            got = stream.read().splitlines()[1:]
        if expected is None:
            if nearest(Fraction(got[-1])) != nearest(Fraction(nearest(Fraction("1e-38"))) / 5):
                fail("M2", f"lost residual: {got}", src)
        elif got != expected:
            fail("regression", f"{ops}: {got} instead of {expected}", src)
    for seed in range(RUNS):
        rng = random.Random(seed)
        sep, dec = rng.choice([(",", "."), (",", "."), (";", ","), ("\t", "."), ("|", ",")])
        n = rng.choice([0, 1, 2, 7, 60, 60, 60, 60, 60, 60, 3000, 5000])
        names = ["c%d" % i for i in range(rng.randint(1, 6))]
        raw = [make_column(rng, n) for _ in names]
        huge = rng.random() < .05
        if huge:
            raw[0] = make_huge(rng, n)
        kinds = [kind(c) for c in raw]
        def cell(k, f):
            f = f.replace(".", dec) if k == "Num" else f
            return '"' + f.replace('"', '""') + '"' if any(x in f for x in (sep, '"')) else f
        lines = [sep.join(names)] + [sep.join(cell(k, c[i]) for k, c in zip(kinds, raw)) for i in range(n)]
        open(src, "w", encoding="utf-8", newline="").write("\n".join(lines) + "\n")
        t = Table([[m, k, [None if f in MISSING else int(f) if k == "Int" else nearest(Fraction(f)) if k == "Num" else f for f in c]] for m, k, c in zip(names, kinds, raw)])
        why, ops = None, []
        for _ in range(1 if huge else rng.randint(1, 5)):
            for op in [] if why else [(rng.choice(["mean", "median"]), "c0", "-")] if huge else make_request(rng, t):
                ops.append(op)
                seen[op[0]] = seen.get(op[0], 0) + 1
                try:
                    t.do(*op)
                except Refused as e:
                    why = e
                    # a condition is only looked at when something is filtered by it
                    ops += [("keep", "-", "-")] * (op[0] in CONDS)
                    break
        p = subprocess.run([BIN, src, dst, sep, dec] + [x for op in ops for x in op], capture_output=True, text=True)
        told = f"{src} {sep!r} {dec!r} {' '.join(repr(x) for op in ops for x in op)}"
        if why is not None:
            by = {"keep": "filter", "hot": "categories|one_hot|fill", "categories": "categories|encode", "most": "most|fill"}.get(ops[-1][0], ops[-1][0])
            if p.returncode == 0:
                fail(seed, f"accepted, and it should refuse ({why}): {told}", src)
            if not re.match(f"({by}): .", p.stderr):
                fail(seed, f"died instead of refusing ({why}): {p.stderr}{told}", src)
            refused += 1
        else:
            if p.returncode:
                fail(seed, f"refused: {p.stderr}{told}", src)
            try:
                check(seed, t, dst, sep, dec, p.stdout, src)
            except SystemExit as e:
                sys.exit(f"{e}\n{told}")
            done += 1
    print(f"{done} sequences equal, {refused} refused by both; {dict(sorted(seen.items()))}")


main()
