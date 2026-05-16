from flask import Flask, jsonify, send_from_directory, request
from flask_cors import CORS
import serial
import re
import time
from serial.tools import list_ports
import threading
import argparse
from pathlib import Path
from datetime import datetime, timedelta

app = Flask(__name__)
CORS(app)

BASE_DIR = Path(__file__).resolve().parent
FRONTEND_DIST = BASE_DIR / 'frontend' / 'dist'

# Serial port config
PORT = 'COM11'
BAUD = 115200
ser = None
state_lock = threading.Lock()
last_gas_detected_time = None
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

def read_serial():
    global ser, sensor_data
    while True:
        port_to_try = PORT
        
        # If hardcoded port doesn't exist, auto-detect first available
        if port_to_try:
            available_ports = [p.device for p in list_ports.comports()]
            if available_ports and port_to_try not in available_ports:
                print(f"Port {port_to_try} not found. Auto-detecting...")
                port_to_try = available_ports[0]
                print(f"Using auto-detected port: {port_to_try}")
        
        try:
            ser = serial.Serial(port_to_try, BAUD, timeout=1)
            print(f"Connected to {port_to_try}")

            while True:
                if ser.in_waiting:
                    line = ser.readline().decode('utf-8', errors='ignore').strip()
                    if line:
                        parse_uart_data(line)
                else:
                    time.sleep(0.02)

        except Exception as e:
            print(f"Serial error: {e}")
            ports = [p.device for p in list_ports.comports()]
            print(f"Available COM ports: {ports if ports else 'None detected'}")

            # Keep retrying so the dashboard auto-recovers after unplug/replug
            # or when another program releases the COM port.
            time.sleep(2)

        finally:
            try:
                if ser and ser.is_open:
                    ser.close()
            except Exception:
                pass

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

    print(f"Data: {line}")

@app.route('/')
def index():
    if FRONTEND_DIST.exists():
        return send_from_directory(FRONTEND_DIST, 'index.html')
    return (
        'React frontend not built yet. Run the frontend in frontend/ with npm install and npm run dev, or build it with npm run build.',
        200,
    )


@app.route('/<path:path>')
def serve_frontend_assets(path):
    if FRONTEND_DIST.exists() and (FRONTEND_DIST / path).exists():
        return send_from_directory(FRONTEND_DIST, path)
    return index()

@app.route('/api/sensor_data')
def get_sensor_data():
    global last_gas_detected_time

    with state_lock:
        now = datetime.now()

        # Force clear gas after 5 seconds (timeout mechanism)
        if last_gas_detected_time and now - last_gas_detected_time > timedelta(seconds=5):
            sensor_data['gas_detected'] = False
            last_gas_detected_time = None

        if sensor_data['mode'] == 'AUTO':
            dark_active = sensor_data['ldr_dark'] == 'DARK'
            sensor_data['lamp_status'] = 'ON' if dark_active else 'OFF'
            sensor_data['light_status'] = sensor_data['lamp_status']

        return jsonify(sensor_data)

@app.route('/api/control', methods=['POST'])
def control_fpga():
    """Receive control commands from dashboard and send via UART to FPGA"""
    global ser
    try:
        data = request.get_json()
        cmd = data.get('cmd')
        
        if not ser or not ser.is_open:
            return jsonify({'error': 'Serial port not open'}), 500
        
        # Send command via UART
        if cmd == 'TOGGLE_LAMP':
            ser.write(b'TOGGLE_LAMP\r\n')
        elif cmd == 'MODE_AUTO':
            ser.write(b'A\r\n')
        elif cmd == 'MODE_MANUAL':
            ser.write(b'M\r\n')
        elif cmd == 'EMERGENCY_ALERT':
            ser.write(b'EMERGENCY\r\n')
        
        return jsonify({'status': 'sent', 'cmd': cmd})
    except Exception as e:
        print(f"Control error: {e}")
        return jsonify({'error': str(e)}), 500

if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('--com', default=PORT, help='Serial COM port (e.g. COM11)')
    parser.add_argument('--baud', type=int, default=BAUD, help='UART baud rate (default: 115200)')
    args = parser.parse_args()

    PORT = args.com
    BAUD = args.baud

    # Start serial reader in background thread
    serial_thread = threading.Thread(target=read_serial, daemon=True)
    serial_thread.start()
    
    print(f"Starting dashboard on http://localhost:5000 (UART {PORT} @ {BAUD})")
    app.run(debug=False, host='0.0.0.0', port=5000)
