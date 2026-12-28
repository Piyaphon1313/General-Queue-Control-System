## ================================================================
## toplevel.xdc  -  Nexys A7-100T  Queue System + Emergency
## ================================================================

## Clock
set_property PACKAGE_PIN E3 [get_ports CLK100MHZ]
set_property IOSTANDARD LVCMOS33 [get_ports CLK100MHZ]
create_clock -add -name sys_clk_pin -period 10.00 -waveform {0 5} [get_ports CLK100MHZ]

## ================================================================
## Buttons (active HIGH)
## ================================================================
## BTNC (center) = Issue ticket / take (SW0 selects A/B)
set_property PACKAGE_PIN N17 [get_ports BTNC]
set_property IOSTANDARD LVCMOS33 [get_ports BTNC]

## BTNU (up)     = Call next ticket, channel A / arriveA
set_property PACKAGE_PIN M18 [get_ports BTNU]
set_property IOSTANDARD LVCMOS33 [get_ports BTNU]

## BTNL (left)   = Recall channel A or B (SW0 selects)
set_property PACKAGE_PIN P17 [get_ports BTNL]
set_property IOSTANDARD LVCMOS33 [get_ports BTNL]

## BTNR (right)  = Call next ticket, channel B / arriveB
set_property PACKAGE_PIN M17 [get_ports BTNR]
set_property IOSTANDARD LVCMOS33 [get_ports BTNR]

## BTND (down)   = Done (SW1 selects A/B)
set_property PACKAGE_PIN P18 [get_ports BTND]
set_property IOSTANDARD LVCMOS33 [get_ports BTND]

## CPU_RESETN = dedicated CPU reset button (active LOW, pin C12)
set_property PACKAGE_PIN C12 [get_ports CPU_RESETN]
set_property IOSTANDARD LVCMOS33 [get_ports CPU_RESETN]

## ================================================================
## Switches
## ================================================================
## SW0  = channel select for take / recall (0=A, 1=B)
set_property PACKAGE_PIN J15 [get_ports {SW[0]}]
set_property IOSTANDARD LVCMOS33 [get_ports {SW[0]}]

## SW1  = channel select for done (0=A, 1=B)
set_property PACKAGE_PIN L16 [get_ports {SW[1]}]
set_property IOSTANDARD LVCMOS33 [get_ports {SW[1]}]

set_property PACKAGE_PIN M13 [get_ports {SW[2]}]
set_property IOSTANDARD LVCMOS33 [get_ports {SW[2]}]

## SW3  = show remaining queue count on 7-seg (A=xx | b=xx)
set_property PACKAGE_PIN R15 [get_ports {SW[3]}]
set_property IOSTANDARD LVCMOS33 [get_ports {SW[3]}]

## SW4  = show recall count on 7-seg (A_x | b_x)
set_property PACKAGE_PIN R17 [get_ports {SW[4]}]
set_property IOSTANDARD LVCMOS33 [get_ports {SW[4]}]
set_property PACKAGE_PIN T18 [get_ports {SW[5]}]
set_property IOSTANDARD LVCMOS33 [get_ports {SW[5]}]
set_property PACKAGE_PIN U18 [get_ports {SW[6]}]
set_property IOSTANDARD LVCMOS33 [get_ports {SW[6]}]
set_property PACKAGE_PIN R13 [get_ports {SW[7]}]
set_property IOSTANDARD LVCMOS33 [get_ports {SW[7]}]
set_property PACKAGE_PIN T8  [get_ports {SW[8]}]
set_property IOSTANDARD LVCMOS33 [get_ports {SW[8]}]
set_property PACKAGE_PIN U8  [get_ports {SW[9]}]
set_property IOSTANDARD LVCMOS33 [get_ports {SW[9]}]
set_property PACKAGE_PIN R16 [get_ports {SW[10]}]
set_property IOSTANDARD LVCMOS33 [get_ports {SW[10]}]
set_property PACKAGE_PIN T13 [get_ports {SW[11]}]
set_property IOSTANDARD LVCMOS33 [get_ports {SW[11]}]
set_property PACKAGE_PIN H6  [get_ports {SW[12]}]
set_property IOSTANDARD LVCMOS33 [get_ports {SW[12]}]
set_property PACKAGE_PIN U12 [get_ports {SW[13]}]
set_property IOSTANDARD LVCMOS33 [get_ports {SW[13]}]
set_property PACKAGE_PIN U11 [get_ports {SW[14]}]
set_property IOSTANDARD LVCMOS33 [get_ports {SW[14]}]

