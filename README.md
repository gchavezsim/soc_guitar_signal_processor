# Real-Time I2S Guitar DSP (Zybo Z7-10)

## Overview
In this project, I implemented a real-time 24-bit, 48 kHz System-on-Chip (SoC) audio pass-through and gain-scaling system for electric guitar applications on the Digilent Zybo Z7-10 using Vivado and Vitis 2023.2. The Zynq-7000 Processing System (PS) configures the on-board Analog Devices SSM2603 codec over I2C and reads switch status through AXI GPIO (`XGpio`), while Programmable Logic (PL) handles AXI-Lite IP configuration via finite state machines, AXI-Stream audio handshaking, and gain scaling (`2x`, `4x`, `8x`) with saturation clamping in I2S format.

## Design Summary
The architecture pairs the Zynq PS with the PL exported as an XSA platform for Vitis:

- **PS `I2C0` (EMIO) — SSM2603 Codec (`0x1A`):** Initialized in bare-metal C, including register `0x07` (enabling 24-bit I2S slave framing) and register `0x05` (enabling a 3.7 Hz ADC high-pass filter).
- **AXI GPIO (`sws_4bits` / `axi_gpio_0` at `0x4120_0000`):** 4-bit input peripheral polled by Vitis C for switch status (`sw[3:0]`), with `sw[0]` gating `effect_enable` and `sw[3:1]` selecting `2x`, `4x`, or `8x` gain in the PL.
- **AXI-Lite Configuration State Machines (`axi_sm.vhd`):** Hardware FSMs in PL perform a "Handshake and Verify" sequence over `s_axi_ctrl` to initialize the I2S IP blocks before audio streaming begins.
- **I2S Receiver & Transmitter IP (`i2s_receiver_0` / `i2s_transmitter_0`):** Configured for 2 stereo channels, 24-bit audio inside 32-bit subframes, and a 64-sample FIFO (half-full startup threshold), driven by a `12.28814 MHz` MCLK (`48 kHz` `LRCLK`, `3.072 MHz` `SCLK`).
- **Custom DSP Block (`signal_processing.vhd`):** Extracts 24-bit signed samples from `tdata(27 downto 4)`, applies `effect_enable` bypass or `2x`/`4x`/`8x` left shift gain scaling, routes `tid` signal required for proper AXI-streaming (`000` Left, `001` Right), and clamps to `MAX_24` / `MIN_24` (`±2^23`) via the hard-clipping transfer function below.

$$
f(x) = \begin{cases}
\text{Threshold}, & x > \text{Threshold} \\
x, & -\text{Threshold} \le x \le \text{Threshold} \\
-\text{Threshold}, & x < -\text{Threshold}
\end{cases}
$$

| Control / Mode | `effect_enable` (`sw[0]`) | Gain / Routing Behavior | Codec / Status Notes |
| :--- | :--- | :--- | :--- |
| Bypass | `0` | Unity pass-through (no gain shift) | `led[0]` high after config done; `led[1]` reflects `irq` signal from I2S RX or TX IPs|
| `2x` Gain | `1` | Left shift by 1 with `±2^23` clamp | Preserves headroom on clean guitar signals |
| `4x` Gain | `1` | Left shift by 2 with `±2^23` clamp | Moderate boost / early clipping on some peaks |
| `8x` Gain | `1` | Left shift by 3 with `±2^23` clamp | Heavy boost; verifies saturation clamping |

## Protocol & Interface Mechanics
- **I2S Timing:** Uses `BCLK` (`SCLK`), `LRCLK` (`WS`), and two's-complement MSB-first `SDATA` with the standard 1-BCLK delay after `LRCLK` transitions.
- **AXI-Lite Control Plane & Initialization State Machines (`axi_sm.vhd`):** Dedicated PL state machines drive the AXI-Lite master interface (`s_axi_ctrl`) to program and read back the I2S IP control registers (`0x20` clock divider, `0x30` channel mux, `0x10` interrupts, and `0x08` core enable). Each register goes through a **Write (`STATE_AW_W` / `STATE_B`) → Read-Back (`STATE_AR_R`) → Compare (`STATE_COMP`)** loop, retrying on mismatch and asserting `config_done_out` / `config_finished` only after all registers are verified.
- **AXI-Stream Data Plane:** Uses `tvalid`/`tready` handshakes and `tid` (`000` Left, `001` Right) to move 24-bit audio words through the 64-deep FIFO without blocking.

