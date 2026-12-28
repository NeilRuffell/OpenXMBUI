PREFIX ?= $(HOME)/.local
CACHE_DIR ?= .cache
IMPORT_DIR := .godot
ROOTFS ?= $(CACHE_DIR)/rootfs
OGUI_VERSION ?= $(shell grep 'core = ' core/global/version.tres | cut -d '"' -f2)
GODOT ?= godot
GODOT_VERSION ?= $(shell $(GODOT) --version | grep -o '[0-9].*[0-9]\.' | sed 's/.$$//')
GODOT_RELEASE ?= $(shell $(GODOT) --version | grep -oP '^[0-9].*?[a-z]\.' | grep -oP '[a-z]+')
GODOT_REVISION := $(GODOT_VERSION).$(GODOT_RELEASE)
GAMESCOPE ?= gamescope
GAMESCOPE_CMD ?= $(GAMESCOPE) --force-composition -e --xwayland-count 2 --
BUILD_TYPE ?= release
HOST_ARCH := $(shell uname -m)
TARGET_ARCH ?= $(HOST_ARCH)

ifeq ($(TARGET_ARCH),x86_64)
	EXPORT_ARCH = x86_64
else ifeq ($(TARGET_ARCH),aarch64)
	EXPORT_ARCH = arm64
endif

EXPORT_TEMPLATE ?= $(HOME)/.local/share/godot/export_templates/$(GODOT_REVISION)/linux_$(BUILD_TYPE).$(EXPORT_ARCH)
#EXPORT_TEMPLATE_URL ?= https://downloads.tuxfamily.org/godotengine/$(GODOT_VERSION)/Godot_v$(GODOT_VERSION)-$(GODOT_RELEASE)_export_templates.tpz
EXPORT_TEMPLATE_URL ?= https://github.com/godotengine/godot/releases/download/$(GODOT_VERSION)-$(GODOT_RELEASE)/Godot_v$(GODOT_VERSION)-$(GODOT_RELEASE)_export_templates.tpz

ALL_EXTENSIONS := ./addons/core/bin/libopengamepadui-core.linux.template_$(BUILD_TYPE).$(TARGET_ARCH).so
ALL_EXTENSION_FILES := $(shell find ./extensions/ -regex  '.*\(\.rs|\.toml\|\.lock\)$$')
ALL_GDSCRIPT := $(shell find ./ -name '*.gd')
ALL_SCENES := $(shell find ./ -name '*.tscn')
ALL_RESOURCES := $(shell find ./ -regex  '.*\(\.tres\|\.svg\|\.png\)$$')
PROJECT_FILES := $(ALL_EXTENSIONS) $(ALL_GDSCRIPT) $(ALL_SCENES) $(ALL_RESOURCES)

# Docker image variables
IMAGE_NAME ?= ghcr.io/shadowblip/opengamepadui-builder
IMAGE_TAG ?= latest

# Remote debugging variables 
SSH_USER ?= deck
SSH_HOST ?= 192.168.0.65
SSH_MOUNT_PATH ?= /tmp/remote
SSH_DATA_PATH ?= /home/$(SSH_USER)/Projects

# systemd-sysext variables 
SYSEXT_ID ?= steamos
SYSEXT_VERSION_ID ?= 3.6.3
SYSEXT_LIBIIO_VERSION ?= 0.26-5
SYSEXT_LIBSERIALPORT_VERSION ?= 0.1.2-1

# Include any user defined settings
-include settings.mk

##@ General

# The help target prints out all targets with their descriptions organized
# beneath their categories. The categories are represented by '##@' and the
# target descriptions by '##'. The awk commands is responsible for reading the
# entire set of makefiles included in this invocation, looking for lines of the
# file as xyz: ## something, and then pretty-format the target and help. Then,
# if there's a line with ##@ something, that gets pretty-printed as a category.
# More info on the usage of ANSI control characters for terminal formatting:
# https://en.wikipedia.org/wiki/ANSI_escape_code#SGR_parameters
# More info on the awk command:
# http://linuxcommand.org/lc3_adv_awk.php

