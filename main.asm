; StopNext (.sn) - Main Entry Point, CLI Parser & Windows File I/O
default rel

extern GetCommandLineA
extern GetStdHandle
extern CreateFileA
extern ReadFile
extern WriteFile
extern ExitProcess

extern decode_sn
extern run_vm

global print_err_syn
global print_err_vm
global exit_ok

section .bss
    global in_buf
    global code_buf
    global out_buf
    global bytes_io

    in_buf      resb 65536      ; 64KB raw .sn input
    code_buf    resb 16384      ; 16KB decoded source code
    out_buf     resb 16384      ; 16KB stdout buffer
    bytes_io    resd 1
    file_path   resb 260
    read_mode   resb 1          ; 1 = 'read' mode, 0 = execute mode

section .data
    ready_msg   db "ready", 13, 10
    ready_len   equ $ - ready_msg

    err_syn     db "Syntax Error: Strict single block of 'next' and 'stop' required!", 13, 10
    err_slen    equ $ - err_syn

    err_file    db "File Error: Could not open .sn file!", 13, 10
    err_flen    equ $ - err_file

    err_vm      db "Runtime Error: Invalid statement in decoded code!", 13, 10
    err_vlen    equ $ - err_vm

section .text
    global main

main:
    sub rsp, 56                 ; Shadow space + 16-byte stack alignment

    call GetCommandLineA
    mov rsi, rax

    ; Skip argv[0]
    cmp byte [rsi], '"'
    je .skip_q0
.skip_u0:
    lodsb
    test al, al
    jz print_ready              ; No arguments passed -> print "ready"
    cmp al, ' '
    jne .skip_u0
    jmp .ws1
.skip_q0:
    inc rsi
.find_q0:
    lodsb
    test al, al
    jz print_ready
    cmp al, '"'
    jne .find_q0

.ws1:
    lodsb
    test al, al
    jz print_ready              ; Only trailing spaces after exe -> print "ready"
    cmp al, ' '
    je .ws1
    cmp al, 9
    je .ws1
    dec rsi

    ; Check for "read " subcommand
    cmp dword [rsi], 0x64616572 ; "read"
    jne .parse_filename
    mov al, [rsi + 4]
    cmp al, ' '
    je .set_read_mode
    cmp al, 9
    jne .parse_filename

.set_read_mode:
    mov byte [read_mode], 1
    add rsi, 4
.ws2:
    lodsb
    test al, al
    jz file_error
    cmp al, ' '
    je .ws2
    cmp al, 9
    je .ws2
    dec rsi

.parse_filename:
    lea rdi, [file_path]
    cmp byte [rsi], '"'
    sete bl
    je .skip_fq
    jmp .copy_fn
.skip_fq:
    inc rsi
.copy_fn:
    lodsb
    test al, al
    jz .done_fn
    test bl, bl
    jnz .chk_fq
    cmp al, ' '
    je .done_fn
    jmp .put_fn
.chk_fq:
    cmp al, '"'
    je .done_fn
.put_fn:
    stosb
    jmp .copy_fn
.done_fn:
    mov byte [rdi], 0

    ; Open .sn file
    lea rcx, [file_path]
    mov edx, 0x80000000         ; GENERIC_READ
    mov r8d, 1                  ; FILE_SHARE_READ
    xor r9d, r9d
    mov qword [rsp + 32], 3     ; OPEN_EXISTING
    mov qword [rsp + 40], 128   ; FILE_ATTRIBUTE_NORMAL
    mov qword [rsp + 48], 0
    call CreateFileA

    cmp rax, -1
    je file_error
    mov rbx, rax

    ; Read .sn file into in_buf
    mov rcx, rbx
    lea rdx, [in_buf]
    mov r8d, 65536
    lea r9, [bytes_io]
    mov qword [rsp + 32], 0
    call ReadFile

    mov ecx, [bytes_io]
    test ecx, ecx
    jle exit_ok

    ; Decode in_buf -> code_buf (returns decoded byte length in rax)
    call decode_sn
    mov r14, rax

    ; If 'read' mode, print decoded code_buf and exit
    cmp byte [read_mode], 1
    jne .execute_code

    mov ecx, -11                ; STD_OUTPUT_HANDLE
    call GetStdHandle
    mov rcx, rax
    lea rdx, [code_buf]
    mov r8d, r14d
    lea r9, [bytes_io]
    mov qword [rsp + 32], 0
    call WriteFile
    jmp exit_ok

.execute_code:
    call run_vm                 ; Executes code_buf -> writes to out_buf, returns length in rax
    test rax, rax
    jz exit_ok

    mov r14, rax
    mov ecx, -11                ; STD_OUTPUT_HANDLE
    call GetStdHandle
    mov rcx, rax
    lea rdx, [out_buf]
    mov r8d, r14d
    lea r9, [bytes_io]
    mov qword [rsp + 32], 0
    call WriteFile
    jmp exit_ok

print_ready:
    mov ecx, -11                ; STD_OUTPUT_HANDLE
    call GetStdHandle
    mov rcx, rax
    lea rdx, [ready_msg]
    mov r8d, ready_len
    lea r9, [bytes_io]
    mov qword [rsp + 32], 0
    call WriteFile
    jmp exit_ok

file_error:
    lea rdx, [err_file]
    mov r8d, err_flen
    jmp write_stderr

print_err_syn:
    lea rdx, [err_syn]
    mov r8d, err_slen
    jmp write_stderr

print_err_vm:
    lea rdx, [err_vm]
    mov r8d, err_vlen

write_stderr:
    sub rsp, 40
    push rdx
    push r8
    mov ecx, -12                ; STD_ERROR_HANDLE
    call GetStdHandle
    pop r8
    pop rdx
    mov rcx, rax
    lea r9, [bytes_io]
    mov qword [rsp + 32], 0
    call WriteFile
    mov ecx, 1
    call ExitProcess

exit_ok:
    xor ecx, ecx
    call ExitProcess
