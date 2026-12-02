# AHB-Lite to APB3 GPIO Controller

An RTL design of a **single-clock AHB-Lite to APB3 bridge integrated with an 8-bit GPIO peripheral**, developed using Verilog HDL and verified using Icarus Verilog and GTKWave.

The project also includes a Python utility that converts GPIO configuration parameters into aligned 32-bit AHB read/write transactions.

---

## 1. Project Overview

This project implements an AHB-Lite to APB3 bridge that allows an AHB-Lite master to access an APB-based GPIO peripheral.

The system consists of four main blocks:

1. **AHB-to-APB Bridge:** Accepts AHB-Lite transactions and converts them into APB3 transfers.
2. **GPIO Peripheral:** Implements an 8-bit GPIO register bank with direction control, input reading, and bitwise SET, CLEAR, and TOGGLE operations.
3. **Python Utility:** Generates AHB transaction sequences from user-defined GPIO configurations.
4. **Verification Environment:** Uses Verilog testbenches to verify the bridge, GPIO peripheral, integration, pipelining, and software-generated transactions.

## 2. System Architecture

```text
                 +----------------------+
                 |    AHB-Lite Master   |
                 +----------+-----------+
                            |
                      AHB-Lite Interface
                            |
                 +----------v-----------+
                 |    AHB-to-APB3       |
                 |       Bridge         |
                 |                      |
                 |   Transaction FSM    |
                 +----------+-----------+
                            |
                        APB3 Interface
                            |
                 +----------v-----------+
                 |    GPIO Peripheral   |
                 |                      |
                 |   DIR Register       |
                 |   OUT Register       |
                 |   IN Register        |
                 |   SET Register       |
                 |   CLEAR Register     |
                 |   TOGGLE Register    |
                 +----------+-----------+
                            |
                      8-bit GPIO
                   Input / Output Pins
```

The bridge and GPIO peripheral operate using a common clock.

## 3. AHB-to-APB Bridge

The bridge converts AHB-Lite transfers into APB3 transfers.

### AHB-Lite Interface

The bridge receives:

| Signal | Description |
|---|---|
| HCLK | System clock |
| HRESETn | Active-low reset |
| HSEL | Slave select |
| HADDR | Address |
| HWRITE | Transfer direction |
| HTRANS | Transfer type |
| HWDATA | Write data |
| HREADY | AHB transfer readiness |

It returns:

| Signal | Description |
|---|---|
| HRDATA | Read data |
| HREADYOUT | Transfer completion indication |
| HRESP | AHB response |

### APB3 Interface

The bridge generates:

| Signal | Description |
|---|---|
| PADDR | Peripheral address |
| PSEL | Peripheral select |
| PENABLE | Access phase indication |
| PWRITE | Read/write control |
| PWDATA | Write data |

It receives:

| Signal | Description |
|---|---|
| PRDATA | Peripheral read data |
| PREADY | Peripheral ready |
| PSLVERR | Peripheral error |

### Bridge State Machine

The bridge uses the following states:

- **IDLE:** Waits for a valid selected AHB transfer.
- **WRITE_DATA:** Captures the write data belonging to the accepted AHB address phase.
- **SETUP:** Starts the APB setup phase.
- **ACCESS:** Performs the APB access phase and waits until PREADY is asserted.
- **ERROR_1:** Generates the first cycle of an AHB error response.
- **ERROR_2:** Generates the second cycle of the AHB error response.

### Transaction Workflow

**AHB write transaction:**

1. The bridge accepts a selected NONSEQ AHB transfer when HREADY is high.
2. It captures the address and write control information.
3. It captures the corresponding write data in the following AHB data phase.
4. It asserts PSEL and presents the address and write data during the APB setup phase.
5. It asserts PENABLE to enter the APB access phase.
6. It waits for PREADY.
7. When the peripheral is ready, the transaction completes.

**AHB read transaction:**

1. The bridge accepts the selected AHB read address.
2. It generates the APB setup phase.
3. It asserts PENABLE for the access phase.
4. It waits until PREADY is asserted.
5. It captures PRDATA and returns the read data through HRDATA.

**Back-to-back transfers:**

The bridge supports accepting a subsequent valid AHB address when the current APB access completes, allowing pipelined AHB transfers without unnecessarily returning to the idle state.

**Error handling:**

When the peripheral asserts PSLVERR, the bridge generates the required two-cycle AHB ERROR response using HRESP and HREADYOUT.

## 4. GPIO Peripheral

The GPIO peripheral implements an 8-bit register bank.

### Register Map

The peripheral uses the following register addresses:

| Register | Address | Function |
|---|---:|---|
| DIR | 0x00 | GPIO direction control |
| OUT | 0x04 | GPIO output data |
| IN | 0x08 | GPIO input data |
| SET | 0x0C | Set selected output bits |
| CLEAR | 0x10 | Clear selected output bits |
| TOGGLE | 0x14 | Toggle selected output bits |

### Register Functionality

**DIR – Direction Register**

