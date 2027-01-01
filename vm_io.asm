; StopNext (.sn) - Console I/O, Float Formatting/Parsing & PRNG
default rel

extern out_buf
extern bytes_io
extern GetStdHandle
extern ReadFile
extern WriteFile
extern GetTickCount64

global vm_flush_now
global vm_write_float
global vm_parse_float
global vm_read_line
global vm_gen_rand

section .bss
    num_buf     resb 32
    rng_seed    resq 1
    rng_init    resb 1

section .data
    ten_d       dq 10.0
    zero_d      dq 0.0
    round_eps   dq 0.00005
    scale_10k   dq 10000.0

section .text

vm_flush_now:
    lea rax, [out_buf]
    sub rdi, rax
    test rdi, rdi
    jz .flush_done

    push rsi
    mov r8d, edi
    sub rsp, 40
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

; Reads a line of text from stdin into [rdx] (max 255 chars), strips \r\n
vm_read_line:
    push rdx
    call vm_flush_now
    pop rdx

    push rsi
    push rdi
    push rdx
    sub rsp, 40                 ; 32 shadow + 8 stack arg (3 pushes = 16-byte aligned)
    mov ecx, -10                ; STD_INPUT_HANDLE
    call GetStdHandle
    mov rcx, rax
    mov rdx, [rsp + 40]         ; buffer pointer
    mov r8d, 254
    lea r9, [bytes_io]
    mov qword [rsp + 32], 0
    call ReadFile
    add rsp, 40
    pop rdx
    pop rdi
    pop rsi

    mov eax, [bytes_io]
.strip_nl:
    test eax, eax
    jz .rl_done
    mov cl, [rdx + rax - 1]
    cmp cl, 10
    je .dec_rl
    cmp cl, 13
    je .dec_rl
    jmp .rl_done
.dec_rl:
    dec eax
    jmp .strip_nl
.rl_done:
    mov byte [rdx + rax], 0
    ret

; Parses ASCII float at [rcx] -> returns double in xmm0, advances rcx
vm_parse_float:
.pf_ws:
    mov al, [rcx]
    cmp al, ' '
    je .pf_ws_next
    cmp al, 9
    je .pf_ws_next
    jmp .pf_sign
.pf_ws_next:
    inc rcx
    jmp .pf_ws

.pf_sign:
    xor r8d, r8d
    cmp byte [rcx], '-'
    jne .pf_int_init
    mov r8d, 1
    inc rcx

.pf_int_init:
    xorpd xmm0, xmm0
    movsd xmm2, [ten_d]
.pf_int_loop:
    movzx eax, byte [rcx]
    cmp al, '0'
    jl .pf_chk_dot
    cmp al, '9'
    jg .pf_chk_dot
    sub al, '0'
    mulsd xmm0, xmm2
    cvtsi2sd xmm1, eax
    addsd xmm0, xmm1
    inc rcx
    jmp .pf_int_loop

.pf_chk_dot:
    cmp byte [rcx], '.'
    jne .pf_apply_sign
    inc rcx
    movsd xmm3, [ten_d]         ; divisor = 10.0, 100.0, ...
.pf_frac_loop:
    movzx eax, byte [rcx]
    cmp al, '0'
    jl .pf_apply_sign
    cmp al, '9'
    jg .pf_apply_sign
    sub al, '0'
    cvtsi2sd xmm1, eax
    divsd xmm1, xmm3
    addsd xmm0, xmm1
    mulsd xmm3, xmm2
    inc rcx
    jmp .pf_frac_loop

.pf_apply_sign:
    test r8d, r8d
    jz .pf_done
    movsd xmm1, [zero_d]
    subsd xmm1, xmm0
    movapd xmm0, xmm1
.pf_done:
    ret

; Writes double in xmm0 to [rdi] (prints clean integer if whole, or up to 4 decimals)
vm_write_float:
    ucomisd xmm0, [zero_d]
    jae .wf_pos
    mov byte [rdi], '-'
    inc rdi
    movsd xmm1, [zero_d]
    subsd xmm1, xmm0
    movapd xmm0, xmm1

.wf_pos:
    addsd xmm0, [round_eps]     ; round to nearest 0.0001
    cvttsd2si rax, xmm0         ; integer part in rax
    cvtsi2sd xmm1, rax
    subsd xmm0, xmm1            ; fractional part in xmm0
    mulsd xmm0, [scale_10k]
    cvttsd2si r8, xmm0          ; 4-digit fraction (0..9999) in r8

    ; Write integer part
    call vm_write_uint64

    test r8, r8
    jz .wf_done                 ; omit decimal point if whole number!

    mov byte [rdi], '.'
    inc rdi

    ; Extract 4 decimal digits into num_buf[0..3]
    mov rax, r8
    mov rcx, 10
    xor rdx, rdx
    div rcx
    add dl, '0'
    mov [num_buf + 3], dl
    xor rdx, rdx
    div rcx
    add dl, '0'
    mov [num_buf + 2], dl
    xor rdx, rdx
    div rcx
    add dl, '0'
    mov [num_buf + 1], dl
    add al, '0'
    mov [num_buf + 0], al

    ; Trim trailing zeros (e.g. 5.5000 -> 5.5)
    mov ecx, 4
.trim_z:
    cmp ecx, 1
    jle .emit_frac
    lea rbx, [num_buf]
    cmp byte [rbx + rcx - 1], '0'
    jne .emit_frac
    dec ecx
    jmp .trim_z

.emit_frac:
    xor edx, edx
.ef_loop:
    cmp edx, ecx
    jge .wf_done
    lea rbx, [num_buf]
    mov al, [rbx + rdx]
    stosb
    inc edx
    jmp .ef_loop

.wf_done:
    ret

vm_write_uint64:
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
    stosb
    jmp .copy_digits
.int_done:
    ret

vm_gen_rand:
    push rcx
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
    pop rcx
    div rcx
    mov rax, rdx
    ret