.PHONY: help
help: ## Display this help.
	@echo "Godot Version: '$(GODOT_VERSION)'"
	@awk 'BEGIN {FS = ":.*##"; printf "\nUsage:\n  make \033[36m<target>\033[0m\n"} /^[a-zA-Z_0-9-]+:.*?##/ { printf "  \033[36m%-15s\033[0m %s\n", $$1, $$2 } /^##@/ { printf "\n\033[1m%s\033[0m\n", substr($$0, 5) } ' $(MAKEFILE_LIST)

.PHONY: install 
install: rootfs ## Install OpenXMBUI (default: ~/.local)
	cd $(ROOTFS) && make install PREFIX=$(PREFIX)

.PHONY: uninstall
uninstall: ## Uninstall OpenXMBUI
	cd $(ROOTFS) && make uninstall PREFIX=$(PREFIX)

##@ Systemd Extension

.PHONY: enable-ext
enable-ext: ## Enable systemd extensions
	mkdir -p $(HOME)/.var/lib/extensions
	sudo ln -s $(HOME)/.var/lib/extensions /var/lib/extensions
	sudo systemctl enable systemd-sysext
	sudo systemctl start systemd-sysext
	systemd-sysext status

.PHONY: disable-ext
disable-ext: ## Disable systemd extensions
	sudo systemctl stop systemd-sysext
	sudo systemctl disable systemd-sysext

.PHONY: install-ext
install-ext: systemd-sysext ## Install OpenXMBUI as a systemd extension
	cp dist/openxmbui-$(TARGET_ARCH).raw $(HOME)/.var/lib/extensions
	sudo systemd-sysext refresh
	systemd-sysext status

.PHONY: uninstall-ext
uninstall-ext: ## Uninstall the OpenXMBUI systemd extension
	rm -f $(HOME)/.var/lib/extensions/openxmbui-$(TARGET_ARCH).raw
	sudo systemd-sysext refresh
	systemd-sysext status

##@ Development

.PHONY: test
test: $(IMPORT_DIR) ## Run all unit tests without access to the desktop, controllers or services
	core/systems/testing/run_isolated.sh $(GODOT) \
		--path $(PWD) --headless \
		--script res://addons/gut/gut_cmdln.gd $(GODOT_ARGS)

.PHONY: build
build: build/openxmbui.$(TARGET_ARCH) ## Build and export the project
build/openxmbui.$(TARGET_ARCH): $(IMPORT_DIR) $(PROJECT_FILES) $(EXPORT_TEMPLATE)
	@echo "Building OpenXMBUI v$(OGUI_VERSION)"
	mkdir -p build
	$(GODOT) -v --headless --export-$(BUILD_TYPE) "Linux/X11 $(TARGET_ARCH)"

.PHONY: import
import: $(IMPORT_DIR) ## Import project assets
$(IMPORT_DIR): $(ALL_EXTENSIONS)
	@echo "Importing project assets. This will take some time..."
	command -v $(GODOT) > /dev/null 2>&1
	$(GODOT) --headless --import > /dev/null 2>&1 || echo "Finished"
	touch $(IMPORT_DIR)

.PHONY: force-import
force-import: $(ALL_EXTENSIONS)
	@echo "Force importing project assets. This will take some time..."
	command -v $(GODOT) > /dev/null 2>&1
	$(GODOT) --headless --import > /dev/null 2>&1 || echo "Finished"
	$(GODOT) --headless --import > /dev/null 2>&1 || echo "Finished"

.PHONY: extensions
extensions: $(ALL_EXTENSIONS) ## Build engine extensions
$(ALL_EXTENSIONS) &: $(ALL_EXTENSION_FILES)
	@echo "Building engine extensions..."
	cd ./extensions && $(MAKE) build TARGET_ARCH="$(TARGET_ARCH)-unknown-linux-gnu"

