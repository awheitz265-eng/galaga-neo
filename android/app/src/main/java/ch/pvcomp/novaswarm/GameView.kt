package ch.pvcomp.novaswarm

import android.annotation.SuppressLint
import android.content.Context
import android.graphics.Rect
import android.os.Build
import android.os.Handler
import android.os.HandlerThread
import android.os.SystemClock
import android.view.Choreographer
import android.view.InputDevice
import android.view.KeyEvent
import android.view.MotionEvent
import android.view.Surface
import android.view.SurfaceHolder
import android.view.SurfaceView
import android.view.WindowInsets
import kotlin.math.abs

/**
 * Zeichenfläche und Eingabe. Spiel und Rendering laufen auf einem eigenen Thread im Takt des Displays;
 * der UI-Thread reicht Eingaben nur über den Handler weiter.
 */
@SuppressLint("ViewConstructor")
class GameView(context: Context, private val game: Game, private val synth: Synth) : SurfaceView(context), SurfaceHolder.Callback {
    private val thread = HandlerThread("game").apply { start() }
    private val handler = Handler(thread.looper)
    private val renderer by lazy { Renderer(resources.getFont(R.font.nunito_sans_bold), resources.getFont(R.font.nunito_sans_black)) }

    @Volatile var layout: ScreenLayout? = null; private set
    @Volatile private var touchUi = true
    private var safe = Rect()
    private var hinge: Rect? = null

    // nur Spiel-Thread
    private var running = false
    private var lastNs = 0L
    private val tick = Choreographer.FrameCallback { onFrame(it) }

    // nur UI-Thread
    private var steerId = -1; private var lastX = 0f; private var lastY = 0f; private var lastTap = 0L
    private val held = HashSet<Int>()

    init {
        holder.addCallback(this)
        isFocusable = true; isFocusableInTouchMode = true
        keepScreenOn = true
        contentDescription = "Nova Swarm – Spielfeld"
    }

    internal val gameLooper get() = thread.looper

    fun onGame(block: Game.() -> Unit) { handler.post { game.block() } }
    fun pauseGame() { resetInput(); onGame { pause() } }
    fun release() { thread.quitSafely() }

    // --- Layout ----------------------------------------------------------------------

    fun setHinge(r: Rect?) {
        if (r == hinge) return
        hinge = r
        pauseGame()
        relayout()
    }

    override fun onApplyWindowInsets(insets: WindowInsets): WindowInsets {
        // Systemleisten sind ausgeblendet; nur die Kameraaussparung muss frei bleiben.
        val c = insets.displayCutout
        val r = if (c == null) Rect() else Rect(c.safeInsetLeft, c.safeInsetTop, c.safeInsetRight, c.safeInsetBottom)
        if (r != safe) { safe = r; relayout() }
        return insets
    }

    override fun onSizeChanged(w: Int, h: Int, oldw: Int, oldh: Int) {
        super.onSizeChanged(w, h, oldw, oldh)
        if (oldw > 0) pauseGame() // auf-/zugeklappt oder gedreht
        relayout()
    }

    private fun relayout() {
        val w = width; val h = height
        if (w == 0 || h == 0) return
        val dp = resources.displayMetrics.density
        val s = Box(safe.left.toFloat(), safe.top.toFloat(), (w - safe.right).toFloat(), (h - safe.bottom).toFloat())
        layout = ScreenLayout(w.toFloat(), h.toFloat(), dp, s, hinge?.let { Box(it.left.toFloat(), it.top.toFloat(), it.right.toFloat(), it.bottom.toFloat()) })
        // Zurück-Geste am Rand unterdrücken, wo die Daumen steuern (max. 200 dp erlaubt)
        val y0 = (h * 0.75f - 100 * dp).toInt(); val y1 = (h * 0.75f + 100 * dp).toInt(); val e = (32 * dp).toInt()
        systemGestureExclusionRects = listOf(Rect(0, y0, e, y1), Rect(w - e, y0, w, y1))
    }

    // --- Spielschleife ------------------------------------------------------------------

    override fun surfaceCreated(h: SurfaceHolder) {
        if (Build.VERSION.SDK_INT >= 30) {
            val hz = display?.supportedModes?.maxOfOrNull { it.refreshRate } ?: 0f
            if (hz > 0f) h.surface.setFrameRate(hz, Surface.FRAME_RATE_COMPATIBILITY_DEFAULT)
        }
        handler.post {
            if (!running) { running = true; lastNs = 0L; Choreographer.getInstance().postFrameCallback(tick) }
        }
    }

    override fun surfaceChanged(h: SurfaceHolder, format: Int, w: Int, ht: Int) {}

    override fun surfaceDestroyed(h: SurfaceHolder) {
        // Erst zurückkehren, wenn der Spiel-Thread die Fläche sicher nicht mehr anfasst
        val done = java.util.concurrent.CountDownLatch(1)
        val posted = handler.post { running = false; Choreographer.getInstance().removeFrameCallback(tick); done.countDown() }
        if (posted) done.await()
    }

    private fun onFrame(ns: Long) {
        if (!running) return
        Choreographer.getInstance().postFrameCallback(tick)
        val dt = if (lastNs == 0L) 0f else clamp((ns - lastNs) / 1e9f, 0f, 0.05f)
        lastNs = ns
        game.frame(dt)
        val l = layout ?: return
        val c = (if (holder.surface.isValid) holder.lockHardwareCanvas() else null) ?: return
        try { renderer.draw(c, game, l, dt, synth.muted, touchUi) } finally { holder.unlockCanvasAndPost(c) }
    }

    // --- Berührung --------------------------------------------------------------------------

