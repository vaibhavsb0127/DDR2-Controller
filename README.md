# DDR2 Controller

A simplified behavioral DDR2 Controller design and verification project developed using Verilog and SystemVerilog.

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
