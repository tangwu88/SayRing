package cc.saidian.saydian_app

import com.oudmon.ble.base.bean.SleepDisplay
import com.oudmon.ble.base.communication.entity.BleStepDetails
import com.oudmon.ble.base.communication.bigData.BloodOxygenEntity
import com.oudmon.ble.base.communication.bigData.bean.IntervalTemperatureEntity
import com.oudmon.ble.base.communication.rsp.HRVRsp
import com.oudmon.ble.base.communication.rsp.PressureRsp
import com.oudmon.ble.base.communication.rsp.ReadHeartRateRsp
import com.oudmon.ble.base.communication.rsp.SetTimeRsp
import com.oudmon.ble.base.communication.rsp.DeviceSupportFunctionRsp
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId

class QRingRecordMapperTest {
    @Test
    fun `manual skin temperature respects actual sensor app-measure and no-single flags`() {
        val time = SetTimeRsp().apply { mSupportAppMeasure = true }
        val support = DeviceSupportFunctionRsp().apply { supportSkinTemperature = true }
        assertEquals(true, QRingBridge.supportsManualTemperature(time, support))
        support.supportNoSingleTemperature = true
        assertEquals(false, QRingBridge.supportsManualTemperature(time, support))
        assertEquals(true, support.supportSkinTemperature) // history capability remains intact
        support.supportNoSingleTemperature = false
        time.mSupportAppMeasure = false
        assertEquals(false, QRingBridge.supportsManualTemperature(time, support))
        time.mSupportAppMeasure = true
        support.supportSkinTemperature = false
        assertEquals(false, QRingBridge.supportsManualTemperature(time, support))
        assertEquals(false, QRingBridge.supportsManualTemperature(null, support))
    }

    @Test
    fun `manual temperature uses SDK tenths while rejecting absent and wrong-scale values`() {
        assertEquals(36.5, QRingRecordMapper.manualSkinTemperature(365)!!, 0.0001)
        assertEquals(27.9, QRingRecordMapper.manualSkinTemperature(279)!!, 0.0001)
        assertEquals(20.0, QRingRecordMapper.manualSkinTemperature(200)!!, 0.0001)
        assertEquals(45.0, QRingRecordMapper.manualSkinTemperature(450)!!, 0.0001)
        listOf(0, -1, 36, 199, 451, 3650).forEach { raw ->
            assertEquals(null, QRingRecordMapper.manualSkinTemperature(raw))
        }
    }

    @Test
    fun `seconds and milliseconds from SDK normalize to milliseconds`() {
        val fallback = 1_700_000_000_000L
        assertEquals(1_700_000_000_000L, QRingRecordMapper.sdkTimestamp(1_700_000_000L, fallback))
        assertEquals(1_700_000_000_123L, QRingRecordMapper.sdkTimestamp(1_700_000_000_123L, fallback))
        assertEquals(fallback, QRingRecordMapper.sdkTimestamp(0, fallback))
    }

    @Test
    fun `real SDK hourly HRV slots stay in the requested day without expanding time twice`() {
        val response = decodedHrv(intervalMinutes = 60, sampleCount = 24, wordEncoded = false)
        // 使用随包 AAR 的真实解析结果，不能用未展开的数组替代这条契约。
        assertEquals(60, response.range)
        assertEquals(288, response.array.size)
        assertEquals((0 until 24).map { it * 12 }, response.array.indices.filter { response.array[it] > 0 })
        val start = QRingRecordMapper.dayStart(1)
        val records = QRingRecordMapper.hrvRecords("ring", "R8", "1", 1, response)
        assertEquals(24, records.size)
        records.forEachIndexed { index, record ->
            assertEquals(Instant.ofEpochMilli(start + index * 60L * 60_000L).toString(), record["measuredAt"])
            assertTrue(Instant.parse(record["measuredAt"] as String).toEpochMilli() < start + 24L * 60 * 60_000L)
            assertEquals(40 + index % 20, (record["values"] as Map<*, *>)["value"])
            assertEquals("ms", record["unit"])
        }
        assertTrue(records.all { it["rawVersion"] == 2 })
        assertEquals(records.size, records.map { it["id"] }.toSet().size)
    }

