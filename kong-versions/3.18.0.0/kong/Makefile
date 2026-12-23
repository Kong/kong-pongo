OS := $(shell uname | awk '{print tolower($$0)}')
MACHINE := $(shell uname -m)

BAZEL_REMOTE_CACHE_OPT := $(if $(BAZEL_REMOTE_CACHE),--remote_cache=$(BAZEL_REMOTE_CACHE))
KONG_ROCKS_SERVER ?= https://kong.github.io/kongrocks-dev/rocks/
LUAROCKS_SERVER_OPTS ?= --server $(KONG_ROCKS_SERVER)
LUAROCKS_BUILD_OPTS ?= OPENSSL_DIR=$(OPENSSL_DIR) YAML_DIR=$(YAML_DIR) AVRO_INCDIR=$(AVRO_INCDIR) AVRO_LIBDIR=$(AVRO_LIBDIR)
LUAROCKS_OPTS ?= $(LUAROCKS_BUILD_OPTS)
# Pin dkjson from Kong's mirror because LuaRocks 3.12.2 can crash
# when it fetches newer dkjson from luarocks.org.
DEV_ROCK_PREREQ_OPTS = --only-server $(KONG_ROCKS_SERVER) $(LUAROCKS_BUILD_OPTS)
DEV_ROCK_PREREQS = "dkjson 2.1"
DEV_ROCKS = "busted 2.3.0" "busted-hjtest 0.0.5" "luacheck 1.2.0" "lua-llthreads2 0.1.6" "ldoc 1.5.0" "luacov 0.17.0" "cluacov 1.0.0" "lua-reqwest 0.1.5"
WIN_SCRIPTS = "bin/busted" "bin/kong" "bin/kong-health"
BUSTED_ARGS ?= -v
TEST_CMD ?= bin/busted $(BUSTED_ARGS)
PYTHON ?= python3
TEST_PYTHON_REQUIREMENTS_FILE = "spec-ee/fixtures/mcp/requirements.txt"

BUILD_NAME ?= kong-dev
BAZEL_ARGS ?= --verbose_failures --action_env=BUILD_NAME=$(BUILD_NAME) --//:skip_webui=true $(BAZEL_REMOTE_CACHE_OPT) --remote_upload_local_results=false

ifeq ($(OS), darwin)
HOMEBREW_DIR ?= /opt/homebrew
OPENSSL_DIR ?= $(shell brew --prefix)/opt/openssl
EXPAT_DIR ?= $(HOMEBREW_DIR)/opt/expat
LIBXML2_DIR ?= $(HOMEBREW_DIR)/opt/libxml2
GRPCURL_OS ?= osx
YAML_DIR ?= $(shell brew --prefix)/opt/libyaml
AVRO_LIBDIR ?= $(shell brew --prefix)/opt/avro/lib
AVRO_INCDIR ?= $(shell brew --prefix)/opt/avro/include
else
LIBRARY_PREFIX ?= /usr
OPENSSL_DIR ?= $(LIBRARY_PREFIX)
EXPAT_DIR ?= $(LIBRARY_PREFIX)
LIBXML2_DIR ?= $(LIBRARY_PREFIX)
GRPCURL_OS ?= $(OS)
YAML_DIR ?= /usr
AVRO_LIBDIR ?= /usr/local/kong/lib
AVRO_INCDIR ?= /usr/local/kong/include/avro
endif

ifeq ($(MACHINE), aarch64)
GRPCURL_MACHINE ?= arm64
H2CLIENT_MACHINE ?= arm64
else
GRPCURL_MACHINE ?= $(MACHINE)
H2CLIENT_MACHINE ?= $(MACHINE)
endif

ifeq ($(MACHINE), aarch64)
BAZELISK_MACHINE ?= arm64
else ifeq ($(MACHINE), x86_64)
BAZELISK_MACHINE ?= amd64
else
BAZELISK_MACHINE ?= $(MACHINE)
endif

# ast-grep release assets use Rust target names. macOS reports arm64.
ifeq ($(MACHINE), arm64)
AST_GREP_MACHINE ?= aarch64
else
AST_GREP_MACHINE ?= $(MACHINE)
endif
ifeq ($(OS), darwin)
AST_GREP_PLATFORM ?= $(AST_GREP_MACHINE)-apple-darwin
else
AST_GREP_PLATFORM ?= $(AST_GREP_MACHINE)-unknown-linux-gnu
endif

.PHONY: install dev \
	sca test test-integration test-plugins test-all \
	pdk-phase-check functional-tests \
	fix-windows release test-logs bin/ast-grep