- A bit value of 1 configures the corresponding GPIO pin as an output.
- A bit value of 0 configures the corresponding GPIO pin as an input.
- Reset value: `0x00`.

**OUT – Output Register**

- Stores the output values for the GPIO pins.
- Reset value: `0x00`.

**IN – Input Register**

- Reads the external GPIO input values.
- Read-only register.

**SET – Set Register**

- Writing a 1 to a bit sets the corresponding OUT bit.
- Writing a 0 leaves the corresponding bit unchanged.

**CLEAR – Clear Register**

- Writing a 1 to a bit clears the corresponding OUT bit.
- Writing a 0 leaves the corresponding bit unchanged.

**TOGGLE – Toggle Register**

- Writing a 1 to a bit toggles the corresponding OUT bit.
- Writing a 0 leaves the corresponding bit unchanged.

SET, CLEAR, and TOGGLE are write-one command registers and read as zero.

### GPIO Output Enable

The GPIO output-enable signal is controlled by DIR.

A pin drives the corresponding OUT value only when its direction bit is configured as an output. Input-configured pins are not driven by the peripheral.

The upper 24 bits of register read data are zero because the GPIO peripheral is 8 bits wide.

## 5. Python GPIO Utility

File: `software/gpio_utility.py`

The Python utility converts user-defined GPIO configurations into a sequence of aligned 32-bit AHB transactions.

### Utility Workflow

```text
       User Configuration
                |
                v
       Python GPIO Utility
                |
                v
       Validate GPIO Values
       and Register Addresses
                |
                v
       Generate AHB Transactions
                |
                v
       Save Transaction File
                |
                v
 software/gpio_transactions.txt
                |
                v
       Verilog Testbench
                |
                v
       AHB-Lite Interface
```

The utility supports:

- GPIO direction configuration.
- Initial GPIO output configuration.
- GPIO input read operation.
- SET operation.
- CLEAR operation.
- Optional TOGGLE operation.
- 8-bit value validation.
- Word-aligned register address validation.

### Running the Utility

Generate the default transaction sequence:

```bash
python software/gpio_utility.py
```

Generate a sequence with a TOGGLE operation:

```bash
python software/gpio_utility.py --toggle 0x03
```

Additional configuration options can be supplied through the command-line arguments:

```bash
python software/gpio_utility.py --dir 0x0F --out 0x05 --set 0x02 --clear 0x01
```

The generated transactions are stored in:

`software/gpio_transactions.txt`

Example transaction file:

```text
1 00000000 0000000F
1 00000004 00000005
0 00000008 00000000
1 0000000C 00000002
1 00000010 00000001
```

Each line contains:

```text
Operation  Address  Write_Data
```

- `1` represents an AHB write.
- `0` represents an AHB read.
- Addresses and data are represented using hexadecimal values.

The software testbench reads this file and drives the corresponding AHB transactions into the design.

## 6. Verification Environment

The design is verified using five Verilog testbenches.

| Testbench | Verification |
|---|---|
| `tb_bridge.v` | AHB write, AHB read, and two-cycle AHB error response |
| `tb_gpio.v` | GPIO register operations, direction, input/output, SET, CLEAR, and TOGGLE |
| `tb_top.v` | Complete bridge and GPIO integration |
| `tb_pipeline.v` | Back-to-back AHB transfers and data-phase association |
| `tb_software.v` | Execution of Python-generated AHB transactions |

### Testbench Workflow

```text
       Verilog Testbench
               |
               v
        AHB-Lite Signals
               |
               v
        AHB-to-APB Bridge
               |
               v
        APB3 GPIO Peripheral
               |
               v
        Response Verification
               |
               v
        PASS / FAIL Checks
               |
               v
         VCD Waveform Dump
```

### Important Verification Scenarios

**1. Bridge Verification**

- AHB write transaction.
- AHB read transaction.
- Two-cycle AHB ERROR response.

**2. GPIO Verification**

- DIR and OUT register operations.
- GPIO input reading.
- Output-enable behavior.
- SET, CLEAR, and TOGGLE operations.
- Register reset and readback behavior.

**3. Top-Level Integration Verification**

The acceptance scenario checks:

- DIR = `0x0F`
- OUT = `0x05`
- External GPIO inputs = `0xA0`
- GPIO input readback = `0xA5`
- SET = `0x02`
- CLEAR = `0x01`
- Final OUT = `0x06`

It also verifies:

- Upper 24 read-data bits are zero.
- SET and CLEAR read as zero.
- Each successful write is counted exactly once.
- Invalid peripheral access generates a two-cycle AHB ERROR response.

**4. Pipelining Verification**

Back-to-back WRITE, WRITE, and READ transfers are tested to verify correct address and data association.

**5. Software Integration Verification**

The testbench reads the Python-generated transaction file and executes the transactions through the complete hardware design.

It verifies the number of transactions, write count, read data, GPIO direction, and final output value.

## 7. Simulation and Execution

### Tools Used

- Verilog HDL
- Icarus Verilog
- GTKWave
- Python 3
- MSYS2 UCRT64
- Visual Studio Code
- Git and GitHub

