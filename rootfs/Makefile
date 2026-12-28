PREFIX ?= $(HOME)/.local
INSTALL_PREFIX ?= $(PREFIX)
ARCH ?= $(shell uname -m)

##@ General

.PHONY: help
help: ## Display this help.
	@awk 'BEGIN {FS = ":.*##"; printf "\nUsage:\n  make \033[36m<target>\033[0m\n"} /^[a-zA-Z_0-9-]+:.*?##/ { printf "  \033[36m%-15s\033[0m %s\n", $$1, $$2 } /^##@/ { printf "\n\033[1m%s\033[0m\n", substr($$0, 5) } ' $(MAKEFILE_LIST)

.PHONY: install 
install: ## Install OpenXMBUI (default: ~/.local)
	@echo "Using prefix: $(PREFIX)"
	mkdir -p $(PREFIX)/bin
	install -Dm755 usr/bin/openxmbui \
		$(PREFIX)/bin/openxmbui
	mkdir -p $(PREFIX)/share/applications
	install -Dm644 usr/share/applications/io.github.NeilRuffell.OpenXMBUI.desktop \
		$(PREFIX)/share/applications/io.github.NeilRuffell.OpenXMBUI.desktop
	sed -i 's|Exec=openxmbui|Exec=$(INSTALL_PREFIX)/bin/openxmbui|g' \
		$(PREFIX)/share/applications/io.github.NeilRuffell.OpenXMBUI.desktop
	mkdir -p $(PREFIX)/share/icons/hicolor/scalable/apps
	install -Dm644 usr/share/icons/hicolor/scalable/apps/io.github.NeilRuffell.OpenXMBUI.svg \
		$(PREFIX)/share/icons/hicolor/scalable/apps/io.github.NeilRuffell.OpenXMBUI.svg
	mkdir -p $(PREFIX)/share/openxmbui
	install -Dm644 usr/share/openxmbui/*.so \
		$(PREFIX)/share/openxmbui/
	install -Dm755 usr/share/openxmbui/openxmbui.$(ARCH) \
		$(PREFIX)/share/openxmbui/openxmbui.$(ARCH)
	install -Dm644 usr/share/openxmbui/openxmbui.pck \
		$(PREFIX)/share/openxmbui/openxmbui.pck
	install -Dm755 -t $(PREFIX)/share/openxmbui \
		usr/share/openxmbui/reaper \
		usr/share/openxmbui/controller-broker \
		usr/share/openxmbui/steam-session \
		usr/share/openxmbui/gamescope-compat
	setcap 'cap_sys_nice=eip' $(PREFIX)/share/openxmbui/openxmbui.$(ARCH) || true
	mkdir -p $(PREFIX)/share/openxmbui/scripts
	install -Dm755 usr/share/openxmbui/scripts/manage_input \
		$(PREFIX)/share/openxmbui/scripts/manage_input
	install -Dm644 usr/share/polkit-1/actions/io.github.NeilRuffell.OpenXMBUI.manage_input.policy \
		$(PREFIX)/share/polkit-1/actions/io.github.NeilRuffell.OpenXMBUI.manage_input.policy
	install -Dm644 usr/share/polkit-1/actions/io.github.NeilRuffell.OpenXMBUI.nixos_updater.policy \
		$(PREFIX)/share/polkit-1/actions/io.github.NeilRuffell.OpenXMBUI.nixos_updater.policy
	install -Dm644 usr/lib/systemd/user/openxmbui-sysext-updater.service \
		$(PREFIX)/lib/systemd/user/openxmbui-sysext-updater.service
	install -Dm644 usr/lib/systemd/user/openxmbui-overlay-mode.service \
		$(PREFIX)/lib/systemd/user/openxmbui-overlay-mode.service
	install -Dm644 usr/lib/udev/rules.d/70-openxmbui-ayaneo-modules.rules \
		$(PREFIX)/lib/udev/rules.d/70-openxmbui-ayaneo-modules.rules
	@echo "Installation complete"

.PHONY: uninstall
uninstall: ## Uninstall OpenXMBUI
	rm -rf $(PREFIX)/share/applications/io.github.NeilRuffell.OpenXMBUI.desktop
	rm -rf $(PREFIX)/icons/hicolor/scalable/apps/io.github.NeilRuffell.OpenXMBUI.svg
	rm -rf $(PREFIX)/bin/openxmbui
	rm -rf $(PREFIX)/share/openxmbui/openxmbui.$(ARCH)
	rm -rf $(PREFIX)/share/openxmbui/openxmbui.pck
	rm -rf $(PREFIX)/share/openxmbui/reaper
	rm -rf $(PREFIX)/share/openxmbui/controller-broker
	rm -rf $(PREFIX)/share/openxmbui/steam-session
	rm -rf $(PREFIX)/share/openxmbui/gamescope-compat
	rm -rf $(PREFIX)/share/openxmbui/*.so
	rm -rf $(PREFIX)/lib/systemd/user/openxmbui-sysext-updater.service
	rm -rf $(PREFIX)/lib/systemd/user/openxmbui-overlay-mode.service
	rm -rf $(PREFIX)/lib/udev/rules.d/70-openxmbui-ayaneo-modules.rules
	@echo "Uninstall complete"
