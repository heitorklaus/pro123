package com.taos.roof_ar

import android.content.Context
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RectF
import android.view.View

internal class OverlayPolygon(
    val screen: List<FloatArray>,
    val areaM2: Double,
    val label: String?,
)

internal class OverlaySnapshot(
    val planes: List<OverlayPolygon>,
    val faces: List<OverlayPolygon>,
    val current: List<FloatArray?>,
    val segmentLabels: List<Pair<FloatArray, String>>,
    val reticle: FloatArray,
    val reticleHasHit: Boolean,
    /** Ponto sem leitura de superfície: vai na distância aproximada (laranja). */
    val reticleApprox: Boolean,
    val reticleScreenPoint: FloatArray?,
    val liveLength: String?,
    val previewArea: String?,
    val areaFormatter: (Double) -> String,
)

/** Camada 2D desenhada por cima da câmera: superfícies, águas, cantos e medidas. */
internal class RoofOverlayView(context: Context) : View(context) {
    private var snap: OverlaySnapshot? = null
    private val density = resources.displayMetrics.density

    private val planeFill = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = 0x332563EB; style = Paint.Style.FILL }
    private val planeStroke = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = 0x993B82F6.toInt(); style = Paint.Style.STROKE; strokeWidth = 1.5f * density
    }
    private val faceFill = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = 0x66F59E0B; style = Paint.Style.FILL }
    private val faceStroke = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = 0xFFF59E0B.toInt(); style = Paint.Style.STROKE; strokeWidth = 3f * density
    }
    private val previewFill = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = 0x4410B981; style = Paint.Style.FILL }
    private val line = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.WHITE; style = Paint.Style.STROKE; strokeWidth = 3f * density
    }
    private val liveLine = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = 0xFF10B981.toInt(); style = Paint.Style.STROKE; strokeWidth = 2.5f * density
        pathEffect = android.graphics.DashPathEffect(floatArrayOf(12f * density, 8f * density), 0f)
    }
    private val dot = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.WHITE; style = Paint.Style.FILL }
    private val dotRing = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = 0xFF2563EB.toInt(); style = Paint.Style.STROKE; strokeWidth = 3f * density
    }
    private val reticlePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        style = Paint.Style.STROKE; strokeWidth = 2.5f * density
    }
    private val text = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.WHITE; textSize = 13f * density; isFakeBoldText = true; textAlign = Paint.Align.CENTER
    }
    private val labelBg = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = 0xCC0F172A.toInt() }

    fun update(snapshot: OverlaySnapshot?) {
        snap = snapshot
        invalidate()
    }

    override fun onDraw(canvas: Canvas) {
        super.onDraw(canvas)
        val s = snap ?: return

        for (p in s.planes) {
            val path = pathOf(p.screen, true) ?: continue
            canvas.drawPath(path, planeFill)
            canvas.drawPath(path, planeStroke)
            if (p.areaM2 > 0.5) centroid(p.screen)?.let { label(canvas, it, s.areaFormatter(p.areaM2)) }
        }

        for (f in s.faces) {
            val path = pathOf(f.screen, true) ?: continue
            canvas.drawPath(path, faceFill)
            canvas.drawPath(path, faceStroke)
            centroid(f.screen)?.let { label(canvas, it, "${f.label ?: ""}  ${s.areaFormatter(f.areaM2)}") }
        }

        // Água em andamento + prévia fechando pela mira.
        val cur = s.current.filterNotNull()
        if (cur.size >= 2 && s.reticleScreenPoint != null) {
            pathOf(cur + listOf(s.reticleScreenPoint), true)?.let { canvas.drawPath(it, previewFill) }
        }
        pathOf(cur, false)?.let { canvas.drawPath(it, line) }
        if (cur.isNotEmpty() && s.reticleScreenPoint != null) {
            val a = cur.last()
            val b = s.reticleScreenPoint
            canvas.drawLine(a[0], a[1], b[0], b[1], liveLine)
            s.liveLength?.let { label(canvas, floatArrayOf((a[0] + b[0]) / 2, (a[1] + b[1]) / 2 - 18 * density), it) }
        }
        for (p in cur) {
            canvas.drawCircle(p[0], p[1], 7f * density, dot)
            canvas.drawCircle(p[0], p[1], 7f * density, dotRing)
        }
        for ((pos, txt) in s.segmentLabels) label(canvas, pos, txt)

        // Mira no centro da tela.
        reticlePaint.color = when {
            s.reticleApprox -> 0xFFF59E0B.toInt()
            s.reticleHasHit -> 0xFF10B981.toInt()
            else -> 0xFFEF4444.toInt()
        }
        val c = s.reticle
        canvas.drawCircle(c[0], c[1], 18f * density, reticlePaint)
        canvas.drawLine(c[0] - 26 * density, c[1], c[0] - 8 * density, c[1], reticlePaint)
        canvas.drawLine(c[0] + 8 * density, c[1], c[0] + 26 * density, c[1], reticlePaint)
        canvas.drawLine(c[0], c[1] - 26 * density, c[0], c[1] - 8 * density, reticlePaint)
        canvas.drawLine(c[0], c[1] + 8 * density, c[0], c[1] + 26 * density, reticlePaint)
        s.previewArea?.let { label(canvas, floatArrayOf(c[0], c[1] + 48 * density), it) }
    }

    private fun pathOf(pts: List<FloatArray>, close: Boolean): Path? {
        if (pts.size < 2) return null
        val path = Path()
        path.moveTo(pts[0][0], pts[0][1])
        for (i in 1 until pts.size) path.lineTo(pts[i][0], pts[i][1])
        if (close) path.close()
        return path
    }

    private fun centroid(pts: List<FloatArray>): FloatArray? {
        if (pts.isEmpty()) return null
        var x = 0f
        var y = 0f
        for (p in pts) {
            x += p[0]
            y += p[1]
        }
        return floatArrayOf(x / pts.size, y / pts.size)
    }

    private fun label(canvas: Canvas, pos: FloatArray, txt: String) {
        val w = text.measureText(txt)
        val h = text.textSize
        val pad = 6 * density
        val r = RectF(pos[0] - w / 2 - pad, pos[1] - h - pad / 2, pos[0] + w / 2 + pad, pos[1] + pad)
        canvas.drawRoundRect(r, 8 * density, 8 * density, labelBg)
        canvas.drawText(txt, pos[0], pos[1], text)
    }
}
