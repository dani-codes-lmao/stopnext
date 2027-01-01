; StopNext (.sn) Esolang Interpreter - Pure x86-64 Linux Assembly (NASM)
; Usage: ./stopnext program.sn   (or pipe code via stdin)

section .bss
    in_buf  resb 65536          ; 64KB buffer for .sn source code
    out_buf resb 8192           ; 8KB buffer for decoded ASCII output

section .data
    err_syn  db "Syntax Error: Only 'next' and 'stop' allowed!", 10
    err_slen equ $ - err_syn

    err_file db "File Error: Could not open .sn file!", 10
    err_flen equ $ - err_file

section .text
    global _start

_start:
    ; Check argc (top of stack)
    pop rcx                     ; rcx = argc
    cmp rcx, 2
    jl .use_stdin               ; If no file passed, read from stdin (fd 0)

    ; Open the .sn file passed in argv[1]
    pop rax                     ; skip argv[0] (program name)
    pop rdi                     ; rdi = argv[1] (filename pointer)
    mov eax, 2                  ; syscall 2 = sys_open
    xor esi, esi                ; flags = 0 (O_RDONLY)
    xor edx, edx                ; mode = 0
    syscall

    test rax, rax
    js .file_error              ; If fd < 0, file failed to open
    mov rdi, rax                ; Move opened file descriptor into rdi
    jmp .read_source

.use_stdin:
    xor edi, edi                ; fd 0 = stdin

.read_source:
    ; sys_read(fd, in_buf, 65536)
    xor eax, eax                ; syscall 0 = sys_read
    mov rsi, in_buf
    mov edx, 65536
    syscall

    test rax, rax
    jle .exit                   ; EOF or empty input

    mov r12, rax                ; r12 = total bytes read
    xor r13, r13                ; r13 = input index
    xor r14, r14                ; r14 = output byte index
    xor bl, bl                  ; bl  = current Base-2 state (0 or 1)
    xor cl, cl                  ; cl  = bit counter (0 to 7)
    xor dl, dl                  ; dl  = current ASCII byte accumulator

.parse_loop:
    cmp r13, r12
    jge .flush_output

    mov al, [in_buf + r13]

    ; Skip whitespace (space=32, newline=10, carriage return=13, tab=9)
    cmp al, 32
    je .skip_char
    cmp al, 10
    je .skip_char
    cmp al, 13
    je .skip_char
    cmp al, 9
    je .skip_char

    ; Ensure at least 4 bytes remain for "next" or "stop"
    mov rax, r12
    sub rax, r13
    cmp rax, 4
    jl .syntax_error

    ; Load 4 bytes at once into eax (little-endian)
    mov eax, dword [in_buf + r13]

    ; "next" -> 0x7478656E
    cmp eax, 0x7478656E
    je .cmd_next

    ; "stop" -> 0x706F7473
    cmp eax, 0x706F7473
    je .cmd_stop

    jmp .syntax_error

.skip_char:
    inc r13
    jmp .parse_loop

.cmd_next:
    mov bl, 1                   ; Base-2 increment capped at 1
    add r13, 4
    jmp .parse_loop

.cmd_stop:
    shl dl, 1                   ; Shift byte accumulator left
    or dl, bl                   ; Append current state bit (0 or 1)
    xor bl, bl                  ; Reset Base-2 state to 0

    add r13, 4
    inc cl

    cmp cl, 8                   ; Wait until 8 bits form a full ASCII byte
    jl .parse_loop

    mov [out_buf + r14], dl
    inc r14
    xor cl, cl
    xor dl, dl
    jmp .parse_loop

.flush_output:
    ; sys_write(1, out_buf, r14)
    mov eax, 1
    mov edi, 1
    mov rsi, out_buf
    mov rdx, r14
    syscall
    jmp .exit

.file_error:
    mov eax, 1
    mov edi, 2
    mov rsi, err_file
    mov rdx, err_flen
    syscall
    jmp .exit_err

.syntax_error:
    mov eax, 1
    mov edi, 2
    mov rsi, err_syn
    mov rdx, err_slen
    syscall

.exit_err:
    mov eax, 60
    mov edi, 1
    syscall

.exit:
    mov eax, 60
    xor edi, edi
    syscall