ROOT_DIR:=$(shell dirname $(realpath $(lastword $(MAKEFILE_LIST))))
KONG_SOURCE_LOCATION ?= $(ROOT_DIR)
GRPCURL_VERSION ?= 1.9.3
BAZLISK_VERSION ?= 1.30.0
H2CLIENT_VERSION ?= 0.4.5
# The ast-grep workflow (.github/workflows/ast-grep.yml) installs ast-grep
# with this target, so local runs and CI use the same version.
AST_GREP_VERSION := 0.51.3
AST_GREP_SHA256_x86_64-unknown-linux-gnu := 22803eb0c5bf83164fb7fd76d4721d355ecf0c8466ef47342c1ec7d80897ca47
AST_GREP_SHA256_aarch64-unknown-linux-gnu := 5b44fd68e78744934b359b07badce347d4197ed50b341d50f1f99d056ecedb08
AST_GREP_SHA256_x86_64-apple-darwin := af04ed50179e51316a0139b8bb39502a3841d6c8e9fd9a4bac40987a8c7c3acd
AST_GREP_SHA256_aarch64-apple-darwin := 7954eab1e2803d1485f263377be7f359db6d3915312b5d773cd575eb009330b1
AST_GREP_SHA256 := $(AST_GREP_SHA256_$(AST_GREP_PLATFORM))
BAZEL := $(shell command -v bazel 2> /dev/null)
VENV = /dev/null # backward compatibility when no venv is built

PACKAGE_TYPE ?= deb

bin/bazel:
	@curl -s -S -L \
		https://github.com/bazelbuild/bazelisk/releases/download/v$(BAZLISK_VERSION)/bazelisk-$(OS)-$(BAZELISK_MACHINE) -o bin/bazel
	@chmod +x bin/bazel

bin/grpcurl:
	@curl -s -S -L \
		https://github.com/fullstorydev/grpcurl/releases/download/v$(GRPCURL_VERSION)/grpcurl_$(GRPCURL_VERSION)_$(GRPCURL_OS)_$(GRPCURL_MACHINE).tar.gz | tar xz -C bin;
	@$(RM) bin/LICENSE

bin/h2client:
	@curl -s -S -L \
		https://github.com/Kong/h2client/releases/download/v$(H2CLIENT_VERSION)/h2client_$(H2CLIENT_VERSION)_$(OS)_$(H2CLIENT_MACHINE).tar.gz | tar xz -C bin;
	@$(RM) bin/README.md

# Phony, so that a change to AST_GREP_VERSION replaces an old binary. The
# recipe skips the download when the installed version already matches.
bin/ast-grep:
	@if [ "$$($(KONG_SOURCE_LOCATION)/bin/ast-grep --version 2>/dev/null)" = "ast-grep $(AST_GREP_VERSION)" ]; then \
		exit 0; \
	fi; \
	if [ -z "$(AST_GREP_SHA256)" ]; then \
		echo "ast-grep: no pinned checksum for platform $(AST_GREP_PLATFORM)" >&2; \
		exit 1; \
	fi; \
	echo "Installing ast-grep $(AST_GREP_VERSION) to bin/ast-grep"; \
	if command -v sha256sum >/dev/null; then sha256="sha256sum"; else sha256="shasum -a 256"; fi; \
	tmp=$$(mktemp -d); \
	curl -fsSL -o $$tmp/ast-grep.zip \
		https://github.com/ast-grep/ast-grep/releases/download/$(AST_GREP_VERSION)/app-$(AST_GREP_PLATFORM).zip && \
	[ "$$($$sha256 $$tmp/ast-grep.zip | cut -d ' ' -f 1)" = "$(AST_GREP_SHA256)" ] && \
	unzip -q -o $$tmp/ast-grep.zip ast-grep -d $(KONG_SOURCE_LOCATION)/bin; \
	status=$$?; \
	rm -rf $$tmp; \
	if [ $$status -ne 0 ]; then echo "ast-grep: download or checksum check failed" >&2; fi; \
	exit $$status

install-rust-toolchain:
	@if command -v cargo; then \
		echo "Rust is already installed in the local directory, skipping"; \
	else \
		echo "Installing Rust..."; \
		curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y --no-modify-path; \
		. $$HOME/.cargo/env; \
		rustup toolchain install stable; \
		rustup default stable; \
	fi

check-bazel: bin/bazel
ifndef BAZEL
	$(eval BAZEL := bin/bazel)
endif

build-cache: check-bazel
	$(BAZEL) build //build:cacheable-targets $(BAZEL_REMOTE_CACHE_OPT)

build-kong: check-bazel
	$(BAZEL) build //build:kong $(BAZEL_ARGS)

