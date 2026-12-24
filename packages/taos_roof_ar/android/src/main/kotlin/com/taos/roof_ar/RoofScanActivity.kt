package com.taos.roof_ar

import android.Manifest
import android.app.Activity
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.opengl.GLES20
import android.opengl.GLSurfaceView
import android.opengl.Matrix
import android.os.Bundle
import android.util.TypedValue
import android.view.Gravity
import android.view.Surface
import android.view.View
import android.view.WindowManager
import android.widget.Button
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.TextView
import com.google.ar.core.Anchor
import com.google.ar.core.ArCoreApk
import com.google.ar.core.Camera
import com.google.ar.core.Config
import com.google.ar.core.DepthPoint
import com.google.ar.core.Frame
import com.google.ar.core.HitResult
import com.google.ar.core.Plane
import com.google.ar.core.Point
import com.google.ar.core.Pose
import com.google.ar.core.Session
import com.google.ar.core.TrackingFailureReason
import com.google.ar.core.TrackingState
import com.google.ar.core.exceptions.CameraNotAvailableException
import com.google.ar.core.exceptions.UnavailableException
import org.json.JSONArray
import org.json.JSONObject
import javax.microedition.khronos.egl.EGLConfig
import javax.microedition.khronos.opengles.GL10
import kotlin.math.abs
import kotlin.math.sqrt

/**
 * Tela nativa de escaneamento do telhado (ARCore).
 *
 * Pensada para quem caminha EM CIMA do telhado: a mira no centro da tela mede a
 * superfície logo à frente (até ~5 m). Cada canto marcado vira uma âncora do
 * ARCore, que fica presa no lugar enquanto a pessoa anda. A água (face) é
 * preenchida em tempo real com a área, e a inclinação é calculada depois, no
 * Flutter, a partir dos cantos.
 */
class RoofScanActivity : Activity(), GLSurfaceView.Renderer {

    private lateinit var surfaceView: GLSurfaceView
    private lateinit var overlay: RoofOverlayView
    private lateinit var statusText: TextView

    private val background = BackgroundRenderer()
    private var session: Session? = null
    private var installRequested = false
    private var textureSet = false
    private var viewWidth = 0
    private var viewHeight = 0

    // Estado do escaneamento: mexido só na thread do OpenGL.
    private val closedFaces = mutableListOf<MutableList<Anchor>>()
    private val currentFace = mutableListOf<Anchor>()
    private var addRequested = false
    /** Cantos marcados sem leitura de superfície (distância aproximada). */
    private val approxAnchors = mutableSetOf<Anchor>()
    private var lastGoodDistance: Float? = null

    /** Onde o próximo canto vai cair; [approx] = sem leitura da superfície. */
    private class Aim(val point: FloatArray, val approx: Boolean)