    @Test
    fun `real SDK half hourly word encoded HRV retains five minute grid and sample values`() {
        val response = decodedHrv(intervalMinutes = 30, sampleCount = 48, wordEncoded = true)
        assertEquals(288, response.array.size)
        assertEquals((0 until 48).map { it * 6 }, response.array.indices.filter { response.array[it] > 0 })
        val start = QRingRecordMapper.dayStart(1)
        val records = QRingRecordMapper.hrvRecords("ring", "R8", "1", 1, response)
        assertEquals(48, records.size)
        records.forEachIndexed { index, record ->
            assertEquals(Instant.ofEpochMilli(start + index * 30L * 60_000L).toString(), record["measuredAt"])
            assertEquals(40 + index % 20, (record["values"] as Map<*, *>)["value"])
        }
        assertTrue(records.all { it["rawVersion"] == 2 })
        assertEquals(records, QRingRecordMapper.hrvRecords("ring", "R8", "1", 1, response))
    }

    @Test
    fun `SDK start offset is not inside the expanded HRV grid and is added exactly once`() {
        for (interval in listOf(5, 30, 60)) {
            for (wordEncoded in listOf(false, true)) {
                // 至少 6 个 byte 样本，避免 SDK 对极短包的 byte/word 猜测产生歧义。
                val response = decodedHrv(interval, 6, wordEncoded, startMinutes = 60)
                assertEquals(60, response.startInterval)
                assertEquals(interval, response.range)
                assertEquals(288, response.array.size)
                // SDK 的展开只使用原样本下标，未把 startInterval 加进槽位。
                assertEquals((0 until 6).map { it * interval / 5 },
                    response.array.indices.filter { response.array[it] > 0 })
                val start = QRingRecordMapper.dayStart(1)
                val records = QRingRecordMapper.hrvRecords("ring", "R8", "1", 1, response)
                assertEquals(6, records.size)
                records.forEachIndexed { index, record ->
                    assertEquals(Instant.ofEpochMilli(start + (60L + index * interval) * 60_000L).toString(),
                        record["measuredAt"])
                    assertEquals(40 + index, (record["values"] as Map<*, *>)["value"])
                }
            }
        }
    }

    @Test
    fun `pressure offset is a day index and missing samples keep their original slot`() {
        val response = PressureRsp().apply {
            acceptData(byteArrayOf(0, 3, 30))
            acceptData(byteArrayOf(1, 3, 21, 0))
            acceptData(byteArrayOf(2, 44))
        }
        assertTrue(QRingTrendReadback.complete(response))
        assertEquals(3, response.offset)
        val records = QRingRecordMapper.stressRecords("ring", "R21", "1", 3, response)
        val start = QRingRecordMapper.dayStart(3)
        assertEquals(listOf(start, start + 60L * 60_000L),
            records.map { Instant.parse(it["measuredAt"] as String).toEpochMilli() })
        assertEquals(listOf(21, 44), records.map { (it["values"] as Map<*, *>)["value"] })
        assertTrue(records.all { it["type"] == "stress" })
    }

    @Test
    fun `wrong day or missing pressure interval fails instead of fabricating timestamps`() {
        val response = PressureRsp().apply { setOtherDataPressure(2, 0, 15, byteArrayOf(35)) }
        assertNull(QRingRecordMapper.stressRecords("ring", "R21", "1", 1, response))
        response.setOtherDataPressure(2, 0, 0, byteArrayOf(35))
        assertNull(QRingRecordMapper.stressRecords("ring", "R21", "1", 2, response))
        assertNull(QRingRecordMapper.hrvRecords("ring", "R21", "1", 2, decodedHrv(30, 6, false)))
    }

