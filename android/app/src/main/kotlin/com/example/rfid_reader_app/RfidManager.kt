package com.example.rfid_reader_app

import android.content.Context
import android.os.Handler
import android.os.Looper
import com.zebra.rfid.api3.ENUM_OPERATING_MODE
import com.zebra.rfid.api3.ENUM_TRANSPORT
import com.zebra.rfid.api3.HANDHELD_TRIGGER_EVENT_TYPE
import com.zebra.rfid.api3.INVENTORY_STATE
import com.zebra.rfid.api3.InvalidUsageException
import com.zebra.rfid.api3.OperationFailureException
import com.zebra.rfid.api3.RFIDReader
import com.zebra.rfid.api3.ReaderDevice
import com.zebra.rfid.api3.Readers
import com.zebra.rfid.api3.RfidEventsListener
import com.zebra.rfid.api3.RfidReadEvents
import com.zebra.rfid.api3.RfidStatusEvents
import com.zebra.rfid.api3.SESSION
import com.zebra.rfid.api3.SL_FLAG
import com.zebra.rfid.api3.START_TRIGGER_TYPE
import com.zebra.rfid.api3.STATUS_EVENT_TYPE
import com.zebra.rfid.api3.STOP_TRIGGER_TYPE
import com.zebra.rfid.api3.TriggerInfo
import java.util.concurrent.Executors

/**
 * Lớp bọc Zebra RFIDAPI3 SDK. Mọi lệnh chặn (connect, inventory...) chạy trên 1 luồng nền,
 * kết quả trả về luồng chính qua callback. Sự kiện (thẻ, trạng thái) đẩy qua [emit].
 */