.PHONY: edit
edit: $(IMPORT_DIR) ## Open the project in the Godot editor
	$(GODOT) --editor .

.PHONY: purge 
purge: clean ## Remove all build artifacts including engine extensions
	rm -rf $(ROOTFS)
	cd ./extensions && $(MAKE) clean

.PHONY: clean
clean: ## Remove Godot build artifacts
	rm -rf build
	rm -rf $(CACHE_DIR)
	rm -rf dist
	rm -rf $(IMPORT_DIR)

.PHONY: run run-force
run: build/openxmbui.$(TARGET_ARCH) run-force ## Run the project in gamescope
run-force:
	$(GAMESCOPE) --force-composition -w 1920 -h 1080 -f \
		--xwayland-count 2 -- ./build/openxmbui.$(TARGET_ARCH)

$(EXPORT_TEMPLATE):
	mkdir -p $(HOME)/.local/share/godot/export_templates
	@echo "Downloading export templates"
	wget $(EXPORT_TEMPLATE_URL) -O $(HOME)/.local/share/godot/export_templates/templates.zip
	@echo "Extracting export templates"
	unzip $(HOME)/.local/share/godot/export_templates/templates.zip -d $(HOME)/.local/share/godot/export_templates/
	rm $(HOME)/.local/share/godot/export_templates/templates.zip
	mv $(HOME)/.local/share/godot/export_templates/templates $(@D)

UI ?= xmb
.PHONY: dev
dev: $(IMPORT_DIR) ## Run the project in gamescope without exporting it (UI=<shell>)
	$(GAMESCOPE) --force-composition -w 1920 -h 1080 --xwayland-count 2 -- \
		$(GODOT) --path $(PWD) --shell $(UI)

.PHONY: debug 
debug: $(IMPORT_DIR) ## Run the project in debug mode in gamescope
	$(GAMESCOPE) --force-composition -e --xwayland-count 2 --expose-wayland -- \
		$(GODOT) --path $(PWD) --remote-debug tcp://127.0.0.1:6007 \
		--position 320,140 res://entrypoint.tscn

.PHONY: debug-overlay
debug-overlay: $(IMPORT_DIR) ## Run the project in debug mode in gamescope with --overlay-mode
	$(GAMESCOPE) --force-composition --xwayland-count 2 -- \
		$(GODOT) --path $(PWD) --remote-debug tcp://127.0.0.1:6007 \
		--position 320,140 res://entrypoint.tscn --overlay-mode -- steam -gamepadui -steamos3 -steampal -steamdeck

