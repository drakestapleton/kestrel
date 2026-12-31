# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Drake Stapleton
#
#   make        build build/kestrel, build/symphony and build/sym
#   make test   build and run every test
#   make V=1    also show each command
#
# Both commands need one outside file, the pinned Omega compiler. Put it at
# ./omc or name it with OMC=/path/to/omc. README.md says where to get it.
SHELL := /bin/sh
.SUFFIXES:
.DELETE_ON_ERROR:
B := build
OMC ?= $(CURDIR)/omc
override OMC := $(shell realpath -m -- '$(OMC)')
OMC_SHA256 := $(shell cut -d' ' -f1 compiler.sha256)
export LC_ALL := C.UTF-8

ifndef V
.SILENT:
endif

PROGRAMS := $(B)/kestrel $(B)/symphony $(B)/sym
KESTREL_TESTS := pty reports screen workspace layout progress reuse symphony accept restore
SYM_TESTS := service browser rpc restart worker ws_mock dm_mock mock_ai journal swap taken_over
TESTS := $(KESTREL_TESTS:%=$(B)/test/%) $(B)/test/refuse $(B)/test/studio $(SYM_TESTS:%=$(B)/test/%)

.PHONY: all test pin clean
all: $(PROGRAMS)
	@echo 'Built these programs. The long numbers are their SHA-256 checksums.'
	@sha256sum $(PROGRAMS)

test: $(PROGRAMS) $(TESTS)
	@echo 'Running the tests.'
	OMC='$(OMC)' sh tests/run.sh

clean:
	rm -rf $(B)

# Refuse any compiler whose bytes differ from the pinned one.
pin:
	@test "$$(uname -sm)" = 'Linux aarch64' || { echo 'This project builds and runs on Linux ARM64 (aarch64) only.' >&2; exit 1; }
	@test -f '$(OMC)' || { echo 'Omega compiler not found at $(OMC). See "Build it" in README.md.' >&2; exit 1; }
	@test "$$(sha256sum < '$(OMC)' | cut -d' ' -f1)" = '$(OMC_SHA256)' || { echo 'Refused: $(OMC) is not the pinned compiler $(OMC_SHA256).' >&2; exit 1; }
	@test -x '$(OMC)' || { echo 'Make the compiler executable first: chmod +x $(OMC)' >&2; exit 1; }

# ---------------------------------------------------------------- shared
COMPILE = '$(OMC)' --out $@.tmp < $< && chmod 755 $@.tmp && mv $@.tmp $@
SPLIT_DECLS := grep -hE '^(text|const|global) '
SPLIT_BODY := grep -hvE '^(text|const|global) '

$(B) $(B)/test:
	mkdir -p $@

$(B)/compose: omega/seed/omc/uni/omc_compose.om Makefile | $(B) pin
	$(COMPILE)

# The binaries print exactly these files, in this order.
LICENSE_FILES := LICENSE NOTICE licenses/oh-my-pi.MIT licenses/tern.MIT
$(B)/licenses.txt: $(LICENSE_FILES) Makefile | $(B)
	{ first=; for f in $(LICENSE_FILES); do $$first; first='echo'; echo "==== $$f ===="; echo; cat "$$f"; done; } > $@
$(B)/licenses.om: $(B)/licenses.txt $(B)/compose
	echo 'source:lc_text $<' > $(B)/licenses.units
	$(B)/compose --manifest $(B)/licenses.units --target a64linux --out $@.tmp
	sed '1{/^om2$$/d;}' $@.tmp > $@

