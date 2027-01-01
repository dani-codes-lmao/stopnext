# StopNext (.sn)

A really hard (supposed to be) programming language where all source code must be written as a single, unbroken wall of next and stop tokens—powered by a custom virtual machine written in pure x86-64 Windows Assembly (NASM).

## How StopNext Works

StopNext uses a Base-2 state accumulator (0 or 1, starting at 0) with zero whitespace allowed inside your .sn file:

- next: Advances the state (0 -> 1), capped at 1 (the maximum digit in Base-2).
- stop: Outputs the current bit (0 or 1) and resets the state back to 0.

This means every bit is encoded as:
- 0 -> stop
- 1 -> nextstop

Every 8 bits form one ASCII character. At runtime, stopnext.exe decodes your unbroken next/stop block into source instructions and executes them directly inside its built-in x86-64 assembly VM.

### Example: Encoding "H"

"H" in 8-bit ASCII binary is 01001000:
stopnextstopstopstopnextstopstopstop

(Any space, tab, or mid-file newline triggers an immediate syntax error.)

## Quick Start (Windows)

### 1. Download stopnext.exe
1. Go to the Actions tab in this repository and open the latest green workflow run.
2. Download the stopnext-windows-x64 artifact and extract stopnext.exe to a folder (e.g., C:\StopNext\stopnext.exe).

### 2. Verify Installation
Run stopnext.exe with no arguments in cmd:
stopnext.exe

If everything is working, it prints:
ready

### 3. Associate .sn Files with Windows (Optional)
Run this once to register .sn files in Windows Explorer (no Administrator rights required):
stopnext.exe register

You can now double-click any .sn file in File Explorer to execute it automatically.

## CLI Commands

- stopnext.exe : Prints ready to verify the executable works.
- stopnext.exe <file.sn> : Decodes the .sn file and executes the program in the VM.
- stopnext.exe read <file.sn> : Decodes the .sn file and prints the underlying source code without running it.
- stopnext.exe register : Registers .sn files in Windows (HKCU\Software\Classes) to open with stopnext.exe.

## Language Features (Decoded Layer)

Once decoded from next/stop binary, the StopNext VM supports Python-style syntax and control flow:

- Output and f-Strings: print("Hello!"), print(f"Total: {total}")
- User Input: name = input("What is your name? ")
- Numbers and Casting: int(...), float(...), Decimal(...) (with from decimal import Decimal support)
- Math and Comparisons: +, -, *, /, ==, !=, <, >, <=, >=
- Control Flow: if / elif / else and while loops (supports both Python : indentation and { } braces)
- Random Numbers: random.randint(1, 10) (with import random) and rand(10)
- Real-Time Delays: wait(500(ms)) and wait(1(s)) (flushes output live before pausing)
- Comments: # Single-line comments

## Architecture

StopNext is built with zero external runtime dependencies using NASM (x86-64) and MinGW-w64:

- main.asm : Windows CLI parser, file I/O, and Explorer double-click handler
- decoder.asm : Strict single-block Base-2 (next/stop) decoder
- vm.asm : Core VM loop, assignments, imports, and wait()
- vm_flow.asm : if / elif / else and while control flow
- vm_block.asm : Indentation tracker and block scanners
- vm_vars.asm : Symbol table for variables (strings and floats)
- vm_print.asm : print(), f-string interpolation, and input prompts
- vm_expr.asm : SSE2 floating-point math, int/float/Decimal, and RNG calls
- vm_io.asm : Console I/O, high-precision decimal formatting, and LCG PRNG
- newstuff/win_assoc.asm : Windows Registry .sn file association registrar
- .github/workflows/build.yml : Automated CI build and verification pipeline

## Building from Source

Every push to main automatically builds and verifies stopnext.exe via GitHub Actions. To build locally on Windows with NASM and GCC (MinGW-w64):

New-Item -ItemType Directory -Force -Path build | Out-Null
$asmFiles = @(Get-ChildItem -Filter *.asm) + @(Get-ChildItem -Path "newstuff" -Filter *.asm)
$objFiles = foreach ($f in $asmFiles) { $obj = "build\$($f.BaseName).obj"; nasm -f win64 $f.FullName -o $obj; $obj }
gcc $objFiles -o stopnext.exe -s
