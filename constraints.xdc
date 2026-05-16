set_property PACKAGE_PIN W5 [get_ports clk]
set_property IOSTANDARD LVCMOS33 [get_ports clk]
create_clock -period 10.000 -name sys_clk_pin -waveform {0.000 5.000} -add [get_ports clk]

set_property PACKAGE_PIN W19 [get_ports rstn]
set_property IOSTANDARD LVCMOS33 [get_ports rstn]
set_property PULLUP true [get_ports rstn]

set_property PACKAGE_PIN A18 [get_ports uart_tx]
set_property IOSTANDARD LVCMOS33 [get_ports uart_tx]

set_property PACKAGE_PIN B18 [get_ports uart_rx]
set_property IOSTANDARD LVCMOS33 [get_ports uart_rx]
set_property PULLUP true [get_ports uart_rx]

# ESP32 UART on Pmod JB (physical header you can touch!)
# Connect these to ESP32 via breadboard wires
set_property PACKAGE_PIN B16 [get_ports uart_tx_esp32]
set_property IOSTANDARD LVCMOS33 [get_ports uart_tx_esp32]

set_property PACKAGE_PIN B15 [get_ports uart_rx_esp32]
set_property IOSTANDARD LVCMOS33 [get_ports uart_rx_esp32]
set_property PULLUP true [get_ports uart_rx_esp32]

set_property PACKAGE_PIN L2 [get_ports ir_detect]
set_property IOSTANDARD LVCMOS33 [get_ports ir_detect]

set_property PACKAGE_PIN J2 [get_ports ldr_dark]
set_property IOSTANDARD LVCMOS33 [get_ports ldr_dark]

set_property PACKAGE_PIN V16 [get_ports auto_mode]
set_property IOSTANDARD LVCMOS33 [get_ports auto_mode]

set_property PACKAGE_PIN V17 [get_ports manual_on]
set_property IOSTANDARD LVCMOS33 [get_ports manual_on]

# MQ-2 gas/smoke digital alarm input (DO)
# Connect MQ-2 DO -> JB1 (A14)
set_property PACKAGE_PIN A14 [get_ports mq2_alarm]
set_property IOSTANDARD LVCMOS33 [get_ports mq2_alarm]

# DHT11/DS18B20 one-wire data pin (add external 4.7k pull-up to 3.3V for DS18B20)
set_property PACKAGE_PIN J1 [get_ports dht11_io]
set_property IOSTANDARD LVCMOS33 [get_ports dht11_io]
set_property PULLUP true [get_ports dht11_io]

# Buzzer output (for gas/smoke alert) on Pmod JC1*
set_property PACKAGE_PIN K17 [get_ports buzzer]
set_property IOSTANDARD LVCMOS33 [get_ports buzzer]

# Flame sensor digital output on Pmod JC2
set_property PACKAGE_PIN M18 [get_ports flame_alarm]
set_property IOSTANDARD LVCMOS33 [get_ports flame_alarm]

set_property PACKAGE_PIN U16 [get_ports {status_led[0]}]
set_property IOSTANDARD LVCMOS33 [get_ports {status_led[0]}]
set_property PACKAGE_PIN E19 [get_ports {status_led[1]}]
set_property IOSTANDARD LVCMOS33 [get_ports {status_led[1]}]
set_property PACKAGE_PIN U19 [get_ports {status_led[2]}]
set_property IOSTANDARD LVCMOS33 [get_ports {status_led[2]}]

set_property PACKAGE_PIN W7 [get_ports {seg[6]}]
set_property IOSTANDARD LVCMOS33 [get_ports {seg[6]}]

set_property PACKAGE_PIN W6 [get_ports {seg[5]}]
set_property IOSTANDARD LVCMOS33 [get_ports {seg[5]}]

set_property PACKAGE_PIN U8 [get_ports {seg[4]}]
set_property IOSTANDARD LVCMOS33 [get_ports {seg[4]}]

set_property PACKAGE_PIN U5 [get_ports {seg[2]}]
set_property IOSTANDARD LVCMOS33 [get_ports {seg[2]}]

set_property PACKAGE_PIN V5 [get_ports {seg[1]}]
set_property IOSTANDARD LVCMOS33 [get_ports {seg[1]}]

set_property PACKAGE_PIN U7 [get_ports {seg[0]}]
set_property IOSTANDARD LVCMOS33 [get_ports {seg[0]}]

set_property PACKAGE_PIN V7 [get_ports dp]
set_property IOSTANDARD LVCMOS33 [get_ports dp]

set_property PACKAGE_PIN U2 [get_ports {an[0]}]
set_property IOSTANDARD LVCMOS33 [get_ports {an[0]}]

set_property PACKAGE_PIN U4 [get_ports {an[1]}]
set_property IOSTANDARD LVCMOS33 [get_ports {an[1]}]

set_property PACKAGE_PIN V4 [get_ports {an[2]}]
set_property IOSTANDARD LVCMOS33 [get_ports {an[2]}]

set_property PACKAGE_PIN W4 [get_ports {an[3]}]
set_property IOSTANDARD LVCMOS33 [get_ports {an[3]}]

set_property PACKAGE_PIN V8 [get_ports {seg[3]}]
set_property IOSTANDARD LVCMOS33 [get_ports {seg[3]}]
