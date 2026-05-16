import { useEffect, useMemo, useState, useRef } from 'react';
import mqtt from 'mqtt/dist/mqtt.min.js';

const emptyState = {
  gas_detected: false,
  flame_detected: false,
  light_status: 'OFF',
  mode: 'MANUAL',
  lamp_status: 'OFF',
  ldr_dark: 'UNKNOWN',
  ir_detect: 'UNKNOWN',
  temperature_c: null,
  seven_seg_temp: '--',
  buzzer_active: false,
  latest_uart: '',
  timestamp: ''
};

function statusText(value) {
  return value ? 'Active' : 'Idle';
}

function Card({ label, value, detail, tone, accent, pulse }) {
  return (
    <section className={`card card-${tone} ${pulse ? 'card-pulse' : ''}`} style={{ '--accent': accent }}>
      <div className="card-label">{label}</div>
      <div className="card-value">{value}</div>
      <div className="card-detail">{detail}</div>
    </section>
  );
}

export default function App() {
  const [data, setData] = useState(emptyState);
  const [error, setError] = useState('');
  const [lastSeen, setLastSeen] = useState(null);
  const [mqttConnected, setMqttConnected] = useState(false);
  const [apiConnected, setApiConnected] = useState(false);
  const clientRef = useRef(null);

  useEffect(() => {
    let mounted = true;

    const mqttUrl = import.meta.env.VITE_MQTT_URL || 'ws://localhost:9001';
    const sensorTopic = import.meta.env.VITE_SENSOR_TOPIC || 'home/automation/smoke-test/sensor';
    const uartTopic = import.meta.env.VITE_UART_TOPIC || 'home/automation/smoke-test/uart';

    try {
      clientRef.current = mqtt.connect(mqttUrl, { reconnectPeriod: 2000 });
      const client = clientRef.current;

      client.on('connect', () => {
        if (!mounted) return;
        setMqttConnected(true);
        setError('');
        client.subscribe([sensorTopic, uartTopic], { qos: 1 }, (err) => {
          if (err) console.warn('Subscribe error', err);
        });
      });

      client.on('reconnect', () => {
        if (!mounted) return;
        setMqttConnected(false);
        setError('Reconnecting to MQTT broker');
      });

      client.on('error', (err) => {
        if (!mounted) return;
        console.error('MQTT error', err);
        setMqttConnected(false);
        setError('MQTT connection error');
      });

      client.on('message', (topic, payload) => {
        if (!mounted) return;
        try {
          const text = payload.toString();
          let msg = null;
          try {
            msg = JSON.parse(text);
          } catch (e) {
            // not JSON, fall back to plain uart line
            msg = { latest_uart: text };
          }

          // Merge incoming sensor messages into state
          setData((prev) => ({ ...prev, ...msg }));
          setLastSeen(new Date());
        } catch (err) {
          console.warn('Failed to handle MQTT message', err);
        }
      });
    } catch (err) {
      console.warn('MQTT init failed', err);
      setError('Failed to initialize MQTT client');
    }

    return () => {
      mounted = false;
      try {
        if (clientRef.current) {
          clientRef.current.end(true);
          clientRef.current = null;
        }
      } catch (e) {
        /* ignore */
      }
    };
  }, []);

  useEffect(() => {
    let mounted = true;

    async function pollApi() {
      try {
        const response = await fetch('/api/sensor_data', { cache: 'no-store' });
        if (!response.ok) {
          throw new Error(`HTTP ${response.status}`);
        }
        const payload = await response.json();
        if (!mounted) return;
        setData((prev) => ({ ...prev, ...payload }));
        setLastSeen(new Date());
        setApiConnected(true);
      } catch (err) {
        if (!mounted) return;
        setApiConnected(false);
      }
    }

    pollApi();
    const id = setInterval(pollApi, 1000);

    return () => {
      mounted = false;
      clearInterval(id);
    };
  }, []);

  // Helper to publish control messages or call backend API
  const publishControl = (payload) => {
    try {
      // First try backend API endpoint (preferred)
      fetch('/api/control', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify(payload)
      }).catch(err => {
        console.warn('API control failed, falling back to MQTT', err);
        // Fallback: try MQTT
        try {
          const controlTopic = import.meta.env.VITE_CONTROL_TOPIC || 'home/automation/smoke-test/control';
          const message = typeof payload === 'string' ? payload : JSON.stringify(payload);
          const client = clientRef.current;

          if (client && mqttConnected) {
            client.publish(controlTopic, message, { qos: 1 }, (err) => {
              if (err) console.warn('Publish error', err);
            });
          }
        } catch (e) {
          console.warn('MQTT fallback failed', e);
        }
      });
    } catch (err) {
      console.warn('Control failed', err);
    }
  };

  const receivedAt = useMemo(() => {
    if (data.timestamp) {
      return data.timestamp;
    }
    return lastSeen ? lastSeen.toLocaleString() : '--';
  }, [data.timestamp, lastSeen]);

  const statusTone = data.gas_detected ? 'danger' : 'ok';
  const modeTone = data.mode === 'AUTO' ? 'info' : 'neutral';
  const lampActive = data.lamp_status === 'ON';
  const lightActive = data.light_status === 'ON';
  const latestLine = data.latest_uart || 'Waiting for UART stream...';
  const connectedState = mqttConnected || apiConnected;
  const connectedText = connectedState
    ? `Connected (${mqttConnected ? 'MQTT' : 'API'})`
    : (error || 'Waiting for backend data');

  return (
    <main className="shell">
      <div className="background-orb orb-a" />
      <div className="background-orb orb-b" />

      <section className="panel">
        <header className="hero">
          <div className="hero-badge">IoT Home Automation</div>
          <h1>Live Sensor Dashboard</h1>
          <p>React frontend for MQ-2, LDR, IR, and lamp status updates from the FPGA.</p>
          <div className={`connection ${connectedState ? 'connection-ok' : 'connection-warn'}`}>
            <span className="dot" />
            <span>{connectedText}</span>
          </div>
        </header>

        <section className="grid">
          <Card
            label="Gas / Smoke"
            value={data.gas_detected ? 'DETECTED' : 'CLEAR'}
            detail={data.gas_detected ? 'Alert message received from the MQ-2 stream.' : 'No active gas alert in the latest status.'}
            tone={statusTone}
            accent={data.gas_detected ? '#ef4444' : '#22c55e'}
            pulse={data.gas_detected}
          />

          <Card
            label="Flame Sensor"
            value={data.flame_detected ? 'DETECTED' : 'CLEAR'}
            detail={data.flame_detected ? 'Flame input is active on the FPGA.' : 'No flame detected in the latest status.'}
            tone={data.flame_detected ? 'warning' : 'ok'}
            accent={data.flame_detected ? '#fb923c' : '#22c55e'}
            pulse={data.flame_detected}
          />

          <Card
            label="Buzzer Alert"
            value={data.buzzer_active ? 'SOUNDING' : 'SILENT'}
            detail={data.buzzer_active ? 'Buzzer is actively sounding as a gas/smoke alert.' : 'Buzzer is off — no active alert.'}
            tone={data.buzzer_active ? 'danger' : 'ok'}
            accent={data.buzzer_active ? '#ef4444' : '#22c55e'}
            pulse={data.buzzer_active}
          />

          <Card
            label="Light Status"
            value={data.light_status}
            detail={lightActive ? 'The room lights are currently on.' : 'The room lights are currently off.'}
            tone={lightActive ? 'warning' : 'muted'}
            accent={lightActive ? '#f59e0b' : '#94a3b8'}
            pulse={lightActive}
          />

          <Card
            label="Mode"
            value={data.mode}
            detail={data.mode === 'AUTO' ? 'Automatic control is active.' : 'Manual control is active.'}
            tone={modeTone}
            accent={data.mode === 'AUTO' ? '#3b82f6' : '#64748b'}
            pulse={false}
          />

          <Card
            label="Temperature"
            value={data.temperature_c === null ? '--' : `${data.temperature_c}°C`}
            detail={data.temperature_c === null ? 'Waiting for DS18B20 temperature frame.' : 'Measured from DS18B20 sensor.'}
            tone={data.temperature_c !== null && data.temperature_c >= 35 ? 'danger' : 'info'}
            accent={data.temperature_c !== null && data.temperature_c >= 35 ? '#ef4444' : '#0ea5e9'}
            pulse={false}
          />

          <Card
            label="7-Segment Temp"
            value={data.seven_seg_temp || '--'}
            detail={'The FPGA display mirrors this two-digit temperature value.'}
            tone={'muted'}
            accent={'#f59e0b'}
            pulse={false}
          />

          <Card
            label="Lamp"
            value={data.lamp_status}
            detail={lampActive ? 'Lamp output is energized.' : 'Lamp output is idle.'}
            tone={lampActive ? 'violet' : 'muted'}
            accent={lampActive ? '#8b5cf6' : '#94a3b8'}
            pulse={lampActive}
          />

          <Card
            label="LDR Input"
            value={data.ldr_dark}
            detail={data.ldr_dark === 'DARK' ? 'The room is dark, so auto mode can turn the lamp on.' : data.ldr_dark === 'BRIGHT' ? 'The room is bright, so auto mode can keep the lamp off.' : 'Waiting for LDR data from the FPGA.'}
            tone={data.ldr_dark === 'DARK' ? 'warning' : 'neutral'}
            accent={data.ldr_dark === 'DARK' ? '#f59e0b' : '#94a3b8'}
            pulse={false}
          />

          <Card
            label="IR Motion"
            value={data.ir_detect}
            detail={data.ir_detect === 'MOTION' ? 'Motion is detected.' : data.ir_detect === 'CLEAR' ? 'No motion is detected right now.' : 'Waiting for IR data from the FPGA.'}
            tone={data.ir_detect === 'MOTION' ? 'info' : 'neutral'}
            accent={data.ir_detect === 'MOTION' ? '#3b82f6' : '#94a3b8'}
            pulse={data.ir_detect === 'MOTION'}
          />
        </section>

        <footer className="footer">
          <div>
            <strong>Latest update:</strong> {receivedAt}
          </div>
          <div>
            <strong>Stream state:</strong> {connectedState ? (mqttConnected ? 'MQTT connected' : 'API connected') : (error || 'Disconnected')}
          </div>
          <div>
            <strong>Mode summary:</strong> {data.mode === 'AUTO' ? 'Auto lighting follows LDR and motion inputs' : 'Manual lighting control'}
          </div>
          <div className="footer-wide">
            <strong>Latest UART:</strong> {latestLine}
          </div>
          <div style={{ display: 'flex', gap: 8, alignItems: 'center' }}>
            <button className="btn" onClick={() => publishControl({ cmd: 'TOGGLE_LAMP' })}>Toggle Lamp</button>
            <button className="btn btn-danger" onClick={() => publishControl({ cmd: 'EMERGENCY_ALERT', priority: 'HIGH' })}>Send Emergency</button>
          </div>
        </footer>
      </section>
      {(data.gas_detected || data.flame_detected) && (
        <div className="emergency-banner">
          <strong>EMERGENCY:</strong> Gas or flame detected — take action immediately.
          <button className="btn btn-danger" onClick={() => publishControl({ cmd: 'EMERGENCY_ACK', immediate: true })}>Force Lamp OFF / Alert</button>
        </div>
      )}
    </main>
  );
}
