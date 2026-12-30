# Floating menu research for Cairo

The original *Sword Art Online* television interface grew from a different idea in the novels. Creator Reki Kawahara has said his prose described a conventional window with tabs. For the first TV series, director Tomohiko Ito commissioned UI designer Satoshi Watsuji to make the distinctive gesture-driven interface in which moving a finger summons icons. Watsuji is credited for UI design on *Ordinal Scale*. Later *Alicization* credits Hiromu Oshiro as motion graphics designer. These credits establish the design lineage, but they do not disclose the original animation files, software, timing curves or source code. We should not claim a specific production tool or a code-for-code recreation.

The linked CodePen is an independent fan implementation. It uses HTML for six links, CSS for the darkening layer and animation, a sprite sheet for the icons, and jQuery only to toggle `open` and `show` classes. Its menu button rises 80 px over 1.5 s. Links begin translated 50–300 px downward, then return to zero with opacity increasing over 0.6 s. Opening delays step from 0.1 to 0.6 s; exit delays reverse. The easing is `cubic-bezier(0.645, 0.045, 0.355, 1)`. It creates a cascading reveal but takes long enough to slow ordinary desktop navigation. The linked YouTube video demonstrates SAO Utils on Windows; it does not provide the anime's production code.

Cairo adapts the interaction: its toast opens a short stagger of original SF Symbol category controls, with a separate detail panel. The player version uses 65 ms per category and a 220 ms ease-out; the main quick menu uses 55 ms per route and a 200 ms ease-out. Reduced Motion reveals all items at once. The interface uses Cairo's own toast mark, theme colours and native SwiftUI transitions. It does not import the fan sprite sheet, anime graphics or sounds.

Future refinements should prioritize a crisp first response, keyboard focus, a clear selected category, a bounded menu that fits compact windows, and a predictable exit. Motion should clarify the relationship between the toast, categories and panel without covering video content or blocking the next action. Timing, focus and low-motion behaviour should be checked on the actual macOS app.

The community wiki supplied by the user could not be opened from this environment because its robots rules block access, so no claims here rely on it.

Sources:
- Reki Kawahara interview: https://spice.eplus.jp/articles/295536
- Official *Ordinal Scale* credits: https://sao-movie.net/us/staffcast/staff.html
- Official *Alicization* credits: https://www.swordart-onlineusa.com/alicization/staffcast/
- Fan CodePen: https://codepen.io/glitchworker/pen/RJOjyM
- Linked SAO Utils video: https://www.youtube.com/watch?v=82yPo7IMMAk
