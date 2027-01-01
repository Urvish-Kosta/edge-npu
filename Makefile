SHELL := /bin/bash
.SHELLFLAGS := -o pipefail -c
JOBS  ?= 60
RTL   := $(sort $(wildcard rtl/*.sv))
VERI  := verilator --cc --exe --build -O3 -CFLAGS -O2 -Wall -Wno-UNUSEDSIGNAL --x-initial unique
rand   = $(sort $(patsubst %.img,%,$(wildcard build/rand/*.img)))

.PHONY: all test jobs mutants layout check report clean
all: test

jobs:
	@mkdir -p build
	python3 scripts/gen_random.py build/rand $(JOBS)
	python3 scripts/digits.py build/digits

# UNUSEDSIGNAL is off because fixed-point arithmetic discards bits by design.
test: jobs
	$(VERI) --top-module npu --Mdir build/npu $(RTL) $(CURDIR)/tb/tb_npu.cpp > /dev/null
	@rm -f build/test.log
	for a in "fast 1" "fast 40" "stall 1" "stall 9"; do \
	  build/npu/Vnpu $$a $$(ls build/rand/*.img | sed 's/.img//') | tail -1 | tee -a build/test.log || exit 1; done
	for l in 1 10 20 40; do build/npu/Vnpu fast $$l build/digits/digits | tee -a build/test.log || exit 1; done

mutants:        # break the RTL on purpose; every break must be caught
	python3 scripts/mutants.py

layout:         # RTL to GDS, about half an hour; see layout/README.md
	bash layout/run.sh

check:          # design rules, layout versus schematic, gate-level simulation
	bash layout/check.sh

report:         # docs/results from the logs of the steps above
	python3 scripts/report.py

clean:
	rm -rf build
