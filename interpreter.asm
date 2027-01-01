; StopNext (.sn) Esolang Interpreter - Pure x86-64 Linux Assembly (NASM)
; Strict single-block mode: NO spaces or tabs allowed!
; Usage: ./stopnext program.sn   (or pipe code via stdin)

section .bss
    in_buf  resb 65536          ; 64KB buffer for .sn source code
    out_buf resb 8192           ; 8KB buffer for decoded ASCII output

section .data
    err_syn  db "Syntax Error: Strict single block of 'next' and 'stop' required (no spaces)!", 10
    err_slen equ $ - err_syn

    err_file db "File Error: Could not open .sn file!", 10
    err_flen equ $ - err_file

section .text
    global _start

_start:
    pop rcx                     ; rcx = argc
    cmp rcx, 2
    jl .use_stdin

    ; Open the .sn file passed in argv[1]
    pop rax                     ; skip argv[0]
    pop rdi                     ; rdi = argv[1]
    mov eax, 2                  ; sys_open
    xor esi, esi                ; O_RDONLY
    xor edx, edx
    syscall

    test rax, rax
    js .file_error
    mov rdi, rax
    jmp .read_source

.use_stdin:
    xor edi, edi                ; fd 0 = stdin

.read_source:
    xor eax, eax                ; sys_read
    mov rsi, in_buf
    mov edx, 65536
    syscall

    test rax, rax
    jle .exit

    ; Strip trailing newline (\n = 10 or \r = 13) at EOF if present
.strip_eof:
    test rax, rax
    jz .start_parse
    mov cl, [in_buf + rax - 1]
    cmp cl, 10
    je .dec_len
    cmp cl, 13
    je .dec_len
    jmp .start_parse
.dec_len:
    dec rax
    jmp .strip_eof

.start_parse:
    mov r12, rax                ; r12 = exact code length
    xor r13, r13                ; r13 = input index
    xor r14, r14                ; r14 = output byte index
    xor bl, bl                  ; bl  = current Base-2 state (0 or 1)
    xor cl, cl                  ; cl  = bit counter (0 to 7)
    xor dl, dl                  ; dl  = current ASCII byte accumulator

.parse_loop:
    cmp r13, r12
    jge .flush_output

    ; Ensure at least 4 bytes remain (no spaces or mid-file newlines allowed)
    mov rax, r12
    sub rax, r13
    cmp rax, 4
    jl .syntax_error

    ; Load 4 bytes at once into eax
    mov eax, dword [in_buf + r13]

    ; "next" -> 0x7478656E
    cmp eax, 0x7478656E
    je .cmd_next

    ; "stop" -> 0x706F7473
    cmp eax, 0x706F7473
    je .cmd_stop

    jmp .syntax_error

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

    cmp cl, 8
    jl .parse_loop

    mov [out_buf + r14], dl
    inc r14
    xor cl, cl
    xor dl, dl
    jmp .parse_loop

.flush_output:
    mov eax, 1                  ; sys_write
    mov edi, 1                  ; stdout
    mov rsi, out_buf
    mov rdx, r14
    syscall
    jmp .exit

.file_error:
    mov eax, 1
    mov edi, 2                  ; stderr
    mov rsi, err_file
    mov rdx, err_flen
    syscall
    jmp .exit_err

.syntax_error:
    mov eax, 1
    mov edi, 2                  ; stderr
    mov rsi, err_syn
    mov rdx, err_slen
    syscall

.exit_err:
    mov eax, 60                 ; sys_exit
    mov edi, 1
    syscall

.exit:
    mov eax, 60
    xor edi, edi
    syscall