    @Test
    fun `late callbacks preserve request date and skip samples outside that day`() {
        val start = Instant.parse("2026-12-01T00:00:00Z").toEpochMilli()
        val rsp = PressureRsp().apply { setOtherDataPressure(1, 0, 60, ByteArray(26) { 28 }) }
        val records = QRingRecordMapper.stressRecords("ring", "R22", "1", 1, start, rsp)
        assertEquals(24, records.size)
        assertEquals("2026-12-01T23:00:00Z", records.last()["measuredAt"])
        val hrv = decodedHrv(30, 48, false, startMinutes = 30)
        val hrvRecords = QRingRecordMapper.hrvRecords("ring", "R22", "1", 1, start, hrv)
        assertEquals(47, hrvRecords.size)
        assertEquals("2026-12-01T23:30:00Z", hrvRecords.last()["measuredAt"])
    }

    @Test
    fun `HRV fixed grid does not change other metrics explicit sampling intervals`() {
        val heart = ReadHeartRateRsp().apply {
            interval = 30
            array = listOf(70, 72)
        }
        val oxygen = BloodOxygenEntity().apply {
            interval = 20
            array = listOf(96, 97)
        }
        val temperature = IntervalTemperatureEntity().apply {
            interval = 45
            array = listOf(32.0f, 32.1f)
        }
        val stress = PressureRsp().apply {
            setOtherDataPressure(1, 0, 15, byteArrayOf(21, 22))
        }
        val cases = listOf(
            30 to QRingRecordMapper.heartRecords("ring", "R8", "1", 1, heart),
            20 to QRingRecordMapper.oxygenRecords("ring", "R8", "1", 1, oxygen),
            45 to QRingRecordMapper.temperatureRecords("ring", "R8", "1", 1, temperature),
            15 to QRingRecordMapper.stressRecords("ring", "R8", "1", 1, stress),
        )
        cases.forEach { (minutes, records) ->
            assertEquals(2, records.size)
            val first = Instant.parse(records[0]["measuredAt"] as String)
            val second = Instant.parse(records[1]["measuredAt"] as String)
            assertEquals(minutes * 60L, second.epochSecond - first.epochSecond)
        }
    }

    private fun decodedHrv(
        intervalMinutes: Int,
        sampleCount: Int,
        wordEncoded: Boolean,
        startMinutes: Int? = null,
    ): HRVRsp {
        val response = HRVRsp()
        // 1.0.0.86 determines byte/word format from the declared packet count,
        // not from whether every second data byte happens to be zero. Model a
        // full daily grid over real 20-byte command packets (including dayIndex).
        val samples = mutableListOf<Byte>()
        repeat((1440 + intervalMinutes - 1) / intervalMinutes) { index ->
            samples.add(if (index < sampleCount) (40 + index % 20).toByte() else 0)
            if (wordEncoded) samples.add(0)
        }
        val packetCount = (samples.size + 1 + 19) / 20
        val header = mutableListOf<Byte>(0, (packetCount + 1).toByte(), intervalMinutes.toByte())
        if (startMinutes != null) header.add(startMinutes.toByte())
        response.acceptData(header.toByteArray())
        val body = listOf<Byte>(1) + samples // First packet includes yesterday's dayIndex.
        body.chunked(20).forEachIndexed { index, chunk ->
            response.acceptData((listOf((index + 1).toByte()) + chunk).toByteArray())
        }
        response.acceptData(byteArrayOf(0xff.toByte()))
        assertTrue(response.isEndFlag)
        assertEquals(1, response.offset)
        return response
    }

    @Test
    fun `supported sports round trip and unknown modes fail closed`() {
        val modes = listOf(
            "running",
            "indoor_running",
            "walking",
            "cycling",
            "indoor_cycling",
            "basketball",
            "football",
            "badminton",
            "swimming",
            "jump_rope",
            "yoga",
            "hiking",
            "mountaineering",
        )

        modes.forEach { mode ->
            val type = QRingRecordMapper.sportType(mode)
            assertTrue("missing QRing sport type for $mode", type != null)
            assertEquals(mode, QRingRecordMapper.sportMode(type!!))
        }
        assertEquals(null, QRingRecordMapper.sportType("unknown"))
        assertEquals(null, QRingRecordMapper.sportMode(9_999))
    }