build-venv: check-bazel
	$(eval VENV := bazel-bin/build/$(BUILD_NAME)-venv.sh)

	@if [ ! -e bazel-bin/build/$(BUILD_NAME)-venv.sh ]; then \
		$(BAZEL) build //build:venv $(BAZEL_ARGS); \
	fi

build-openresty: check-bazel

	@if [ ! -e bazel-bin/build/$(BUILD_NAME)/openresty ]; then \
		$(BAZEL) build //build:install-openresty --verbose_failures --action_env=BUILD_NAME=$(BUILD_NAME); \
	else \
		$(BAZEL) build //build:dev-make-openresty --verbose_failures --action_env=BUILD_NAME=$(BUILD_NAME); \
	fi

build-static-assets: check-bazel
	$(BAZEL) build //build:install-static-assets --verbose_failures --action_env=BUILD_NAME=$(BUILD_NAME)

install-dev-rocks: build-venv
	@. $(VENV) ;\
	export PATH=$$PATH:$$HOME/.cargo/bin; \
	for rock in $(DEV_ROCK_PREREQS) ; do \
	  if luarocks list --porcelain $$rock | grep -q "installed" ; then \
		echo $$rock already installed, skipping ; \
	  else \
		echo $$rock not found, installing via Kong rocks mirror... ; \
		LIBRARY_PREFIX=$$(pwd)/bazel-bin/build/$(BUILD_NAME)/kong ; \
		luarocks install $$rock $(DEV_ROCK_PREREQ_OPTS) || exit 1; \
	  fi \
	done; \
	for rock in $(DEV_ROCKS) ; do \
	  if luarocks list --porcelain $$rock | grep -q "installed" ; then \
		echo $$rock already installed, skipping ; \
	  else \
		echo $$rock not found, installing via luarocks... ; \
		LIBRARY_PREFIX=$$(pwd)/bazel-bin/build/$(BUILD_NAME)/kong ; \
		luarocks install $$rock $(LUAROCKS_SERVER_OPTS) $(LUAROCKS_OPTS) || exit 1; \
	  fi \
	done;

install-test-python-packages: build-venv
	@. $(VENV) ;\
	$(PYTHON) -m pip --version || { \
	  echo "Python pip is not installed, install it first"; \
	  bash ./scripts/install-pip.sh; \
	}; \
	for file in $(TEST_PYTHON_REQUIREMENTS_FILE); do \
	  echo "Installing Python package from $$file"; \
	  PIP_BREAK_SYSTEM_PACKAGES=1 $(PYTHON) -m pip install --user -r $$file; \
	done;

dev: install-rust-toolchain build-venv install-dev-rocks install-test-python-packages bin/grpcurl bin/h2client bin/ast-grep

build-release: check-bazel
	$(BAZEL) clean --expunge
	$(BAZEL) build //build:kong --verbose_failures --config release

package/deb: check-bazel build-release
	$(BAZEL) build --config release :kong_deb

package/rpm: check-bazel build-release
	$(BAZEL) build --config release :kong_el8 --action_env=RPM_SIGNING_KEY_FILE --action_env=NFPM_RPM_PASSPHRASE
	$(BAZEL) build --config release :kong_aws2 --action_env=RPM_SIGNING_KEY_FILE --action_env=NFPM_RPM_PASSPHRASE
	$(BAZEL) build --config release :kong_aws2022 --action_env=RPM_SIGNING_KEY_FILE --action_env=NFPM_RPM_PASSPHRASE

functional-tests: dev test

install: dev
	@$(VENV) luarocks make $$(ls kong-[0-9]*.rockspec | head -1)
	@if ls kong-aigw-*.rockspec >/dev/null 2>&1; then $(VENV) luarocks make $$(ls kong-aigw-*.rockspec | head -1); fi

clean: check-bazel
	$(BAZEL) clean
	$(RM) bin/bazel bin/grpcurl bin/h2client bin/ast-grep

expunge: check-bazel
	$(BAZEL) clean --expunge
	$(RM) bin/bazel bin/grpcurl bin/h2client bin/ast-grep

sca: bin/ast-grep
	@!(grep -R -E -I -n -w '#only|#o' spec && echo "#only or #o tag detected") >&2
	@!(grep -R -E -I -n -w '#only|#o' spec-ee && echo "#only or #o tag detected") >&2
	@!(grep -R -E -I -n -- '---\s+ONLY' t && echo "--- ONLY block detected") >&2
	@cd $(KONG_SOURCE_LOCATION) && bin/ast-grep scan
	@$(KONG_SOURCE_LOCATION)/scripts/copyright-header-checker

update-copyright: build-venv
	bash -c 'OPENSSL_DIR=$(OPENSSL_DIR) EXPAT_DIR=$(EXPAT_DIR) $(VENV) luajit $(KONG_SOURCE_LOCATION)/scripts/update-copyright'

