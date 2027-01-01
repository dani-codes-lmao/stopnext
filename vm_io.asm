; StopNext (.sn) - Console I/O, Integer Formatting & PRNG
default rel

extern out_buf
extern bytes_io
extern GetStdHandle
extern ReadFile
extern WriteFile
extern GetTickCount64

global vm_flush_now
global vm_write_int
global vm_read_input
global vm_gen_rand

section .bss
    num_buf     resb 32         ; Integer-to-ASCII scratch buffer
    in_line     resb 64         ; User input line buffer
    rng_seed    resq 1          ; PRNG state
    rng_init    resb 1          ; 1 if PRNG seeded

section .text

; Flushes pending bytes in out_buf to stdout and resets rdi
vm_flush_now:
    lea rax, [out_buf]
    sub rdi, rax
    test rdi, rdi
    jz .flush_done

    push rsi
    mov r8d, edi
    sub rsp, 40                 ; 32 shadow + 8 alignment (with push rsi = 16-byte aligned)
    mov ecx, -11                ; STD_OUTPUT_HANDLE
    call GetStdHandle
    mov rcx, rax
    lea rdx, [out_buf]
    lea r9, [bytes_io]
    mov qword [rsp + 32], 0
    call WriteFile
    add rsp, 40
    pop rsi

.flush_done:
    lea rdi, [out_buf]
    ret

; Reads a signed 64-bit integer from stdin into rax
vm_read_input:
    call vm_flush_now

    push rsi
    push rdi
    sub rsp, 48                 ; 32 shadow + 8 stack arg + 8 alignment
    mov ecx, -10                ; STD_INPUT_HANDLE
    call GetStdHandle
    mov rcx, rax
    lea rdx, [in_line]
    mov r8d, 63
    lea r9, [bytes_io]
    mov qword [rsp + 32], 0
    call ReadFile
    add rsp, 48
    pop rdi
    pop rsi

    lea rcx, [in_line]
    mov edx, [bytes_io]
    mov byte [rcx + rdx], 0

.in_ws:
    mov al, [rcx]
    cmp al, ' '
    je .in_ws_next
    cmp al, 9
    je .in_ws_next
    jmp .in_sign
.in_ws_next:
    inc rcx
    jmp .in_ws

.in_sign:
    xor r8d, r8d
    cmp byte [rcx], '-'
    jne .in_digits_init
    mov r8d, 1
    inc rcx

.in_digits_init:
    xor rax, rax
.in_digits:
    movzx rdx, byte [rcx]
    cmp dl, '0'
    jl .in_done
    cmp dl, '9'
    jg .in_done
    sub dl, '0'
    imul rax, 10
    add rax, rdx
    inc rcx
    jmp .in_digits

.in_done:
    test r8d, r8d
    jz .in_ret
    neg rax
.in_ret:
    ret

; Generates random integer in [0, rcx - 1] -> returns in rax
vm_gen_rand:
    push rcx                    ; save max

    cmp byte [rng_init], 1
    je .gen_step

    push rsi
    push rdi
    sub rsp, 32
    call GetTickCount64
    add rsp, 32
    pop rdi
    pop rsi
    mov [rng_seed], rax
    mov byte [rng_init], 1

.gen_step:
    mov rax, [rng_seed]
    mov rcx, 6364136223846793005
    mul rcx
    mov rcx, 1442695040888963407
    add rax, rcx
    mov [rng_seed], rax

    shr rax, 16
    xor rdx, rdx
    pop rcx                     ; restore max
    div rcx
    mov rax, rdx
    ret

; Writes signed 64-bit integer in rax to [rdi]
vm_write_int:
    test rax, rax
    jns .pos_int
    mov byte [rdi], '-'
    inc rdi
    neg rax
.pos_int:
    lea rbx, [num_buf + 31]
    mov rcx, 10
.div_loop:
    xor rdx, rdx
    div rcx
    add dl, '0'
    mov [rbx], dl
    dec rbx
    test rax, rax
    jnz .div_loop
.copy_digits:
    inc rbx
    lea rcx, [num_buf + 32]
    cmp rbx, rcx
    jge .int_done
    mov al, [rbx]
    mov [rdi], al
    inc rdi
    jmp .copy_digits
.int_done:
    ret
