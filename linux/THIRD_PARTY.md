# Linux runtime components

Cairo's Linux client uses PySide6 6.8.3 and Qt 6.8.3. The packaged Qt and
PySide shared libraries remain dynamically linked. They are distributed under
their applicable LGPLv3 or other component licenses. See the accompanying
[LGPLv3](../ThirdParty/LGPL-3.0.txt) and [GPLv3](../ThirdParty/GPL-3.0.txt).

Qt source and licensing information
- https://www.qt.io/qt-licensing
- https://download.qt.io/official_releases/qt/6.8/6.8.3/
- https://code.qt.io/cgit/pyside/pyside-setup.git/tag/?h=v6.8.3
- https://doc.qt.io/qt-6/licenses-used-in-qt.html

PyInstaller's bootloader is distributed under its GPL exception.
https://pyinstaller.org/en/stable/license.html

Qt Multimedia may include FFmpeg libraries. See
https://www.qt.io/licensing/ for Qt component licensing and
https://ffmpeg.org/legal.html for FFmpeg licensing. The exact bundled
libraries are in the portable package's _internal directory.
