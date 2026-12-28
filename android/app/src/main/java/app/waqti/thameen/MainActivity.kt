package app.waqti.thameen

import android.content.Intent
import android.os.Bundle
import android.view.KeyEvent
import androidx.activity.*
import androidx.activity.compose.*
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.animation.*
import androidx.compose.animation.core.*
import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.*
import androidx.compose.ui.*
import androidx.compose.ui.draw.*
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.platform.*
import androidx.compose.ui.semantics.*
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.unit.*
import androidx.core.view.WindowCompat
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.*

class MainActivity : ComponentActivity() {
    private val store by viewModels<Library>()
    private var want by mutableStateOf("")

    override fun onCreate(saved: Bundle?) {
        super.onCreate(saved)
        enableEdgeToEdge()
        window.setBackgroundDrawable(android.graphics.drawable.ColorDrawable(0xff092C3D.toInt()))
        Art.open(this)
        Art.warm(glasses[5], 226 * resources.displayMetrics.density)
        if (saved == null) want = Bell.door(intent)
        Bell.wake(this)
        setContent {
            val dark = when (store.int("theme", 1)) { 0 -> isSystemInDarkTheme(); 2 -> true; else -> false }
            SideEffect { P.dark = dark }
            CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Rtl) {
                MaterialTheme(
                    (if (dark) darkColorScheme() else lightColorScheme()).copy(primary = P.teal, onPrimary = Color.White, background = P.bg, surface = P.bg, onSurface = P.ink, onBackground = P.ink, surfaceContainerHigh = P.soft, surfaceContainerHighest = P.soft, primaryContainer = P.soft, onPrimaryContainer = P.ink, outline = P.muted)
                ) { ProvideTextStyle(TextStyle(fontFamily = Plex, color = P.ink, fontSize = 15.sp)) { Waqti(store, want) { want = "" } } }
            }
        }
    }

    override fun onNewIntent(intent: Intent) { super.onNewIntent(intent); want = Bell.door(intent) }
    override fun onResume() { super.onResume(); store.refresh() }
    override fun onPause() { super.onPause(); store.flush() }

    override fun onKeyDown(code: Int, event: KeyEvent): Boolean {
        val turn = Keys.turn
        if (turn != null && (code == KeyEvent.KEYCODE_VOLUME_DOWN || code == KeyEvent.KEYCODE_VOLUME_UP)) {
            if (event.repeatCount == 0) turn(if (code == KeyEvent.KEYCODE_VOLUME_DOWN) 1 else -1)
            return true
        }
        return super.onKeyDown(code, event)
    }
}

