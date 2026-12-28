"""Generate Icons.kt: one consistent line set (Lucide, ISC licence) drawn at 24 units with the same stroke.
Usage: python tools/icons.py <folder with lucide svg files> <Icons.kt>"""
import pathlib, re, sys
import xml.etree.ElementTree as ET

src, out = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2])
use = dict(
    Check='check', AutoStories='book-open', Search='search', LocalLibrary='library', ArrowForward='arrow-right', TaskAlt='circle-check-big', Refresh='refresh-cw',
    OpenInNew='external-link', HourglassTop='hourglass', HourglassBottom='hourglass', EditNote='notebook-pen', BookmarkBorder='bookmark', Add='plus', StarBorder='star', Share='share-2',
    Remove='minus', Person='user-round', LocalFireDepartment='flame', Image='image', FormatQuote='quote', EventAvailable='calendar-check', DeleteOutline='trash-2', ChevronLeft='chevron-left',
    CheckCircle='circle-check', WorkspacePremium='medal', Whatshot='flame-kindling', ViewColumn='library-big', ViewAgenda='rows-3', Verified='badge-check', Toc='table-of-contents',
    TextFormat='a-large-small', Sync='refresh-ccw', Stop='square', Send='send-horizontal', SelfImprovement='target', ScreenRotation='smartphone', Schedule='clock', RadioButtonUnchecked='circle',
    Public='earth', PlayCircle='circle-play', PlayArrow='play', PauseCircle='circle-pause', Pause='pause', MoreHoriz='ellipsis', MenuBook='book', ManageSearch='text-search', Logout='log-out',
    Lock='lock', Insights='chart-no-axes-column', Info='info', ImportContacts='book-text', History='history', Forum='messages-square', Flag='flag', FileOpen='file-up', Favorite='heart-handshake',
    Explore='compass', ExpandMore='chevron-down', ExpandLess='chevron-up', Event='calendar', EmojiEvents='trophy', EditCalendar='calendar-plus', DownloadForOffline='download', Diamond='gem',
    ContentCopy='copy', Close='x', Casino='dices', Bolt='zap', AvTimer='timer', AdminPanelSettings='shield-check', Home='house', Today='sun', Palette='palette', Language='languages', Feather='feather',
    Layers='layers', Undo='undo-2', Ruler='between-horizontal-start', Sound='volume-2', Mute='volume-x', Bell='bell', Moon='moon', Goal='target', Save='hard-drive-download', Upload='hard-drive-upload',
    Shelf='book-marked', Cards='gallery-vertical-end', Rain='cloud-rain', Wave='waves', Fire='flame', Coffee='coffee', Gear='settings', Plant='sprout', Scroll='scroll-text', Highlighter='highlighter', Users='users-round', Paper='book-copy', Hand='pointer', Headset='headphones',
    ArrowUp='arrow-up', Mic='mic', Ask='message-circle-question', Explain='lightbulb', Compare='scale', Words='whole-word', Quiz='list-checks', Summary='list-collapse', Key='key-round', Spark='sparkles', Phone='phone', MapPin='map-pin', Chat='message-circle', Facebook='facebook', Instagram='instagram', Filter='sliders-horizontal',
)
solid = dict(Bookmark='bookmark', Star='star')


def path(el):
    g = lambda k, d='0': float(el.get(k, d))
    t = el.tag.split('}')[1]
    if t == 'path': return el.get('d')
    if t == 'line': return f"M{g('x1')} {g('y1')}L{g('x2')} {g('y2')}"
    if t in ('polyline', 'polygon'):
        n = re.findall(r'-?[\d.]+', el.get('points'))
        return 'M' + 'L'.join(f'{a} {b}' for a, b in zip(n[::2], n[1::2])) + ('Z' if t == 'polygon' else '')
    if t in ('circle', 'ellipse'):
        rx, ry = (g('r'), g('r')) if t == 'circle' else (g('rx'), g('ry'))
        return f"M{g('cx') - rx} {g('cy')}a{rx} {ry} 0 1 0 {2 * rx} 0a{rx} {ry} 0 1 0 {-2 * rx} 0"
    if t == 'rect':
        x, y, w, h = g('x'), g('y'), g('width'), g('height')
        r = float(el.get('rx') or el.get('ry') or 0)
        return f'M{x + r} {y}h{w - 2 * r}a{r} {r} 0 0 1 {r} {r}v{h - 2 * r}a{r} {r} 0 0 1 {-r} {r}h{-(w - 2 * r)}a{r} {r} 0 0 1 {-r} {-r}v{-(h - 2 * r)}a{r} {r} 0 0 1 {r} {-r}z' if r else f'M{x} {y}h{w}v{h}h{-w}z'
    raise SystemExit(t)


lines, gone = [], []
for name, file, full in [(k, v, False) for k, v in use.items()] + [(k, v, True) for k, v in solid.items()]:
    f = src / (file + '.svg')
    if not f.exists(): gone.append(file); continue
    ds = [path(e) for e in ET.parse(f).getroot()]
    lines.append(f'    val {name} by lazy {{ line("{name}", {str(full).lower()}, ' + ', '.join('"' + d + '"' for d in ds) + ') }')
out.write_text('''package app.waqti.thameen

import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.vector.*
import androidx.compose.ui.unit.dp

/** مجموعة واحدة بسماكة خط واحدة (Lucide، رخصة ISC). وُلّدت بـ tools/icons.py */
object I {
    private fun line(name: String, full: Boolean, vararg d: String) = ImageVector.Builder(name, 24.dp, 24.dp, 24f, 24f).apply {
        d.forEach { addPath(PathParser().parsePathString(it).toNodes(), fill = if (full) SolidColor(Color.Black) else null, stroke = SolidColor(Color.Black), strokeLineWidth = 1.75f, strokeLineCap = StrokeCap.Round, strokeLineJoin = StrokeJoin.Round) }
    }.build()

''' + '\n'.join(lines) + '\n}\n', encoding='utf8', newline='\n')
print(len(lines), 'icons; missing:', gone)
