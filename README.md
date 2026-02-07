# IOT-Integrated home automation gateway on FPGA

## Overview
This project implements an FPGA-based gateway for integrated home automation. It targets the Digilent Basys 3 board, uses Vivado, and focuses on light control and UART-based communication between the FPGA design and a PC gateway. The hardware setup includes two sensors: IR and LDR.

## Toolchain
- Xilinx Vivado

## Target Hardware
- Digilent Basys 3 FPGA board
- Sensors: IR and LDR

## How It Works
The FPGA reads the IR and LDR sensor inputs and drives the light control logic accordingly. Status or control data is exchanged with a PC gateway over a UART link. The design is simulated with the provided light controller testbench and then synthesized and implemented in Vivado for the Basys 3 board.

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
