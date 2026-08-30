# DDR2 Controller

A simplified behavioral DDR2 controller design and verification project developed using Verilog and SystemVerilog.

## Project Overview

This project implements a simplified DDR2 controller along with a behavioral DDR2 device model and a SystemVerilog testbench for functional verification.

The controller handles basic initialization, read, and write operations between the user command interface and the DDR2 memory interface.

## Project Structure

```text
DDR2-Controller/
│
├── rtl/
│   └── ddr2_controller.sv
│
├── model/
│   └── ddr2_device_model.v
│
├── tb/
│   └── ddr2_tb.sv
│
└── README.md
```

## Files

### DDR2 Controller

`rtl/ddr2_controller.sv`

Implements the simplified DDR2 controller logic.

### DDR2 Device Model

`model/ddr2_device_model.v`

A behavioral model used to simulate DDR2 memory operations.

### Testbench

`tb/ddr2_tb.sv`

Verifies controller functionality by performing write and read operations and checking the returned data.

## Verification

The testbench performs:

- DDR2 initialization
- Write operations
- Read operations
- Burst data verification
- Data comparison and error reporting

## Simulation

The design was simulated using EDA Playground with QuestaSim.

## Author

**Vaibhav S B**

VLSI and Digital Design Enthusiast
