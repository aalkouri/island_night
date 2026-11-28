package com.alkouri.islandnight

import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Ask the phone to keep one steady, fast refresh rate; left alone it drops when nobody touches the screen and the game turns uneven.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            val modes = display?.supportedModes ?: return
            val now = display?.mode ?: return
            val best = modes.filter { it.physicalWidth == now.physicalWidth && it.refreshRate < 91f }.maxByOrNull { it.refreshRate } ?: return
            window.attributes = window.attributes.apply { preferredDisplayModeId = best.modeId }
        }
    }
}