    private val viewMatrix = FloatArray(16)
    private val projMatrix = FloatArray(16)
    private val viewProj = FloatArray(16)

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)

        val root = FrameLayout(this)
        surfaceView = GLSurfaceView(this).apply {
            preserveEGLContextOnPause = true
            setEGLContextClientVersion(2)
            setEGLConfigChooser(8, 8, 8, 8, 16, 0)
            setRenderer(this@RoofScanActivity)
            renderMode = GLSurfaceView.RENDERMODE_CONTINUOUSLY
        }
        overlay = RoofOverlayView(this)
        root.addView(surfaceView, FrameLayout.LayoutParams(-1, -1))
        root.addView(overlay, FrameLayout.LayoutParams(-1, -1))
        root.addView(buildTopBar(), FrameLayout.LayoutParams(-1, -2, Gravity.TOP))
        root.addView(buildBottomBar(), FrameLayout.LayoutParams(-1, -2, Gravity.BOTTOM))
        setContentView(root)

        if (checkSelfPermission(Manifest.permission.CAMERA) != PackageManager.PERMISSION_GRANTED) {
            requestPermissions(arrayOf(Manifest.permission.CAMERA), CAMERA_REQUEST)
        }
    }

    // ───────────────────────────── Interface ─────────────────────────────

    private fun dp(v: Float) = TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, v, resources.displayMetrics).toInt()

    private fun pill(color: Int, radius: Float = 22f) = GradientDrawable().apply {
        setColor(color)
        cornerRadius = dp(radius).toFloat()
    }

    private fun buildTopBar(): View {
        val bar = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(dp(12f), dp(28f), dp(12f), dp(8f))
        }
        val close = Button(this).apply {
            text = "✕"
            setTextColor(Color.WHITE)
            textSize = 18f
            background = pill(0x99000000.toInt())
            setOnClickListener { cancel() }
        }
        statusText = TextView(this).apply {
            setTextColor(Color.WHITE)
            textSize = 14f
            background = pill(0x99000000.toInt(), 14f)
            setPadding(dp(14f), dp(10f), dp(14f), dp(10f))
            text = "Iniciando a câmera…"
        }
        bar.addView(close, LinearLayout.LayoutParams(dp(48f), dp(48f)))
        bar.addView(statusText, LinearLayout.LayoutParams(0, -2, 1f).apply { leftMargin = dp(10f) })
        return bar
    }

    private fun actionButton(label: String, color: Int, onClick: () -> Unit) = Button(this).apply {
        text = label
        isAllCaps = false
        setTextColor(Color.WHITE)
        textSize = 14f
        typeface = Typeface.DEFAULT_BOLD
        background = pill(color)
        setOnClickListener { onClick() }
    }

    private fun buildBottomBar(): View {
        val col = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(12f), dp(8f), dp(12f), dp(24f))
        }
        val add = actionButton("+ Marcar canto", 0xFF2563EB.toInt()) {
            surfaceView.queueEvent { addRequested = true }
        }
        val row = LinearLayout(this).apply { orientation = LinearLayout.HORIZONTAL }
        val undo = actionButton("Desfazer", 0xCC334155.toInt()) { surfaceView.queueEvent { undo() } }
        val closeFace = actionButton("Fechar água", 0xCCF59E0B.toInt()) { surfaceView.queueEvent { closeCurrentFace() } }
        val done = actionButton("Concluir", 0xFF10B981.toInt()) { surfaceView.queueEvent { finishScan() } }
        listOf(undo, closeFace, done).forEachIndexed { i, b ->
            row.addView(b, LinearLayout.LayoutParams(0, dp(48f), 1f).apply { if (i > 0) leftMargin = dp(8f) })
        }
        col.addView(add, LinearLayout.LayoutParams(-1, dp(58f)))
        col.addView(row, LinearLayout.LayoutParams(-1, -2).apply { topMargin = dp(8f) })
        return col
    }

    private fun setStatus(text: String) = runOnUiThread { statusText.text = text }

    // ───────────────────────────── Ciclo de vida ─────────────────────────────

    override fun onResume() {
        super.onResume()
        if (checkSelfPermission(Manifest.permission.CAMERA) != PackageManager.PERMISSION_GRANTED) return
        if (session == null) {
            try {
                when (ArCoreApk.getInstance().requestInstall(this, !installRequested)) {
                    ArCoreApk.InstallStatus.INSTALL_REQUESTED -> {
                        installRequested = true
                        return
                    }
                    ArCoreApk.InstallStatus.INSTALLED -> Unit
                    else -> Unit
                }
                val s = Session(this)
                val config = Config(s).apply {
                    planeFindingMode = Config.PlaneFindingMode.HORIZONTAL_AND_VERTICAL
                    updateMode = Config.UpdateMode.LATEST_CAMERA_IMAGE
                    focusMode = Config.FocusMode.AUTO
                    // Profundidade: é ela que mede a água inclinada (o ARCore só
                    // reconhece planos horizontais e verticais).
                    if (s.isDepthModeSupported(Config.DepthMode.AUTOMATIC)) {
                        depthMode = Config.DepthMode.AUTOMATIC
                    }
                }
                s.configure(config)
                session = s
            } catch (e: UnavailableException) {
                finishWithError("ARCore indisponível neste aparelho: ${e.javaClass.simpleName}")
                return
            } catch (e: Exception) {
                finishWithError("Não foi possível iniciar a realidade aumentada: ${e.message}")
                return
            }
        }
        try {
            session?.resume()
        } catch (e: CameraNotAvailableException) {
            finishWithError("A câmera está ocupada por outro app.")
            return
        }
        surfaceView.onResume()
    }

    override fun onPause() {
        super.onPause()
        surfaceView.onPause()
        session?.pause()
    }

    override fun onDestroy() {
        session?.close()
        session = null
        super.onDestroy()
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == CAMERA_REQUEST &&
            (grantResults.isEmpty() || grantResults[0] != PackageManager.PERMISSION_GRANTED)
        ) {
            finishWithError("Sem permissão de câmera não dá para escanear.")
        }
    }

    @Deprecated("Deprecated in Java")
    override fun onBackPressed() = cancel()

    private fun cancel() {
        setResult(RESULT_CANCELED)
        finish()
    }

    private fun finishWithError(message: String) {
        setResult(RESULT_CANCELED, Intent().putExtra(EXTRA_ERROR, message))
        finish()
    }

    // ───────────────────────────── Ações (thread GL) ─────────────────────────────

    private fun undo() {
        if (currentFace.isNotEmpty()) {
            val a = currentFace.removeAt(currentFace.size - 1)
            approxAnchors.remove(a)
            a.detach()
        } else if (closedFaces.isNotEmpty()) {
            // Reabre a última água fechada para continuar editando.
            currentFace.addAll(closedFaces.removeAt(closedFaces.size - 1))
        }
    }

    private fun closeCurrentFace() {
        if (currentFace.size < 3) {
            setStatus("Marque pelo menos 3 cantos para fechar a água.")
            return
        }
        closedFaces.add(currentFace.toMutableList())
        currentFace.clear()
        setStatus("Água ${closedFaces.size} salva. Vá para a próxima ou toque em Concluir.")
    }

    private fun finishScan() {
        if (currentFace.size >= 3) closeCurrentFace()
        if (closedFaces.isEmpty()) {
            setStatus("Nenhuma água fechada ainda.")
            return
        }
        val faces = JSONArray()
        for (face in closedFaces) {
            val pts = JSONArray()
            for (a in face) {
                val t = a.pose.translation
                pts.put(JSONArray().put(t[0].toDouble()).put(t[1].toDouble()).put(t[2].toDouble()))
            }
            faces.put(JSONObject().put("points", pts).put("approx", face.count { it in approxAnchors }))
        }
        val approxTotal = closedFaces.sumOf { face -> face.count { it in approxAnchors } }
        val json = JSONObject()
            .put("platform", "arcore")
            .put("lidar", false)
            .put("depth", session?.config?.depthMode == Config.DepthMode.AUTOMATIC)
            .put("approxPoints", approxTotal)
            .put("faces", faces)
            .toString()
        runOnUiThread {
            setResult(RESULT_OK, Intent().putExtra(EXTRA_RESULT, json))
            finish()
        }
    }

    // ───────────────────────────── Renderização ─────────────────────────────

    override fun onSurfaceCreated(gl: GL10?, config: EGLConfig?) {
        GLES20.glClearColor(0f, 0f, 0f, 1f)
        background.createOnGlThread()
        textureSet = false
    }

    override fun onSurfaceChanged(gl: GL10?, width: Int, height: Int) {
        GLES20.glViewport(0, 0, width, height)
        viewWidth = width
        viewHeight = height
        // A tela fica travada em retrato.
        session?.setDisplayGeometry(Surface.ROTATION_0, width, height)
    }

    override fun onDrawFrame(gl: GL10?) {
        GLES20.glClear(GLES20.GL_COLOR_BUFFER_BIT or GLES20.GL_DEPTH_BUFFER_BIT)
        val s = session ?: return
        if (!textureSet) {
            s.setCameraTextureName(background.textureId)
            s.setDisplayGeometry(Surface.ROTATION_0, viewWidth, viewHeight)
            textureSet = true
        }
        val frame: Frame = try {
            s.update()
        } catch (e: Exception) {
            return
        }
        background.draw(frame)

        val camera = frame.camera
        if (camera.trackingState != TrackingState.TRACKING) {
            setStatus(trackingMessage(camera))
            overlay.post { overlay.update(null) }
            return
        }

        camera.getViewMatrix(viewMatrix, 0)
        camera.getProjectionMatrix(projMatrix, 0, 0.05f, 100f)
        Matrix.multiplyMM(viewProj, 0, projMatrix, 0, viewMatrix, 0)

        val aim = centerAim(frame, camera)
        if (addRequested) {
            addRequested = false
            val anchor = s.createAnchor(Pose.makeTranslation(aim.point[0], aim.point[1], aim.point[2]))
            currentFace.add(anchor)
            if (aim.approx) approxAnchors.add(anchor)
        }

        overlay.post { overlay.update(buildSnapshot(s, camera, aim)) }
    }

    /**
     * Marcação livre: sempre devolve um ponto. Ordem: profundidade/planos do
     * ARCore, depois o plano da água atual (a partir do 3º canto) e, por último,
     * a última distância lida, marcada como aproximada (mira laranja).
     */
    private fun centerAim(frame: Frame, camera: Camera): Aim {
        val pose = camera.displayOrientedPose
        val origin = pose.translation
        val z = pose.zAxis
        val dir = floatArrayOf(-z[0], -z[1], -z[2])

        pickHit(frame, viewWidth / 2f, viewHeight / 2f)?.let { hit ->
            val p = hit.hitPose.translation
            lastGoodDistance = dist(p, origin).toFloat()
            return Aim(p, false)
        }
        facePlaneHit(origin, dir)?.let { p ->
            if (dist(p, origin) <= MAX_PLANE_DISTANCE) {
                lastGoodDistance = dist(p, origin).toFloat()
                return Aim(p, false)
            }
        }
        val d = lastGoodDistance ?: DEFAULT_APPROX_DISTANCE
        return Aim(floatArrayOf(origin[0] + dir[0] * d, origin[1] + dir[1] * d, origin[2] + dir[2] * d), true)
    }

    /** Cruza a mira com o plano dos cantos já marcados na água atual (3 ou mais). */
    private fun facePlaneHit(origin: FloatArray, dir: FloatArray): FloatArray? {
        val pts = currentFace.map { anchorPos(it) }
        if (pts.size < 3) return null
        var nx = 0.0
        var ny = 0.0
        var nz = 0.0
        var cx = 0.0
        var cy = 0.0
        var cz = 0.0
        for (i in pts.indices) {
            val a = pts[i]
            val b = pts[(i + 1) % pts.size]
            nx += (a[1] - b[1]).toDouble() * (a[2] + b[2])
            ny += (a[2] - b[2]).toDouble() * (a[0] + b[0])
            nz += (a[0] - b[0]).toDouble() * (a[1] + b[1])
            cx += a[0]; cy += a[1]; cz += a[2]
        }
        val len = sqrt(nx * nx + ny * ny + nz * nz)
        if (len < 1e-4) return null
        nx /= len; ny /= len; nz /= len
        cx /= pts.size; cy /= pts.size; cz /= pts.size
        val denom = nx * dir[0] + ny * dir[1] + nz * dir[2]
        if (abs(denom) < 1e-3) return null
        val t = (nx * (cx - origin[0]) + ny * (cy - origin[1]) + nz * (cz - origin[2])) / denom
        if (t <= 0) return null
        return floatArrayOf(
            (origin[0] + dir[0] * t).toFloat(),
            (origin[1] + dir[1] * t).toFloat(),
            (origin[2] + dir[2] * t).toFloat(),
        )
    }

    /**
     * Escolhe o ponto medido pela mira. Em cima do telhado a água é inclinada e o
     * ARCore não a reconhece como plano, então a profundidade vem primeiro.
     */
    private fun pickHit(frame: Frame, x: Float, y: Float): HitResult? {
        val hits = try {
            frame.hitTest(x, y)
        } catch (e: Exception) {
            return null
        }
        hits.firstOrNull { it.trackable is DepthPoint && it.distance < MAX_DISTANCE }?.let { return it }
        hits.firstOrNull {
            val t = it.trackable
            t is Plane && t.trackingState == TrackingState.TRACKING && t.isPoseInPolygon(it.hitPose) &&
                it.distance < MAX_DISTANCE
        }?.let { return it }
        hits.firstOrNull {
            val t = it.trackable
            t is Point && t.orientationMode == Point.OrientationMode.ESTIMATED_SURFACE_NORMAL &&
                it.distance < MAX_DISTANCE
        }?.let { return it }
        return null
    }

    private fun trackingMessage(camera: Camera): String = when (camera.trackingFailureReason) {
        TrackingFailureReason.INSUFFICIENT_LIGHT -> "Pouca luz. Procure um lugar mais claro."
        TrackingFailureReason.EXCESSIVE_MOTION -> "Movimento rápido demais. Ande mais devagar."
        TrackingFailureReason.INSUFFICIENT_FEATURES -> "Aponte para uma área com mais textura (telhas, bordas)."
        TrackingFailureReason.CAMERA_UNAVAILABLE -> "Câmera indisponível."
        else -> "Mova o celular devagar para reconhecer o telhado…"
    }

    private fun project(x: Float, y: Float, z: Float): FloatArray? {
        val out = FloatArray(4)
        Matrix.multiplyMV(out, 0, viewProj, 0, floatArrayOf(x, y, z, 1f), 0)
        if (out[3] <= 0.0001f) return null
        val nx = out[0] / out[3]
        val ny = out[1] / out[3]
        return floatArrayOf((nx + 1f) / 2f * viewWidth, (1f - ny) / 2f * viewHeight)
    }

    private fun anchorPos(a: Anchor): FloatArray = a.pose.translation

    private fun buildSnapshot(s: Session, camera: Camera, aim: Aim): OverlaySnapshot {
        // Planos reconhecidos (chão, laje, platibanda): preenchidos em azul.
        val planes = mutableListOf<OverlayPolygon>()
        for (plane in s.getAllTrackables(Plane::class.java)) {
            if (plane.trackingState != TrackingState.TRACKING || plane.subsumedBy != null) continue
            val poly = plane.polygon
            poly.rewind()
            val local = FloatArray(poly.remaining())
            poly.get(local)
            if (local.size < 6) continue
            val pose = plane.centerPose
            val screen = mutableListOf<FloatArray>()
            var ok = true
            var i = 0
            while (i < local.size) {
                val w = pose.transformPoint(floatArrayOf(local[i], 0f, local[i + 1]))
                val p = project(w[0], w[1], w[2])
                if (p == null) {
                    ok = false
                    break
                }
                screen.add(p)
                i += 2
            }
            if (!ok) continue
            planes.add(OverlayPolygon(screen, shoelace(local), null))
        }

        val faces = closedFaces.mapIndexed { index, face ->
            val world = face.map { anchorPos(it) }
            OverlayPolygon(world.mapNotNull { project(it[0], it[1], it[2]) }, polygonArea3d(world), "Água ${index + 1}")
        }

        val reticleWorld = aim.point
        val currentWorld = currentFace.map { anchorPos(it) }
        val currentScreen = currentWorld.map { project(it[0], it[1], it[2]) }
        val segLabels = mutableListOf<Pair<FloatArray, String>>()
        for (i in 1 until currentWorld.size) {
            val a = currentScreen[i - 1]
            val b = currentScreen[i]
            if (a != null && b != null) {
                segLabels.add(floatArrayOf((a[0] + b[0]) / 2, (a[1] + b[1]) / 2) to meters(dist(currentWorld[i - 1], currentWorld[i])))
            }
        }
        var liveLength: String? = null
        if (currentWorld.isNotEmpty()) {
            liveLength = meters(dist(currentWorld.last(), reticleWorld))
        }
        // Prévia da água em andamento, fechando pela mira.
        var previewArea: Double? = null
        if (currentWorld.size >= 2) {
            previewArea = polygonArea3d(currentWorld + listOf(reticleWorld))
        }

        val status = when {
            currentWorld.isEmpty() && closedFaces.isEmpty() ->
                if (aim.approx) "Mira laranja: sem leitura da telha, o ponto fica aproximado. Chegue a até 5 m."
                else "Mire num canto da água e toque em + Marcar canto."
            currentWorld.isEmpty() -> "${closedFaces.size} água(s) prontas. Marque o 1º canto da próxima."
            else -> "Água ${closedFaces.size + 1}: ${currentWorld.size} canto(s)" +
                (previewArea?.let { " • ${area(it)}" } ?: "") +
                (if (aim.approx) " • mira aproximada" else "")
        }
        setStatus(status)

        return OverlaySnapshot(
            planes = planes,
            faces = faces,
            current = currentScreen,
            segmentLabels = segLabels,
            reticle = floatArrayOf(viewWidth / 2f, viewHeight / 2f),
            reticleHasHit = !aim.approx,
            reticleApprox = aim.approx,
            reticleScreenPoint = project(reticleWorld[0], reticleWorld[1], reticleWorld[2]),
            liveLength = liveLength,
            previewArea = previewArea?.let { area(it) },
            areaFormatter = { area(it) },
        )
    }

    companion object {
        const val EXTRA_RESULT = "roof_scan_result"
        const val EXTRA_ERROR = "roof_scan_error"
        private const val CAMERA_REQUEST = 7310
        /** Alcance confiável da profundidade do ARCore. */
        private const val MAX_DISTANCE = 5f
        /** O plano da água atual pode ser estendido um pouco além disso. */
        private const val MAX_PLANE_DISTANCE = 8.0
        /** Distância do ponto aproximado quando nada foi lido ainda. */
        private const val DEFAULT_APPROX_DISTANCE = 3f

        fun dist(a: FloatArray, b: FloatArray): Double {
            val dx = (a[0] - b[0]).toDouble()
            val dy = (a[1] - b[1]).toDouble()
            val dz = (a[2] - b[2]).toDouble()
            return sqrt(dx * dx + dy * dy + dz * dz)
        }

        /** Área em m² de um polígono 2D (pares x,z) pela fórmula do cadarço. */
        fun shoelace(xz: FloatArray): Double {
            var sum = 0.0
            val n = xz.size / 2
            for (i in 0 until n) {
                val j = (i + 1) % n
                sum += xz[i * 2].toDouble() * xz[j * 2 + 1] - xz[j * 2].toDouble() * xz[i * 2 + 1]
            }
            return abs(sum) / 2.0
        }

        /** Área real (inclinada) de um polígono 3D pelo método de Newell. */
        fun polygonArea3d(pts: List<FloatArray>): Double {
            var nx = 0.0
            var ny = 0.0
            var nz = 0.0
            for (i in pts.indices) {
                val a = pts[i]
                val b = pts[(i + 1) % pts.size]
                nx += (a[1] - b[1]).toDouble() * (a[2] + b[2])
                ny += (a[2] - b[2]).toDouble() * (a[0] + b[0])
                nz += (a[0] - b[0]).toDouble() * (a[1] + b[1])
            }
            return sqrt(nx * nx + ny * ny + nz * nz) / 2.0
        }

        fun meters(v: Double): String = String.format(java.util.Locale("pt", "BR"), "%.2f m", v)
        fun area(v: Double): String = String.format(java.util.Locale("pt", "BR"), "%.2f m²", v)
    }
}
