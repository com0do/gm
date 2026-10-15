# SPDX-License-Identifier: MIT
#
# graph.mk -- the target graph in the top-level make: three files under GM_OUT that the
# dependency scan writes (DRY_RUN sub-makes, docs/3-DRY_RUN.md), and when they are rebuilt.
#
#   depend.mk     <t>: <deps>                   read here: the build order of the targets
#   pkg_of.mk     PKG_OF_<lib> := <pkg>         read by target sub-makes (env.mk): PKG_HEADERS := yes
#   import_of.mk  IMPORT_OF_<a> := <import-mk>  read by target sub-makes (env.mk): pkg.yaml artefacts
#
# Included once, by the Makefile, after project.mk has found the targets.

TARGET_DEP ?= $(GM_DEP_FILE)

ifneq ($(DRY_RUN),1)
.PRECIOUS: $(TARGET_DEP) $(GM_PKG_OF_FILE) $(GM_IMPORT_OF_FILE)
.PHONY: deps

deps:
	@$(RM) $(TARGET_DEP) $(GM_PKG_OF_FILE) $(GM_IMPORT_OF_FILE)
	@GM_TREE= $(MAKE) $(TARGET_DEP)

# make remakes every makefile it includes before it looks at any goal, so including depend.mk
# scans the tree whenever depend.mk is stale, whatever the goal.  It is included only when a
# goal builds targets in this make: not for gm's goals in _GM_GOALS_ALONE (project.mk), nor for
# the sub-goals in SUB_TARGET_ALONE (env.mk).  Anything else -- a target, run-<t>, show, test,
# all, a project's own goal -- gets the build order.
_GM_GRAPH_GOALS := $(filter-out $(_GM_GOALS_ALONE),$(or $(MAKECMDGOALS),$(.DEFAULT_GOAL)))
ifneq ($(_GM_GRAPH_GOALS),)
ifeq ($(filter $(SUB_TARGET),$(SUB_TARGET_ALONE)),)

include $(TARGET_DEP)
ifeq ($(origin _DEP_DIGEST_NOW),undefined)
_DEP_DIGEST_NOW := $(shell echo $(sort $(TARGET_ALL_MK)) | md5sum | cut -c1-32)
endif
# A target added or removed: every scan result is stale, start over.
ifneq ($(_DEP_DIGEST),$(_DEP_DIGEST_NOW))
$(shell $(RM) $(TARGET_DEP) $(GM_PKG_OF_FILE) $(GM_IMPORT_OF_FILE))
endif

# The scan is serial and strictly ordered:
#   1. imports FIRST -- write IMPORT_OF_<artefact> := <mk> into
#      $(GM_IMPORT_OF_FILE).  Pkgs need this map to resolve
#      multi-artefact vendor products (pkg.yaml referencing e.g.
#      libminijson_file.so where the .mk basename is libminijson).
#   2. pkgs SECOND -- read IMPORT_OF_*, write PKG_OF_<lib> := <pkg>
#      into $(GM_PKG_OF_FILE).
#   3. everything else THIRD -- reads both maps to fill in reverse deps.
#
# Serial (not -j) because every DRY_RUN sub-make does `sed -i` on the
# SHARED depend.mk / pkg_of.mk / import_of.mk files; parallel sed on
# one file races and drops DAG edges.  See docs/4-DEBUGGING.md.
#
# One broken .mk must not stop everyone's build.  A lib / exe / test / go / java target whose scan
# fails (a syntax error, a $(error) in an unfinished .mk) only writes its own edges: it is left out
# -- named in _GM_SCAN_FAILED, rescanned by every make until it passes -- and the scan goes on.
# Building it, or what needs it, shows its error (_gm_scan_failed-<t>); the rest builds.  An import
# or a pkg is different: the others read the maps it writes (import_of.mk, pkg_of.mk), so without
# it their results would be wrong.  Its failure stops the scan and removes depend.mk (half updated
# and newer than every .mk, it would look current).
$(TARGET_DEP): _RESCAN = $(if $(MAKE_RESTARTS),,$(filter $(TARGET_ALL),$(_GM_SCAN_FAILED)))
$(TARGET_DEP): _CHANGED = $(sort $(foreach mk,$(filter %.mk,$?),$(call _TARGET_NAME_FROM_MK,$(mk))) $(_RESCAN))
$(TARGET_DEP): _IMPORT_ALL = $(TARGET_IMPORT_LIB) $(TARGET_IMPORT_EXE)
$(TARGET_DEP): _ORDERED = \
    $(filter $(_IMPORT_ALL),$(_CHANGED)) \
    $(filter $(TARGET_PKG),$(_CHANGED)) \
    $(filter-out $(_IMPORT_ALL) $(TARGET_PKG),$(_CHANGED))
