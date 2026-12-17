package app.netcatty.mobile

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.pdf.PdfRenderer
import android.os.Handler
import android.os.Looper
import android.os.ParcelFileDescriptor
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.util.UUID
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.Executors
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

class PdfPreviewChannel(messenger: BinaryMessenger) : MethodChannel.MethodCallHandler {
    private companion object {
        const val MAX_DOCUMENT_BYTES = 64L * 1024 * 1024
        const val MAX_RENDER_EDGE = 2880
        const val MAX_OPEN_DOCUMENTS = 4
    }

    private val channel = MethodChannel(messenger, "app.netcatty.mobile/pdf_preview")
    private val executor = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())
    private val documents = ConcurrentHashMap<String, OpenDocument>()

    private data class OpenDocument(
        val fd: ParcelFileDescriptor,
        val renderer: PdfRenderer,
    ) {
        val lock = Any()
    }

    init {
        channel.setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "openDocument" -> {
                val path = call.argument<String>("path")
                if (path.isNullOrEmpty()) {
                    result.error("invalid_args", "Missing PDF path", null)
                    return
                }
                executor.execute {
                    try {
                        val file = File(path)
                        require(file.isFile && file.length() in 1L..MAX_DOCUMENT_BYTES) {
                            "Invalid or oversized PDF file"
                        }
                        check(documents.size < MAX_OPEN_DOCUMENTS) { "Too many open PDF previews" }
                        val fd = ParcelFileDescriptor.open(file, ParcelFileDescriptor.MODE_READ_ONLY)
                        val renderer = try {
                            PdfRenderer(fd)
                        } catch (e: Exception) {
                            fd.close()
                            throw e
                        }
                        val docId = UUID.randomUUID().toString()
                        documents[docId] = OpenDocument(fd, renderer)
                        val payload = mapOf(
                            "docId" to docId,
                            "pageCount" to renderer.pageCount,
                        )
                        mainHandler.post { result.success(payload) }
                    } catch (e: Exception) {
                        mainHandler.post {
                            result.error("pdf_open_failed", e.message ?: "Failed to open PDF", null)
                        }
                    }
                }
            }
            "renderPage" -> {
                val docId = call.argument<String>("docId")
                val pageIndex = call.argument<Number>("pageIndex")?.toInt() ?: 0
                val maxWidth = (call.argument<Number>("maxWidth")?.toInt() ?: 1440)
                    .coerceIn(240, MAX_RENDER_EDGE)
                val doc = if (docId != null) documents[docId] else null
                if (doc == null) {
                    result.error("not_found", "PDF document handle not found", null)
                    return
                }
                executor.execute {
                    try {
                        val bytes = synchronized(doc.lock) {
                            if (pageIndex < 0 || pageIndex >= doc.renderer.pageCount) {
                                throw IndexOutOfBoundsException("Page index $pageIndex out of bounds")
                            }
                            doc.renderer.openPage(pageIndex).use { page ->
                                require(page.width > 0 && page.height > 0) { "Invalid PDF page size" }
                                val scale = min(
                                    maxWidth.toDouble() / page.width,
                                    MAX_RENDER_EDGE.toDouble() / page.height,
                                )
                                val width = max(1, (page.width * scale).roundToInt())
                                val height = max(1, (page.height * scale).roundToInt())
                                val bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
                                try {
                                    val canvas = Canvas(bitmap)
                                    canvas.drawColor(Color.WHITE)
                                    page.render(
                                        bitmap,
                                        null,
                                        null,
                                        PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY,
                                    )
                                    ByteArrayOutputStream().use { out ->
                                        bitmap.compress(Bitmap.CompressFormat.PNG, 100, out)
                                        out.toByteArray()
                                    }
                                } finally {
                                    bitmap.recycle()
                                }
                            }
                        }
                        mainHandler.post { result.success(bytes) }
                    } catch (e: Exception) {
                        mainHandler.post {
                            result.error("pdf_render_failed", e.message ?: "Failed to render page", null)
                        }
                    }
                }
            }
            "closeDocument" -> {
                val docId = call.argument<String>("docId")
                val removed = if (docId != null) documents.remove(docId) else null
                executor.execute {
                    if (removed != null) {
                        closeQuietly(removed)
                    }
                    mainHandler.post { result.success(null) }
                }
            }
            else -> result.notImplemented()
        }
    }

    private fun closeQuietly(doc: OpenDocument) {
        synchronized(doc.lock) {
            try {
                doc.renderer.close()
            } catch (_: Exception) {
            }
            try {
                doc.fd.close()
            } catch (_: Exception) {
            }
        }
    }

    fun dispose() {
        channel.setMethodCallHandler(null)
        executor.execute {
            val all = documents.values.toList()
            documents.clear()
            all.forEach { closeQuietly(it) }
            executor.shutdown()
        }
    }
}
