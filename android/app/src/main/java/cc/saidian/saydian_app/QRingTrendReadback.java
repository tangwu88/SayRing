package cc.saidian.saydian_app;

import com.oudmon.ble.base.communication.req.BaseReqCmd;
import com.oudmon.ble.base.communication.req.HRVReq;
import com.oudmon.ble.base.communication.req.PressureReq;
import com.oudmon.ble.base.communication.rsp.BaseRspCmd;
import com.oudmon.ble.base.communication.rsp.HRVRsp;
import com.oudmon.ble.base.communication.rsp.PressureRsp;

import java.util.HashSet;
import java.util.Objects;
import java.util.Set;

/** A switch reply proves a history feature, never permission to start a measurement. */
final class QRingTrendReadback {
    private final int generation;
    private final String deviceId;
    private final String owner;
    private final Set<String> confirmed = new HashSet<>();
    private boolean intervalPressure;
    private final Set<String> probed = new HashSet<>();

    QRingTrendReadback(int generation, String deviceId, String owner) {
        this.generation = generation;
        this.deviceId = deviceId;
        this.owner = owner;
    }

    boolean matches(int connection, String id, String context) {
        return connection == generation && deviceId != null && deviceId.equalsIgnoreCase(id)
                && Objects.equals(context, owner);
    }

    boolean supports(String metric) {
        return confirmed.contains(metric);
    }

    boolean needsProbe(String metric, boolean advertised) {
        return trend(metric) && !advertised && !probed.contains(metric);
    }

    boolean accept(String metric, QRingMonitoringSetting setting) {
        if (!trend(metric)) return false;
        probed.add(metric);
        if (setting == null) return false;
        if ("stress".equals(metric)) intervalPressure = setting.minimum > 0;
        return confirmed.add(metric);
    }

    boolean needsPressureFile() {
        return supports("stress") && intervalPressure;
    }

    BaseReqCmd historyCommand(String metric, int day) {
        if (day < 0 || day > 6 || !supports(metric)) return null;
        if ("hrv".equals(metric)) return new HRVReq((byte) day);
        return needsPressureFile() ? null : new PressureReq((byte) day);
    }

    static boolean complete(BaseRspCmd response) {
        if (response instanceof HRVRsp) return ((HRVRsp) response).isEndFlag();
        return response instanceof PressureRsp && ((PressureRsp) response).isEndFlag();
    }

    private static boolean trend(String metric) {
        return "hrv".equals(metric) || "stress".equals(metric);
    }
}
