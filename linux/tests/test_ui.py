import os
import sys
import unittest
from pathlib import Path
from unittest.mock import patch

os.environ.setdefault("QT_QPA_PLATFORM", "offscreen")
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
try:
    from PySide6.QtWidgets import QApplication
    from cairo_linux import CairoWindow, Switch
except ImportError:
    QApplication = None


@unittest.skipIf(QApplication is None, "PySide6 is not installed")
class QtTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.app = QApplication.instance() or QApplication([])

    def test_navigation_and_switch(self):
        switch = Switch("Test")
        switch.setChecked(True)
        self.assertTrue(switch.isChecked())
        with patch.object(CairoWindow, "work", lambda *args: None):
            window = CairoWindow()
            window.library.data["series"] = []
            window.library_page()
            self.assertEqual(window.index, 1)
            window.history(-1)
            self.assertEqual(window.index, 0)
            window.history(1)
            self.assertEqual(window.index, 1)
            window.settings_page()
            self.assertEqual(window.index, 2)
            window.close()


if __name__ == "__main__":
    unittest.main()
