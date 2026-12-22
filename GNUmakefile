# GNUmakefile - pounicode: the library and its tests.
#
# `make` builds the library pounicode under both size models in build/;
# `make check` builds each test program on the library under both and
# compares its output with test/<Test>.expected, and its standard error
# with test/<Test>.errors (empty if there is no such file). It also builds
# each example in examples/, runs it there, and compares its output with
# examples/<Example>.expected and its standard error with nothing.
#
# `make install` installs pounicode under both models, with and without
# debug information, in $(POCLIBDIR), ~/.local/lib/poc by default (poc puts
# each in <triple>/<variant>/ there), where other repos' poc makefiles find
# it with -library-path. `make uninstall` removes what it wrote.
#
# `make tables` regenerates each src/<Module>.Mod that has a template,
# tools/<Module>.Mod.in, from it and the UCD, and `make data` the tests' expected
# output that comes from the UCD; both are checked in, so that building and
# testing need no Python.

POC ?= poc
PYTHON ?= python3
UCD ?= /usr/share/unicode/ucd
PREFIX ?= $(HOME)/.local
POCLIBDIR ?= $(PREFIX)/lib/poc
BUILD := build

# An installed library on POC_LIBRARY_PATH would be taken in place of this
# checkout's source, or would stop the build if another poc wrote it.
unexport POC_LIBRARY_PATH

