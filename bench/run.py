"""Reading build/bench.csv: tamandua against Polars with one thread and with all. Best of N, in whole processes for
tamandua and in calls for Polars, whose import is not counted."""
import os, resource, subprocess, sys, time

N, FILE = 15, "build/bench.csv"
POLARS = f"""
import time, polars as pl
best = 9
for _ in range({N}):
    t = time.perf_counter(); pl.read_csv("{FILE}"); best = min(best, time.perf_counter() - t)
print(best)
"""

def cpu():
    r = resource.getrusage(resource.RUSAGE_CHILDREN)
    return r.ru_utime + r.ru_stime

walls, cpus = [], []
for _ in range(N):
    c, t = cpu(), time.perf_counter()
    subprocess.run(["build/read", FILE], check=True)
    walls.append(time.perf_counter() - t); cpus.append(cpu() - c)
print(f"{os.path.getsize(FILE) / 1e6:.1f} MB, load {os.getloadavg()[0]:.0f} on {os.cpu_count()} cpus, best of {N}")
print(f"tamandua          {min(walls):.3f} s   cpu {min(cpus):.3f} s   peak {resource.getrusage(resource.RUSAGE_CHILDREN).ru_maxrss / 1024:.0f} MB")
for name, env in (("polars, 1 thread", {"POLARS_MAX_THREADS": "1"}), ("polars", {})):
    out = subprocess.run([sys.executable, "-c", POLARS], env={**os.environ, **env}, capture_output=True, text=True, check=True)
    print(f"{name:17} {float(out.stdout):.3f} s")
