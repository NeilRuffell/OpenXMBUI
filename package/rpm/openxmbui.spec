Name:           openxmbui
Version:        0.47.0
Release:        1
Summary:        A free and open source game launcher and overlay written using the Godot Game Engine 4 designed with a gamepad native experience in mind
License:        GPL-3.0-only
URL:            https://github.com/NeilRuffell/OpenXMBUI

Source:         https://github.com/NeilRuffell/OpenXMBUI/releases/download/v%{version}/openxmbui-%{_arch}.tar.gz

Requires:       gamescope

BuildRequires:  make
BuildRequires:  systemd-rpm-macros

%description
A free and open source game launcher and overlay written using the Godot Game Engine 4 designed with a gamepad native experience in mind

%define debug_package %{nil}
%define _build_id_links none
%define __os_install_post %{nil}

%prep
%autosetup -p1 -n openxmbui

%install
make install PREFIX=%{buildroot}%{_prefix} INSTALL_PREFIX=%{_prefix} ARCH=%{_arch}

%files
/usr/bin/openxmbui
/usr/share/openxmbui/*.so
/usr/share/openxmbui/reaper
/usr/share/openxmbui/controller-broker
/usr/share/openxmbui/steam-session
/usr/share/openxmbui/gamescope-compat
/usr/share/openxmbui/scripts/*
/usr/share/openxmbui/openxmbui.%{_arch}
/usr/share/openxmbui/openxmbui.pck
/usr/share/applications/io.github.NeilRuffell.OpenXMBUI.desktop
/usr/share/icons/hicolor/scalable/apps/io.github.NeilRuffell.OpenXMBUI.svg
/usr/share/polkit-1/actions/*
/usr/lib/systemd/user/*
/usr/lib/udev/rules.d/70-openxmbui-ayaneo-modules.rules

%changelog
%autochangelog