    @Test
    fun `native records use qring scoped device identity without double prefix`() {
        val values = linkedMapOf<String, Any>("value" to 72)
        val first = QRingRecordMapper.healthRecord(
            "AA:BB:CC:DD:EE:FF",
            "Q_HR01",
            "1.0.0",
            "heart_rate",
            1_700_000_000_000L,
            values,
            "bpm",
            "watch_history",
            "device_reported",
        )
        val second = QRingRecordMapper.healthRecord(
            "qring:AA:BB:CC:DD:EE:FF",
            "Q_HR01",
            "1.0.0",
            "heart_rate",
            1_700_000_000_000L,
            values,
            "bpm",
            "watch_history",
            "device_reported",
        )

        assertEquals("qring:AA:BB:CC:DD:EE:FF", first["deviceId"])
        assertEquals(first["deviceId"], second["deviceId"])
        assertEquals("qring", first["sourceVendor"])
        assertEquals("ring", first["sourceDeviceCategory"])
    }

    @Test
    fun `step detail uses fifteen minute slots and separates old record identity`() {
        val item = BleStepDetails().apply {
            timeIndex = 4
            walkSteps = 12
        }
        val record = QRingRecordMapper.stepRecords("ring", "R22", "1", 0, listOf(item)).single()
        val start = QRingRecordMapper.dayStart(0)
        assertEquals(Instant.ofEpochMilli(start + 60 * 60_000L).toString(), record["measuredAt"])
        val legacy = QRingRecordMapper.healthRecord(
            "ring", "R22", "1", "steps", start + 2 * 60 * 60_000L,
            linkedMapOf<String, Any>("value" to 12), "步", "watch_history", "device_reported",
        )
        assertNotEquals(legacy["id"], record["id"])
        assertEquals(2, record["rawVersion"])
    }

    @Test
    fun `sleep seconds become hours and corrected sync keeps old row separate`() {
        val sleep = SleepDisplay().apply {
            totalSleepDuration = 23_700
            deepSleepDuration = 7_200
            shallowSleepDuration = 12_600
            rapidDuration = 3_900
            awakeDuration = 600
        }
        val record = QRingRecordMapper.sleepRecords("ring", "R22", "1", 0, sleep).single()
        @Suppress("UNCHECKED_CAST")
        val values = record["values"] as Map<String, Number>
        assertEquals(23_700 / 3600.0, values["value"]!!.toDouble(), 0.001)
        assertEquals(2.0, values["deepHours"]!!.toDouble(), 0.001)
        assertEquals(3.5, values["lightHours"]!!.toDouble(), 0.001)
        assertEquals(3_900 / 3600.0, values["remHours"]!!.toDouble(), 0.001)
        assertEquals(10.0, values["awakeMinutes"]!!.toDouble(), 0.001)
        val legacy = QRingRecordMapper.healthRecord(
            "ring", "R22", "1", "sleep", QRingRecordMapper.dayStart(0) + 12 * 60 * 60_000L,
            linkedMapOf<String, Any>(
                "value" to 23_700 / 60.0,
                "deepHours" to 7_200 / 60.0,
                "lightHours" to 12_600 / 60.0,
                "remHours" to 3_900 / 60.0,
                "awakeMinutes" to 600,
                "score" to sleep.sleepScore,
            ), "h", "watch_history", "device_reported",
        )
        assertNotEquals(legacy["id"], record["id"])
    }

