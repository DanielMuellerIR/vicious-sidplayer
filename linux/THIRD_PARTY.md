# Third-party notices for Linux

## Qt for Python

The Linux interface uses unmodified PySide6 Essentials and Shiboken 6.12.0,
loaded dynamically from the `python/` directory. The player source is included
in `ui/`; replacing compatible Qt/PySide libraries does not require rebuilding
or signing the application. The project code remains WTFPL.

The Qt/PySide components used by this interface are available under LGPLv3.
The upstream wheel also contains optional modules. Their original metadata is
retained; the LGPLv3, GPLv2, GPLv3 and Qt exception texts are included here.

- [Qt for Python licensing](https://doc.qt.io/qtforpython-6/licenses.html)
- [PySide source, version 6.12.0](https://code.qt.io/cgit/pyside/pyside-setup.git/tree/?h=v6.12.0)
- [Qt source, version 6.12.0](https://code.qt.io/cgit/qt/qtbase.git/tree/?h=v6.12.0)
- [Upstream source downloads](https://download.qt.io/official_releases/QtForPython/)

The original SID/6502 emulation is based on jsSID 0.9.1 by Hermit
(Mihály Horváth), licensed under WTFPL. The root `LICENSE` applies to the
player. No music files are included.

The Linux updater verifies Ed25519 signatures with [cryptography 50.0.2](https://pypi.org/project/cryptography/50.0.2/)
by the Python Cryptographic Authority (Apache-2.0 OR BSD-3-Clause). The binary
wheel and its dependencies retain their license notices under `python/`. No
cryptographic implementation is copied into the player.

## Swift and system libraries

The desktop engine and the separate command-line player link the Swift runtime
statically. The desktop archive includes the Apache License 2.0 with Runtime
Library Exception as `licenses/Swift-LICENSE.txt`. The command-line Debian
package installs the same text at `/usr/share/doc/vicious-sid/Swift-LICENSE.txt`.
The build checks the copy inside the finished Debian package. Linux supplies
ALSA and D-Bus, plus Python and the graphics libraries for the desktop player.

## Geist and Geist Mono

The desktop UI bundles unmodified static OpenType fonts from
[Geist 1.10.0](https://github.com/vercel/geist-font/releases/tag/v1.10.0)
under the SIL Open Font License 1.1. See `ui/vicious_sid/assets/fonts/OFL.txt`
and `SOURCE.json` in the same folder for the license, source and checksums.
