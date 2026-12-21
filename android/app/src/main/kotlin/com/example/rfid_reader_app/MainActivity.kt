package com.example.rfid_reader_app

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var sink: EventChannel.EventSink? = null
    private var manager: RfidManager? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger

        // Activity context: Zebra SDK dùng context này để làm việc với Bluetooth/USB.
        val mgr = RfidManager(this) { event -> runOnUiThread { sink?.success(event) } }
        manager = mgr

        EventChannel(messenger, "rfid/events").setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                sink = events
            }

            override fun onCancel(arguments: Any?) {
                sink = null
            }
        })

        MethodChannel(messenger, "rfid/methods").setMethodCallHandler { call, result ->
            when (call.method) {
                "connect" -> {
                    @Suppress("UNCHECKED_CAST")
                    val args = (call.arguments as? Map<String, Any?>) ?: emptyMap()
                    mgr.connect(args, { info -> result.success(info) }, { code, msg -> result.error(code, msg, null) })
                }
                "startInventory" -> mgr.startInventory({ c, m -> result.error(c, m, null) }, { result.success(null) })
                "stopInventory" -> mgr.stopInventory({ c, m -> result.error(c, m, null) }, { result.success(null) })
                "setPower" -> {
                    val p = call.argument<Int>("percent") ?: 100
                    mgr.setPower(p, { c, m -> result.error(c, m, null) }, { result.success(null) })
                }
                "disconnect" -> mgr.disconnect { result.success(null) }
                else -> result.notImplemented()
            }
        }
    }

    override fun onDestroy() {
        manager?.shutdown()
        manager = null
        super.onDestroy()
    }
}