    @Test
    fun `current SDK stage codes retain night and nap intervals excluding awake`() {
        assertEquals("deep", QRingRecordMapper.sleepStage(1))
        assertEquals("light", QRingRecordMapper.sleepStage(2))
        assertEquals("awake", QRingRecordMapper.sleepStage(3))
        assertEquals("rem", QRingRecordMapper.sleepStage(4))
        assertEquals("unknown", QRingRecordMapper.sleepStage(5))
        val start = 1_700_000_000L
        val sleep = SleepDisplay().apply {
            list = listOf(
                SleepDisplay.SleepDataBean(start, start + 3600, 1),
                SleepDisplay.SleepDataBean(start + 3600, start + 4200, 3),
                SleepDisplay.SleepDataBean(start + 4200, start + 6000, 2),
            )
            napList = listOf(SleepDisplay.SleepDataBean(start + 36_000, start + 36_900, 4))
            totalSleepDuration = 6000
            awakeDuration = 600
        }
        val record = QRingRecordMapper.sleepRecords("ring", "R21", "1", 0, sleep).single()
        @Suppress("UNCHECKED_CAST")
        val values = record["values"] as Map<String, Number>
        assertEquals(6300 / 3600.0, values["value"]!!.toDouble(), 0.001)
        assertEquals(10.0, values["awakeMinutes"]!!.toDouble(), 0.001)
        @Suppress("UNCHECKED_CAST")
        val timeline = record["sleepTimeline"] as Map<String, Any>
        @Suppress("UNCHECKED_CAST")
        val sessions = timeline["sessions"] as List<Map<String, Any>>
        assertEquals(listOf("night", "nap"), sessions.map { it["kind"] })
        assertTrue(QRingRecordMapper.sleepTimelineIsComplete(timeline))
        assertTrue(QRingRecordMapper.sleepTimelineHasData(timeline))
    }

    @Test
    fun `partial overlapping stages preserve valid edges and invalid cross-session data fails`() {
        val start = 1_700_000_000L
        val sleep = SleepDisplay().apply {
            list = listOf(
                SleepDisplay.SleepDataBean(start, start + 3600, 1),
                SleepDisplay.SleepDataBean(start + 1800, start + 5400, 2),
            )
        }
        val record = QRingRecordMapper.sleepRecords("ring", "R21", "1", 0, sleep).single()
        @Suppress("UNCHECKED_CAST")
        val values = record["values"] as Map<String, Number>
        assertEquals(0.5, values["deepHours"]!!.toDouble(), 0.001)
        assertEquals(0.5, values["lightHours"]!!.toDouble(), 0.001)
        assertEquals(1.0, values["value"]!!.toDouble(), 0.001)
        sleep.napList = listOf(SleepDisplay.SleepDataBean(start + 600, start + 900, 4))
        assertTrue(!QRingRecordMapper.sleepTimelineIsComplete(QRingRecordMapper.sleepTimeline("ring", 0, sleep)))
        assertTrue(QRingRecordMapper.sleepRecords("ring", "R21", "1", 0, sleep).isEmpty())
        val empty = QRingRecordMapper.sleepTimeline("ring", 0, SleepDisplay())
        assertTrue(QRingRecordMapper.sleepTimelineIsComplete(empty))
        assertTrue(!QRingRecordMapper.sleepTimelineHasData(empty))
        val absentDay = QRingRecordMapper.sleepTimelineForSuccessfulRead(
            "ring", QRingRecordMapper.sleepRequestDay(0), null,
        )
        assertTrue(QRingRecordMapper.sleepTimelineIsComplete(absentDay))
        assertTrue(!QRingRecordMapper.sleepTimelineHasData(absentDay))
        assertTrue(!QRingRecordMapper.sleepTimelineIsComplete(
            QRingRecordMapper.sleepTimeline("ring", 0, null),
        ))
        assertTrue(QRingRecordMapper.sleepRecords("ring", "R21", "1", 0, SleepDisplay()).isEmpty())
    }

