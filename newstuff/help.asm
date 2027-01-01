; StopNext (.sn) - CLI Help Command (newstuff/help.asm)
default rel

extern bytes_io
extern GetStdHandle
extern WriteFile

global print_help_msg

section .data
    help_text   db "StopNext (.sn) - Pure x86-64 Windows Assembly Interpreter", 13, 10
                db 13, 10
                db "Usage:", 13, 10
                db "  stopnext.exe                  Check if executable is ready", 13, 10
                db "  stopnext.exe help             Show this help message", 13, 10
                db "  stopnext.exe <file.sn>        Decode and execute a .sn program", 13, 10
                db "  stopnext.exe read <file.sn>   Print decoded code without running it", 13, 10
                db "  stopnext.exe register         Associate .sn files with Windows Explorer", 13, 10
                db 13, 10
                db "Supported Decoded Syntax:", 13, 10
                db "  - print(...) / print(f'...')  Output text, numbers, and variables", 13, 10
                db "  - input('prompt')             Read text or numbers (int / float / Decimal)", 13, 10
                db "  - if / elif / else, while     Control flow (: indentation or { } braces)", 13, 10
                db "  - random.randint(a, b)        Inclusive random integers (also rand(max))", 13, 10
                db "  - wait(100(ms)) / wait(1(s))  Flush output and pause execution", 13, 10
                db "  - Multi-layer .sn             Automatically peels nested .sn encodings", 13, 10
    help_len    equ $ - help_text

section .text

print_help_msg:
    sub rsp, 40                 ; 32 shadow + 8 alignment

    mov ecx, -11                ; STD_OUTPUT_HANDLE
    call GetStdHandle
    mov rcx, rax
    lea rdx, [help_text]
    mov r8d, help_len
    lea r9, [bytes_io]
    mov qword [rsp + 32], 0
    call WriteFile

    add rsp, 40
    ret
