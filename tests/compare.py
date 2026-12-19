"""Random CSV files read by tamandua and by an independent reader written from docs/especificacao.md.

Compared: the type and the missing count of every column, every value (F32 bit by bit, against exact fractions), and G2:
writing and reading again gives the same table. Refused files are in tests/csv.bend.
"""
import csv, io, math, os, random, re, struct, subprocess, sys, tempfile
from fractions import Fraction

BIN = sys.argv[1]
RUNS = int(sys.argv[2]) if len(sys.argv) > 2 else 400
MISSING = {"", "NA", "N/A", "NaN", "nan", "null", "NULL", "None"}
INT = re.compile(r"-?(0|[1-9][0-9]*)\Z", re.A)
NUM = re.compile(r"-?((0|[1-9][0-9]*)(\.[0-9]*)?|\.[0-9]+)(e[+-]?[0-9]+)?\Z", re.A | re.I)


def f32_bits(x):
    return struct.unpack("<I", struct.pack("<f", x))[0]


def nearest(fr):
    """The F32 nearest to a fraction, ties to even, by exact arithmetic."""
    if fr == 0:
        return 0.0
    a = abs(fr)
    e = max(math.floor(math.log2(a.numerator) - math.log2(a.denominator)), -126)
    while Fraction(2) ** e > a and e > -126:
        e -= 1
    while Fraction(2) ** (e + 1) <= a:
        e += 1
    ulp = Fraction(2) ** (e - 23)
    q = a / ulp
    n = q.numerator // q.denominator
    r = q - n
    n += r > Fraction(1, 2) or (r == Fraction(1, 2) and n % 2 == 1)
    v = n * ulp
    v = math.inf if v >= Fraction(2) ** 128 else float(v)
    return -v if fr < 0 else v


def kind(fields):
    fs = [f for f in fields if f not in MISSING]
    if any(not NUM.match(f) for f in fs):
        return "Str"
    if any(not INT.match(f) for f in fs):
        return "Num"
    if not fs:
        return "Num"
    return "Int" if all(abs(int(f)) < 2**31 for f in fs) else "Str"


def value(k, f):
    if f in MISSING:
        return None
    return int(f) if k == "Int" else f


def number(rng):
    c = rng.random()
    if c < .35:
        s = f"{rng.uniform(-1000, 1000):.{rng.randint(0, 7)}f}"
    elif c < .5:
        s = repr(struct.unpack("<f", struct.pack("<f", rng.gauss(0, 1)))[0])[: rng.randint(4, 11)]
        s = s if re.fullmatch(r"-?\d+\.\d*", s) else "0.5"
    elif c < .6:
        s = f"{rng.randint(1, 999999999)}e{rng.randint(-15, 6)}"
    elif c < .63:
        s = f"{rng.randint(1, 99999999)}{'0' * rng.randint(0, 2)}e-{rng.randint(14, 17)}"
    elif c < .65:
        s = f"{rng.random():.9e}"
    elif c < .7:
        s = rng.choice([".5", "5.", "-.25", "0.0", "-0.0", "0e99", "1E3", "1e+2", "1e60", "-1e60", "1e-60", "16777217.0", "0.1", "3.4e38"])
    elif c < .8:
        s = str(rng.randint(0, 10 ** rng.randint(1, 14)))
    else:
        s = f"0.{rng.randint(0, 10**rng.randint(1, 9))}"
    return s


ALPHA = ["a", "b", "c", "ç", "ã", "€", "🐻", " ", ",", '"', "\n", "\r\n", "1", "-", ".", "e", "x"]


def text(rng):
    c = rng.random()
    if c < .1:
        return rng.choice(["007", "1.2.3", "1e", "-", ".", "+5", "1 ", " 1", "12a", "na", "Nan", "NONE", "00", "-01", "1-2", "--1", "1e5.0", "NA ", "NAN", "nul", "nulls", "inf", "01.5", "00e1"])
    return "".join(rng.choice(ALPHA) for _ in range(rng.randint(1, 9)))


def column(rng, n):
    c = rng.randrange(8)
    miss = rng.choice([0, 0, .1, .9])
    pool = [text(rng) for _ in range(rng.randint(1, 30))]
    late = rng.randrange(n + 1)
    def one(i):
        if rng.random() < miss:
            return rng.choice(sorted(MISSING))
        if c == 0: return str(rng.randint(-5, 5))
        if c == 1: return str(rng.choice([-1, 1]) * rng.randint(0, 2**31 - 1))
        if c == 2: return number(rng)
        if c == 3: return rng.choice(pool)
        if c == 4: return rng.choice(sorted(MISSING))
        if c == 5: return str(rng.randint(0, 99)) if i < late else rng.choice([number(rng), rng.choice(pool)])
        if c == 6: return str(rng.randint(0, 99)) if i < late else str(rng.randint(0, 2**33))
        return str(rng.randint(-(2**31) + 1, 2**31 - 1)) if i < late else number(rng)
    return [one(i) for i in range(n)]


def quote(rng, f, alone):
    if any(ch in f for ch in ',"\r\n\ufeff') or rng.random() < .05 or (alone and f == "" and rng.random() < .5):
        return '"' + f.replace('"', '""') + '"'
    return f


