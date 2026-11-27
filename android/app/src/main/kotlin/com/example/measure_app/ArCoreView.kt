package com.example.measure_app

import android.content.Context
import android.opengl.GLES11Ext
import android.opengl.GLES20
import android.opengl.GLSurfaceView
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.view.Surface
import android.view.View
import android.view.WindowManager
import com.google.ar.core.ArCoreApk
import com.google.ar.core.Config
import com.google.ar.core.Coordinates2d
import com.google.ar.core.DepthPoint
import com.google.ar.core.Frame
import com.google.ar.core.HitResult
import com.google.ar.core.Plane
import com.google.ar.core.Point
import com.google.ar.core.Session
import com.google.ar.core.TrackingState
import com.google.ar.core.exceptions.CameraNotAvailableException
import com.google.ar.core.exceptions.UnavailableDeviceNotCompatibleException
import com.google.ar.core.exceptions.UnavailableException
import com.google.ar.core.exceptions.UnavailableUserDeclinedInstallationException
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.nio.FloatBuffer
import javax.microedition.khronos.egl.EGLConfig
import javax.microedition.khronos.opengles.GL10

class ArCoreViewFactory(
    private val activity: MainActivity,
    private val messenger: BinaryMessenger,
) : PlatformViewFactory(StandardMessageCodec.INSTANCE) {
    override fun create(context: Context, viewId: Int, args: Any?): PlatformView =
        ArCoreView(activity, messenger, viewId)

    companion object {
        const val TYPE = "measure_app/arcore_view"
    }
}

/**
 * Shows the ARCore camera feed and, every frame, tells Flutter
 * (channel `measure_app/arcore_<id>`, method `frame`) where the centre of the
 * screen lands in the world plus the camera matrices, so Flutter can draw the
 * points, lines and angle itself.
 */