# ---------------------------------------------------------------- Kestrel
KESTREL_SOURCES := $(wildcard kestrel/src/*.om) $(wildcard kestrel/tests/*.om) omega/seed/json/json.om $(B)/licenses.om
$(B)/%.kestrel.om: kestrel/units/%.units $(KESTREL_SOURCES) $(B)/compose
	$(B)/compose --manifest $< --target a64linux --out $@
.PRECIOUS: $(B)/%.kestrel.om
$(B)/kestrel: $(B)/kestrel.kestrel.om | pin
	$(COMPILE)
$(KESTREL_TESTS:%=$(B)/test/%): $(B)/test/%: $(B)/%.kestrel.om | $(B)/test pin
	$(COMPILE)
$(B)/test/refuse.om: kestrel/tests/refuse.om | $(B)/test
	{ echo om2; cat $<; } > $@
$(B)/test/refuse: $(B)/test/refuse.om | pin
	$(COMPILE)

# ---------------------------------------------------------------- Symphony
SCORE := omega/si/harness/skills/omega-turing-swarm/turing_score.om
FRONT := omega/seed/uncol/uncol_front.om
LIB := $(sort $(wildcard symphony/src/defs/*.om)) $(sort $(filter-out symphony/src/main.om,$(wildcard symphony/src/*.om)))
PANEL := $(addprefix symphony/interactive/,panel.om terminal.om brain.om omegese.om cooperate.om chat.om controls.om actions.om models.om input.om)
HANDBOOK := README 01-getting-started 02-language 03-memory-and-safety
GUIDES := Symphony.md docs/ASSISTANT.md $(HANDBOOK:%=docs/handbook/%.md) docs/omega/TUTORIAL.md docs/omega/REFERENCE.md

# The formatter turns model proposals from infix into prefix notation.
$(B)/om-fmt.om: omega/seed/ng/infix/infix_front.om omega/seed/ng/infix/om_fmt.om | $(B)
	{ echo om2; cat $^; } > $@
$(B)/om-fmt: $(B)/om-fmt.om | pin
	$(COMPILE)

# Embed the guides, their names and the lookup calls.
$(B)/index: tools/guide_index.om | $(B) pin
	$(COMPILE)
$(B)/guides/%: guides/%
	@mkdir -p $(@D)
	cp $< $@
# The pinned compiler prints its own language reference and error catalog.
$(B)/guides/docs/omega/REFERENCE.md: tools/reference.sh compiler.sha256 | pin
	@mkdir -p $(@D)
	OMC='$(OMC)' sh tools/reference.sh > $@
$(B)/book.om: $(GUIDES:%=$(B)/guides/%) $(B)/index $(B)/compose
	cd $(B)/guides && ../index m $(GUIDES) > ../book.units && ../compose --manifest ../book.units --target a64linux --out ../book.tmp
	sed '1{/^om2$$/d;}' $(B)/book.tmp > $@
	cd $(B)/guides && ../index p $(GUIDES) >> ../book.om && ../index c $(GUIDES) > ../calls.om

$(B)/score.om: $(SCORE) | $(B)
	sed -e '/^om2$$/d' -e 's/^fn main to int$$/fn sx_score to int/' -e 's/ac = argcnt/ac = sub long sx_ac 1/' -e 's/argread idx /argread sx_arg add idx 1 /g' $< > $@

# Tested sample programs, offered to the model as examples in both notations.
SAMPLES := branch prefix range while select transform
$(B)/samples.om: symphony/units/omegese.units symphony/units/infix.units $(wildcard symphony/test/omega-*.om) $(B)/om-fmt $(B)/compose
	mkdir -p $(B)/infix
	set -e; for k in $(SAMPLES); do $(B)/om-fmt --to-infix < symphony/test/omega-$$k.om > $(B)/infix/$$k.omi; done
	{ cat symphony/test/omega-scan.om; sed -n '/^fn print_num /,/^fn main /{ /^fn main /!p; }' symphony/test/omega-print.om; } > $(B)/infix/scan.om
	$(B)/om-fmt --to-infix < $(B)/infix/scan.om > $(B)/infix/scan-full.omi
	sed '/^fn print_num(/,$$d' $(B)/infix/scan-full.omi > $(B)/infix/scan.omi
	$(B)/compose --manifest symphony/units/omegese.units --root symphony --target a64linux --out $(B)/om-examples.om
	$(B)/compose --manifest symphony/units/infix.units --root $(B)/infix --target a64linux --out $(B)/infix-examples.om
	{ grep '^text oc_' $(B)/om-examples.om; grep '^text oi_' $(B)/infix-examples.om; } > $@

# Symphony accepts exactly this compiler and this formatter when it checks code.
$(B)/pins.om: $(B)/om-fmt compiler.sha256
	{ echo 'text oc_pin "$(OMC_SHA256)"'; sha256sum $< | awk '{print "text oi_pin \"" $$1 "\""}'; } > $@

$(B)/sym-library.om: $(B)/book.om $(B)/score.om omega/seed/json/json.om $(B)/pins.om $(B)/licenses.om $(LIB) $(B)/samples.om Makefile
	cat $(filter-out $(B)/book.om Makefile,$^) > $(B)/library.tmp
	{ echo 'note SPDX-License-Identifier: MIT'; cat $(B)/book.om; $(SPLIT_DECLS) $(B)/library.tmp; $(SPLIT_BODY) $(B)/library.tmp; cat $(B)/calls.om; } > $@
$(B)/sym-base.om: $(B)/sym-library.om omega/gpu/tile/sha256_dyn.om
	{ sed -n '/^fn /,$$!p' $(word 2,$^); cat $<; sed -n '/^fn /,$$p' $(word 2,$^); } > $@
$(B)/sym.om: $(B)/sym-base.om $(FRONT) symphony/src/main.om
	{ echo om2; sed -n '/^fn /,$$!p' $<; cat $(FRONT); sed -n '/^fn /,$$p' $<; cat symphony/src/main.om; } > $@
$(B)/sym: $(B)/sym.om | pin
	$(COMPILE)
$(B)/symphony-core.om: $(B)/sym-base.om $(FRONT) $(PANEL)
	{ echo om2; sed -n '/^fn /,$$!p' $<; $(SPLIT_DECLS) $(PANEL); cat $(FRONT); sed -n '/^fn /,$$p' $<; $(SPLIT_BODY) $(PANEL); } > $@
$(B)/symphony.om: $(B)/symphony-core.om symphony/interactive/main.om
	cat $^ > $@
$(B)/symphony: $(B)/symphony.om | pin
	$(COMPILE)

# ---------------------------------------------------------------- Symphony tests
STUDIO := $(addprefix symphony/test/,studio.om assistant.om approvals.om cooperate.om)
$(B)/test/studio.om: $(B)/symphony-core.om $(STUDIO) | $(B)/test
	{ echo om2; $(SPLIT_DECLS) $(STUDIO); sed 1d $<; $(SPLIT_BODY) $(STUDIO); } > $@
$(B)/test/service.om: symphony/src/defs/service.om symphony/src/service.om symphony/test/service.om | $(B)/test
	{ echo om2; cat $^; } > $@
$(B)/test/browser.om: $(FRONT) $(B)/sym-base.om symphony/test/browser_checks.om symphony/test/browser.om | $(B)/test
	{ echo om2; cat $^; } > $@
$(B)/test/mock_ai.om: symphony/src/defs/service.om symphony/src/service.om symphony/test/mock_ai.om | $(B)/test
	{ echo om2; cat $^; } > $@
$(B)/test/journal.om: $(FRONT) $(B)/sym-base.om symphony/test/journal.om | $(B)/test
	{ echo om2; cat $^; } > $@
$(B)/test/rpc.om: $(FRONT) $(B)/sym-base.om symphony/test/rpc.om | $(B)/test
	{ echo om2; cat $^; } > $@
$(B)/test/restart.om: $(B)/test/%.om: $(B)/sym.om symphony/test/%.om | $(B)/test
	{ echo om2; $(SPLIT_DECLS) symphony/test/$*.om; sed -e 1d -e '/^fn main to int$$/,$$d' $<; $(SPLIT_BODY) symphony/test/$*.om; } > $@
$(B)/test/swap.om $(B)/test/taken_over.om: $(B)/test/%.om: symphony/test/%.om | $(B)/test
	{ echo om2; cat $<; } > $@
$(B)/test/worker.om: symphony/test/worker.om | $(B)/test
	cp $< $@
$(B)/test/ws_mock.om: symphony/test/window_sock_mock.om | $(B)/test
	cp $< $@
$(B)/test/dm_mock.om: symphony/test/daemon_open_mock.om | $(B)/test
	cp $< $@
$(B)/test/studio $(SYM_TESTS:%=$(B)/test/%): $(B)/test/%: $(B)/test/%.om | pin
	$(COMPILE)
