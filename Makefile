GLUON_BUILD_DIR := gluon-build
GLUON_GIT_URL := https://github.com/ffbs/gluon-parker.git
GLUON_GIT_REF := 029ea6027c5b88740b653daeb30c002ec15d294c # 2026-09-24 v2025.1.x-parker

PATCH_DIR := ./patches
SECRET_KEY_FILE ?= ${HOME}/.gluon-secret-key

GLUON_TARGETS ?= $(shell cat targets | tr '\n' ' ')
GLUON_AUTOUPDATER_ENABLED := 1

# Release name of an untagged build. Tag the release with this name.
GLUON_RELEASE_NEXT ?= v2026.11.1-parker4

ifneq (,$(shell git describe --exact-match --tags 2>/dev/null))
	GLUON_AUTOUPDATER_BRANCH := stable
	GLUON_RELEASE := $(shell git describe --tags 2>/dev/null)
else
	GLUON_AUTOUPDATER_BRANCH := experimental
	EXP_FALLBACK = $(shell date '+%Y%m%d')
	BUILD_NUMBER ?= exp$(EXP_FALLBACK)
	GLUON_RELEASE := $(GLUON_RELEASE_NEXT)~$(BUILD_NUMBER)
endif

GLUON_SITE_VERSION := $(shell git --git-dir=.git describe --tags --always --abbrev=7 --dirty=+ 2>/dev/null || echo unknown)

JOBS ?= $(shell nproc)

GLUON_MAKE := ${MAKE} -j ${JOBS} -C ${GLUON_BUILD_DIR} \
	GLUON_RELEASE=${GLUON_RELEASE} \
	GLUON_SITE_VERSION=${GLUON_SITE_VERSION} \
	GLUON_AUTOUPDATER_BRANCH=${GLUON_AUTOUPDATER_BRANCH} \
	GLUON_AUTOUPDATER_ENABLED=${GLUON_AUTOUPDATER_ENABLED}

all: info
	${MAKE} manifest

info:
	@echo
	@echo '#########################'
	@echo '# FFMUC Firmware build'
	@echo '# Building release ${GLUON_RELEASE} for branch ${GLUON_AUTOUPDATER_BRANCH}'
	@echo

build: gluon-prepare output-clean
ifeq ($(origin GLUON_DEVICES), undefined)
	for target in ${GLUON_TARGETS}; do \
		echo ""Building target $$target""; \
		${GLUON_MAKE} download all GLUON_TARGET="$$target"; \
	done
else # only run for specific gluon devices (works only for a single GLUON_TARGET)
	echo ""Building target ${GLUON_TARGETS} for devices ${GLUON_DEVICES}""; \
	${GLUON_MAKE} download all GLUON_DEVICES="${GLUON_DEVICES}" GLUON_TARGET="${GLUON_TARGETS}"
endif

# The parker manifest is for the transition only. Nodes on the old parker
# branch need it to get this release. Then update_channel in site.conf
# sets them to experimental.
manifest: build
	for branch in parker experimental testing stable; do \
		${GLUON_MAKE} manifest GLUON_AUTOUPDATER_BRANCH=$$branch;\
	done
	mv -f ${GLUON_BUILD_DIR}/output/* ./output/

sign: manifest
	${GLUON_BUILD_DIR}/contrib/sign.sh ${SECRET_KEY_FILE} output/images/sysupgrade/${GLUON_AUTOUPDATER_BRANCH}.manifest

${GLUON_BUILD_DIR}:
	mkdir -p ${GLUON_BUILD_DIR}

# Note: "|" means "order only", e.g. "do not care about folder timestamps"
# https://www.gnu.org/savannah-checkouts/gnu/make/manual/html_node/Prerequisite-Types.html
${GLUON_BUILD_DIR}/.git: | ${GLUON_BUILD_DIR}
	git init ${GLUON_BUILD_DIR}
	cd ${GLUON_BUILD_DIR} && git remote add origin ${GLUON_GIT_URL}

gluon-update: | ${GLUON_BUILD_DIR}/.git
	cd ${GLUON_BUILD_DIR} && git fetch --no-tags https://github.com/freifunk-gluon/gluon.git 'refs/tags/v*:refs/tags/v*'
	cd ${GLUON_BUILD_DIR} && git fetch --tags origin ${GLUON_GIT_REF}
	cd ${GLUON_BUILD_DIR} && git reset --hard FETCH_HEAD
	cd ${GLUON_BUILD_DIR} && git clean -fd

gluon-prepare: gluon-update
	make gluon-patch
	ln -sfT .. ${GLUON_BUILD_DIR}/site
	${GLUON_MAKE} update

gluon-patch:
	scripts/apply_patches.sh ${GLUON_BUILD_DIR} ${PATCH_DIR}

gluon-clean:
	rm -rf ${GLUON_BUILD_DIR}

output-clean:
	mkdir -p output/
	rm -rf output/*

clean: gluon-clean output-clean

update-targets: gluon-update gluon-patch
	ls -1 ${GLUON_BUILD_DIR}/targets/ | grep -v "\.inc" | grep -v "\.mk" | grep -v '^generic$$' > targets
	git diff targets