@Composable
private fun Waqti(s: Library, want: String, taken: () -> Unit) {
    val n = remember { Nav() }
    val ctx = LocalContext.current
    val view = LocalView.current
    val focus = remember(s.owner) { Focus(ctx.applicationContext, s.owner) }
    val holder = rememberSaveableStateHolder()
    val snack = remember { SnackbarHostState() }
    var opening by rememberSaveable { mutableStateOf(true) }
    // the first page is prepared while the mark is resting, so a weak device spends its strength on the film
    var warm by remember { mutableStateOf(!opening) }
    LaunchedEffect(Unit) { delay(FILM_MS - 1000); warm = true }
    var hello by rememberSaveable { mutableStateOf(!s.flag("hello") && s.allMinutes == 0 && !s.logged) }
    val pick = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri -> if (uri != null) s.runTask { n.read(s.import(uri)) } }
    val import = { pick.launch(arrayOf("application/pdf", "text/plain")) }
    LaunchedEffect(Unit) { snapshotFlow { s.notice }.filter { it.isNotBlank() }.collectLatest {
        val back = s.undo; s.undo = null; s.notice = ""
        if (snack.showSnackbar(it, if (back != null) "تراجع" else null, duration = if (back != null) SnackbarDuration.Long else SnackbarDuration.Short) == SnackbarResult.ActionPerformed) back?.invoke()
    } }
    // ما استحقه القارئ يُكتب له فور استحقاقه، ويُخبر به حين يفرغ من كتابه
    LaunchedEffect(s.owner) { snapshotFlow { s.feats }.collect { s.settle() } }
    LaunchedEffect(want, s.ready) {
        if (want.isEmpty() || !s.ready) return@LaunchedEffect
        when (want) { "focus" -> if (n.top?.name != "focus") n.open("focus"); "read" -> if (n.top?.name != "reader") s.current?.let { n.read(it) } ?: n.go(1); "ask" -> n.go(2); "choose" -> if (n.top?.name != "choose") n.open("choose") }
        taken()
    }
    LaunchedEffect(s.curious) { if (s.curious) { s.curious = false; s.set("taste-asked", true); n.open("tastes") } }
    BackHandler(n.sheet != null || n.stack.isNotEmpty() || n.tab != 0) { if (n.sheet == null && n.stack.isEmpty()) n.tab = 0 else n.back() }

    val top = n.top
    LaunchedEffect(s.won, s.harvest == null, top?.name) {
        if (s.won.isEmpty() || s.harvest != null || top?.name in listOf("reader", "focus")) return@LaunchedEffect
        delay(900)
        s.notice = "فُتح لك " + s.won.joinToString(" و") { "«${it.name}»" } + "، وتجده في رحلتي"
        s.won = emptyList()
    }
    LaunchedEffect(top?.key, s.owner, focus.running) {
        if (top?.name == "reader" && focus.running) {
            focus.pause()
            s.notice = "أوقفنا الساعة مؤقتًا. يحسب الكتاب وقت القراءة تلقائيًا."
        }
    }
    // الترويسات كلها فيروزية داكنة، فأيقونات شريط الحالة بيضاء إلا في صفحة الكتاب
    LaunchedEffect(P.dark, top?.key, opening, hello) {
        if (top?.name != "reader") (ctx as? ComponentActivity)?.window?.let { w -> WindowCompat.getInsetsController(w, view).apply { isAppearanceLightStatusBars = false; isAppearanceLightNavigationBars = !P.dark && !hello && !opening && top?.name !in listOf("focus", "finished", "intro", "tastes") } }
    }
    CompositionLocalProvider(LocalStore provides s, LocalNav provides n) {
        Box(Modifier.fillMaxSize().background(P.bg)) {
            val here = top ?: Screen("tab" + n.tab)
            val covered = if (opening || hello) Modifier.clearAndSetSemantics { } else Modifier
            if (warm) AnimatedContent(here, Modifier.fillMaxSize().imePadding().then(covered), contentKey = { it.key }, label = "screen", transitionSpec = {
                val deeper = !targetState.name.startsWith("tab")
                val out = !initialState.name.startsWith("tab")
                when {
                    targetState.name == "reader" || targetState.name == "focus" -> (fadeIn(tween(320)) + scaleIn(tween(380, easing = FastOutSlowInEasing), .93f)) togetherWith fadeOut(tween(220))
                    initialState.name == "reader" || initialState.name == "focus" -> fadeIn(tween(300)) togetherWith (fadeOut(tween(220)) + scaleOut(tween(320), .95f))
                    deeper -> (slideInHorizontally(tween(340, easing = FastOutSlowInEasing)) { -it / 4 } + fadeIn(tween(260))) togetherWith fadeOut(tween(160))
                    out -> fadeIn(tween(240)) togetherWith (slideOutHorizontally(tween(280)) { -it / 4 } + fadeOut(tween(200)))
                    else -> fadeIn(tween(230)) togetherWith fadeOut(tween(140))
                }
            }) { screen ->
                CompositionLocalProvider(LocalHere provides screen.key) { holder.SaveableStateProvider(s.owner + screen.key) {
                    when (screen.name) {
                        "tab0" -> Today(focus)
                        "tab1" -> Halls(import)
                        "tab2" -> AskTab()
                        "tab3" -> Account()
                        "ask" -> AskTab(true)
                        "asking" -> AskTab(true, only = screen.book)
                        "answer" -> AnswerPage(screen.text, screen.book, screen.arg == 1)
                        "asks" -> AsksPage()
                        "reader" -> Reader(screen.book!!, screen.arg, screen.text)
                        "book" -> BookPage(screen.book!!)
                        "hall" -> HallPage(screen.arg, false)
                        "century" -> HallPage(screen.arg, true)
                        "path" -> PathPage(screen.arg)
                        "choose" -> ChoosePage()
                        "search" -> Search(screen.text, screen.arg == 1)
                        "shelf" -> MyShelf(import)
                        "quotes" -> Quotes()
                        "notebook" -> BookNotes(screen.book!!)
                        "journey" -> Journey()
                        "council" -> Council()
                        "focus" -> { LaunchedEffect(screen) { if (screen.book != null && !focus.begun) focus.read(screen.book) }; FocusScreen(focus) }
                        "finished" -> Finished(screen.book!!)
                        "author" -> AuthorPage(screen.text)
                        "review" -> Review()
                        "about" -> About()
                        "rakwa" -> RakwaPage()
                        "intro" -> Intro(true) { n.back() }
                        "tastes" -> TastePages()
                        "blocks" -> Blocks()
                        "admin" -> Dashboard(screen.book, screen.arg)
                        "desk" -> MajlisDesk(screen.text)
                        "ward" -> WardPage(screen.arg)
                    }
                } }
            }
            Band(n.strips[here.key] == true && here.name !in listOf("reader", "focus", "finished"))
            AnimatedVisibility(warm && top == null && !hello, Modifier.align(Alignment.BottomCenter).then(covered), slideInVertically { it } + fadeIn(), slideOutVertically { it } + fadeOut()) { Dock(focus) }
            if (s.busy) LinearProgressIndicator(fill.align(Alignment.TopCenter).statusBarsPadding(), color = P.gold, trackColor = Color.Transparent)
            AnimatedVisibility(s.harvest != null && top?.name != "reader", enter = fadeIn(tween(400)), exit = fadeOut(tween(260))) {
                var last by remember { mutableStateOf(s.harvest) }
                s.harvest?.let { last = it }
                last?.let { h -> HarvestScreen(h) { s.harvest = null; s.won = emptyList() } }
            }
            SnackbarHost(snack, Modifier.align(Alignment.BottomCenter).navigationBarsPadding().padding(bottom = if (top == null) 98.dp else 16.dp)) {
                Box(fill.padding(horizontal = 20.dp).shadow(10.dp, CircleShape).background(P.night, CircleShape).padding(22.dp, 13.dp)) {
                    Row(fill, Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
                        Txt(it.visuals.message, 14, Color.White, mod = Modifier.weight(1f))
                        it.visuals.actionLabel?.let { label -> Txt(label, 14, P.honey, true, Modifier.press { it.performAction() }.padding(horizontal = 8.dp, vertical = 2.dp)) }
                    }
                }
            }
            when (val k = n.sheet?.name) {
                "goal" -> GoalSheet()
                "rack" -> RackSheet(n.sheet!!.book!!)
                "reach" -> ReachSheet(n.sheet!!.book!!)
                "own" -> OwnBookSheet({ n.sheet = null }) { b -> n.sheet = null; n.open("book", b) }
                "note" -> NoteSheet(n.sheet!!.book!!)
                "plan" -> PlanSheet(n.sheet!!.book!!, n.sheet!!.arg)
                "quote" -> QuoteSheet(n.sheet!!.text)
                "delete" -> DeleteSheet()
                "signin" -> SignInSheet()
                "conflict" -> ConflictSheet()
                else -> k?.let { }
            }
            Cards.asked?.let { CardSheet(it) }
            s.arrival?.let { ArrivalSheet(it) }
            Gained()
            BackHandler(s.harvest != null && top?.name != "reader") { s.harvest = null; s.won = emptyList() }
            AnimatedVisibility(opening || hello, enter = EnterTransition.None, exit = fadeOut(tween(260))) {
                Opening(opening, hello, done = { opening = false }, begin = { hello = false })
            }
        }
    }
}

