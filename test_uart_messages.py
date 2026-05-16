#!/usr/bin/env python3
"""Monitor raw UART messages from FPGA to debug MQ2 sensor behavior."""

import serial
import time

PORT = 'COM11'
BAUD = 115200
ser = None

try:
    ser = serial.Serial(PORT, BAUD, timeout=1)
    print(f"Connected to {PORT} at {BAUD} baud")
    print("Monitoring UART output. Press Ctrl+C to exit.\n")
    print("=" * 80)

    last_print_time = 0
    while True:
        if ser.in_waiting:
            line = ser.readline().decode('utf-8', errors='ignore').strip()
            if line:
                current_time = time.time()
                print(f"[{current_time:.2f}] {line}")
                last_print_time = current_time
        else:
            current_time = time.time()
            if current_time - last_print_time > 3:
                print(f"[{current_time:.2f}] ... waiting for data ...")
                last_print_time = current_time

except KeyboardInterrupt:
    print("\nExiting...")
except Exception as e:
    print(f"Error: {e}")
finally:
    if ser:
        ser.close()
