; StopNext (.sn) Esolang Interpreter - Pure x86-64 Windows Assembly (NASM)
; Strict single-block mode: NO spaces or tabs allowed!
; Usage: stopnext.exe program.sn   (or pipe via cmd)

default rel

extern GetCommandLineA
extern GetStdHandle
extern CreateFileA
extern ReadFile
extern WriteFile
extern ExitProcess

section .bss
    in_buf     resb 65536       ; 64KB buffer for .sn source code
    out_buf    resb 8192        ; 8KB buffer for decoded ASCII output
    bytes_io   resd 1           ; Bytes read/written counter
    file_path  resb 260         ; MAX_PATH buffer for filename

section .data
    err_syn    db "Syntax Error: Strict single block of 'next' and 'stop' required (no spaces)!", 13, 10
    err_slen   equ $ - err_syn

    err_file   db "File Error: Could not open .sn file!", 13, 10
    err_flen   equ $ - err_file

section .text
    global main

main:
    sub rsp, 56                 ; Shadow space (32 bytes) + stack args + 16-byte alignment

    ; Get full command line string to check if a .sn file argument was passed
    call GetCommandLineA
    mov rsi, rax

    ; Skip argv[0] (handle quoted or unquoted executable path)
    cmp byte [rsi], '"'
    je .skip_quoted_exe
.skip_unquoted_exe:
    lodsb
    test al, al
    jz .use_stdin
    cmp al, ' '
    jne .skip_unquoted_exe
    jmp .skip_spaces

.skip_quoted_exe:
    inc rsi
.find_closing_quote:
    lodsb
    test al, al
    jz .use_stdin
    cmp al, '"'
    jne .find_closing_quote

.skip_spaces:
    lodsb
    test al, al
    jz .use_stdin
    cmp al, ' '
    je .skip_spaces
    cmp al, 9
    je .skip_spaces

    ; Copy filename argument into file_path buffer
    dec rsi
    lea rdi, [file_path]
    cmp byte [rsi], '"'
    sete bl                     ; bl = 1 if filename is quoted
    je .skip_arg_quote
    jmp .copy_char
.skip_arg_quote:
    inc rsi
.copy_char:
    lodsb
    test al, al
    jz .done_copy
    test bl, bl
    jnz .check_quote_end
    cmp al, ' '
    je .done_copy
    jmp .store_char
.check_quote_end:
    cmp al, '"'
    je .done_copy
.store_char:
    stosb
    jmp .copy_char
.done_copy:
    mov byte [rdi], 0

    ; CreateFileA(file_path, GENERIC_READ, FILE_SHARE_READ, NULL, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, NULL)
    lea rcx, [file_path]
    mov edx, 0x80000000         ; GENERIC_READ
    mov r8d, 1                  ; FILE_SHARE_READ
    xor r9d, r9d                ; lpSecurityAttributes = NULL
    mov qword [rsp + 32], 3     ; OPEN_EXISTING
    mov qword [rsp + 40], 128   ; FILE_ATTRIBUTE_NORMAL
    mov qword [rsp + 48], 0     ; hTemplateFile = NULL
    call CreateFileA

    cmp rax, -1                 ; INVALID_HANDLE_VALUE
    je .file_error
    mov rbx, rax                ; Save file handle in rbx
    jmp .read_input

.use_stdin:
    mov ecx, -10                ; STD_INPUT_HANDLE
    call GetStdHandle
    mov rbx, rax

.read_input:
    ; ReadFile(handle, in_buf, 65536, &bytes_io, NULL)
    mov rcx, rbx
    lea rdx, [in_buf]
    mov r8d, 65536
    lea r9, [bytes_io]
    mov qword [rsp + 32], 0
    call ReadFile

    mov eax, [bytes_io]
    test eax, eax
    jle .exit_ok

    ; Strip trailing \r or \n at EOF
.strip_eof:
    test eax, eax
    jz .start_parse
    lea rcx, [in_buf]
    mov cl, [rcx + rax - 1]
    cmp cl, 10
    je .dec_len
    cmp cl, 13
    je .dec_len
    jmp .start_parse
.dec_len:
    dec eax
    jmp .strip_eof

.start_parse:
    mov r12d, eax               ; r12 = exact code length
    xor r13, r13                ; r13 = input index
    xor r14, r14                ; r14 = output byte index
    xor bl, bl                  ; bl  = current Base-2 state (0 or 1)
    xor cl, cl                  ; cl  = bit counter (0 to 7)
    xor dl, dl                  ; dl  = current ASCII byte accumulator
    lea rsi, [in_buf]
    lea rdi, [out_buf]

.parse_loop:
    cmp r13, r12
    jge .flush_output

    mov rax, r12
    sub rax, r13
    cmp rax, 4
    jl .syntax_error

    mov eax, dword [rsi + r13]

    ; "next" -> 0x7478656E
    cmp eax, 0x7478656E
    je .cmd_next

    ; "stop" -> 0x706F7473
    cmp eax, 0x706F7473
    je .cmd_stop

    jmp .syntax_error

.cmd_next:
    mov bl, 1
    add r13, 4
    jmp .parse_loop

.cmd_stop:
    shl dl, 1
    or dl, bl
    xor bl, bl

    add r13, 4
    inc cl

    cmp cl, 8
    jl .parse_loop

    mov [rdi + r14], dl
    inc r14
    xor cl, cl
    xor dl, dl
    jmp .parse_loop

.flush_output:
    test r14, r14
    jz .exit_ok

    mov ecx, -11                ; STD_OUTPUT_HANDLE
    call GetStdHandle

    mov rcx, rax
    lea rdx, [out_buf]
    mov r8d, r14d
    lea r9, [bytes_io]
    mov qword [rsp + 32], 0
    call WriteFile
    jmp .exit_ok

.file_error:
    mov ecx, -12                ; STD_ERROR_HANDLE
    call GetStdHandle

    mov rcx, rax
    lea rdx, [err_file]
    mov r8d, err_flen
    lea r9, [bytes_io]
    mov qword [rsp + 32], 0
    call WriteFile
    jmp .exit_err

.syntax_error:
    mov ecx, -12                ; STD_ERROR_HANDLE
    call GetStdHandle

    mov rcx, rax
    lea rdx, [err_syn]
    mov r8d, err_slen
    lea r9, [bytes_io]
    mov qword [rsp + 32], 0
    call WriteFile

.exit_err:
    mov ecx, 1
    call ExitProcess

.exit_ok:
    xor ecx, ecx
    call ExitProcess