class ArCoreView(
    private val activity: MainActivity,
    messenger: BinaryMessenger,
    id: Int,
) : PlatformView, GLSurfaceView.Renderer, MethodChannel.MethodCallHandler {

    private val channel = MethodChannel(messenger, "measure_app/arcore_$id")
    private val main = Handler(Looper.getMainLooper())

    private val surface = GLSurfaceView(activity).apply {
        preserveEGLContextOnPause = true
        setEGLContextClientVersion(2)
        setEGLConfigChooser(8, 8, 8, 8, 16, 0)
        setRenderer(this@ArCoreView)
        renderMode = GLSurfaceView.RENDERMODE_CONTINUOUSLY
    }

    @Volatile private var session: Session? = null
    @Volatile private var textureAttached = false
    @Volatile private var disposed = false
    private var installRequested = false

    /** False while Flutter has paused us (app not on screen). */
    private var wanted = true

    private var viewWidth = 0
    private var viewHeight = 0
    @Volatile private var displayChanged = false

    private val background = BackgroundRenderer()

    init {
        channel.setMethodCallHandler(this)
        start()
    }

    override fun getView(): View = surface

    override fun dispose() {
        disposed = true
        channel.setMethodCallHandler(null)
        surface.onPause()
        session?.let {
            it.pause()
            it.close()
        }
        session = null
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "pause" -> {
                pause()
                result.success(null)
            }
            "resume" -> {
                start()
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    private fun pause() {
        wanted = false
        surface.onPause()
        session?.pause()
    }

    private fun start() {
        if (disposed) return
        wanted = true
        activity.requestCamera { granted ->
            // The app may have left the screen while the permission prompt
            // was up; it will be started again when it comes back.
            if (disposed || !wanted) return@requestCamera
            if (!granted) {
                sendStatus("error", "Camera access is off. Turn it on in Settings to use AR.")
                return@requestCamera
            }
            try {
                if (session == null) {
                    val install = ArCoreApk.getInstance().requestInstall(activity, !installRequested)
                    if (install == ArCoreApk.InstallStatus.INSTALL_REQUESTED) {
                        // The Play Store opens; we start again when the app resumes.
                        installRequested = true
                        return@requestCamera
                    }
                    val s = Session(activity)
                    val config = Config(s).apply {
                        planeFindingMode = Config.PlaneFindingMode.HORIZONTAL_AND_VERTICAL
                        focusMode = Config.FocusMode.AUTO
                        if (s.isDepthModeSupported(Config.DepthMode.AUTOMATIC)) {
                            // Lets points land on plain, textureless surfaces.
                            depthMode = Config.DepthMode.AUTOMATIC
                        }
                    }
                    s.configure(config)
                    textureAttached = false
                    displayChanged = true
                    session = s
                }
                session!!.resume()
                surface.onResume()
                sendStatus("running", null)
            } catch (e: UnavailableDeviceNotCompatibleException) {
                sendStatus("error", "This phone doesn't support ARCore.")
            } catch (e: UnavailableUserDeclinedInstallationException) {
                sendStatus("error", "AR measuring needs Google Play Services for AR.")
            } catch (e: UnavailableException) {
                sendStatus("error", "ARCore isn't available: ${e.message}")
            } catch (e: CameraNotAvailableException) {
                sendStatus("error", "The camera is being used by another app.")
            } catch (e: SecurityException) {
                sendStatus("error", "Camera access is off. Turn it on in Settings to use AR.")
            }
        }
    }

    private fun sendStatus(state: String, message: String?) {
        main.post {
            if (!disposed) channel.invokeMethod("status", mapOf("state" to state, "message" to message))
        }
    }

    // ---- Rendering (GL thread) ----

    override fun onSurfaceCreated(gl: GL10?, config: EGLConfig?) {
        GLES20.glClearColor(0f, 0f, 0f, 1f)
        background.create()
        textureAttached = false
    }

    override fun onSurfaceChanged(gl: GL10?, width: Int, height: Int) {
        GLES20.glViewport(0, 0, width, height)
        viewWidth = width
        viewHeight = height
        displayChanged = true
    }

    override fun onDrawFrame(gl: GL10?) {
        GLES20.glClear(GLES20.GL_COLOR_BUFFER_BIT or GLES20.GL_DEPTH_BUFFER_BIT)
        val s = session ?: return
        if (!textureAttached) {
            s.setCameraTextureName(background.textureId)
            textureAttached = true
        }
        if (displayChanged && viewWidth > 0) {
            s.setDisplayGeometry(displayRotation(), viewWidth, viewHeight)
            displayChanged = false
        }
        val frame = try {
            s.update()
        } catch (e: Exception) {
            return
        }
        // Must run on every frame: ARCore reports a geometry change only once,
        // and that is often a frame with no camera image yet.
        background.updateGeometry(frame)
        if (frame.timestamp == 0L) return
        background.draw()

        val camera = frame.camera
        val tracking = camera.trackingState == TrackingState.TRACKING
        val view = FloatArray(16)
        val proj = FloatArray(16)
        var aim: List<Double>? = null
        if (tracking) {
            camera.getViewMatrix(view, 0)
            camera.getProjectionMatrix(proj, 0, 0.05f, 100f)
            aim = hitCenter(frame)
        }
        val reason = if (tracking) null else camera.trackingFailureReason.name
        val message = mapOf(
            "tracking" to tracking,
            "reason" to reason,
            "aim" to aim,
            "view" to view.map { it.toDouble() },
            "proj" to proj.map { it.toDouble() },
        )
        main.post { if (!disposed) channel.invokeMethod("frame", message) }
    }

    /** World position under the centre of the screen, preferring real surfaces. */
    private fun hitCenter(frame: Frame): List<Double>? {
        fun rank(hit: HitResult): Int = when (val t = hit.trackable) {
            is Plane -> if (t.isPoseInPolygon(hit.hitPose)) 0 else 9
            is DepthPoint -> 1
            is Point ->
                if (t.orientationMode == Point.OrientationMode.ESTIMATED_SURFACE_NORMAL) 2 else 3
            else -> 9
        }
        val best = frame.hitTest(viewWidth / 2f, viewHeight / 2f)
            .filter { rank(it) < 9 }
            .minByOrNull(::rank) ?: return null
        val p = best.hitPose
        return listOf(p.tx().toDouble(), p.ty().toDouble(), p.tz().toDouble())
    }

    @Suppress("DEPRECATION")
    private fun displayRotation(): Int =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            activity.display?.rotation ?: Surface.ROTATION_0
        } else {
            (activity.getSystemService(Context.WINDOW_SERVICE) as WindowManager)
                .defaultDisplay.rotation
        }
}

/** Draws the ARCore camera image as a full-screen quad. */
private class BackgroundRenderer {
    var textureId = -1
        private set
    private var program = 0
    private var positionAttr = 0
    private var texCoordAttr = 0

    private val quad: FloatBuffer = floatBuffer(floatArrayOf(-1f, -1f, 1f, -1f, -1f, 1f, 1f, 1f))
    private val texCoords: FloatBuffer = floatBuffer(FloatArray(8))

    fun create() {
        val tex = IntArray(1)
        GLES20.glGenTextures(1, tex, 0)
        textureId = tex[0]
        val target = GLES11Ext.GL_TEXTURE_EXTERNAL_OES
        GLES20.glBindTexture(target, textureId)
        GLES20.glTexParameteri(target, GLES20.GL_TEXTURE_WRAP_S, GLES20.GL_CLAMP_TO_EDGE)
        GLES20.glTexParameteri(target, GLES20.GL_TEXTURE_WRAP_T, GLES20.GL_CLAMP_TO_EDGE)
        GLES20.glTexParameteri(target, GLES20.GL_TEXTURE_MIN_FILTER, GLES20.GL_LINEAR)
        GLES20.glTexParameteri(target, GLES20.GL_TEXTURE_MAG_FILTER, GLES20.GL_LINEAR)

        program = GLES20.glCreateProgram().also {
            GLES20.glAttachShader(it, compile(GLES20.GL_VERTEX_SHADER, VERTEX))
            GLES20.glAttachShader(it, compile(GLES20.GL_FRAGMENT_SHADER, FRAGMENT))
            GLES20.glLinkProgram(it)
        }
        positionAttr = GLES20.glGetAttribLocation(program, "a_Position")
        texCoordAttr = GLES20.glGetAttribLocation(program, "a_TexCoord")
    }

    /** Maps the camera image onto the screen quad when the screen changes. */
    fun updateGeometry(frame: Frame) {
        if (frame.hasDisplayGeometryChanged()) {
            quad.position(0)
            texCoords.position(0)
            frame.transformCoordinates2d(
                Coordinates2d.OPENGL_NORMALIZED_DEVICE_COORDINATES, quad,
                Coordinates2d.TEXTURE_NORMALIZED, texCoords,
            )
        }
    }

    fun draw() {
        GLES20.glDisable(GLES20.GL_DEPTH_TEST)
        GLES20.glDepthMask(false)
        GLES20.glActiveTexture(GLES20.GL_TEXTURE0)
        GLES20.glBindTexture(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, textureId)
        GLES20.glUseProgram(program)
        quad.position(0)
        texCoords.position(0)
        GLES20.glVertexAttribPointer(positionAttr, 2, GLES20.GL_FLOAT, false, 0, quad)
        GLES20.glVertexAttribPointer(texCoordAttr, 2, GLES20.GL_FLOAT, false, 0, texCoords)
        GLES20.glEnableVertexAttribArray(positionAttr)
        GLES20.glEnableVertexAttribArray(texCoordAttr)
        GLES20.glDrawArrays(GLES20.GL_TRIANGLE_STRIP, 0, 4)
        GLES20.glDisableVertexAttribArray(positionAttr)
        GLES20.glDisableVertexAttribArray(texCoordAttr)
        GLES20.glDepthMask(true)
        GLES20.glEnable(GLES20.GL_DEPTH_TEST)
    }

    private fun compile(type: Int, source: String): Int =
        GLES20.glCreateShader(type).also {
            GLES20.glShaderSource(it, source)
            GLES20.glCompileShader(it)
        }

    private companion object {
        const val VERTEX = """
            attribute vec4 a_Position;
            attribute vec2 a_TexCoord;
            varying vec2 v_TexCoord;
            void main() {
                gl_Position = a_Position;
                v_TexCoord = a_TexCoord;
            }
        """
        const val FRAGMENT = """
            #extension GL_OES_EGL_image_external : require
            precision mediump float;
            varying vec2 v_TexCoord;
            uniform samplerExternalOES sTexture;
            void main() {
                gl_FragColor = texture2D(sTexture, v_TexCoord);
            }
        """

        fun floatBuffer(values: FloatArray): FloatBuffer =
            ByteBuffer.allocateDirect(values.size * 4)
                .order(ByteOrder.nativeOrder())
                .asFloatBuffer()
                .apply { put(values); position(0) }
    }
}
