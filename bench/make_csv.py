"""The benchmark file: 200k rows by 11 columns, the shape used to compare with bend-frame and Polars."""
import random, sys
rng = random.Random(7)
cats = ["alpha", "beta", "gamma", "delta", "epsilon"]
n = int(sys.argv[2]) if len(sys.argv) > 2 else 200_000
with open(sys.argv[1], "w") as f:
    f.write("id,cat," + ",".join(f"x{i}" for i in range(9)) + "\n")
    for i in range(n):
        f.write(f"{i},{rng.choice(cats)}," + ",".join(f"{rng.gauss(0, 1):.4f}" for _ in range(9)) + "\n")
