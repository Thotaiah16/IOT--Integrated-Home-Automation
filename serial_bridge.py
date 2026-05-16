import serial
import threading
import time
import re
import argparse
from pathlib import Path
from flask import Flask, jsonify
from datetime import datetime, timedelta
import json

# Optional MQTT publishing (requires paho-mqtt)
try:
    import paho.mqtt.client as mqtt
    MQTT_AVAILABLE = True
except Exception:
    MQTT_AVAILABLE = False

MQTT_BROKER = 'localhost'
MQTT_PORT = 1883
MQTT_TOPIC_UART = 'home/automation/smoke-test/uart'
MQTT_TOPIC_SENSOR = 'home/automation/smoke-test/sensor'
mqtt_client = None

app = Flask(__name__)

# Default settings
PORT_DEFAULT = 'COM11'
BAUD_CANDIDATES = [115200, 57600, 38400, 19200, 9600]
PROBE_SECONDS = 1.0

sensor_data = {
    'gas_detected': False,
    'flame_detected': False,
    'light_status': 'OFF',
    'mode': 'MANUAL',
    'lamp_status': 'OFF',
    'ldr_dark': 'UNKNOWN',
    'ir_detect': 'UNKNOWN',
    'temperature_c': None,
    'seven_seg_temp': '--',
    'buzzer_active': False,
    'latest_uart': '',
    'timestamp': ''
}

TEMP_RE = re.compile(r'TEMP:(\d{1,2})')
HUM_RE = re.compile(r'HUM:(\d{1,2})')

state_lock = threading.Lock()
last_gas_detected_time = None

# Parse lines emitted by the FPGA into sensor_data
def parse_uart_data(line):
    global sensor_data, last_gas_detected_time
    now = datetime.now()

    with state_lock:
        sensor_data['timestamp'] = now.strftime('%Y-%m-%d %H:%M:%S')
        sensor_data['latest_uart'] = line

        if 'GAS/SMOKE DETECTED' in line:
            sensor_data['gas_detected'] = True
            sensor_data['buzzer_active'] = True
            last_gas_detected_time = now
        else:
            # The FPGA sends a normal status line as soon as gas clears,
            # so clear the alert state immediately instead of latching it.
            sensor_data['gas_detected'] = False
            sensor_data['buzzer_active'] = False
            last_gas_detected_time = None

        if 'FLAME:1' in line:
            sensor_data['flame_detected'] = True
        elif 'FLAME:0' in line:
            sensor_data['flame_detected'] = False

        if 'MODE:AUTO' in line:
            sensor_data['mode'] = 'AUTO'
        elif 'MODE:MANUAL' in line:
            sensor_data['mode'] = 'MANUAL'

        if 'LAMP:ON' in line:
            sensor_data['lamp_status'] = 'ON'
            sensor_data['light_status'] = 'ON'
        elif 'LAMP:OFF' in line:
            sensor_data['lamp_status'] = 'OFF'
            sensor_data['light_status'] = 'OFF'

        if 'LDR:1' in line:
            sensor_data['ldr_dark'] = 'DARK'
        elif 'LDR:0' in line:
            sensor_data['ldr_dark'] = 'BRIGHT'

        if 'IR:0' in line:
            sensor_data['ir_detect'] = 'MOTION'
        elif 'IR:1' in line:
            sensor_data['ir_detect'] = 'CLEAR'

        temp_match = TEMP_RE.search(line)
        if temp_match:
            temp_val = int(temp_match.group(1))
            sensor_data['temperature_c'] = temp_val
            sensor_data['seven_seg_temp'] = f"{temp_val:02d}"

    print(f"[UART] {line}")
    # publish to MQTT if available
    if MQTT_AVAILABLE and mqtt_client is not None:
        try:
            # publish raw uart line
            mqtt_client.publish(MQTT_TOPIC_UART, line, qos=1)
            # publish full sensor snapshot as JSON
            with state_lock:
                mqtt_client.publish(MQTT_TOPIC_SENSOR, json.dumps(sensor_data), qos=1)
        except Exception:
            pass


# Probe a port for a readable ASCII stream matching expected tokens
def probe_baud(port, candidates=None, probe_seconds=PROBE_SECONDS):
    candidates = candidates or BAUD_CANDIDATES
    print(f"Probing {port} for baud rate among: {candidates}")

    for baud in candidates:
        try:
            s = serial.Serial(port, baud, timeout=0.1)
        except Exception as e:
            print(f"Could not open {port} at {baud}: {e}")
            continue

        buf = b''
        t0 = time.time()
        try:
            while time.time() - t0 < probe_seconds:
                buf += s.read(256)
            s.close()
        except Exception:
            try:
                s.close()
            except Exception:
                pass

        if not buf:
            print(f"No data at {baud}")
            continue

        try:
            txt = buf.decode('latin1', errors='ignore')
        except Exception:
            txt = ''

        # Quick heuristic: look for known labels
        if re.search(r"MODE:|LAMP:|LDR:|IR:|GAS/SMOKE", txt):
            print(f"Found readable tokens at {baud}")
            return baud

        # Otherwise check printable ratio
        printable = sum(1 for c in txt if 32 <= ord(c) <= 126)
        ratio = printable / max(1, len(txt))
        print(f"Baud {baud} printable ratio {ratio:.2f}")
        if ratio > 0.6:
            print(f"Accepting {baud} based on printable ratio")
            return baud

    return None


def serial_reader_loop(port, baud):
    try:
        ser = serial.Serial(port, baud, timeout=1)
    except Exception as e:
        print(f"Failed to open {port} at {baud}: {e}")
        return

    print(f"Listening on {port} @ {baud}")
    try:
        while True:
            try:
                line = ser.readline().decode('utf-8', errors='ignore').strip()
            except Exception:
                # fallback Latin-1
                try:
                    line = ser.readline().decode('latin1', errors='ignore').strip()
                except Exception:
                    line = ''
            if line:
                parse_uart_data(line)
            else:
                time.sleep(0.05)
    except KeyboardInterrupt:
        pass
    finally:
        try:
            ser.close()
        except Exception:
            pass


@app.route('/api/sensor_data')
def get_sensor_data():
    with state_lock:
        return jsonify(sensor_data)


def start_bridge(port, baud=None):
    # If baud not provided, probe it
    if baud is None:
        baud = probe_baud(port)
        if baud is None:
            print("Could not determine baud rate. Try specifying --baud or reprogram FPGA.")
            return False
    # Try to connect to local MQTT broker for publishing (optional)
    global mqtt_client
    if MQTT_AVAILABLE:
        try:
            mqtt_client = mqtt.Client()
            mqtt_client.connect(MQTT_BROKER, MQTT_PORT, keepalive=60)
            mqtt_client.loop_start()
            print(f"MQTT: connected to {MQTT_BROKER}:{MQTT_PORT}")
        except Exception as e:
            print(f"MQTT connect failed: {e}")

    t = threading.Thread(target=serial_reader_loop, args=(port, baud), daemon=True)
    t.start()
    return True


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('port', nargs='?', default=PORT_DEFAULT)
    parser.add_argument('--baud', type=int, help='Explicit baud rate (skip probing)')
    parser.add_argument('--host', default='0.0.0.0')
    parser.add_argument('--port_http', type=int, default=5000)
    args = parser.parse_args()

    ok = start_bridge(args.port, args.baud)
    if not ok:
        return

    print(f"Starting HTTP server on http://{args.host}:{args.port_http}")
    app.run(host=args.host, port=args.port_http, debug=False)


if __name__ == '__main__':
    main()
