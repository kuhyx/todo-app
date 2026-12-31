package dev.kuhy.todo

import android.content.Intent
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    /** image_picker starts the camera here (Camera.kt). */
    override fun startActivityForResult(intent: Intent, requestCode: Int, options: Bundle?) =
        super.startActivityForResult(Camera.aim(intent, packageManager), requestCode, options)
}
