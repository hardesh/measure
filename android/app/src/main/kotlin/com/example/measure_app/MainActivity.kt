package com.example.measure_app

import android.Manifest
import android.content.pm.PackageManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    private val cameraCallbacks = mutableListOf<(Boolean) -> Unit>()

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        flutterEngine.platformViewsController.registry.registerViewFactory(
            ArCoreViewFactory.TYPE,
            ArCoreViewFactory(this, flutterEngine.dartExecutor.binaryMessenger),
        )
    }

    /** Asks for camera access if needed, then calls [done] on the main thread. */
    fun requestCamera(done: (Boolean) -> Unit) {
        if (checkSelfPermission(Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED) {
            done(true)
            return
        }
        cameraCallbacks += done
        if (cameraCallbacks.size == 1) {
            requestPermissions(arrayOf(Manifest.permission.CAMERA), CAMERA_REQUEST)
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != CAMERA_REQUEST) return
        val granted = grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED
        val waiting = cameraCallbacks.toList()
        cameraCallbacks.clear()
        waiting.forEach { it(granted) }
    }

    private companion object {
        const val CAMERA_REQUEST = 4201
    }
}