class RfidManager(
    private val context: Context,
    private val emit: (Map<String, Any?>) -> Unit
) {
    private val executor = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())

    private var readers: Readers? = null
    private var reader: RFIDReader? = null
    private var listener: RfidEventsListener? = null
    private var mode: String = "handheld"
    private var protocol: String = "LLRP"

    // ---------------------------------------------------------------- public API

    fun connect(
        args: Map<String, Any?>,
        onOk: (Map<String, Any?>) -> Unit,
        onError: (String, String) -> Unit
    ) {
        executor.execute {
            try {
                val info = doConnect(args)
                main.post { onOk(info) }
            } catch (e: Exception) {
                cleanup()
                val msg = describe(e)
                main.post { onError("CONNECT_FAILED", msg) }
            }
        }
    }

    fun startInventory(onError: (String, String) -> Unit, onOk: () -> Unit) {
        executor.execute {
            try {
                val r = reader ?: throw IllegalStateException("Chưa kết nối reader")
                if (mode == "network" && protocol == "ZIOTC") {
                    // Theo ZIOTCSampleApp: reader cố định ZIOTC chạy ở chế độ inventory tự động
                    r.Config.setInventoryModeSettings("hours", 1)
                    r.Config.setOperatingMode(ENUM_OPERATING_MODE.INVENTORY_MODE)
                } else {
                    r.Actions.Inventory.perform()
                }
                emit(mapOf("type" to "status", "state" to "scanning"))
                main.post { onOk() }
            } catch (e: Exception) {
                val msg = describe(e)
                main.post { onError("START_FAILED", msg) }
            }
        }
    }

    fun stopInventory(onError: (String, String) -> Unit, onOk: () -> Unit) {
        executor.execute {
            try {
                reader?.Actions?.Inventory?.stop()
                emit(mapOf("type" to "status", "state" to "stopped"))
                main.post { onOk() }
            } catch (e: Exception) {
                val msg = describe(e)
                main.post { onError("STOP_FAILED", msg) }
            }
        }
    }

    fun setPower(percent: Int, onError: (String, String) -> Unit, onOk: () -> Unit) {
        executor.execute {
            try {
                applyPower(percent)
                main.post { onOk() }
            } catch (e: Exception) {
                val msg = describe(e)
                main.post { onError("POWER_FAILED", msg) }
            }
        }
    }

    fun disconnect(onDone: () -> Unit) {
        executor.execute {
            try {
                reader?.Actions?.Inventory?.stop()
            } catch (ignored: Exception) {
            }
            cleanup()
            emit(mapOf("type" to "status", "state" to "disconnected"))
            main.post { onDone() }
        }
    }

    fun shutdown() {
        executor.execute { cleanup() }
        executor.shutdown()
    }

    // ---------------------------------------------------------------- internals

    private fun doConnect(args: Map<String, Any?>): Map<String, Any?> {
        cleanup()

        mode = (args["mode"] as? String) ?: "handheld"
        protocol = (args["protocol"] as? String) ?: "LLRP"
        val powerPercent = (args["powerPercent"] as? Int) ?: 100

        val rdr: RFIDReader
        if (mode == "network") {
            val host = (args["host"] as? String)?.trim().orEmpty()
            if (host.isEmpty()) throw IllegalArgumentException("Chưa nhập IP của reader")
            val port = (args["port"] as? Int) ?: 0
            if (protocol == "ZIOTC") {
                rdr = RFIDReader(host, if (port > 0) port else 443, 2000, "ZIOTC", "ZIOTC")
                rdr.setPassword((args["password"] as? String) ?: "")
                rdr.secureConnection(false)
            } else {
                rdr = RFIDReader(host, if (port > 0) port else 5084, 5000)
            }
        } else {
            rdr = findHandheldReader((args["namePrefix"] as? String)?.trim().orEmpty())
        }
        reader = rdr

        connectWithRegionFallback(rdr)
        configureReader(rdr, powerPercent)

        val info = HashMap<String, Any?>()
        info["host"] = safe { rdr.getHostName() }
        info["model"] = safe { rdr.ReaderCapabilities.getModelName() }
        info["readerId"] = safe { rdr.ReaderCapabilities.ReaderID.getID() }
        info["firmware"] = safe { rdr.ReaderCapabilities.getFirwareVersion() }
        emit(mapOf("type" to "status", "state" to "connected"))
        return info
    }

    /** Tìm reader cầm tay/sled lần lượt qua các transport như HHSampleApp. */
    private fun findHandheldReader(namePrefix: String): RFIDReader {
        val transports = listOf(
            ENUM_TRANSPORT.RE_SERIAL,
            ENUM_TRANSPORT.BLUETOOTH,
            ENUM_TRANSPORT.SERVICE_SERIAL,
            ENUM_TRANSPORT.SERVICE_USB,
            ENUM_TRANSPORT.QC_SERIAL
        )
        val rs = Readers(context, transports[0])
        readers = rs
        var list: List<ReaderDevice> = emptyList()
        for ((i, t) in transports.withIndex()) {
            if (i > 0) rs.setTransport(t)
            list = rs.GetAvailableRFIDReaderList() ?: arrayListOf()
            if (list.isNotEmpty()) break
        }
        if (list.isEmpty()) {
            throw IllegalStateException(
                "Không thấy reader RFID nào (đã thử Serial, Bluetooth, USB). " +
                    "Kiểm tra đã ghép Bluetooth / gắn sled / bật reader chưa."
            )
        }
        val device: ReaderDevice = if (namePrefix.isNotEmpty()) {
            list.firstOrNull { (it.getName() ?: "").startsWith(namePrefix) }
                ?: throw IllegalStateException("Không có reader nào tên bắt đầu bằng \"$namePrefix\"")
        } else {
            list[0]
        }
        return device.getRFIDReader()
    }

    private fun connectWithRegionFallback(rdr: RFIDReader) {
        try {
            if (!rdr.isConnected()) rdr.connect()
        } catch (e: OperationFailureException) {
            val msg = describe(e)
            if (msg.contains("REGION_NOT_CONFIGURED")) {
                // Reader chưa chọn vùng tần số -> chọn vùng đầu tiên reader hỗ trợ (giống HHSampleApp)
                try {
                    val regCfg = rdr.Config.getRegulatoryConfig()
                    if (regCfg != null) {
                        val regionInfo = rdr.ReaderCapabilities.SupportedRegions.getRegionInfo(0)
                        regCfg.setRegion(regionInfo.getRegionCode())
                        regCfg.setIsHoppingOn(regionInfo.isHoppingConfigurable())
                        regCfg.setEnabledChannels(regionInfo.getSupportedChannels())
                        regCfg.setStandardName(regionInfo.getName())
                        rdr.Config.setRegulatoryConfig(regCfg)
                    }
                } catch (inner: Exception) {
                    throw IllegalStateException("Reader chưa cấu hình vùng tần số và tự cấu hình thất bại: ${describe(inner)}")
                }
                if (!rdr.isConnected()) throw e
            } else {
                throw e
            }
        }
        if (!rdr.isConnected()) throw IllegalStateException("Kết nối reader thất bại")
    }

    private fun configureReader(rdr: RFIDReader, powerPercent: Int) {
        val el = object : RfidEventsListener {
            override fun eventReadNotify(e: RfidReadEvents?) {
                handleTags()
            }

            override fun eventStatusNotify(e: RfidStatusEvents?) {
                handleStatus(e)
            }
        }
        listener = el
        rdr.Events.addEventsListener(el)
        rdr.Events.setHandheldEvent(mode == "handheld")
        rdr.Events.setTagReadEvent(true)
        rdr.Events.setAttachTagDataWithReadEvent(false)
        rdr.Events.setReaderDisconnectEvent(true)

        val trigger = TriggerInfo()
        trigger.StartTrigger.setTriggerType(START_TRIGGER_TYPE.START_TRIGGER_TYPE_IMMEDIATE)
        trigger.StopTrigger.setTriggerType(STOP_TRIGGER_TYPE.STOP_TRIGGER_TYPE_IMMEDIATE)
        rdr.Config.setStartTrigger(trigger.StartTrigger)
        rdr.Config.setStopTrigger(trigger.StopTrigger)

        try {
            applyPower(powerPercent)
        } catch (e: Exception) {
            emit(mapOf("type" to "log", "message" to "Không chỉnh được công suất: ${describe(e)}"))
        }
        try {
            // Session S0, mỗi thẻ báo liên tục (app tự lọc trùng phía Dart)
            val sc = rdr.Config.Antennas.getSingulationControl(1)
            sc.setSession(SESSION.SESSION_S0)
            sc.Action.setInventoryState(INVENTORY_STATE.INVENTORY_STATE_A)
            sc.Action.setSLFlag(SL_FLAG.SL_ALL)
            rdr.Config.Antennas.setSingulationControl(1, sc)
        } catch (e: Exception) {
            emit(mapOf("type" to "log", "message" to "Không chỉnh được singulation: ${describe(e)}"))
        }
        try {
            rdr.Actions.PreFilters.deleteAll()
        } catch (ignored: Exception) {
        }
    }

    private fun applyPower(percent: Int) {
        val rdr = reader ?: throw IllegalStateException("Chưa kết nối reader")
        val levels = rdr.ReaderCapabilities.getTransmitPowerLevelValues()
        val maxIndex = levels.size - 1
        val p = percent.coerceIn(0, 100)
        val index = (maxIndex * p) / 100
        val cfg = rdr.Config.Antennas.getAntennaRfConfig(1)
        cfg.setTransmitPowerIndex(index)
        cfg.setrfModeTableIndex(0)
        cfg.setTari(0)
        rdr.Config.Antennas.setAntennaRfConfig(1, cfg)
    }

    private fun handleTags() {
        val r = reader ?: return
        val tags = r.Actions.getReadTags(100) ?: return
        val now = System.currentTimeMillis()
        for (t in tags) {
            val epc = t.getTagID() ?: continue
            emit(
                mapOf(
                    "type" to "tag",
                    "epc" to epc,
                    "rssi" to t.getPeakRSSI().toInt(),
                    "antenna" to t.getAntennaID().toInt(),
                    "time" to now
                )
            )
        }
    }

    private fun handleStatus(e: RfidStatusEvents?) {
        val data = e?.StatusEventData ?: return
        val type = data.getStatusEventType()
        if (type == STATUS_EVENT_TYPE.HANDHELD_TRIGGER_EVENT) {
            val ev = data.HandheldTriggerEventData.getHandheldEvent()
            if (ev == HANDHELD_TRIGGER_EVENT_TYPE.HANDHELD_TRIGGER_PRESSED) {
                startInventory({ _, m -> emit(mapOf("type" to "log", "message" to m)) }, {})
            } else if (ev == HANDHELD_TRIGGER_EVENT_TYPE.HANDHELD_TRIGGER_RELEASED) {
                stopInventory({ _, m -> emit(mapOf("type" to "log", "message" to m)) }, {})
            }
        } else if (type == STATUS_EVENT_TYPE.DISCONNECTION_EVENT) {
            executor.execute {
                cleanup()
                emit(mapOf("type" to "status", "state" to "disconnected"))
            }
        }
    }

    private fun cleanup() {
        try {
            val r = reader
            val l = listener
            if (r != null) {
                if (l != null) r.Events.removeEventsListener(l)
                if (r.isConnected()) r.disconnect()
            }
        } catch (ignored: Exception) {
        }
        try {
            readers?.Dispose()
        } catch (ignored: Exception) {
        }
        listener = null
        reader = null
        readers = null
    }

    private fun describe(e: Exception): String {
        return when (e) {
            is OperationFailureException ->
                "${e.getVendorMessage() ?: ""} ${e.getResults() ?: ""}".trim().ifEmpty { e.message ?: "OperationFailure" }
            is InvalidUsageException ->
                (e.getVendorMessage() ?: e.getInfo() ?: e.message ?: "InvalidUsage").toString()
            else -> e.message ?: e.javaClass.simpleName
        }
    }

    private inline fun <T> safe(block: () -> T): T? {
        return try {
            block()
        } catch (ignored: Exception) {
            null
        }
    }
}
