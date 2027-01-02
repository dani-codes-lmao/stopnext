; newstuff/hard_vm.asm
default rel
bits 64

global run_hard_vm
extern vm_flush_now
extern GetStdHandle
extern ReadFile
extern WriteFile

section .bss
    bf_tape     resb 30000
    bf_io_byte  resb 4
    bf_io_done  resd 1

section .text

; rcx = code_ptr (decoded ASCII)
; rdx = out_ptr  (output buffer for Inception check & stdout)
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

    mov r12, rcx            ; code base
    mov r13, rdx            ; out_buf base
    xor r14, r14            ; out_len = 0

    ; Zero the 30,000-byte tape
    lea rdi, [bf_tape]
    xor eax, eax
    mov ecx, 30000 / 8
    rep stosq

    ; Check if code contains at least one BF op; otherwise raw-text fallback
    mov rsi, r12
    xor ebx, ebx
.scan_ops:
    mov al, [rsi]
    test al, al
    jz .check_has_ops
    cmp al, '>'
    je .found_op
    cmp al, '<'
    je .found_op
    cmp al, '+'
    je .found_op
    cmp al, '-'
    je .found_op
    cmp al, '.'
    je .found_op
    cmp al, ','
    je .found_op
    cmp al, '['
    je .found_op
    cmp al, ']'
    je .found_op
    inc rsi
    jmp .scan_ops
.found_op:
    mov ebx, 1
.check_has_ops:
    test ebx, ebx
    jz .raw_fallback

    ; Initialize IP (rsi) and Tape Pointer (rbx = 0..29999)
    mov rsi, r12
    xor ebx, ebx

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
    lea rdi, [bf_tape]
    mov al, [rdi + rbx]
    mov [r13 + r14], al
    inc r14
    jmp .next_ip

.op_in:
    ; Flush any pending output before reading stdin
    mov rcx, r13
    mov rdx, r14
    call .flush_slice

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
    mov ecx, 1              ; bracket depth
.seek_close:
    inc rsi
    mov al, [rsi]
    test al, al
    jz .vm_done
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
    mov ecx, 1              ; bracket depth
.seek_open:
    dec rsi
    cmp rsi, r12
    jb .vm_done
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

.flush_slice:
    ; Helper to print buffered output immediately when ',' blocks for input
    test rdx, rdx
    jz .flush_ret
    push rcx
    push rdx
    mov ecx, -11            ; STD_OUTPUT_HANDLE
    call GetStdHandle
    mov rcx, rax
    pop r8                  ; len
    pop rdx                 ; buf
    lea r9, [bf_io_done]
    mov qword [rsp + 32], 0
    call WriteFile
.flush_ret:
    ret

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
