; newstuff/help.asm
default rel
bits 64

global print_help_msg
extern GetStdHandle
extern WriteFile

section .rodata
help_text:
    db "StopNext (.sn) x86-64 Windows VM", 13, 10
    db 13, 10
    db "Usage:", 13, 10
    db "  stopnext.exe              Print ready status", 13, 10
    db "  stopnext.exe <file.sn>    Decode and execute .sn program", 13, 10
    db "  stopnext.exe read <file>  Print decoded payload without executing", 13, 10
    db "  stopnext.exe register     Associate .sn files with Windows Explorer", 13, 10
    db "  stopnext.exe help         Show this help message", 13, 10
    db 13, 10
    db "Encoding Rules:", 13, 10
    db "  - Single unbroken block of lowercase 'next' and 'stop' (no spaces).", 13, 10
    db "  - 'next' toggles bit state modulo 2 (0 -> 1 -> 0 -> 1).", 13, 10
    db "  - 'stop' emits current bit and resets state to 0.", 13, 10
    db "  - Byte mutation at index i: odd-byte invert -> ROL (i % 8) -> XOR prev.", 13, 10
    db 13, 10
    db "Inner VM (30,000-cell Brainfuck Tape + Recursive Inception):", 13, 10
    db "  > <   Move tape pointer right / left (wraps at 0 and 29999)", 13, 10
    db "  + -   Increment / decrement current cell byte", 13, 10
    db "  . ,   Output cell ASCII char / read 1 byte from stdin", 13, 10
    db "  [ ]   Loop while current cell != 0", 13, 10
help_text_len equ $ - help_text

section .bss
    help_written resd 1

section .text

print_help_msg:
    sub rsp, 40

    mov ecx, -11            ; STD_OUTPUT_HANDLE
    call GetStdHandle

    mov rcx, rax
    lea rdx, [help_text]
    mov r8d, help_text_len
    lea r9, [help_written]
    mov qword [rsp + 32], 0
    call WriteFile

    add rsp, 40
    ret
