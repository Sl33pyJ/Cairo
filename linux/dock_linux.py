"""Navigation docks for Cairo's Qt interface."""
from PySide6.QtCore import Qt, QSize
from PySide6.QtGui import QIcon, QPixmap
from PySide6.QtWidgets import QWidget, QFrame, QHBoxLayout, QVBoxLayout, QPushButton

DOCK_LAYOUTS = ("Bottom Pill", "Top Capsule", "Left Floating Rail",
                "Compact Corner Dock", "Split Glass Dock", "Adaptive Glass Dock")


ICON_PATHS = {
    "Anime": '<circle cx="10" cy="10" r="6"/><path d="m15 15 5 5M10 7v6M7 10h6"/>',
    "Library": '<rect x="3" y="3" width="7" height="7" rx="1.5"/><rect x="14" y="3" width="7" height="7" rx="1.5"/><rect x="3" y="14" width="7" height="7" rx="1.5"/><rect x="14" y="14" width="7" height="7" rx="1.5"/>',
    "Schedule": '<rect x="3" y="5" width="18" height="16" rx="2"/><path d="M7 3v4M17 3v4M3 10h18"/>',
    "Downloads": '<path d="M12 3v13m-5-5 5 5 5-5M4 17v4h16v-4"/>',
    "Settings": '<path d="m9 3 1-1h4l1 3 3 2 3-1 2 4-2 2v3l2 2-2 4-3-1-3 2-1 3h-4l-1-3-3-2-3 1-2-4 2-2v-3L1 9l2-4 3 1 3-2z" transform="translate(2 2) scale(.83)"/><circle cx="12" cy="12" r="3"/>',
}


def dock_icon(title):
    icon = QIcon()
    for state, color in ((QIcon.State.Off, "#e5e7eb"), (QIcon.State.On, "#17191e")):
        svg = (f'<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" '
               f'fill="none" stroke="{color}" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round">'
               + ICON_PATHS[title] + '</svg>')
        pixmap = QPixmap()
        pixmap.loadFromData(svg.encode(), "SVG")
        icon.addPixmap(pixmap, QIcon.Mode.Normal, state)
    return icon


class NavigationDock(QWidget):
    def __init__(self, actions, parent=None):
        super().__init__(parent)
        self.actions = actions
        self.row = QHBoxLayout(self)
        self.row.setContentsMargins(0, 0, 0, 0)
        self.buttons = {}
        self.current = "Anime"
        self.layout_name = DOCK_LAYOUTS[0]
        self.rebuild(self.layout_name, False)

    def rebuild(self, name, narrow, show_labels=True):
        self.layout_name = name if name in DOCK_LAYOUTS else DOCK_LAYOUTS[0]
        while self.row.count():
            item = self.row.takeAt(0)
            if item.widget():
                item.widget().hide()
                item.widget().deleteLater()
        self.buttons = {}
        vertical = self.layout_name == "Left Floating Rail" or (self.layout_name == "Adaptive Glass Dock" and narrow)
        compact = not show_labels or vertical or self.layout_name == "Compact Corner Dock" or narrow
        groups = [self.actions]
        if self.layout_name == "Split Glass Dock" and not narrow:
            groups = [self.actions[:-1], self.actions[-1:]]
        for index, actions in enumerate(groups):
            if index:
                self.row.addStretch(1)
            surface = QFrame()
            surface.setObjectName("navigationDock")
            layout = QVBoxLayout(surface) if vertical else QHBoxLayout(surface)
            layout.setContentsMargins(6, 6, 6, 6)
            layout.setSpacing(4)
            for title, symbol, callback in actions:
                button = QPushButton("" if compact else title)
                button.setIcon(dock_icon(title))
                button.setIconSize(QSize(18, 18))
                button.setObjectName("dockButton")
                button.setAccessibleName(title)
                button.setToolTip(title)
                button.setCheckable(title != "Settings")
                button.clicked.connect(lambda checked=False, fn=callback: fn())
                self.buttons[title] = button
                layout.addWidget(button)
            self.row.addWidget(surface)
        self.select(self.current)

    def select(self, title):
        self.current = title
        for name, button in self.buttons.items():
            button.setChecked(name == title and name != "Settings")