trigger-api-tests:
	-docker manifest inspect kong/kong-gateway-internal:${DOCKER_IMAGE_TAG} 2>&1 >/dev/null && \
		curl \
			-X POST \
			-H "Accept: application/vnd.github+json" \
			-H "Authorization: Bearer ${GITHUB_TOKEN}" \
			https://api.github.com/repos/kong/kong-api-tests/dispatches \
			-d '{"event_type":"per-commit-test","client_payload":{"docker_image":"kong/kong-gateway-internal:${DOCKER_IMAGE_TAG}"}' \

test: dev
	@$(VENV) $(TEST_CMD) spec/01-unit

test-integration: dev
	@$(VENV) $(TEST_CMD) spec/02-integration

test-plugins-spec: dev
	@$(VENV) $(TEST_CMD) spec/03-plugins

test-all: dev
	@$(VENV) $(TEST_CMD) spec/

test-ee: dev
	@$(VENV) $(TEST_CMD) spec-ee/01-unit

test-integration-ee: dev
	@$(VENV) $(TEST_CMD) spec-ee/02-integration

test-plugins-spec-ee: dev
	@$(VENV) $(TEST_CMD) spec-ee/03-plugins

test-all-ee: dev
	@$(VENV) $(TEST_CMD) spec-ee/

test-custom: dev
ifndef test_spec
	$(error test_spec variable needs to be set, i.e. make test-custom test_spec=foo/bar/baz_spec.lua)
endif
	@$(VENV) $(TEST_CMD) $(test_spec)

test-logs:
	tail -F servroot/logs/error.log

pdk-phase-checks: dev
	rm -f t/phase_checks.stats
	rm -f t/phase_checks.report
	PDK_PHASE_CHECKS_LUACOV=1 prove -I. t/01*/*/00-phase*.t
	luacov -c t/phase_checks.luacov
	grep "ngx\\." t/phase_checks.report
	grep "check_" t/phase_checks.report

test-plugins-ee:
ifndef EE_PLUGIN
	$(error "Please use make plugins-ee EE_PLUGIN=plugin-name")
endif
	scripts/enterprise_plugin.sh build-deps
	scripts/enterprise_plugin.sh test $(EE_PLUGIN)

fix-windows:
	@for script in $(WIN_SCRIPTS) ; do \
	  echo Converting Windows file $$script ; \
	  mv $$script $$script.win ; \
	  tr -d '\015' <$$script.win >$$script ; \
	  rm $$script.win ; \
	  chmod 0755 $$script ; \
	done;

# the following targets are kept for backwards compatibility
# dev is renamed to dev-legacy
remove:
	$(warning 'remove' target is deprecated, please use `make dev` instead)
	-@luarocks remove kong

dependencies: install-rust-toolchain bin/grpcurl bin/h2client
	$(warning 'dependencies' target is deprecated, this is now not needed when using `make dev`, but are kept for installation that are not built by Bazel)

	export PATH=$$PATH:$$HOME/.cargo/bin; \
	for rock in $(DEV_ROCK_PREREQS) ; do \
	  if luarocks list --porcelain $$rock | grep -q "installed" ; then \
		echo $$rock already installed, skipping ; \
	  else \
		echo $$rock not found, installing via Kong rocks mirror... ; \
		luarocks install $$rock $(DEV_ROCK_PREREQ_OPTS) || exit 1; \
	  fi \
	done; \
	for rock in $(DEV_ROCKS) ; do \
	  if luarocks list --porcelain $$rock | grep -q "installed" ; then \
		echo $$rock already installed, skipping ; \
	  else \
		echo $$rock not found, installing via luarocks... ; \
		luarocks install $$rock $(LUAROCKS_SERVER_OPTS) $(LUAROCKS_OPTS) || exit 1; \
	  fi \
	done;

install-legacy:
	@luarocks make $$(ls kong-[0-9]*.rockspec | head -1) OPENSSL_DIR=$(OPENSSL_DIR) YAML_DIR=$(YAML_DIR) AVRO_INCDIR=$(AVRO_INCDIR) AVRO_LIBDIR=$(AVRO_LIBDIR)
	@if ls kong-aigw-*.rockspec >/dev/null 2>&1; then luarocks make $$(ls kong-aigw-*.rockspec | head -1) OPENSSL_DIR=$(OPENSSL_DIR) YAML_DIR=$(YAML_DIR) AVRO_INCDIR=$(AVRO_INCDIR) AVRO_LIBDIR=$(AVRO_LIBDIR); fi

dev-legacy: remove install-legacy dependencies
