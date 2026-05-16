# IOT-Integrated home automation gateway on FPGA

## Overview
This project implements an FPGA-based gateway for integrated home automation. It targets the Digilent Basys 3 board, uses Vivado, and focuses on light control and UART-based communication between the FPGA design and a PC gateway. The hardware setup includes two sensors: IR and LDR.

## Toolchain
- Xilinx Vivado

## Target Hardware
- Digilent Basys 3 FPGA board
- Sensors: IR and LDR

## How It Works
The FPGA reads IR, LDR, MQ-2, and DHT11 sensor inputs and drives the light control logic accordingly. Status or control data is exchanged with a PC gateway over a UART link. The design is simulated with the provided light controller testbench and then synthesized and implemented in Vivado for the Basys 3 board.

Temperature from DHT11 is also shown on the on-board two-digit 7-segment display:
- Left digit: temperature tens
- Right digit: temperature ones

## Repository Contents
- `constraints.txt`: FPGA pin and timing constraints.
- `light controller.txt`: Light controller module description or notes.
- `light_controller.txt`: Light controller design/module source.
- `Pc Gateway.txt`: PC-side gateway notes or interface details.
- `tb_light.txt`: Testbench for the light controller.
- `uart_tx.txt`: UART transmitter design/module source.

## How to Use
1. Review `constraints.txt` and adapt it to your target FPGA board.
2. Load the controller and UART modules into your FPGA toolchain.
3. Use `tb_light.txt` to simulate the light control behavior.
4. Use `Pc Gateway.txt` to configure or implement the PC-side interface.

## Notes
- File extensions are `.txt` to keep the design notes and source in a simple format.
- If you convert modules to HDL files (e.g., `.v` or `.vhd`), update the constraints and simulation scripts accordingly.

## Project Name
IOT-Integrated home automation gateway on FPGA

## DHT11 Integration Notes (DEPRECATED - Now Using DS18B20)
- **Switched to DS18B20 Programmable Resolution 1-Wire Digital Thermometer (HW-506 module)**
- DS18B20 data line is mapped to pin J1 in [constraints.xdc](constraints.xdc).
- Use a 4.7kΩ pull-up resistor from DS18B20 data to 3.3V (or rely on FPGA internal pull-up configured in constraints).
- FPGA also has internal PULLUP enabled on J1 as backup.
- DS18B20 is more accurate (±0.5°C vs DHT11's ±5%) and temperature-only (no humidity).
- UART status lines now include:
	- TEMP:xx (temperature in Celsius from DS18B20)

## Buzzer Integration Notes
- Buzzer output is on **Pmod JC1 (FPGA pin K17)** in [constraints.xdc](constraints.xdc)
- Buzzer automatically activates (HIGH) when MQ-2 detects gas/smoke
- Buzzer deactivates (LOW) when gas alert clears
- **Wire buzzer to Pmod JC header:**
  - Buzzer Signal (control) → JC1 (pin 1)
  - Buzzer VCC (+) → Pin 6 (3.3V)
  - Buzzer GND (-) → Pin 12 (GND)
  - Use a 1k resistor in series if driving a 5V buzzer from 3.3V logic
- Dashboard shows "Buzzer Alert" card that pulses red when sounding

## Flame Sensor Notes
- Flame sensor output is on **Pmod JC2 (FPGA pin M18)** in [constraints.xdc](constraints.xdc)
- Flame detection appears on the dashboard as a separate "Flame Sensor" card
- UART status lines now include `FLAME:0` or `FLAME:1`
- If your flame module is active-low, keep the current wiring as DO -> JC2 and GND/VCC as usual
