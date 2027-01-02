; newstuff/hard_vm.asm
default rel
bits 64

global run_hard_vm
extern code_buf
extern out_buf
extern print_err_vm
extern GetStdHandle
extern ReadFile
extern WriteFile

section .bss
    bf_tape     resb 30000
    bf_io_byte  resb 4
    bf_io_done  resd 1

section .text

; Reads null-terminated decoded code from code_buf
; Writes output to out_buf
; returns rax = output byte length
run_hard_vm:
    push rbx
    push rsi
    push rdi
    push r12
    push r13
    push r14
    push r15
    sub rsp, 40

    lea r12, [code_buf]
    lea r13, [out_buf]
    xor r14, r14            ; out_len = 0

    ; Zero the 30,000-byte tape
    lea rdi, [bf_tape]
    xor eax, eax
    mov ecx, 30000 / 8
    rep stosq

    ; Scan for Brainfuck ops & verify balanced '[' / ']'
    mov rsi, r12
    xor ebx, ebx            ; has_ops flag
    xor ecx, ecx            ; bracket depth
.scan_ops:
    mov al, [rsi]
    test al, al
    jz .scan_done
    cmp al, '>'
    je .mark_op
    cmp al, '<'
    je .mark_op
    cmp al, '+'
    je .mark_op
    cmp al, '-'
    je .mark_op
    cmp al, '.'
    je .mark_op
    cmp al, ','
    je .mark_op
    cmp al, '['
    je .open_brk
    cmp al, ']'
    je .close_brk
    inc rsi
    jmp .scan_ops

.open_brk:
    mov ebx, 1
    inc ecx
    inc rsi
    jmp .scan_ops

.close_brk:
    mov ebx, 1
    dec ecx
    js .vm_syntax_err       ; Unmatched ']'
    inc rsi
    jmp .scan_ops

.mark_op:
    mov ebx, 1
    inc rsi
    jmp .scan_ops

.scan_done:
    test ecx, ecx
    jnz .vm_syntax_err      ; Unclosed '['
    test ebx, ebx
    jz .raw_fallback

    ; Execute Brainfuck tape VM
    mov rsi, r12            ; IP
    xor ebx, ebx            ; Tape pointer (0..29999)

.vm_step:
    mov al, [rsi]
    test al, al
    jz .vm_done

    cmp al, '>'
    je .op_right
    cmp al, '<'
    je .op_left
    cmp al, '+'
    je .op_inc
    cmp al, '-'
    je .op_dec
    cmp al, '.'
    je .op_out
    cmp al, ','
    je .op_in
    cmp al, '['
    je .op_jz
    cmp al, ']'
    je .op_jnz

.next_ip:
    inc rsi
    jmp .vm_step

.op_right:
    inc ebx
    cmp ebx, 30000
    jl .next_ip
    xor ebx, ebx
    jmp .next_ip

.op_left:
    dec ebx
    jns .next_ip
    mov ebx, 29999
    jmp .next_ip

.op_inc:
    lea rdi, [bf_tape]
    inc byte [rdi + rbx]
    jmp .next_ip

.op_dec:
    lea rdi, [bf_tape]
    dec byte [rdi + rbx]
    jmp .next_ip

.op_out:
    cmp r14, 1048575        ; Guard 1MB out_buf
    jae .next_ip
    lea rdi, [bf_tape]
    mov al, [rdi + rbx]
    mov [r13 + r14], al
    inc r14
    jmp .next_ip

.op_in:
    ; Flush buffered output immediately before reading stdin
    test r14, r14
    jz .do_read
    mov ecx, -11
    call GetStdHandle
    mov rcx, rax
    mov rdx, r13
    mov r8d, r14d
    lea r9, [bf_io_done]
    mov qword [rsp + 32], 0
    call WriteFile
    xor r14, r14

.do_read:
    mov ecx, -10            ; STD_INPUT_HANDLE
    call GetStdHandle
    mov rcx, rax
    lea rdx, [bf_io_byte]
    mov r8d, 1
    lea r9, [bf_io_done]
    mov qword [rsp + 32], 0
    call ReadFile

    lea rdi, [bf_tape]
    cmp dword [bf_io_done], 0
    je .eof_input
    mov al, [bf_io_byte]
    mov [rdi + rbx], al
    jmp .next_ip
.eof_input:
    mov byte [rdi + rbx], 0
    jmp .next_ip

.op_jz:
    lea rdi, [bf_tape]
    cmp byte [rdi + rbx], 0
    jne .next_ip
    mov ecx, 1
.seek_close:
    inc rsi
    mov al, [rsi]
    cmp al, '['
    jne .not_open
    inc ecx
    jmp .seek_close
.not_open:
    cmp al, ']'
    jne .seek_close
    dec ecx
    jnz .seek_close
    jmp .next_ip

.op_jnz:
    lea rdi, [bf_tape]
    cmp byte [rdi + rbx], 0
    je .next_ip
    mov ecx, 1
.seek_open:
    dec rsi
    mov al, [rsi]
    cmp al, ']'
    jne .not_close
    inc ecx
    jmp .seek_open
.not_close:
    cmp al, '['
    jne .seek_open
    dec ecx
    jnz .seek_open
    jmp .next_ip

.raw_fallback:
    mov rsi, r12
.copy_raw:
    mov al, [rsi]
    test al, al
    jz .vm_done
    mov [r13 + r14], al
    inc r14
    inc rsi
    jmp .copy_raw

.vm_done:
    mov byte [r13 + r14], 0
    mov rax, r14

    add rsp, 40
    pop r15
    pop r14
    pop r13
    pop r12
    pop rdi
    pop rsi
    pop rbx
    ret

.vm_syntax_err:
    add rsp, 40
    pop r15
    pop r14
    pop r13
    pop r12
    pop rdi
    pop rsi
    pop rbx
    jmp print_err_vm
