; StopNext (.sn) - Main Entry Point, CLI Parser & Windows File I/O
default rel

extern GetCommandLineA
extern GetStdHandle
extern CreateFileA
extern ReadFile
extern WriteFile
extern ExitProcess
extern GetConsoleProcessList

extern decode_sn
extern run_vm
extern register_sn_ext
extern check_next_layer
extern print_decode_count
extern print_help_msg

global print_err_syn
global print_err_vm
global exit_ok
global exec_mode

section .bss
    global in_buf
    global code_buf
    global out_buf
    global bytes_io

    in_buf      resb 4194304    ; 4MB raw .sn input (supports multi-layer nesting)
    code_buf    resb 1048576    ; 1MB decoded source code
    out_buf     resb 1048576    ; 1MB stdout buffer
    bytes_io    resd 1
    decode_cnt  resd 1
    proc_list   resd 4
    dummy_in    resb 16
    file_path   resb 260
    read_mode   resb 1          ; 1 = 'read' mode, 0 = execute mode
    exec_mode   resb 1          ; 1 = 'execute' mode (no raw-text fallback)

section .data
    ready_msg   db "ready", 13, 10
    ready_len   equ $ - ready_msg

    pause_msg   db 13, 10, "Press Enter to exit...", 13, 10
    pause_len   equ $ - pause_msg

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
    jz print_ready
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
    jz print_ready
    cmp al, ' '
    je .ws1
    cmp al, 9
    je .ws1
    dec rsi

    ; Check for "help" subcommand
    cmp dword [rsi], 0x706C6568 ; "help"
    jne .chk_reg_cmd
    mov al, [rsi + 4]
    test al, al
    jz .do_help
    cmp al, ' '
    je .do_help
    cmp al, 9
    jne .chk_reg_cmd
.do_help:
    call print_help_msg
    jmp exit_ok

.chk_reg_cmd:
    ; Check for "register" subcommand
    cmp dword [rsi], 0x69676572 ; "regi"
    jne .chk_exec_cmd
    cmp dword [rsi + 4], 0x72657473 ; "ster"
    jne .chk_exec_cmd
    call register_sn_ext
    jmp exit_ok

.chk_exec_cmd:
    ; Check for "execute " subcommand
    cmp dword [rsi], 0x63657865 ; "exec"
    jne .chk_read_cmd
    cmp dword [rsi + 3], 0x20657475 ; "ute "
    je .set_exec_mode
    cmp dword [rsi + 3], 0x09657475 ; "ute\t"
    jne .chk_read_cmd

.set_exec_mode:
    mov byte [exec_mode], 1
    add rsi, 7
.ws_exec:
    lodsb
    test al, al
    jz file_error
    cmp al, ' '
    je .ws_exec
    cmp al, 9
    je .ws_exec
    dec rsi
    jmp .parse_filename

.chk_read_cmd:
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
    mov r8d, 4194304
    lea r9, [bytes_io]
    mov qword [rsp + 32], 0
    call ReadFile

    mov ecx, [bytes_io]
    test ecx, ecx
    jle exit_ok

    mov dword [decode_cnt], 0

.decode_and_run_loop:
    inc dword [decode_cnt]

    ; Decode in_buf (ecx bytes) -> code_buf
    call decode_sn
    mov r14, rax

    ; If 'read' mode, print decoded code_buf and exit
    cmp byte [read_mode], 1
    jne .execute_code

    mov ecx, -11
    call GetStdHandle
    mov rcx, rax
    lea rdx, [code_buf]
    mov r8d, r14d
    lea r9, [bytes_io]
    mov qword [rsp + 32], 0
    call WriteFile
    jmp exit_ok

.execute_code:
    call run_vm
    mov r14, rax                ; Save output byte length

    ; Check if out_buf contains another valid .sn program
    call check_next_layer
    test rax, rax
    jz .print_final_output

    ; Output WAS valid .sn code -> decode & run the next layer!
    mov ecx, eax
    jmp .decode_and_run_loop

.print_final_output:
    test r14, r14
    jz .report_decodes

    mov ecx, -11
    call GetStdHandle
    mov rcx, rax
    lea rdx, [out_buf]
    mov r8d, r14d
    lea r9, [bytes_io]
    mov qword [rsp + 32], 0
    call WriteFile

.report_decodes:
    mov ecx, [decode_cnt]
    call print_decode_count

.chk_double_click:
    lea rcx, [proc_list]
    mov edx, 4
    call GetConsoleProcessList
    cmp eax, 1
    jne exit_ok

    mov ecx, -11
    call GetStdHandle
    mov rcx, rax
    lea rdx, [pause_msg]
    mov r8d, pause_len
    lea r9, [bytes_io]
    mov qword [rsp + 32], 0
    call ReadFile
    jmp exit_ok

print_ready:
    mov ecx, -11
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
    mov ecx, -12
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