LIBMODS := Utf8 $(patsubst src/%.Mod,%,$(filter-out src/Utf8.Mod,$(wildcard src/*.Mod)))
MODELS := O2 OC
VARIANTS := $(MODELS) $(addsuffix -g,$(MODELS))
SRCS := $(LIBMODS:%=src/%.Mod)
TESTS := $(patsubst test/%.Mod,%,$(wildcard test/*Test.Mod))
EXAMPLES := $(patsubst examples/%.Mod,%,$(wildcard examples/*.Mod))
TEST_SRCS :=$(filter-out $(TESTS:%=test/%.Mod),$(wildcard test/*.Mod))
GENERATED := $(patsubst tools/%.Mod.in,%,$(wildcard tools/*.Mod.in))

.PHONY: all check check-o2 check-oc install uninstall clean tables data FORCE $(GENERATED:%=table-%)
.SECONDEXPANSION:

all: $(MODELS:%=$(BUILD)/%/stamp)

# $(call variant-flags,<variant>) gives poc's flags for a variant: O2-g gives
# -O2 -g.
variant-flags = -$(firstword $(subst -, ,$(1))) $(if $(filter %-g,$(1)),-g)

# what poc -version says, rewritten only when it changes, so that every
# stamp below depends on the compiler: a library records the poc that
# built it, and another poc refuses it
POC_STAMP := $(BUILD)/poc-version

$(POC_STAMP): FORCE
	@mkdir -p $(BUILD)
	@$(POC) -version > $@.new
	@if cmp -s $@.new $@; then rm -f $@.new; else mv $@.new $@; fi

$(BUILD)/%/stamp: $(SRCS) $(POC_STAMP)
	mkdir -p $(BUILD)/$*
	$(POC) $(call variant-flags,$*) -output-dir $(BUILD)/$* -library pounicode $(SRCS)
	touch $@

check: check-o2 check-oc

check-o2: $(TESTS:%=$(BUILD)/O2/%.passed) $(EXAMPLES:%=$(BUILD)/O2/examples/%.ran)
check-oc: $(TESTS:%=$(BUILD)/OC/%.passed) $(EXAMPLES:%=$(BUILD)/OC/examples/%.ran)

# $* is <model>/examples/<Example>. An example runs in examples/, where
# its input is.
$(BUILD)/%.ran: $(BUILD)/$$(firstword $$(subst /, ,$$*))/stamp \
  examples/$$(notdir $$*).Mod examples/$$(notdir $$*).expected $$(wildcard examples/*.txt) $(POC_STAMP)
	mkdir -p $(BUILD)/$(dir $*)
	$(POC) -$(firstword $(subst /, ,$*)) -library-path $(BUILD)/$(firstword $(subst /, ,$*)) \
	  -output-dir $(BUILD)/$(dir $*) -o $(BUILD)/$* examples/$(notdir $*).Mod
	cd examples && $(CURDIR)/$(BUILD)/$* > $(CURDIR)/$(BUILD)/$*.out 2> $(CURDIR)/$(BUILD)/$*.err
	diff -u examples/$(notdir $*).expected $(BUILD)/$*.out
	diff -u /dev/null $(BUILD)/$*.err
	touch $@

# $* is <model>/<Test>. The test is built on the library, so it tests what
# make install installs. test/<Test>.input, if there is one, is its
# standard input.
$(BUILD)/%.passed: $(BUILD)/$$(dir $$*)stamp $(TEST_SRCS) test/$$(notdir $$*).Mod \
  test/$$(notdir $$*).expected $$(wildcard test/$$(notdir $$*).errors) \
  $$(wildcard test/$$(notdir $$*).input) $(POC_STAMP)
	mkdir -p $(BUILD)/$(dir $*)
	$(POC) -$(patsubst %/,%,$(dir $*)) -library-path $(BUILD)/$(dir $*) \
	  -output-dir $(BUILD)/$(dir $*) -import-path test -o $(BUILD)/$* test/$(notdir $*).Mod
	cd $(BUILD)/$(dir $*) && ./$(notdir $*) < $(or $(wildcard $(CURDIR)/test/$(notdir $*).input),/dev/null) \
	  > $(notdir $*).out 2> $(notdir $*).err
	diff -u test/$(notdir $*).expected $(BUILD)/$*.out
	diff -u $(or $(wildcard test/$(notdir $*).errors),/dev/null) $(BUILD)/$*.err
	touch $@


tables: $(GENERATED:%=table-%)

$(GENERATED:%=table-%): table-%:
	mkdir -p $(BUILD)
	$(PYTHON) -I tools/unicode-tables.py tools/$*.Mod.in $(UCD) > $(BUILD)/$*.Mod.new
	mv $(BUILD)/$*.Mod.new src/$*.Mod

data:
	mkdir -p $(BUILD)
	$(PYTHON) -I tools/unicode-expected.py $(UCD) > $(BUILD)/UnicodeTest.expected.new
	mv $(BUILD)/UnicodeTest.expected.new test/UnicodeTest.expected
	$(PYTHON) -I tools/full-case-expected.py $(UCD) > $(BUILD)/FullCaseTest.expected.new
	mv $(BUILD)/FullCaseTest.expected.new test/FullCaseTest.expected

# poc -install-library copies only what a program needs: the archive, the
# shared object, the manifest and each module's .sym and .owner. A library
# records the poc that built it, and another poc refuses it: install again
# after upgrading poc.
define newline


endef

install: $(VARIANTS:%=$(BUILD)/%/stamp)
	$(foreach v,$(VARIANTS),$(POC) $(call variant-flags,$(v)) -library-path $(BUILD)/$(v) \
	  -output-dir $(POCLIBDIR) -install-library pounicode$(newline))

# Remove what install wrote, and only that: other libraries' files stay, and
# a directory goes only when nothing is left in it. The triple is poc's
# target.
INSTALLED_FILES := pounicode.library libpounicode.a libpounicode.so libpounicode.so.0.0 \
  $(foreach x,$(LIBMODS),$(x).sym $(x).owner)

uninstall:
	@triple=$$($(POC) -version | sed -n 's/^target \([^ ]*\).*/\1/p'); \
	if [ -z "$$triple" ]; then echo "uninstall: cannot get the target from $(POC) -version" >&2; exit 1; fi; \
	for v in $(VARIANTS); do \
	  dir=$(POCLIBDIR)/$$triple/$$v; \
	  if [ -d "$$dir" ]; then \
	    echo "cd $$dir && rm -f $(INSTALLED_FILES)"; \
	    (cd "$$dir" && rm -f $(INSTALLED_FILES)) || exit 1; \
	    rmdir "$$dir" 2>/dev/null || :; \
	  fi; \
	done; \
	rmdir $(POCLIBDIR)/$$triple 2>/dev/null || :; \
	rmdir $(POCLIBDIR) 2>/dev/null || :

clean:
	rm -rf $(BUILD)

# Releases (AGENTS.md, "Making a release"). NEWS.md has a section for each
# VERSION.
VERSION := 0.1.0
DIST_BASE := pounicode
DIST_BUILD := build
DIST_TEST = $(MAKE) --no-print-directory check
DIST_INSTALL := yes
include dist.mk
