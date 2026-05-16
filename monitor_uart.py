import serial
import sys
import time

port = sys.argv[1] if len(sys.argv) > 1 else "COM3"
baud = int(sys.argv[2]) if len(sys.argv) > 2 else 115200
ser = None

try:
    print(f"Connecting to {port} at {baud} baud...")
    ser = serial.Serial(port, baud, timeout=1)
    print(f"Connected! Monitoring {port}... (Press Ctrl+C to exit)")
    print("-" * 50)
    
    while True:
        if ser.in_waiting:
            data = ser.read().decode('utf-8', errors='ignore')
            print(data, end='', flush=True)
except FileNotFoundError:
    print(f"ERROR: Port {port} not found. Available ports:")
    print("Use: python monitor_uart.py COM<number> [baud]")
except serial.SerialException as e:
    print(f"ERROR: {e}")
    print("Make sure:")
    print("- FPGA is programmed and running")
    print("- COM port is correct")
    print("- No other application is using the port")
except KeyboardInterrupt:
    print("\n\nClosed.")
finally:
    try:
        if ser:
            ser.close()
    except:
        pass
