package cc.saidian.saydian_app

import com.oudmon.ble.base.communication.req.HRVReq
import com.oudmon.ble.base.communication.req.PressureReq
import com.oudmon.ble.base.communication.rsp.HRVSettingRsp
import com.oudmon.ble.base.communication.rsp.PressureRsp
import com.oudmon.ble.base.communication.rsp.PressureSettingRsp
import org.junit.Assert.*
import org.junit.Test

class QRingTrendReadbackTest {
    @Test fun `each switch proves only its own history even when off`() {
        val state = QRingTrendReadback(7, "AA", "alice")
        assertFalse(state.needsProbe("hrv", true))
        assertTrue(state.needsProbe("hrv", false))
        val off = HRVSettingRsp().apply { acceptData(byteArrayOf(1, 0)) }
        assertTrue(state.accept("hrv", QRingMonitoringSetting.read("hrv", off)))
        assertTrue(state.supports("hrv"))
        assertFalse(state.supports("stress"))
        assertFalse(state.needsProbe("hrv", false))
        assertTrue(state.needsProbe("stress", false))
        assertFalse(state.accept("stress", null))
        assertFalse(state.supports("stress"))
        assertFalse(state.needsProbe("stress", false))
        val on = PressureSettingRsp().apply { acceptData(byteArrayOf(1, 1)) }
        assertTrue(state.accept("stress", QRingMonitoringSetting.read("stress", on)))
        assertTrue(state.supports("stress"))
        assertFalse(state.accept("stress", QRingMonitoringSetting.read("stress", on)))
        assertFalse(state.accept("blood_pressure", QRingMonitoringSetting.read("stress", on)))
    }

    @Test fun `only typed switch evidence selects a queued history command and the firmware pressure format`() {
        val state = QRingTrendReadback(7, "AA", "alice")
        assertNull(state.historyCommand("hrv", 0))
        assertNull(state.historyCommand("stress", 0))
        val hrv = HRVSettingRsp().apply { acceptData(byteArrayOf(1, 0)) }
        state.accept("hrv", QRingMonitoringSetting.read("hrv", hrv))
        assertArrayEquals(HRVReq(3).data, state.historyCommand("hrv", 3).data)
        assertNull(state.historyCommand("hrv", 7))
        assertNull(state.historyCommand("hrv", -1))
        val pressure = PressureSettingRsp().apply { acceptData(byteArrayOf(1, 1)) }
        state.accept("stress", QRingMonitoringSetting.read("stress", pressure))
        assertArrayEquals(PressureReq(2).data, state.historyCommand("stress", 2).data)
        assertFalse(state.needsPressureFile())
        pressure.acceptData(byteArrayOf(1, 0, 5, 30))
        state.accept("stress", QRingMonitoringSetting.read("stress", pressure))
        assertTrue(state.needsPressureFile())
        assertNull(state.historyCommand("stress", 2))
        assertFalse(QRingTrendReadback.complete(PressureRsp()))
        assertFalse(QRingTrendReadback.complete(pressure))
        val file = PressureRsp().apply { setOtherDataPressure(2, 0, 30, byteArrayOf(20)) }
        assertTrue(QRingTrendReadback.complete(file))
    }

    @Test fun `readback is invalid across owners devices and reconnections`() {
        val state = QRingTrendReadback(7, "AA", "alice")
        assertTrue(state.matches(7, "aa", "alice"))
        assertFalse(state.matches(8, "AA", "alice"))
        assertFalse(state.matches(7, "BB", "alice"))
        assertFalse(state.matches(7, "AA", "bob"))
        assertFalse(state.matches(7, "AA", null))
    }
}
