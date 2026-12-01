# Third-party notices

Windows iOS carries forward the **GNU General Public License, version 2 or later** (GPL-2.0-or-later) for the project code inherited from WindowsiOS and for this project’s GPL-covered changes. The full GPLv2 text is in the root license file. Original file-level notices and third-party license terms continue to apply. [Project license](LICENSE) · [GPL-2.0-or-later identifier](https://spdx.org/licenses/GPL-2.0-or-later.html)

## Project lineage and interface references

| Project | Attribution and role |
| --- | --- |
| **WindowsiOS** | Ammaar Reshi and contributors built the original Windows Arm64 guest support, virtual devices, Windows provisioning flow, macOS runner, and iOS interface. This project adds a separate iOS target with its own launcher, pairing flow and session controls. The upstream README credits Gemini 4 Carbon in the original bring-up. GPL-2.0-or-later. [Upstream source](https://github.com/ammaarreshi/WindowsiOS) · [Upstream license](https://github.com/ammaarreshi/WindowsiOS/blob/main/LICENSE) |
| **Henge / HengeVM** | Levii and contributors developed the ARM64 dynamic translator, software MMU, host entry trampoline, JIT allocator, and WebDAV transport adapted by WindowsiOS. Henge PR #7 informed the iOS JIT integration. GPL-2.0-or-later. [Henge](https://github.com/Leviidev/Henge) · [PR #7](https://github.com/Leviidev/Henge/pull/7) |
| **Husk** | Levii and contributors developed related ARM64 JIT and on-device integration work. The iOS dependency builder can use Husk’s libslirp build patch. GPL-2.0-or-later. [Husk](https://github.com/Leviidev/Husk) |
| **LinuxRunner**, **iSH**, and **ios-linuxkit** | Earlier guest bring-up and iOS emulator work acknowledged by WindowsiOS. [LinuxRunner](https://github.com/mxhm11cr/LinuxRunner) · [iSH](https://github.com/ish-app/ish) · [ios-linuxkit](https://github.com/rcarmo/ios-linuxkit) |
| **Ubuntu iOS** | The related Ubuntu iOS app provided the launcher design reference and the GPL-2.0-or-later VirtIO display backend adapted for Windows. |
| **Vehla Cast** | Closed-source product by Kaila Labs. Its hinge-aware Laptop layout and pinch-to-zoom interaction served as design references. Vehla iOS is a separate project with its own terms. [Vehla](https://vehla.app/) |

## Developer connection

- **StikDebug** by BluDood (StephenDev0) and contributors informed the on-device debugger and pairing workflow. The StikDebug app is licensed under AGPL-3.0. [StikDebug source](https://github.com/StikDebug/StikDebug)
- **StikJIT** by the StikDebug project and contributors is embedded as a framework in the helper extension. The standard build script fetches the pinned 2.0.1 release, whose source is licensed under MPL-2.0. The JIT script already present in WindowsiOS is credited to its upstream Henge lineage. [StikJIT 2.0.1 release](https://github.com/StikDebug/StikJIT/releases/tag/2.0.1) · [Tagged source archive](https://codeload.github.com/StikDebug/StikJIT/tar.gz/refs/tags/2.0.1) · [Bundled MPL-2.0 text](ios/OnDevice/JITHelper/StikJIT-LICENSE.txt)
- **idevice** by Jackson Coxson and contributors provides remote pairing. The standard build takes its C header and static FFI archive from the pinned StikJIT 2.0.1 source package. The idevice library is MIT-licensed. [idevice source](https://github.com/jkcoxson/idevice) · [Bundled MIT notice](ios/OnDevice/App/idevice-LICENSE.txt)
- **LocalDevVPN / StosVPN**, copyright © 2025 SideStore Team, with contributions from Stossy11, Magesh K, and others. Windows iOS uses code from the `seomin0610/LocalDevVPN` fork for its embedded packet tunnel. The adapted sources in [`ios/OnDevice/Tunnel/`](ios/OnDevice/Tunnel/) retain the StosVPN License and its attribution and branding terms. The external-VPN variant uses the separate LocalDevVPN app. [StosVPN](https://github.com/SideStore/StosVPN) · [LocalDevVPN](https://github.com/jkcoxson/LocalDevVPN) · [Source fork](https://github.com/seomin0610/LocalDevVPN) · [Bundled StosVPN License](ios/OnDevice/Tunnel/LocalDevVPN-LICENSE.txt)

## Networking libraries

The [iOS dependency build](scripts/build_ios_deps.sh) stages these libraries in `ios/deps/`. The [app target](ios/app-base.yml) links the static libraries into the app. The copied license texts below come from the source trees used by that build.

| Library | Version and license | Source and notice |
| --- | --- | --- |
| **libslirp** | 4.9.1. User-mode networking, primarily BSD-3-Clause, with additional file-level notices in the source tree. | [Upstream](https://gitlab.freedesktop.org/slirp/libslirp) · [UTM release mirror](https://github.com/utmapp/libslirp/releases/tag/v4.9.1-release-mirror) · [Copyright and license text](docs/licenses/libslirp.txt) |
| **GLib** | 2.83.0. LGPL-2.1-or-later for GLib, with file-level notices in its source. | [Source release](https://download.gnome.org/sources/glib/2.83/) · [LGPL text](docs/licenses/GLib.txt) |
| **proxy-libintl** | Tor Lillqvist and contributors. LGPL-2.0-or-later, from the revision pinned by GLib’s Meson wrap. | [Pinned source](https://github.com/frida-forks/proxy-libintl/tree/33934de09af6a6627eb44e310a8079df009abdbb) · [LGPL text](docs/licenses/proxy-libintl.txt) |
| **PCRE2** | 10.44, from the GLib build. BSD license with a binary-distribution exception stated in its text. | [Source release](https://github.com/PCRE2Project/pcre2/releases/tag/pcre2-10.44) · [Copyright and license text](docs/licenses/PCRE2.txt) |
| **libffi** | 3.5.0, by Anthony Green and contributors. MIT. | [Source release](https://github.com/libffi/libffi/releases/tag/v3.5.0) · [Copyright and license text](docs/licenses/libffi.txt) |

## Firmware, drivers, and guest software

- **TianoCore EDK2 ArmVirtQemu** supplies Arm64 UEFI firmware. The provisioner gets it from Homebrew’s QEMU package. The firmware has its own licenses, including BSD-2-Clause-Patent. [Homebrew QEMU firmware notices](docs/licenses/EDK2.txt) · [ArmVirtPkg](https://github.com/tianocore/edk2/tree/master/ArmVirtPkg) · [QEMU](https://www.qemu.org/)
- **virtio-win**, from Red Hat and contributors, supplies the Windows Arm64 NetKVM network driver used in provisioning and the optional VirtIO GPU display driver. Its source is distributed under the terms in the driver project, and the downloaded driver package carries its own notices. [Driver source](https://github.com/virtio-win/kvm-guest-drivers-windows) · [Driver package downloads](https://github.com/virtio-win/virtio-win-pkg-scripts#downloads)
- **wimlib** supplies the tools the Mac provisioner uses to read and prepare Windows installer images. [wimlib](https://wimlib.net/)
- **Microsoft Windows 11 Arm64** is supplied by users under Microsoft’s license terms. Microsoft Edge, the Windows desktop, and related Microsoft branding appear in the documentation screenshots. Google Antigravity, shown in legacy upstream screenshots, is provided separately by Google under its own terms. [Microsoft Windows Arm64 download](https://www.microsoft.com/en-us/software-download/windows11arm64)

## Binary distribution

For an IPA release, provide the corresponding sources and build scripts for the GPL-covered app, the MPL-covered StikJIT source for the packaged version, and the notices for the bundled dependencies. The app links LGPL libraries statically, so check the applicable LGPL terms for the materials required to relink against modified versions. The repository’s source license does not grant redistribution rights to the Windows installer, a disk image containing Windows, or proprietary guest applications. [GPLv2](LICENSE) · [LGPL 2.1](docs/licenses/GLib.txt) · [Mozilla MPL distribution FAQ](https://www.mozilla.org/MPL/2.0/FAQ/)

For each release, identify the exact app source tag and retain the dependency versions, patches, and build inputs that produced the IPA. To verify relinking, build the dependencies from the matching source, stage the rebuilt GLib or proxy-libintl archive in `ios/deps/lib/`, then build the same app target again. Follow the [build guide](docs/building.md) and distribute the exact source and build materials used for the published binary.