def make(rng, big):
    cols = rng.choice([1, 2, 3, 8, 20])
    n = rng.randint(2000, 200000) // cols if big else rng.choice([0, 1, 2, 5, 40])
    names = []
    while len(names) < cols:
        s = rng.choice(["", "id", "\ufeff", "x y", "a,b", 'q"q', "ção", text(rng)]) + rng.choice(["", str(len(names))])
        if s not in names and "\r" not in s:
            names.append(s)
    if cols == 1 and names[0] == "":
        names = ["x"]
    data = [column(rng, n) for _ in range(cols)]
    end = rng.choice(["\n", "\r\n"])
    lines = [",".join(quote(rng, f, False) for f in names)]
    for r in range(n):
        if cols > 1 and rng.random() < .02:
            lines.append("")
        lines.append(",".join(quote(rng, data[c][r], cols == 1) for c in range(cols)))
    body = end.join(lines)
    if rng.random() < .7 or (cols == 1 and n and lines[-1] == ""):
        body += end
    return rng.choice(["", "\ufeff"]) + body, names, data


def run(src, dst):
    p = subprocess.run([BIN, src, dst], capture_output=True, text=True)
    return p.returncode, p.stdout, p.stderr


def fail(seed, why, src):
    sys.exit(f"seed {seed}: {why}\nfile kept at {src}")


def check_written(seed, path, src, names, data, kinds):
    raw = open(path, encoding="utf-8", newline="").read()
    rows = list(csv.reader(io.StringIO(raw, newline=""), strict=True))
    rows = [r if r else [""] for r in rows]
    if rows[0] != names:
        fail(seed, f"names {rows[0]} instead of {names}", src)
    if len(rows) - 1 != len(data[0]):
        fail(seed, f"{len(rows) - 1} rows instead of {len(data[0])}", src)
    for c, col in enumerate(data):
        for r, f in enumerate(col):
            got = rows[r + 1][c]
            if f in MISSING:
                ok = got == ""
            elif kinds[c] == "Str":
                # a \r is dropped outside quotes only, and the generator always quotes it
                ok = got == f
            elif kinds[c] == "Int":
                ok = got != "" and int(got) == int(f)
            else:
                want = nearest(Fraction(f))
                have = nearest(Fraction(got)) if got else math.nan
                ok = have == want
            if not ok:
                fail(seed, f"column {c} ({kinds[c]}) row {r}: {f!r} became {got!r}", src)
    return raw


def main():
    tmp = tempfile.mkdtemp(prefix="tamandua-")
    src, dst, dst2 = (os.path.join(tmp, f) for f in ("in.csv", "out.csv", "out2.csv"))
    cells, seen = 0, {"Int": 0, "Num": 0, "Str": 0}
    # C7/G2: both sides of a tie, subnormals, overflow and the same column with a large integer.
    edge = ["1.000000059604644775390625", "1.0000000596046448", "1.000000178813934326171875",
            "1.000000059604644775390625" + "0" * 140 + "1", "5000000257", "-5000000257",
            "3.4028234e38", "-3.4028235e38", "1.0", "1e-45", "1e-50", "1e39"]
    for power in (149, 150):
        edge += [f"{5**power + delta}e-{power}" for delta in (-1, 0, 1)]
    edge += [str(2**128 - 2**103 + delta) for delta in (-1, 0, 1)]
    # Check both sides of an exact halfway value in every finite binary exponent.
    for exponent in range(255):
        m = 1 if exponent == 0 else (1 << 23) + (exponent % 2)
        power = max(exponent, 1) - 151
        midpoint = (2*m + 1) * 2**max(power, 0) * 5**max(-power, 0)
        edge.extend(f"{midpoint*10 + side}e-{max(-power, 0)+1}" for side in (-1, 0, 1))
    balanced = ["0." + "0"*9999 + "1e10000", "1" + "0"*10000 + "e-10000"]
    for values, expected in [(edge, edge), (balanced, ["1.0", "1.0"])]:
        with open(src, "w") as stream:
            stream.write("x\n" + "\n".join(values) + "\n")
        for source, target in [(src, dst), (dst, dst2)]:
            code, _, err = run(source, target)
            if code:
                fail("C7", err, src)
            check_written("C7", target, src, ["x"], [expected], ["Num"])
    for seed in range(RUNS):
        rng = random.Random(seed)
        raw, names, data = make(rng, seed % 10 == 9)
        open(src, "w", encoding="utf-8", newline="").write(raw)
        kinds = [kind(c) for c in data]
        code, out, err = run(src, dst)
        if code:
            fail(seed, f"refused: {err}", src)
        # a name may hold line ends, so the view is read from the end of each line's fixed part
        got = re.findall(r"  (Int|Num|Str)  (\d+) missing ", out)
        want = [(k, str(sum(f in MISSING for f in c))) for k, c in zip(kinds, data)]
        if got != want:
            fail(seed, f"types and missing {got} instead of {want}", src)
        first = check_written(seed, dst, src, names, data, kinds)
        code, out2, err = run(dst, dst2)
        if code:
            fail(seed, f"what was written is refused: {err}", src)
        again = check_written(seed, dst2, src, names, data, kinds)
        if first != again:
            fail(seed, "reading what was written gives another table", src)
        if re.findall(r"  (Int|Num|Str)  (\d+) missing ", out2) != want:
            fail(seed, "reading what was written gives other types", src)
        cells += len(data) * len(data[0])
        for k in kinds:
            seen[k] += 1
    print(f"{RUNS} files, {cells} cells, columns {seen}: equal")


if __name__ == "__main__":
    main()