    @SuppressLint("ClickableViewAccessibility")
    override fun onTouchEvent(e: MotionEvent): Boolean {
        val l = layout ?: return true
        touchUi = true
        when (e.actionMasked) {
            MotionEvent.ACTION_DOWN, MotionEvent.ACTION_POINTER_DOWN -> down(l, e.getPointerId(e.actionIndex), e.getX(e.actionIndex), e.getY(e.actionIndex))
            MotionEvent.ACTION_MOVE -> {
                val i = e.findPointerIndex(steerId)
                if (i >= 0) {
                    val k = SENSITIVITY / l.scale
                    val dx = (e.getX(i) - lastX) * k; val dy = (e.getY(i) - lastY) * k
                    lastX = e.getX(i); lastY = e.getY(i)
                    onGame { steer(dx, dy) }
                }
            }
            MotionEvent.ACTION_POINTER_UP -> if (e.getPointerId(e.actionIndex) == steerId) endSteering()
            MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL -> endSteering()
        }
        return true
    }

    private fun down(l: ScreenLayout, id: Int, x: Float, y: Float) {
        val ctl = l.controls.firstOrNull { it.hit(x, y) }?.id
        // Zustand auf dem Spiel-Thread auswerten: ausserhalb des Spiels sind DASH/NOVA unsichtbar
        onGame {
            when {
                ctl == CtlId.PAUSE -> if (state == GS.PLAY) press(Btn.PAUSE) else synth.toggleMute()
                state != GS.PLAY -> press(Btn.TAP)
                ctl == CtlId.DASH -> press(Btn.DASH)
                ctl == CtlId.BOMB -> press(Btn.BOMB)
            }
        }
        if (ctl != null || steerId >= 0) return
        steerId = id; lastX = x; lastY = y
        val now = SystemClock.uptimeMillis()
        val double = now - lastTap < 260
        lastTap = now
        onGame { beginSteer(); if (double && state == GS.PLAY) press(Btn.DASH) }
    }

    private fun endSteering() {
        if (steerId < 0) return
        steerId = -1
        onGame { endSteer() }
    }

    // --- Tastatur und Gamepad ------------------------------------------------------------------

    override fun onKeyDown(code: Int, e: KeyEvent): Boolean {
        val btn = when (code) {
            KeyEvent.KEYCODE_SHIFT_LEFT, KeyEvent.KEYCODE_SHIFT_RIGHT, KeyEvent.KEYCODE_BUTTON_X, KeyEvent.KEYCODE_BUTTON_R1 -> Btn.DASH
            KeyEvent.KEYCODE_X, KeyEvent.KEYCODE_BUTTON_B -> Btn.BOMB
            KeyEvent.KEYCODE_P, KeyEvent.KEYCODE_BUTTON_START -> Btn.PAUSE
            KeyEvent.KEYCODE_F, KeyEvent.KEYCODE_BUTTON_Y -> Btn.AUTOFIRE
            KeyEvent.KEYCODE_ENTER -> Btn.TAP
            else -> null
        }
        val move = code in MOVE || code in FIRE
        if (btn == null && !move && code != KeyEvent.KEYCODE_M) return super.onKeyDown(code, e)
        if (e.repeatCount > 0) return true
        touchUi = false
        if (code == KeyEvent.KEYCODE_M) synth.toggleMute()
        if (move) { held += code; pushHeld() }
        onGame {
            if (state != GS.PLAY && (code in FIRE || btn == Btn.PAUSE)) press(Btn.TAP) else if (btn != null) press(btn)
        }
        return true
    }

    override fun onKeyUp(code: Int, e: KeyEvent): Boolean {
        if (!held.remove(code)) return super.onKeyUp(code, e)
        pushHeld()
        return true
    }

    override fun onGenericMotionEvent(e: MotionEvent): Boolean {
        if (!e.isFromSource(InputDevice.SOURCE_JOYSTICK) || e.action != MotionEvent.ACTION_MOVE) return super.onGenericMotionEvent(e)
        fun axis(a: Int, hat: Int): Float { val h = e.getAxisValue(hat); return if (h != 0f) h else e.getAxisValue(a).let { if (abs(it) < 0.18f) 0f else it } }
        val x = axis(MotionEvent.AXIS_X, MotionEvent.AXIS_HAT_X); val y = axis(MotionEvent.AXIS_Y, MotionEvent.AXIS_HAT_Y)
        if (x != 0f || y != 0f) touchUi = false
        onGame { keyX = x; keyY = y }
        return true
    }

    private fun pushHeld() {
        fun any(vararg k: Int) = if (k.any { it in held }) 1f else 0f
        val x = any(KeyEvent.KEYCODE_DPAD_RIGHT, KeyEvent.KEYCODE_D) - any(KeyEvent.KEYCODE_DPAD_LEFT, KeyEvent.KEYCODE_A)
        val y = any(KeyEvent.KEYCODE_DPAD_DOWN, KeyEvent.KEYCODE_S) - any(KeyEvent.KEYCODE_DPAD_UP, KeyEvent.KEYCODE_W)
        val fire = FIRE.any { it in held }
        onGame { keyX = x; keyY = y; fireHeld = fire }
    }

    private fun resetInput() { endSteering(); held.clear(); pushHeld() }

    private companion object {
        const val SENSITIVITY = 1.4f
        val FIRE = setOf(KeyEvent.KEYCODE_SPACE, KeyEvent.KEYCODE_BUTTON_A)
        val MOVE = setOf(
            KeyEvent.KEYCODE_DPAD_LEFT, KeyEvent.KEYCODE_DPAD_RIGHT, KeyEvent.KEYCODE_DPAD_UP, KeyEvent.KEYCODE_DPAD_DOWN,
            KeyEvent.KEYCODE_A, KeyEvent.KEYCODE_D, KeyEvent.KEYCODE_W, KeyEvent.KEYCODE_S,
        )
    }
}
