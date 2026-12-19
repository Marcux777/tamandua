# Run inside the container: docker compose exec dev make check
.PHONY: check types test compare bench clean

check: types test compare

# every module, checked by Bend
types:
	@for f in tamandua.bend src/*.bend; do echo "check $$f"; bend $$f > build/types.log 2>&1 || { cat build/types.log; exit 1; }; done

test: | build
	tests/run.sh

compare: build/roundtrip
	python3 tests/compare.py build/roundtrip 400

bench: build/read build/bench.csv
	python3 bench/run.py

build/roundtrip: tests/roundtrip.bend tamandua.bend $(wildcard src/*.bend) | build
	bend $< -o $@

build/read: bench/read.bend tamandua.bend $(wildcard src/*.bend) | build
	bend $< -o $@

build/bench.csv: bench/make_csv.py | build
	python3 $< $@

types: | build
build:
	mkdir -p $@

clean:
	rm -rf build