## System Integration & Clocks
A Vivado Clocking Wizard supplies `sys_clk` (`100 MHz`) for AXI/DSP logic and `audio_mclk` (`12.28814 MHz`) for the codec/I2S timing domain, with asynchronous clock groups and `cdc_sync_2ff` protecting `effect_enable` through clock domain crossings (CDCs).

## How to Use
### 1. Open and Verify the Vivado Project
1. Clone the repository.
2. Open `guitar_pedal_final_project.xpr` in Vivado 2023.2.
3. From there, you can inspect the schematic/block design, HDL sources (`guitar_pedal_final_project.srcs/sources_1/`), constraints, and simulation testbenches (`sim_1/`), or re-run synthesis, implementation, and bitstream generation.
4. `system_top.xsa` is already included at the repository root.

### 2. Build and Run the Software in Vitis
Because Vitis Unified IDE workspace files store machine-specific absolute paths and vary across versions, only `guitar_pedal_soc/main.c` and `system_top.xsa` are kept in Git.

1. Open Vitis Unified IDE with your workspace set to `guitar_pedal_soc/` (or a local workspace folder).
2. Create a **Platform** component, select `system_top.xsa` (`standalone`, `ps7_cortexa9_0`, **Generate Boot artifacts** enabled), and **Build** it.
3. Create a new **Application** from **Example → Hello World** targeting that platform and domain.
4. Replace the contents of the generated `helloworld.c` with the contents of `guitar_pedal_soc/main.c`.
5. **Build** the app, program the Zybo Z7-10, **Run** it, and open a UART terminal at **`115200` baud**.

### 2. Guitar Pedal Hardware Setup
`Guitar Jack Output` → `1/4" TS Cable` → `1/4" Female to 3.5 mm Male Converter` → `Zybo Z7-10 LINE IN` → `PL DSP Pipeline` → `Zybo Z7-10 LINE OUT / HP OUT` → `3.5 mm Headphones`

## Verification and Results

### Simulation Testbenches
1. **Top-Level I2S RX → DSP → TX Testbench (`testbench.vhd`, `testing_pkg`):**
   - Drives a `125 MHz` system clock and resets the DUT, then waits for `config_done_out = '1'` to confirm the AXI-Lite initialization state machines finish.
   - Measures and checks `BCLK` (`~325,517 ps` / `` `0x0004F78C–0x0004F78E` ``) and `LRCLK` (`` `0x013DE340–0x013DE352` ``) periods.
   - Streams 24-bit Left/Right serial frames (`x"AAAAAA"`, `x"FFFFFF"`, `x"5A5A5A"`) onto `sdata_in` with the 1-BCLK I2S delay after `LRCLK` edges.
   - Samples `sdata_out` at mid-pulse across 64 samples (`S0`–`S63`) to verify bit-exact pass-through and per-bit `BCLK` period timing.
2. **DSP Unit Testbench (`tb_signal_processing.vhd`):**
   - Drives a signed 24-bit triangle wave into `signal_processing.vhd` and checks bypass, `2x`, `4x`, `8x` gain scaling, and `±2^23` saturation clamping.

## References
1. V. Litmanovich and A. Mikler, "FPGA design and implementation of electric guitar audio effects," Project Report, Tel Aviv University, advisor J. Fainguelernt. [Online]. Available: https://github.com/Vladilit/fpgamultieffect/blob/master/FPGA%20Design%20and%20Implementation%20of%20Electric%20Guitar%20Audio%20Effects%20-%20Project%20Report.pdf
2. *SSM2603: Low Power, Audio Codec*, Analog Devices, Norwood, MA, USA. [Online]. Available: https://www.analog.com/media/en/technical-documentation/data-sheets/ssm2603.pdf
3. *I2S Transmitter and I2S Receiver v1.0 LogiCORE IP Product Guide*, PG308 (v1.0), AMD Xilinx, San Jose, CA, USA, Aug. 12, 2025.
4. Maker.io Staff, "What is the I2S communication protocol?" DigiKey, Aug. 30, 2023. [Online]. Available: https://www.digikey.com/en/maker/tutorials/2023/what-is-the-i2s-communication-protocol
5. J. O. Smith III, *Physical Audio Signal Processing*. Stanford, CA: W3K Publishing, 2010. [Online]. Available: https://ccrma.stanford.edu/~jos/pasp/Hard_Clipping.html
6. *Zybo Z7 Reference Manual*, Digilent Inc., Pullman, WA, USA. [Online]. Available: https://digilent.com/reference/programmable-logic/zybo-z7/reference-manual