.PHONY: docs
docs: docs/api/classes/.generated ## Generate class reference docs
docs/api/classes/.generated: $(IMPORT_DIR) $(ALL_GDSCRIPT)
	rm -rf $(CACHE_DIR)/docs/api/classes
	mkdir -p $(CACHE_DIR)/docs/api/classes
	@echo "Generating GDExtension class references"
	$(GODOT) \
		--editor \
		--quit \
		--doctool $(CACHE_DIR)/docs/api/classes \
		--no-docbase \
		--gdextension-docs
	mv $(CACHE_DIR)/docs/api/classes/doc_classes/*.xml $(CACHE_DIR)/docs/api/classes
	rmdir $(CACHE_DIR)/docs/api/classes/doc_classes
	@echo "Generating GDScript class references"
	$(GODOT) \
		--editor \
		--path $(PWD) \
		--quit \
		--doctool $(CACHE_DIR)/docs/api/classes \
		--no-docbase \
		--gdscript-docs .
	@echo "Removing non-class documentation"
	rm $(CACHE_DIR)/docs/api/classes/entrypoint.gd.xml
	rm -rf $(CACHE_DIR)/docs/api/classes/core--*
	rm -rf $(CACHE_DIR)/docs/api/classes/addons--*
	rm -rf $(CACHE_DIR)/docs/api/classes/plugins--*
	$(MAKE) docgen

docgen:
	rm -f ./docs/class-reference/*.md
	cd ./extensions && \
		cargo run --bin docgen -- ../$(CACHE_DIR)/docs/api/classes ../docs/class-reference

.PHONY: inspect
inspect: $(IMPORT_DIR) ## Launch Gamescope inspector
	$(GODOT) --path $(PWD) res://core/ui/menu/debug/gamescope_inspector.tscn


##@ Remote Debugging

.PHONY: deploy
deploy: dist-archive ## Build and deploy to a remote device
	scp dist/openxmbui-$(TARGET_ARCH).tar.gz $(SSH_USER)@$(SSH_HOST):$(SSH_DATA_PATH)
	ssh -t $(SSH_USER)@$(SSH_HOST) tar xvfz "$(SSH_DATA_PATH)/openxmbui-$(TARGET_ARCH).tar.gz"


.PHONY: deploy-ext
deploy-ext: dist-ext ## Build and deploy systemd extension to remote device
	ssh $(SSH_USER)@$(SSH_HOST) mkdir -p .var/lib/extensions .config/systemd/user .local/bin
	scp dist/openxmbui-$(TARGET_ARCH).raw $(SSH_USER)@$(SSH_HOST):~/.var/lib/extensions
	scp rootfs/usr/lib/systemd/user/openxmbui-sysext-updater.service $(SSH_USER)@$(SSH_HOST):~/.config/systemd/user
	scp rootfs/usr/share/openxmbui/scripts/update_systemd_ext.sh $(SSH_USER)@$(SSH_HOST):~/.local/bin/openxmbui-update-systemd-ext.sh
	ssh -t $(SSH_USER)@$(SSH_HOST) systemctl --user enable --now openxmbui-sysext-updater || echo "WARN: failed to restart sysext updater"
	sleep 3
	ssh -t $(SSH_USER)@$(SSH_HOST) sudo systemd-sysext refresh
	ssh $(SSH_USER)@$(SSH_HOST) systemd-sysext status


.PHONY: enable-debug
enable-debug: ## Set OpenXMBUI command to use remote debug on target device
	ssh $(SSH_USER)@$(SSH_HOST) mkdir -p .config/environment.d
	echo 'CLIENTCMD="openxmbui --remote-debug tcp://127.0.0.1:6007"' | \
		ssh $(SSH_USER)@$(SSH_HOST) bash -c \
		'cat > .config/environment.d/openxmbui-session.conf'


.PHONY: tunnel
tunnel: ## Create an SSH tunnel to allow remote debugging
	ssh $(SSH_USER)@$(SSH_HOST) -N -f -R 6007:localhost:6007


##@ Distribution

.PHONY: rootfs
rootfs: build/openxmbui.$(TARGET_ARCH)
	rm -rf $(ROOTFS)
	mkdir -p $(ROOTFS)
	cp -r rootfs/* $(ROOTFS)
	mkdir -p $(ROOTFS)/usr/share/openxmbui
	cp -r build/*.$(TARGET_ARCH).so $(ROOTFS)/usr/share/openxmbui
	cp -r build/openxmbui.$(TARGET_ARCH) $(ROOTFS)/usr/share/openxmbui
	cp -r build/openxmbui.pck $(ROOTFS)/usr/share/openxmbui
	cd ./extensions/target/$(TARGET_ARCH)-unknown-linux-gnu/release && \
		cp reaper controller-broker steam-session gamescope-compat $(abspath $(ROOTFS))/usr/share/openxmbui
	touch $(ROOTFS)/.gdignore


.PHONY: dist
dist: dist/openxmbui-$(TARGET_ARCH).tar.gz dist/openxmbui-$(TARGET_ARCH).raw dist/openxmbui-$(OGUI_VERSION)-1.$(TARGET_ARCH).rpm ## Create all redistributable versions of the project
	cd dist && sha256sum openxmbui-$(OGUI_VERSION)-1.$(TARGET_ARCH).rpm > openxmbui-$(OGUI_VERSION)-1.$(TARGET_ARCH).rpm.sha256.txt
	cd dist && sha256sum openxmbui-$(TARGET_ARCH).tar.gz > openxmbui-$(TARGET_ARCH).tar.gz.sha256.txt
	cd dist && sha256sum openxmbui-$(TARGET_ARCH).raw > openxmbui-$(TARGET_ARCH).raw.sha256.txt

.PHONY: dist-rpm
dist-rpm: dist/openxmbui-$(OGUI_VERSION)-1.$(TARGET_ARCH).rpm ## Create a redistributable RPM
dist/openxmbui-$(OGUI_VERSION)-1.$(TARGET_ARCH).rpm: dist/openxmbui-$(TARGET_ARCH).tar.gz
	@echo "Building redistributable RPM package"
	mkdir -p dist $(HOME)/rpmbuild/SOURCES
	cp dist/openxmbui-$(TARGET_ARCH).tar.gz $(HOME)/rpmbuild/SOURCES
	rpmbuild -bb --target=$(TARGET_ARCH) package/rpm/openxmbui.spec
	cp $(HOME)/rpmbuild/RPMS/$(TARGET_ARCH)/openxmbui-$(OGUI_VERSION)-1.$(TARGET_ARCH).rpm dist

.PHONY: dist-archive
dist-archive: dist/openxmbui-$(TARGET_ARCH).tar.gz ## Create a redistributable tar.gz of the project
dist/openxmbui-$(TARGET_ARCH).tar.gz: rootfs
	@echo "Building redistributable tar.gz archive"
	mkdir -p dist
	mv $(ROOTFS) $(CACHE_DIR)/openxmbui
	cd $(CACHE_DIR) && tar cvfz openxmbui-$(TARGET_ARCH).tar.gz openxmbui
	mv $(CACHE_DIR)/openxmbui-$(TARGET_ARCH).tar.gz dist
	mv $(CACHE_DIR)/openxmbui $(ROOTFS)


.PHONY: dist-nix
dist-nix: dist/openxmbui.nix ## Create a nix package
dist/openxmbui.nix: $(IMPORT_DIR) $(PROJECT_FILES)
	@echo "Building nix package"
	mkdir -p dist
	nix build --impure \
		--expr 'with import (builtins.getFlake "gitlab:shadowapex/os-flake?ref=main").inputs.nixpkgs {}; callPackage ./package/nix/package.nix {}'
	echo $$(file result | cut -d' ' -f5) > $@
	@rm result
	@echo "Built OpenXMBUI package: $$(cat ./dist/openxmbui.nix)"


# https://blogs.igalia.com/berto/2022/09/13/adding-software-to-the-steam-deck-with-systemd-sysext/
.PHONY: dist-ext
dist-ext: dist/openxmbui-$(TARGET_ARCH).raw ## Create a systemd-sysext extension archive
dist/openxmbui-$(TARGET_ARCH).raw: dist/openxmbui-$(TARGET_ARCH).tar.gz $(CACHE_DIR)/gamescope-session.tar.gz $(CACHE_DIR)/powerstation-$(TARGET_ARCH).tar.gz $(CACHE_DIR)/inputplumber-$(TARGET_ARCH).tar.gz
	@echo "Building redistributable systemd extension"
	mkdir -p dist
	rm -rf dist/openxmbui-$(TARGET_ARCH).raw $(CACHE_DIR)/openxmbui-$(TARGET_ARCH).raw
	cp dist/openxmbui-$(TARGET_ARCH).tar.gz $(CACHE_DIR)
	cd $(CACHE_DIR) && tar xvfz openxmbui-$(TARGET_ARCH).tar.gz openxmbui/usr
	mkdir -p $(CACHE_DIR)/openxmbui/usr/lib/extension-release.d
	echo ID=$(SYSEXT_ID) > $(CACHE_DIR)/openxmbui/usr/lib/extension-release.d/extension-release.openxmbui
	echo VERSION_ID=$(SYSEXT_VERSION_ID) >> $(CACHE_DIR)/openxmbui/usr/lib/extension-release.d/extension-release.openxmbui

	@# Copy gamescope-session into the extension
	cd $(CACHE_DIR) && tar xvfz gamescope-session.tar.gz
	cp -r $(CACHE_DIR)/gamescope-session-main/usr/* $(CACHE_DIR)/openxmbui/usr

	@# Copy powerstation into the extension
	cd $(CACHE_DIR) && tar xvfz powerstation-$(TARGET_ARCH).tar.gz
	cp -r $(CACHE_DIR)/powerstation/usr/* $(CACHE_DIR)/openxmbui/usr

	@# Copy inputplumber into the extension
	cd $(CACHE_DIR) && tar xvfz inputplumber-$(TARGET_ARCH).tar.gz
	cp -r $(CACHE_DIR)/inputplumber/usr/* $(CACHE_DIR)/openxmbui/usr

	@# Install libserialport for inputplumber in the extension for libiio compatibility in SteamOS
	cp -r $(CACHE_DIR)/libserialport/usr/lib/libserialport* $(CACHE_DIR)/openxmbui/usr/lib
	
	@# Install libiio for inputplumber in the extension for SteamOS compatibility
	cp -r $(CACHE_DIR)/libiio/usr/lib/libiio* $(CACHE_DIR)/openxmbui/usr/lib

	@# Build the extension archive
	cd $(CACHE_DIR) && mksquashfs openxmbui openxmbui-$(TARGET_ARCH).raw
	rm -rf $(CACHE_DIR)/openxmbui $(CACHE_DIR)/gamescope-session-main
	mv $(CACHE_DIR)/openxmbui-$(TARGET_ARCH).raw $@


$(CACHE_DIR)/gamescope-session.tar.gz:
	wget -O $@ https://github.com/OpenGamingCollective/gamescope-session/archive/refs/heads/main.tar.gz


$(CACHE_DIR)/powerstation-$(TARGET_ARCH).tar.gz:
	export PS_VERSION=$$(curl -s https://api.github.com/repos/ShadowBlip/PowerStation/releases/latest | jq -r '.name') && \
		wget -O $@ https://github.com/ShadowBlip/PowerStation/releases/download/$${PS_VERSION}/powerstation-$(TARGET_ARCH).tar.gz


$(CACHE_DIR)/inputplumber-$(TARGET_ARCH).tar.gz: $(CACHE_DIR)/libiio $(CACHE_DIR)/libserialport
	export IP_VERSION=$$(curl -s https://api.github.com/repos/ShadowBlip/InputPlumber/releases/latest | jq -r '.name') && \
		wget -O $@ https://github.com/ShadowBlip/InputPlumber/releases/download/$${IP_VERSION}/inputplumber-$(TARGET_ARCH).tar.gz


ifeq ($(TARGET_ARCH),x86_64)
LIBIIO_URL ?= https://mirror.rackspace.com/archlinux/extra/os/$(TARGET_ARCH)/libiio-$(SYSEXT_LIBIIO_VERSION)-$(TARGET_ARCH).pkg.tar.zst
else ifeq ($(TARGET_ARCH),aarch64)
LIBIIO_URL ?= http://mirror.archlinuxarm.org/$(TARGET_ARCH)/extra/libiio-$(SYSEXT_LIBIIO_VERSION)-$(TARGET_ARCH).pkg.tar.xz
endif
$(CACHE_DIR)/libiio:
	rm -rf $(CACHE_DIR)/libiio*
ifeq ($(TARGET_ARCH),x86_64)
	wget $(LIBIIO_URL) \
		-O $(CACHE_DIR)/libiio.tar.zst
	zstd -d $(CACHE_DIR)/libiio.tar.zst
else ifeq ($(TARGET_ARCH),aarch64)
	wget $(LIBIIO_URL) \
		-O $(CACHE_DIR)/libiio.tar.xz
	xz -d $(CACHE_DIR)/libiio.tar.xz
endif
	mkdir -p $(CACHE_DIR)/libiio
	tar xvf $(CACHE_DIR)/libiio.tar -C $(CACHE_DIR)/libiio


ifeq ($(TARGET_ARCH),x86_64)
LIBSERIALPORT_URL ?= https://mirror.rackspace.com/archlinux/extra/os/$(TARGET_ARCH)/libserialport-$(SYSEXT_LIBSERIALPORT_VERSION)-$(TARGET_ARCH).pkg.tar.zst
else ifeq ($(TARGET_ARCH),aarch64)
LIBSERIALPORT_URL ?= http://mirror.archlinuxarm.org/$(TARGET_ARCH)/extra/libserialport-$(SYSEXT_LIBSERIALPORT_VERSION)-$(TARGET_ARCH).pkg.tar.xz
endif
$(CACHE_DIR)/libserialport:
	rm -rf $(CACHE_DIR)/libserialport*
ifeq ($(TARGET_ARCH),x86_64)
	wget $(LIBSERIALPORT_URL) \
	  -O $(CACHE_DIR)/libserialport.tar.zst
	zstd -d $(CACHE_DIR)/libserialport.tar.zst
else ifeq ($(TARGET_ARCH),aarch64)
	wget $(LIBSERIALPORT_URL) \
	  -O $(CACHE_DIR)/libserialport.tar.xz
	xz -d $(CACHE_DIR)/libserialport.tar.xz
endif
	mkdir -p $(CACHE_DIR)/libserialport
	tar xvf $(CACHE_DIR)/libserialport.tar -C $(CACHE_DIR)/libserialport

.PHONY: update-pkgbuild-hash
update-pkgbuild-hash: dist/openxmbui-$(TARGET_ARCH).tar.gz ## Update the PKGBUILD hash
	sed -i "s#^sha256sums_$(TARGET_ARCH)=.*#sha256sums_$(TARGET_ARCH)=('$$(cat dist/openxmbui-$(TARGET_ARCH).tar.gz.sha256.txt | cut -d' ' -f1)')#g" \
		package/archlinux/PKGBUILD

# Refer to .releaserc.yaml for release configuration
.PHONY: release 
release: ## Publish a release with semantic release 
	npx semantic-release

# E.g. make in-docker TARGET=build
.PHONY: in-docker
in-docker:
	@# Run the given make target inside Docker
	docker run --rm \
		-v $(PWD):/src \
		--workdir /src \
		-e HOME=/home/build \
		-e PWD=/src \
		-e TARGET_ARCH="$(TARGET_ARCH)" \
		-e PKG_CONFIG_SYSROOT_DIR="/usr/$(TARGET_ARCH)-linux-gnu" \
		--user $(shell id -u):$(shell id -g) \
		$(IMAGE_NAME):$(IMAGE_TAG) \
		make GODOT=/usr/bin/godot $(TARGET)

.PHONY: docker-builder
docker-builder:
	@# Pull any existing image to cache it
	docker pull $(IMAGE_NAME):$(IMAGE_TAG) || echo "No remote image to pull"
	@# Build the Docker image that will build the project
	docker build -t $(IMAGE_NAME):$(IMAGE_TAG) -f docker/Dockerfile ./docker

.PHONY: docker-builder-push
docker-builder-push: docker-builder
	docker push $(IMAGE_NAME):$(IMAGE_TAG)