$(TARGET_DEP): _FAILED_BEFORE = $(filter-out $(_CHANGED),$(filter $(TARGET_ALL),$(_GM_SCAN_FAILED)))
$(TARGET_DEP): $(TARGET_ALL_MK) $(if $(MAKE_RESTARTS),,$(if $(filter $(TARGET_ALL),$(_GM_SCAN_FAILED)),_gm_force))
	@mkdir -p $(@D) && touch $(GM_PKG_OF_FILE) $(GM_IMPORT_OF_FILE)
	@$(call V_DEPS,scanning $(words $(_CHANGED)) target(s))
	@failed='$(_FAILED_BEFORE)' ; \
	 for t in $(_ORDERED) ; do \
	    $(ECHO) "  DEPS    $$t" ; \
	    GM_TREE= $(MAKE) -s DRY_RUN=1 $$t && continue ; rc=$$? ; \
	    case ' $(_IMPORT_ALL) $(TARGET_PKG) ' in *" $$t "*) $(RM) $(TARGET_DEP) ; exit $$rc ;; esac ; \
	    [ ! -f $(TARGET_DEP) ] || sed -i "/^$$t:/d" $(TARGET_DEP) ; \
	    failed="$$failed $$t" ; \
	    $(ECHO) "  DEPS    $$t FAILED -- left out of the build until its .mk is fixed; the other targets build" ; \
	 done ; \
	 [ -f $(TARGET_DEP) ] || echo > $(TARGET_DEP) ; \
	 { echo '_DEP_DIGEST := $(_DEP_DIGEST_NOW)' ; echo "_GM_SCAN_FAILED :=$$failed" ; \
	   grep -Ev '^(_DEP_DIGEST := |_GM_SCAN_FAILED :=|[[:space:]]*$$)' $(TARGET_DEP) | sort -u ; } \
	   > $(TARGET_DEP).tmp && mv $(TARGET_DEP).tmp $(TARGET_DEP)
	@# Drop target.dry-run.mk's seed blank line, sort + dedupe.
	@sort -u $(GM_PKG_OF_FILE) | grep -v '^[[:space:]]*$$' \
	   > $(GM_PKG_OF_FILE).tmp && mv $(GM_PKG_OF_FILE).tmp $(GM_PKG_OF_FILE) || true
	@sort -u $(GM_IMPORT_OF_FILE) | grep -v '^[[:space:]]*$$' \
	   > $(GM_IMPORT_OF_FILE).tmp && mv $(GM_IMPORT_OF_FILE).tmp $(GM_IMPORT_OF_FILE) || true
	@$(call V_DEPS,-> $(patsubst $(PROJ_TOP)/%,%,$(TARGET_DEP)) ($$(($$(grep -c : $(TARGET_DEP)) - 2)) edges))
	@$(call V_DEPS,-> $(patsubst $(PROJ_TOP)/%,%,$(GM_PKG_OF_FILE)) ($$(wc -l < $(GM_PKG_OF_FILE)) pkg-of mappings))
	@$(call V_DEPS,-> $(patsubst $(PROJ_TOP)/%,%,$(GM_IMPORT_OF_FILE)) ($$(wc -l < $(GM_IMPORT_OF_FILE)) import-of mappings))

# A target whose scan failed is not built: building it (or `all`, or what links it) fails.  Its
# error is already on the screen: while _GM_SCAN_FAILED is not empty every make rescans those
# targets first.  Not .PHONY: make skips the pattern-rule search for phony targets, and the file
# never exists anyway.
_GM_SCAN_FAILED_NOW := $(filter $(TARGET_ALL),$(_GM_SCAN_FAILED))
ifneq ($(_GM_SCAN_FAILED_NOW),)
$(foreach t,$(_GM_SCAN_FAILED_NOW),$(eval $(t): _gm_scan_failed-$(t)))
_gm_scan_failed-%:
	@echo "gm: $* is not built: its .mk failed the dependency scan (the error is above)" >&2 ; exit 1
endif

endif
endif
endif # DRY_RUN != 1