    @Test
    fun `future dated SDK sleep is rejected instead of becoming a confirmed empty replacement`() {
        val request = QRingRecordMapper.sleepRequestDay(LocalDate.now(), ZoneId.of("America/Bogota"))
        val future = Instant.now().epochSecond + 3600
        val sleep = SleepDisplay().apply {
            list = listOf(SleepDisplay.SleepDataBean(future, future + 3600, 1))
            totalSleepDuration = 3600
            deepSleepDuration = 3600
        }
        val invalid = QRingRecordMapper.sleepTimelineForSuccessfulRead("ring", request, sleep)
        assertEquals("-05:00", invalid["timezone"])
        assertTrue(!QRingRecordMapper.sleepTimelineIsComplete(invalid))
        assertTrue(QRingRecordMapper.sleepTimelineHasData(invalid))
        assertEquals(3600, (invalid["rawSummary"] as Map<*, *>)["totalSeconds"])
        assertTrue(QRingRecordMapper.sleepRecords("ring", "R8", "1", request, sleep).isEmpty())
        val empty = QRingRecordMapper.sleepTimelineForSuccessfulRead("ring", request, null)
        assertTrue(QRingRecordMapper.sleepTimelineIsComplete(empty))
        assertTrue(!QRingRecordMapper.sleepTimelineHasData(empty))
    }

    @Test
    fun `sleep callback preserves request day and timezone after midnight`() {
        val requested = QRingRecordMapper.sleepRequestDay(
            LocalDate.of(2023, 11, 14), ZoneId.of("Asia/Shanghai"),
        )
        val laterPhoneDay = QRingRecordMapper.sleepRequestDay(
            LocalDate.of(2023, 11, 15), ZoneId.of("America/New_York"),
        )
        assertNotEquals(requested.sdkDate, laterPhoneDay.sdkDate)
        assertNotEquals(requested.timezone, laterPhoneDay.timezone)
        val sleep = SleepDisplay().apply {
            deepSleepDuration = 3600
            awakeDuration = 600
            totalSleepDuration = 4200
        }
        val timeline = QRingRecordMapper.sleepTimeline("ring", requested, sleep)
        assertEquals("2023-11-14", timeline["sdkDate"])
        assertEquals("+08:00", timeline["timezone"])
        val record = QRingRecordMapper.sleepRecords("ring", "R21", "1", requested, sleep).single()
        assertEquals("+08:00", record["timezone"])
        assertEquals(
            Instant.ofEpochMilli(requested.dayStart + 12 * 60 * 60_000L).toString(),
            record["measuredAt"],
        )
        @Suppress("UNCHECKED_CAST")
        assertEquals("2023-11-14", (record["sleepTimeline"] as Map<String, Any>)["sdkDate"])
    }

    @Test
    fun `invalid SDK raw summary rejects day before Flutter batch parsing`() {
        val corrupt: List<(SleepDisplay) -> Unit> = listOf(
            { it.totalSleepDuration = -1 },
            { it.totalSleepDuration = 86401 },
            { it.deepSleepDuration = -1 },
            { it.deepSleepDuration = 86401 },
            { it.shallowSleepDuration = -1 },
            { it.shallowSleepDuration = 86401 },
            { it.awakeDuration = -1 },
            { it.awakeDuration = 86401 },
            { it.rapidDuration = -1 },
            { it.rapidDuration = 86401 },
            { it.napDuration = -1 },
            { it.napDuration = 86401 },
            { it.deepSleepDuration = 50000; it.shallowSleepDuration = 50000 },
        )
        val start = 1_700_000_000L
        for (change in corrupt) {
            val sleep = SleepDisplay().apply {
                list = listOf(SleepDisplay.SleepDataBean(start, start + 3600, 1))
                deepSleepDuration = 3600
                totalSleepDuration = 3600
            }
            change(sleep)
            val timeline = QRingRecordMapper.sleepTimeline("ring", 0, sleep)
            assertTrue(!QRingRecordMapper.sleepTimelineIsComplete(timeline))
            assertTrue(QRingRecordMapper.sleepRecords("ring", "R21", "1", 0, sleep).isEmpty())
        }
    }
}