## SW14 = MUTE buzzer (ding-dong)
set_property PACKAGE_PIN U11 [get_ports {SW[14]}]
set_property IOSTANDARD LVCMOS33 [get_ports {SW[14]}]

## SW15 (leftmost) = EMERGENCY
set_property PACKAGE_PIN V10 [get_ports {SW[15]}]
set_property IOSTANDARD LVCMOS33 [get_ports {SW[15]}]

## ================================================================
## 7-Segment Display
## ================================================================
set_property PACKAGE_PIN T10 [get_ports {SEG[0]}]
set_property PACKAGE_PIN R10 [get_ports {SEG[1]}]
set_property PACKAGE_PIN K16 [get_ports {SEG[2]}]
set_property PACKAGE_PIN K13 [get_ports {SEG[3]}]
set_property PACKAGE_PIN P15 [get_ports {SEG[4]}]
set_property PACKAGE_PIN T11 [get_ports {SEG[5]}]
set_property PACKAGE_PIN L18 [get_ports {SEG[6]}]
set_property IOSTANDARD LVCMOS33 [get_ports {SEG[*]}]

set_property PACKAGE_PIN H15 [get_ports DP]
set_property IOSTANDARD LVCMOS33 [get_ports DP]

set_property PACKAGE_PIN J17 [get_ports {AN[0]}]
set_property PACKAGE_PIN J18 [get_ports {AN[1]}]
set_property PACKAGE_PIN T9  [get_ports {AN[2]}]
set_property PACKAGE_PIN J14 [get_ports {AN[3]}]
set_property PACKAGE_PIN P14 [get_ports {AN[4]}]
set_property PACKAGE_PIN T14 [get_ports {AN[5]}]
set_property PACKAGE_PIN K2  [get_ports {AN[6]}]
set_property PACKAGE_PIN U13 [get_ports {AN[7]}]
set_property IOSTANDARD LVCMOS33 [get_ports {AN[*]}]

## ================================================================
## LEDs (on-board LD0–LD15)
## ================================================================
set_property PACKAGE_PIN H17 [get_ports {LED[0]}]
set_property PACKAGE_PIN K15 [get_ports {LED[1]}]
set_property PACKAGE_PIN J13 [get_ports {LED[2]}]
set_property PACKAGE_PIN N14 [get_ports {LED[3]}]
set_property PACKAGE_PIN R18 [get_ports {LED[4]}]
set_property PACKAGE_PIN V17 [get_ports {LED[5]}]
set_property PACKAGE_PIN U17 [get_ports {LED[6]}]
set_property PACKAGE_PIN U16 [get_ports {LED[7]}]
set_property PACKAGE_PIN V16 [get_ports {LED[8]}]
set_property PACKAGE_PIN T15 [get_ports {LED[9]}]
set_property PACKAGE_PIN U14 [get_ports {LED[10]}]
set_property PACKAGE_PIN T16 [get_ports {LED[11]}]
set_property PACKAGE_PIN V15 [get_ports {LED[12]}]
set_property PACKAGE_PIN V14 [get_ports {LED[13]}]
set_property PACKAGE_PIN V12 [get_ports {LED[14]}]
set_property PACKAGE_PIN V11 [get_ports {LED[15]}]
set_property IOSTANDARD LVCMOS33 [get_ports {LED[*]}]

## ================================================================
## PMOD JA – Buzzer
## JA[0] = pin 1 (C17) → Buzzer[+]
## GND   = pin 5       → Buzzer[−]
## ================================================================
set_property PACKAGE_PIN C17 [get_ports {JA[0]}]
set_property PACKAGE_PIN D18 [get_ports {JA[1]}]
set_property PACKAGE_PIN E18 [get_ports {JA[2]}]
set_property PACKAGE_PIN G17 [get_ports {JA[3]}]
set_property PACKAGE_PIN D17 [get_ports {JA[4]}]
set_property PACKAGE_PIN E17 [get_ports {JA[5]}]
set_property PACKAGE_PIN F18 [get_ports {JA[6]}]
set_property PACKAGE_PIN G18 [get_ports {JA[7]}]
set_property IOSTANDARD LVCMOS33 [get_ports {JA[*]}]

## ================================================================
set_property CONFIG_VOLTAGE 3.3 [current_design]
set_property CFGBVS VCCO [current_design]