### Compile and Run Tests

Run the following commands from the project root directory.

**Bridge testbench**

```bash
iverilog -g2012 -s tb_bridge -o sim/bridge.vvp rtl/ahb_apb_bridge.v tb/tb_bridge.v
vvp sim/bridge.vvp
```

**GPIO testbench**

```bash
iverilog -g2012 -s tb_gpio -o sim/gpio.vvp rtl/gpio_peripheral.v tb/tb_gpio.v
vvp sim/gpio.vvp
```

**Top-level integration with three APB wait states**

```bash
iverilog -g2012 -s tb_top -Ptb_top.WAIT_CYCLES=3 -o sim/top3.vvp rtl/ahb_apb_bridge.v rtl/gpio_peripheral.v rtl/top.v tb/tb_top.v
vvp sim/top3.vvp
```

**Pipelining testbench with three APB wait states**

```bash
iverilog -g2012 -s tb_pipeline -Ptb_pipeline.WAIT_CYCLES=3 -o sim/pipeline3.vvp rtl/ahb_apb_bridge.v rtl/gpio_peripheral.v rtl/top.v tb/tb_pipeline.v
vvp sim/pipeline3.vvp
```

**Python-generated transaction verification**

First generate the transaction file:

```bash
python software/gpio_utility.py
```

Then compile and run the software testbench:

```bash
iverilog -g2012 -s tb_software -o sim/software.vvp rtl/ahb_apb_bridge.v rtl/gpio_peripheral.v rtl/top.v tb/tb_software.v
vvp sim/software.vvp
```

## 8. Simulation Results

The following verification scenarios have passed:

| Test | Result |
|---|---|
| AHB write | PASS |
| AHB read | PASS |
| Two-cycle AHB error response | PASS |
| GPIO register operations | PASS |
| GPIO input and output behavior | PASS |
| SET, CLEAR, and TOGGLE | PASS |
| Top-level integration | PASS |
| Invalid address error handling | PASS |
| Back-to-back AHB transfers | PASS |
| Zero APB wait-state testing | PASS |
| Three APB wait-state testing | PASS |
| Python-to-RTL transaction integration | PASS |
| Write-once transaction counting | PASS |

The software integration test was also verified with and without the optional TOGGLE operation.

## 9. GTKWave Waveform Analysis

Simulation waveforms are generated in VCD (Value Change Dump) format.

The following waveform files are available:

| Waveform | Purpose |
|---|---|
| `sim/bridge_wave.vcd` | AHB-to-APB bridge signal transitions |
| `sim/gpio.vcd` | GPIO register and pin behavior |
| `sim/pipeline_wave.vcd` | Back-to-back AHB transaction timing |

### Opening Waveforms

For example, open the bridge waveform using:

```bash
gtkwave sim/bridge_wave.vcd
```

Open the GPIO waveform:

```bash
gtkwave sim/gpio.vcd
```

Open the pipelining waveform:

```bash
gtkwave sim/pipeline_wave.vcd
```

### Signals to Observe

**Bridge waveform:**

- HADDR, HWRITE, HTRANS
- HWDATA, HRDATA
- HREADY, HREADYOUT, HRESP
- PADDR, PSEL, PENABLE
- PWRITE, PWDATA
- PREADY, PRDATA, PSLVERR
- Bridge state

Observe the transition from AHB address/data phases to APB setup and access phases. Verify that APB controls remain stable while waiting for PREADY.

**GPIO waveform:**

- DIR
- OUT
- IN
- SET
- CLEAR
- TOGGLE
- GPIO output
- GPIO output enable

Observe how writes to DIR and OUT affect the GPIO pins, and how SET, CLEAR, and TOGGLE modify the output register.

**Pipelining waveform:**

- AHB address and control signals
- AHB write data
- APB address and control signals
- Bridge state
- Read data and response signals

Observe how consecutive AHB transactions are accepted and how each write address is associated with its correct data phase.

### GTKWave Screenshots
### AHB-to-APB Bridge
![AHB to APB Bridge](bridge_wave.png)

### GPIO Peripheral
![GPIO Peripheral](gpio_wave.png)

### AHB Pipelining
![AHB Pipelining](pipeline_wave.png)

## 11. Key Features

- Single-clock AHB-Lite to APB3 bridge.
- FSM-based protocol conversion.
- Support for back-to-back AHB transfers.
- APB wait-state handling.
- Two-cycle AHB ERROR response.
- 8-bit GPIO peripheral.
- Programmable GPIO direction and output registers.
- SET, CLEAR, and TOGGLE operations.
- Python-based AHB transaction generation.
- Software-to-RTL integration verification.
- Zero and three APB wait-state verification.
- Functional simulation and GTKWave waveform analysis.

## 12. Future Improvements

- Extend verification to additional randomized AHB transactions.
- Add more extensive protocol assertions.
- Improve coverage of reset and error corner cases.
- Extend the GPIO peripheral with configurable interrupt support.

---

**Developed as part of RTL Rush 2026 – Problem 02: AHB-to-APB GPIO Controller.**