/** شريط التنقل: أربع وجهات، وفي الوسط الساعة الرملية: قلب التطبيق. */
@Composable
private fun Dock(focus: Focus) {
    val n = nav
    val s = lib
    val g = myGlass()
    val f = (s.minutes.toFloat() / s.goal).coerceIn(0f, 1f)
    Box(fill) {
        Row(
            fill.align(Alignment.BottomCenter).shadow(22.dp, RoundedCornerShape(topStart = 24.dp, topEnd = 24.dp), ambientColor = P.night, spotColor = P.night)
                .background(P.bg, RoundedCornerShape(topStart = 24.dp, topEnd = 24.dp)).navigationBarsPadding().height(66.dp).padding(horizontal = 6.dp), verticalAlignment = Alignment.CenterVertically
        ) {
            listOf("اليوم" to I.Home, "المكتبة" to I.LocalLibrary, null, "اسأل" to I.Ask, "حسابي" to I.Person).forEachIndexed { k, t ->
                if (t == null) { Spacer(Modifier.weight(1f)); return@forEachIndexed }
                val i = if (k > 2) k - 1 else k
                val on = n.tab == i
                val c by animateColorAsState2(if (on) P.link else P.muted)
                Column(Modifier.weight(1f).press { n.go(i) }.padding(vertical = 8.dp).semantics(true) { selected = on }, Arrangement.spacedBy(3.dp), Alignment.CenterHorizontally) {
                    Icon(t.second, null, Modifier.size(22.dp), c); Txt(t.first, 11, c, on, lines = 1, tall = 1.3f)
                }
            }
        }
        Column(Modifier.align(Alignment.BottomCenter).navigationBarsPadding().padding(bottom = 7.dp).press { n.open("focus") }.semantics(true) { contentDescription = "ساعة القراءة" }, Arrangement.spacedBy(2.dp), Alignment.CenterHorizontally) {
            var sec by remember { mutableIntStateOf(focus.elapsed()) }
            var rest by remember { mutableIntStateOf(focus.resting()) }
            LaunchedEffect(focus.running, focus.begun, focus.breakEnd) {
                while (true) {
                    sec = focus.elapsed()
                    rest = focus.resting()
                    if (!focus.running && rest == 0) break
                    delay(focus.untilNextSecond().coerceIn(1L,1000L))
                }
            }
            val goal = focus.target * 60
            val portion = if (rest > 0) 1f - rest / 300f else if (goal == 0) sec % 3600 / 3600f else (sec.toFloat()/goal).coerceIn(0f,1f)
            Box(Modifier.size(64.dp).shadow(12.dp, CircleShape, ambientColor = P.night, spotColor = P.night).clip(CircleShape).dial(.5f, 32.dp, 0f, 5.dp, 20).border(1.5.dp, goldLeaf, CircleShape), Alignment.Center) {
                Canvas(Modifier.size(31.dp, 50.dp)) { hourglass(g, if (focus.begun) portion else f, 0f, false, glow = .7f) }
            }
            Txt(if (rest > 0) clock(rest) else if (focus.running) clock(if (goal == 0) sec else (goal - sec).coerceAtLeast(0)) else if (focus.breakEnd > 0L) "تابع" else if (focus.begun) "متوقفة" else "الساعة", 11, P.link, true, lines = 1, tall = 1.3f)
        }
    }
}

/** يلوّن شريط الحالة حين يجاوز التمرير الترويسة. يتحرك وحده فلا يعيد تركيب الشاشة. */
@Composable
private fun BoxScope.Band(on: Boolean) {
    val a = animateFloatAsState(if (on) 1f else 0f, tween(180), label = "strip")
    Box(fill.align(Alignment.TopCenter).windowInsetsTopHeight(WindowInsets.statusBars).graphicsLayer { alpha = a.value }.background(Color(0xff0A555E)))
}
